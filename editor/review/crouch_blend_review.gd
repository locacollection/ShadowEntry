extends SceneTree
## Isolated moderate-crouch review on both actual equipped operator rigs.
const Assembly=preload("res://editor/review/character_assembly.gd")
const Motion=preload("res://editor/review/equipped_room_motion.gd")
const Pose=preload("res://game/presentation/pose_transition.gd")
const Review=preload("res://game/presentation/blend_contact_review.gd")
const Correction=preload("res://game/presentation/world_contact_correction.gd")
const Library=preload("res://game/presentation/contact_profile_library.gd")
var actors: Array[Dictionary]=[]
var clips: Dictionary={}
var axes: Dictionary={}
var speeds: Dictionary={}

func _initialize() -> void:
	call_deferred("_run")

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _load(folder: String,work: String,inputs: Dictionary) -> bool:
	var reference:=Assembly._read(work.path_join("appearance-navy/clothed_report.json"))
	if inputs.get("schema")!=1 or inputs.get("approval")!=false or inputs.get("family")!="moderate_crouch" or inputs.get("target_sha256")!=reference.get("sha256") or inputs.get("phase_reference")!="crouch_forward_mocap" or not inputs.get("clips") is Array or inputs["clips"].size()!=4:
		return false
	for palette in Assembly.PALETTES:
		var item:=Assembly.build(work.path_join("appearance-"+palette),work.path_join("assembly-kit"),palette)
		if not item["ok"]:
			return false
		root.add_child(item["root"])
		actors.append(item)
	var expected: Dictionary={"crouch_forward_mocap":Vector2.DOWN,"crouch_back_mocap_alt_1":Vector2.UP,"crouch_left_mocap_alt_2":Vector2.RIGHT,"crouch_right_mocap_alt_1":Vector2.LEFT}
	for row in inputs["clips"]:
		var id: String=row["id"]
		if not expected.has(id) or clips.has(id) or row.get("approval")!=false:
			return false
		var axis:=Vector2(float(row["axis"][0]),float(row["axis"][1]))
		var speed:=float(row["speed_mps"])
		var phase:=float(row["phase_alignment"]["phase_offset_cycles"])
		if not axis.is_equal_approx(expected[id]) or not is_finite(speed) or speed<0.12 or speed>1.5 or not is_finite(phase) or phase<0.0 or phase>=1.0:
			return false
		var model:=Assembly._verified_model(folder.path_join(id+".glb"),String(row["sha256"]),folder.path_join(id+"-validation.json"))
		if model==null:
			return false
		root.add_child(model)
		model.hide()
		var skeleton:=Assembly._find_skeleton(model)
		var player:=Motion._player(model)
		if skeleton==null or player==null:
			return false
		var names: Array[StringName]=[]
		for name in player.get_animation_list():
			if name!=&"RESET":
				names.append(name)
		if names.size()!=1:
			return false
		var mappings: Array[PackedInt32Array]=[]
		for entry in actors:
			var mapping:=Motion._rest_map(skeleton,entry["skeleton"])
			if mapping.size()!=53:
				return false
			mappings.append(mapping)
		player.play(names[0])
		player.pause()
		clips[id]={"source":skeleton,"player":player,"clip":player.get_animation(names[0]),"mappings":mappings,"speed":speed,"offset":phase}
		axes[id]=axis
		speeds[id]=speed
	return actors.size()==2 and clips.size()==4

func _states(mix: Dictionary,index: int) -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	for id in mix["weights"]:
		var state: Dictionary=clips[id].duplicate()
		state["mapping"]=state["mappings"][index]
		state["weight"]=mix["weights"][id]
		result.append(state)
	return result

func _cycle(index: int,mix: Dictionary,direction: Vector2,step: float,count: int,profile: Dictionary={}) -> Dictionary:
	var entry: Dictionary=actors[index]
	var s: Skeleton3D=entry["skeleton"]
	var actor: Node3D=entry["root"]
	var pelvis:=s.find_bone("pelvis")
	if pelvis<0:
		return {}
	var states:=_states(mix,index)
	var pose:=Pose.new()
	var rows: Array[Dictionary]=[]
	var poses: Array[Dictionary]=[]
	var heights: Array[float]=[]
	if not pose.advance_directional(states,s,Pose.DURATION,0.0):
		return {}
	for i in range(count+1):
		if i>0 and not pose.advance_directional(states,s,1.0/Review.FPS,step):
			return {}
		if not profile.is_empty():
			var phase:=float(i)/float(count)
			if not Correction.lift_pelvis(s,actor,float(profile["lift_m"])) or not Correction.leg(s,actor,"l",Correction.profile_offset(profile,"left",phase)) or not Correction.leg(s,actor,"r",Correction.profile_offset(profile,"right",phase)):
				return {"replay_failed":true}
		var sample:=Review.sample(s,actor)
		if sample.is_empty():
			return {}
		rows.append(sample)
		poses.append(Correction.capture(s))
		var height:=actor.to_local(s.to_global(s.get_bone_global_pose(pelvis).origin)).y
		if not is_finite(height):
			return {}
		heights.append(height)
	var measured:=Review.measure(rows,direction*step*float(profile.get("stride_scale",1.0)))
	if measured.is_empty():
		return {}
	var median:=Review._median(heights)
	var low: float=heights.min()
	var high: float=heights.max()
	var posture_ok:=median>=0.63 and median<=0.77 and low>=0.58 and high<=0.81
	return {"rows":rows,"poses":poses,"measured":measured,"posture":{"median_m":median,"minimum_m":low,"maximum_m":high,"passing":posture_ok}}

