extends "res://editor/review/crouch_blend_review.gd"
## Candidate-only transition tests with the same pose sampler and contact profiles.
const DT:=1.0/60.0
const FloorGuard=preload("res://game/presentation/transition_floor_guard.gd")

func _idle_state(folder: String,id: String,report: Dictionary) -> Dictionary:
	var matches: Array=report["clips"].filter(func(row):return row.get("id")==id)
	if matches.size()!=1 or matches[0].get("approval")!=false:
		return {}
	var model:=Assembly._verified_model(folder.path_join(id+".glb"),String(matches[0]["sha256"]),folder.path_join(id+"-validation.json"))
	if model==null:
		return {}
	root.add_child(model)
	model.hide()
	var source:=Assembly._find_skeleton(model)
	var player:=Motion._player(model)
	if source==null or player==null:
		return {}
	var names: Array[StringName]=[]
	for name in player.get_animation_list():
		if name!=&"RESET":
			names.append(name)
	if names.size()!=1:
		return {}
	var mappings: Array[PackedInt32Array]=[]
	for entry in actors:
		var mapping:=Motion._rest_map(source,entry["skeleton"])
		if mapping.size()!=53:
			return {}
		mappings.append(mapping)
	player.play(names[0])
	player.pause()
	return {"source":source,"player":player,"clip":player.get_animation(names[0]),"mappings":mappings}

func _idle(pose,entry: Dictionary,state: Dictionary,id: String,index: int,dt: float) -> bool:
	return pose.advance(id,state["source"],entry["skeleton"],state["mappings"][index],state["player"],state["clip"],dt,dt)

func _observe(entry: Dictionary,metrics: Dictionary,guard: RefCounted=null) -> bool:
	var s: Skeleton3D=entry["skeleton"]
	var actor: Node3D=entry["root"]
	if guard!=null and not guard.apply(s,actor,DT):
		return false
	var feet:=Review.sample(s,actor)
	if feet.is_empty():
		return false
	for key in feet:
		var point: Vector3=actor.to_global(feet[key])
		if metrics["previous"].has(key):
			var previous: Vector3=metrics["previous"][key]
			metrics["peak_step_m"]=maxf(float(metrics["peak_step_m"]),point.distance_to(previous))
		metrics["previous"][key]=point
		if key.begins_with("ball"):
			metrics["minimum_toe_y_m"]=minf(float(metrics["minimum_toe_y_m"]),point.y)
	var h:=actor.to_local(s.to_global(s.get_bone_global_pose(s.find_bone("pelvis")).origin)).y
	if not is_finite(h):
		return false
	metrics["last_pelvis_m"]=h
	metrics["frames"]+=1
	return true

func _fixture(index: int,direction: Vector2,standing: Dictionary,crouched: Dictionary,library,guard_enabled: bool=true) -> Dictionary:
	var entry: Dictionary=actors[index]
	var actor: Node3D=entry["root"]
	var s: Skeleton3D=entry["skeleton"]
	actor.position=Vector3.ZERO
	var pose:=Pose.new()
	var runtime=Library.Runtime.new()
	var guard: RefCounted=FloorGuard.new() if guard_enabled else null
	var metrics: Dictionary={"previous":{},"frames":0,"peak_step_m":0.0,"minimum_toe_y_m":1.0,"last_pelvis_m":0.0}
	if not _idle(pose,entry,standing,"idle",index,DT) or not _observe(entry,metrics,guard):
		return {}
	var stand_height:=float(metrics["last_pelvis_m"])
	# Both stance transitions and stationary start/stop are sampled at 60 Hz.
	for i in range(24):
		if not _idle(pose,entry,crouched,"crouch_idle_moderate",index,DT) or not _observe(entry,metrics,guard):
			return {}
	var idle_height:=float(metrics["last_pelvis_m"])
	var mix:=Pose.directional_mix(direction,0.0,axes,speeds)
	if mix.is_empty():
		return {}
	var states:=_states(mix,index)
	var profile: Dictionary=library.sample(direction,0.0)
	if profile.is_empty():
		return {}
	var scale:=float(profile["stride"])
	var speed:=float(mix["speed"])*scale
	for i in range(90):
		var distance:=speed*DT
		actor.position+=Vector3(direction.x,0,direction.y)*distance
		if not pose.prepare_direction(s,direction) or not pose.advance_directional(states,s,DT,distance/scale):
			return {}
		var correction: Dictionary=library.sample(direction,pose.phase)
		runtime.apply(s,actor,correction,DT,smoothstep(0.0,1.0,pose.elapsed/Pose.DURATION))
		if not _observe(entry,metrics,guard):
			return {}
	var stop:=actor.position
	for i in range(24):
		if not _idle(pose,entry,crouched,"crouch_idle_moderate",index,DT) or not _observe(entry,metrics,guard):
			return {}
	var stop_height:=float(metrics["last_pelvis_m"])
	for i in range(24):
		if not _idle(pose,entry,standing,"idle",index,DT) or not _observe(entry,metrics,guard):
			return {}
	var reasons: Array[String]=[]
	if stand_height-idle_height<0.10 or idle_height<0.63 or idle_height>0.77 or absf(stop_height-idle_height)>0.04 or absf(float(metrics["last_pelvis_m"])-stand_height)>0.04:
		reasons.append("stance_height")
	if actor.position.distance_to(stop)>0.000001:
		reasons.append("stationary_root_motion")
	if float(metrics["peak_step_m"])>0.18:
		reasons.append("abrupt_world_foot_step")
	if float(metrics["minimum_toe_y_m"])< -0.04:
		reasons.append("ground_penetration")
	if runtime.rejected_frames>4:
		reasons.append("contact_ik_rejections")
	metrics.erase("previous")
	metrics["stand_height_m"]=stand_height
	metrics["idle_height_m"]=idle_height
	metrics["stop_height_m"]=stop_height
	metrics["travel_m"]=stop.length()
	metrics["ik_applied"]=runtime.applied_frames
	metrics["ik_rejected"]=runtime.rejected_frames
	metrics["floor_guard_enabled"]=guard_enabled
	if guard!=null:
		metrics["floor_guard"]={"applied_frames":guard.applied_frames,"peak_lift_m":guard.peak_lift_m,"peak_change_m":guard.peak_change_m,"minimum_raw_toe_m":guard.minimum_raw_toe_m,"rejected_frames":guard.rejected_frames}
	metrics["reasons"]=reasons
	metrics["status"]="calibration_candidate" if reasons.is_empty() else "blocked"
	return metrics

