extends SceneTree
## Compare original and independent backward candidates on identical native target.
const Assembly=preload("res://editor/review/character_assembly.gd")
const Motion=preload("res://editor/review/equipped_room_motion.gd")
const Pose=preload("res://game/presentation/pose_transition.gd")
const Review=preload("res://game/presentation/blend_contact_review.gd")
const Correction=preload("res://game/presentation/world_contact_correction.gd")

func _initialize() -> void:
	call_deferred("_run")

func _load(folder: String,id: String,report: Dictionary,score: Dictionary,target: Skeleton3D) -> Dictionary:
	var rows: Array=report["clips"].filter(func(row):return row["id"]==id)
	if rows.size()!=1 or score["status"]!="calibration_candidate":
		return {}
	var model:=Assembly._verified_model(folder.path_join(id+".glb"),String(rows[0]["sha256"]),folder.path_join(id+"-validation.json"))
	if model==null:
		return {}
	root.add_child(model)
	model.hide()
	var s:=Assembly._find_skeleton(model)
	var player:=Motion._player(model)
	if s==null or player==null:
		return {}
	var indices:=Motion._rest_map(s,target)
	var names:=player.get_animation_list()
	var playable: Array[StringName]=[]
	for name in names:
		if name!=&"RESET":
			playable.append(name)
	if indices.size()!=53 or playable.size()!=1:
		return {}
	player.play(playable[0])
	player.pause()
	var axis: Array=score["expected_direction_xz"]
	return {"source":s,"player":player,"clip":player.get_animation(playable[0]),"mapping":indices,"speed":float(score["estimated_speed_mps"])*float(score["direction_dot"]),"offset":float(score["phase_alignment"]["phase_offset_cycles"]),"axis":Vector2(float(axis[0]),float(axis[1])),"model":model}

func _measure(target: Skeleton3D,actor: Node3D,states: Dictionary,direction: Vector2) -> Dictionary:
	var axes: Dictionary={}
	var speeds: Dictionary={}
	for id in states:
		axes[id]=states[id]["axis"]
		speeds[id]=states[id]["speed"]
	var mix:=Pose.directional_mix(direction,0.0,axes,speeds)
	if mix.is_empty():
		return {}
	var active: Array[Dictionary]=[]
	var stride:=0.0
	for id in mix["weights"]:
		var state: Dictionary=states[id].duplicate()
		state["weight"]=mix["weights"][id]
		var clip: Animation=state["clip"]
		stride+=float(state["weight"])*float(state["speed"])*clip.length
		active.append(state)
	var count:=roundi(stride/float(mix["speed"])*Review.FPS)
	if count<20 or count>240:
		return {}
	var step:=stride/float(count)
	var pose:=Pose.new()
	var rows: Array[Dictionary]=[]
	var poses: Array[Dictionary]=[]
	if not pose.advance_directional(active,target,Pose.DURATION,0.0):
		return {}
	for i in range(count+1):
		if i>0 and not pose.advance_directional(active,target,1.0/Review.FPS,step):
			return {}
		var sample:=Review.sample(target,actor)
		if sample.is_empty():
			return {}
		rows.append(sample)
		poses.append(Correction.capture(target))
	var raw:=Review.measure(rows,direction*step)
	if raw.is_empty():
		return {}
	var trial:=Correction.evaluate(target,actor,rows,poses,direction*step,raw)
	if trial.is_empty():
		return {}
	return {"baseline":raw,"corrected":trial["result"],"correction":trial["correction"]}

func _run() -> void:
	var base_dir:=OS.get_environment("SE_BACKWARD_BASELINE")
	var alt_dir:=OS.get_environment("SE_BACKWARD_ALTERNATIVES")
	var char_dir:=OS.get_environment("SE_CHARACTER_REVIEW")
	var base:=Assembly._read(base_dir.path_join("retarget_report.json"))
	var alternatives:=Assembly._read(alt_dir.path_join("retarget_report.json"))
	var quality:=Assembly._read(base_dir.path_join("directional_quality_report.json"))
	var alt_quality:=Assembly._read(alt_dir.path_join("backward_quality_report.json"))
	var character:=Assembly._read(char_dir.path_join("clothed_report.json"))
	if base.get("target_sha256")!=character.get("sha256") or alternatives.get("target_sha256")!=character.get("sha256") or base.get("approval")!=false or alternatives.get("approval")!=false or quality.get("approval")!=false or alt_quality.get("approval")!=false:
		push_error("Unverified backward comparison inputs")
		quit(1)
		return
	var actor:=Assembly._verified_model(char_dir.path_join("clothed_candidate.glb"),String(character["sha256"]),char_dir.path_join("validation.json"))
	if actor==null:
		quit(1)
		return
	root.add_child(actor)
	var target:=Assembly._find_skeleton(actor)
	if target==null:
		quit(1)
		return
	var lateral_scores: Array=quality["clips"].filter(func(row): return row["id"] in ["walk_left","walk_right"])
	var lateral: Dictionary={}
	for score in lateral_scores:
		var id: String=score["id"]
		var state:=_load(base_dir,id,base,score,target)
		if state.is_empty():
			quit(1)
			return
		lateral[id]=state
	var originals: Array=quality["clips"].filter(func(row):return row["id"]=="walk_back")
	var scores: Array=originals+alt_quality["clips"]
	var result: Array[Dictionary]=[]
	for score in scores:
		var id: String=score["id"]
		if score["status"]!="calibration_candidate":
			result.append({"id":id,"status":"blocked_native_calibration","reasons":score["reasons"],"approval":false})
			print("V2_BACKWARD_CONTACT ",JSON.stringify(result[-1]))
			continue
		var is_base:=id=="walk_back"
		var state:=_load(base_dir if is_base else alt_dir,id,base if is_base else alternatives,score,target)
		if state.is_empty():
			push_error("Cannot load backward candidate "+id)
			quit(1)
			return
		var states:=lateral.duplicate()
		states[id]=state
		var checks: Dictionary={}
		var passed:=0
		for direction in [Vector2(0,-1),Vector2(1,-1).normalized(),Vector2(-1,-1).normalized()]:
			var measured:=_measure(target,actor,states,direction)
			if measured.is_empty():
				push_error("Incomplete backward comparison "+id)
				quit(1)
				return
			checks[str(direction)]=measured
			if measured["corrected"]["status"]=="calibration_candidate":
				passed+=1
		result.append({"id":id,"status":"reviewed","passing":passed,"directions":checks,"approval":false})
		print("V2_BACKWARD_CONTACT ",JSON.stringify(result[-1]))
		var model: Node3D=state["model"]
		model.free()
	var output:=FileAccess.open(alt_dir.path_join("backward_contact_report.json"),FileAccess.WRITE)
	if output==null:
		quit(1)
		return
	output.store_string(JSON.stringify({"approval":false,"candidates":result}))
	output.close()
	print("V2_BACKWARD_CONTACT_REVIEW PASS reviewed=",result.size()," approved=0")
	quit(0)