func _run() -> void:
	var folder:=OS.get_environment("SE_CROUCH_BLEND_DIR")
	var work:=OS.get_environment("SE_CROUCH_BLEND_WORK")
	var inputs:=Assembly._read(folder.path_join("crouch_blend_inputs.json"))
	if folder.is_empty() or work.is_empty() or not _load(folder,work,inputs):
		_fail("Invalid crouched blend inputs.")
		return
	var results: Array[Dictionary]=[]
	var profiles: Array[Dictionary]=[]
	var identities: Dictionary={}
	for row in inputs["clips"]:
		identities[row["id"]]={"source_id":row["id"],"sha256":row["sha256"]}
	for j in range(8):
		var direction: Vector2=Library.AXES[j].normalized()
		var label: String=Library.LABELS[j]
		var mix:=Pose.directional_mix(direction,0.0,axes,speeds)
		if mix.is_empty() or mix["weights"].size()!=(1 if j%2==0 else 2):
			_fail("Invalid crouch blend "+label)
			return
		var stride:=0.0
		for state in _states(mix,0):
			var clip: Animation=state["clip"]
			stride+=float(state["weight"])*float(state["speed"])*clip.length
		var count:=roundi(stride/float(mix["speed"])*Review.FPS)
		if count<20 or count>240 or not is_finite(stride):
			_fail("Invalid crouch cycle stride.")
			return
		var step:=stride/float(count)
		var raw:=_cycle(0,mix,direction,step,count)
		if raw.is_empty():
			_fail("Missing crouched cycle "+label)
			return
		var trial:=Correction.evaluate(actors[0]["skeleton"],actors[0]["root"],raw["rows"],raw["poses"],direction*step,raw["measured"])
		# Preserve the seven already qualified blends. Refine only the
		# previously blocked forward diagonal using the same original poses.
		if label=="forward_negative_x" and not trial.is_empty() and trial["result"]["status"]!="calibration_candidate":
			var refined:=Correction.evaluate(actors[0]["skeleton"],actors[0]["root"],raw["rows"],raw["poses"],direction*step,raw["measured"],true)
			if refined.is_empty():
				_fail("Incomplete diagonal refinement.")
				return
			print("V2_CROUCH_DIAGONAL_REFINEMENT ",JSON.stringify({"previous_slip_mps":trial["result"]["median_world_slip_mps"],"refined_slip_mps":refined["result"]["median_world_slip_mps"],"status":refined["result"]["status"],"correction":refined["correction"],"approval":false}))
			var improves: bool=refined["result"]["reasons"].size()<trial["result"]["reasons"].size() or (refined["result"]["reasons"].size()==trial["result"]["reasons"].size() and float(refined["result"]["median_world_slip_mps"])<float(trial["result"]["median_world_slip_mps"]))
			if improves:
				trial=refined

		if trial.is_empty():
			_fail("Crouch contact evaluation failed "+label)
			return
		var result: Dictionary={"direction":label,"weights":mix["weights"],"nominal_stride_m":stride,"baseline":raw["measured"],"baseline_posture":raw["posture"],"corrected":trial["result"],"correction":trial["correction"],"replay":[],"approval":false}
		var decoded: Variant=JSON.parse_string(JSON.stringify(trial["profile"]))
		if not decoded is Dictionary or not Correction.profile_valid(decoded):
			_fail("Invalid crouch correction profile "+label)
			return
		var profile: Dictionary=decoded
		var passing: bool=bool(raw["posture"]["passing"]) and trial["result"]["status"]=="calibration_candidate"
		for index in range(2):
			var replay:=_cycle(index,mix,direction,step,count,profile)
			if replay.is_empty():
				_fail("Missing crouch profile replay "+label)
				return
			if replay.get("replay_failed",false):
				result["replay"].append({"actor":index,"status":"blocked_ik"})
				passing=false
				continue
			var measured: Dictionary=replay["measured"]
			var replay_ok: bool=measured["status"]=="calibration_candidate" and replay["posture"]["passing"] and absf(float(measured["median_world_slip_mps"])-float(trial["result"]["median_world_slip_mps"]))<=0.003
			result["replay"].append({"actor":index,"status":"calibration_candidate" if replay_ok else "blocked","median_world_slip_mps":measured["median_world_slip_mps"],"posture":replay["posture"],"reasons":measured["reasons"]})
			passing=passing and replay_ok
		result["status"]="calibration_candidate" if passing else "blocked"
		results.append(result)
		if passing:
			profile["direction"]=label
			profile["direction_xz"]=[direction.x,direction.y]
			profile["nominal_stride_m"]=stride
			profile["weights"]=mix["weights"]
			profile["replay"]=result["replay"]
			profiles.append(profile)
		print("V2_CROUCH_BLEND ",JSON.stringify(result))
	var out:=FileAccess.open(folder.path_join("crouch_blend_report.json"),FileAccess.WRITE)
	if out==null:
		_fail("Cannot save crouched blend review.")
		return
	out.store_string(JSON.stringify({"schema":1,"approval":false,"family":"moderate_crouch","source_clips":identities,"directions":results,"profiles":profiles,"passing":profiles.size()}))
	out.close()
	print("V2_CROUCH_BLEND_REVIEW PASS reviewed=8 actors=2 candidates=",profiles.size()," approved=0")
	quit(0)