func _run() -> void:
	var folder:=OS.get_environment("SE_CROUCH_BLEND_DIR")
	var work:=OS.get_environment("SE_CROUCH_BLEND_WORK")
	var idle_dir:=work.path_join("moderate-idle-retarget")
	var idle_quality:=Assembly._read(idle_dir.path_join("moderate_idle_quality.json"))
	if idle_quality.get("approval")!=false:
		_fail("Invalid moderate idle quality input.")
		return
	if idle_quality.get("status")!="calibration_candidate":
		print("V2_MODERATE_TRANSITION_SKIPPED idle blocked approved=0")
		quit(0)
		return
	var inputs:=Assembly._read(folder.path_join("crouch_blend_inputs.json"))
	var report:=Assembly._read(folder.path_join("crouch_blend_report.json"))
	if not _load(folder,work,inputs) or report.get("family")!="moderate_crouch" or int(report.get("passing",0))!=8:
		_fail("Incomplete qualified moderate crouch input.")
		return
	var identities: Dictionary={}
	for row in inputs["clips"]:
		identities[row["id"]]={"source_id":row["id"],"sha256":row["sha256"]}
	var library:=Library.new()
	if not library.load_report(report,identities):
		_fail("Invalid crouch profile library.")
		return
	var base_dir:=work.path_join("retarget-review")
	var base:=Assembly._read(base_dir.path_join("retarget_report.json"))
	var idle:=Assembly._read(idle_dir.path_join("retarget_report.json"))
	if base.get("approval")!=false or idle.get("approval")!=false or idle.get("source_family")!="CC0_moderate_idle_review" or base.get("target_sha256")!=inputs.get("target_sha256") or idle.get("target_sha256")!=inputs.get("target_sha256") or idle_quality.get("target_sha256")!=inputs.get("target_sha256") or idle["clips"][0].get("sha256")!=idle_quality.get("sha256"):
		_fail("Moderate idle identity mismatch.")
		return
	var standing:=_idle_state(base_dir,"idle",base)
	var crouched:=_idle_state(idle_dir,"crouch_idle_moderate",idle)
	if standing.is_empty() or crouched.is_empty():
		_fail("Missing verified idle animations.")
		return
	var results: Array[Dictionary]=[]
	var passing:=0
	for index in range(2):
		for j in range(8):
			var direction: Vector2=Library.AXES[j].normalized()
			var baseline:=_fixture(index,direction,standing,crouched,library,false)
			if baseline.is_empty():
				_fail("Incomplete uncorrected transition fixture.")
				return
			var result:=_fixture(index,direction,standing,crouched,library)
			if result.is_empty():
				_fail("Incomplete moderate transition fixture.")
				return
			result["baseline_status"]=baseline["status"]
			result["baseline_minimum_toe_y_m"]=baseline["minimum_toe_y_m"]
			result["baseline_peak_step_m"]=baseline["peak_step_m"]
			if baseline["status"]=="calibration_candidate" and result["status"]!="calibration_candidate":
				_fail("Floor guard regressed a qualified transition.")
				return
			result["actor"]=index
			result["direction"]=Library.LABELS[j]
			results.append(result)
			if result["status"]=="calibration_candidate":
				passing+=1
			print("V2_MODERATE_TRANSITION ",JSON.stringify(result))
	var file:=FileAccess.open(idle_dir.path_join("moderate_transition_report.json"),FileAccess.WRITE)
	if file==null:
		_fail("Cannot save moderate transition report.")
		return
	file.store_string(JSON.stringify({"schema":1,"approval":false,"idle_sha256":idle_quality["sha256"],"source_clips":identities,"results":results,"passing":passing}))
	file.close()
	print("V2_MODERATE_TRANSITION_REVIEW PASS reviewed=16 candidates=",passing," approved=0")
	quit(0)
