extends SceneTree
## Native playback and quantitative diagnostics. No gameplay approval.
const Assembly = preload("res://editor/review/character_assembly.gd")
const CLIPS := ["idle","walk_forward","run_forward","crouch_idle","crouch_walk"]
const MOCAP_CLIPS := ["walk_forward_mocap","walk_back","walk_left","walk_right"]
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _player(child)
		if found!=null:
			return found
	return null

func _settle() -> void:
	for i in range(3):
		await process_frame

func _pose_snapshot(s: Skeleton3D) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	for i in range(s.get_bone_count()):
		result.append(s.get_bone_global_pose(i))
	return result

func _foot(s: Skeleton3D, name: String) -> Vector3:
	return s.to_global(s.get_bone_global_pose(s.find_bone(name)).origin)

func _review_clip(dir: String, row: Dictionary, reference: Skeleton3D, camera: Camera3D) -> void:
	var id := String(row["id"])
	var actor := Assembly._verified_model(dir.path_join(id+".glb"),String(row["sha256"]),dir.path_join(id+"-validation.json"))
	if actor==null:
		check(false,"Invalid motion candidate: "+id)
		return
	root.add_child(actor)
	var skeleton := Assembly._find_skeleton(actor)
	var player := _player(actor)
	if skeleton==null or player==null or skeleton.get_bone_count()!=53:
		check(false,"Missing native animation or skeleton: "+id)
		actor.free()
		return
	for i in range(reference.get_bone_count()):
		var j := skeleton.find_bone(reference.get_bone_name(i))
		if j<0:
			check(false,"Missing target bone: "+reference.get_bone_name(i))
			continue
		var a := reference.get_bone_rest(i)
		var b := skeleton.get_bone_rest(j)
		check(a.origin.distance_to(b.origin)<0.002 and (a.basis.x-b.basis.x).length()<0.01 and (a.basis.y-b.basis.y).length()<0.01 and (a.basis.z-b.basis.z).length()<0.01,"Rest transform differs: "+id+"/"+reference.get_bone_name(i))
	var names := player.get_animation_list()
	var playable: Array[StringName] = []
	for name in names:
		if name!=&"RESET":
			playable.append(name)
	if playable.size()!=1:
		check(false,"Expected exactly one playable animation: "+id+" "+str(names))
		actor.free()
		return
	var clip := player.get_animation(playable[0])
	check(absf(clip.length-float(row["frames"]-1)/30.0)<0.08,"Native duration mismatch: "+id)
	for i in range(clip.get_track_count()):
		check(clip.track_get_type(i)!=Animation.TYPE_SCALE_3D,"Unexpected native scale track: "+id)
	var foot_ids := ["foot_l","foot_r","ball_l","ball_r"]
	for name in foot_ids:
		if skeleton.find_bone(name)<0:
			check(false,"Missing foot bone "+name)
			actor.free()
			return
	player.play(playable[0])
	player.pause()
	var first: Array[Transform3D] = []
	var moving := {}
	var foot_samples := {}
	var minimum_y := {}
	var maximum_y := {}
	var peak_step := {}
	for name in foot_ids:
		foot_samples[name]=[]
		minimum_y[name]=INF
		maximum_y[name]=-INF
		peak_step[name]=0.0
	var pelvis := skeleton.find_bone("pelvis")
	var root_index := skeleton.find_bone("Root")
	var pelvis_heights: Array[float]=[]
	var max_root_drift := 0.0
	var initial_root := Vector3.ZERO
	var frames := int(row["frames"])
	for frame in range(frames):
		player.seek(minf(float(frame)/30.0,clip.length),true)
		skeleton.force_update_all_bone_transforms()
		var current := _pose_snapshot(skeleton)
		pelvis_heights.append(skeleton.to_global(current[pelvis].origin).y)
		if frame==0:
			first=current
			initial_root=current[root_index].origin
		for i in range(current.size()):
			var t := current[i]
			check(t.origin.is_finite() and t.basis.is_finite(),"Nonfinite native pose: "+id)
			check(t.basis.get_scale().distance_to(first[i].basis.get_scale())<0.005,"Animated bone scale: "+id)
			if (t.basis.x-first[i].basis.x).length()>0.015 or (t.basis.y-first[i].basis.y).length()>0.015:
				moving[i]=true
		var drift := current[root_index].origin-initial_root
		max_root_drift=maxf(max_root_drift,Vector2(drift.x,drift.z).length())
		for name in foot_ids:
			var p := _foot(skeleton,name)
			var samples: Array = foot_samples[name]
			if not samples.is_empty():
				var prev: Vector3 = samples[-1]
				peak_step[name]=maxf(float(peak_step[name]),p.distance_to(prev))
			samples.append(p)
			minimum_y[name]=minf(float(minimum_y[name]),p.y)
			maximum_y[name]=maxf(float(maximum_y[name]),p.y)
	check(moving.size()>=5,"Insufficient native skeletal motion: "+id)
	check(max_root_drift<0.005,"Unexpected horizontal root motion: "+id)
	# Low foot-height samples are only contact candidates, not verified shoe-floor contact.
	var contact := {}
	for name in foot_ids:
		var samples: Array = foot_samples[name]
		var distances: Array[float] = []
		for i in range(1,samples.size()):
			var a: Vector3 = samples[i-1]
			var b: Vector3 = samples[i]
			if a.y<=float(minimum_y[name])+0.035 and b.y<=float(minimum_y[name])+0.035:
				distances.append(Vector2(b.x-a.x,b.z-a.z).length()*30.0)
		var avg := 0.0
		for d in distances:
			avg+=d
		contact[name]={"low_height_samples":distances.size(),"mean_horizontal_speed_mps":avg/maxi(1,distances.size()),"height_min_m":minimum_y[name],"height_max_m":maximum_y[name],"peak_step_m":peak_step[name]}
	# Preserve actual native world trajectories for source/bake/import comparison.
	var trace := {}
	for name in foot_ids:
		var rows: Array = []
		for p: Vector3 in foot_samples[name]:
			rows.append([p.x,p.y,p.z])
		trace[name]=rows
	var trace_file := FileAccess.open(dir.path_join(id+"-native-trace.json"),FileAccess.WRITE)
	if trace_file==null:
		check(false,"Cannot save native foot trace: "+id)
	else:
		trace_file.store_string(JSON.stringify({"id":id,"fps":30,"feet":trace,"pelvis_heights_m":pelvis_heights}))
		trace_file.close()
	# Capture three separate poses from the actual imported animation.
	for phase in [0.0,0.33,0.66]:
		player.seek(clip.length*float(phase),true)
		skeleton.force_update_all_bone_transforms()
		await _settle()
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image==null or image.is_empty():
			check(false,"Missing native motion frame "+id)
			continue
		var path := dir.path_join(id+"-"+str(roundi(float(phase)*100))+".png")
		var colors := {}
		for x in range(10,image.get_width(),10):
			for y in range(10,image.get_height(),10):
				colors[image.get_pixel(x,y).to_html(false)]=true
		check(colors.size()>=16 and image.save_png(path)==OK,"Blank native motion frame "+id)
		print("V2_MOTION_FRAME ",id," phase=",phase," sha256=",FileAccess.get_sha256(path))
	print("V2_NATIVE_MOTION ",JSON.stringify({"id":id,"duration_s":clip.length,"moving_bones":moving.size(),"root_drift_m":max_root_drift,"foot_diagnostics":contact,"foot_contact_approved":false}))
	actor.free()
	await _settle()

func _run() -> void:
	var dir := OS.get_environment("SE_RETARGET_REVIEW")
	var character_dir := OS.get_environment("SE_CHARACTER_REVIEW")
	var report := Assembly._read(dir.path_join("retarget_report.json"))
	var base := Assembly._read(character_dir.path_join("clothed_report.json"))
	var expected: Array= MOCAP_CLIPS if OS.get_environment("SE_MOTION_FAMILY")=="100STYLE" else CLIPS
	if OS.get_environment("SE_MOTION_FAMILY")=="100STYLE_backward_review":
		expected=[]
		if report.get("source_family")!="100STYLE_backward_review" or not report.get("clips") is Array or report["clips"].is_empty() or report["clips"].size()>4:
			push_error("Invalid alternative backward review family")
			quit(1)
			return
		for i in range(report["clips"].size()):
			expected.append("walk_back_alt_"+str(i+1))
	if OS.get_environment("SE_MOTION_FAMILY")=="100STYLE_crouch_review":
		expected=[]
		if report.get("source_family")!="100STYLE_crouch_review" or not report.get("clips") is Array or report["clips"].is_empty() or report["clips"].size()>13:
			push_error("Invalid crouch review family")
			quit(1)
			return
		var allowed: Array[String]=["crouch_forward_mocap","crouch_back_mocap","crouch_left_mocap","crouch_right_mocap"]
		for base_id in ["crouch_back_mocap","crouch_left_mocap","crouch_right_mocap"]:
			for i in range(1,4):
				allowed.append(base_id+"_alt_"+str(i))
		for row in report["clips"]:
			var id: String=row.get("id","")
			if id not in allowed or id in expected:
				push_error("Invalid crouched motion ID")
				quit(1)
				return
			expected.append(id)
	if OS.get_environment("SE_MOTION_FAMILY")=="CC0_moderate_idle_review":
		if report.get("source_family")!="CC0_moderate_idle_review":
			push_error("Invalid moderate idle review family")
			quit(1)
			return
		expected=["crouch_idle_moderate"]
	if expected==MOCAP_CLIPS and report.get("source_family")!="100STYLE":
		push_error("Wrong directional motion family")
		quit(1)
		return
	if dir.is_empty() or character_dir.is_empty() or report.get("approval")!=false or report.get("target_sha256")!=base.get("sha256") or not report.get("clips") is Array or report["clips"].size()!=expected.size():
		push_error("Missing verified motion inputs")
		quit(1)
		return
	var model := Assembly._verified_model(character_dir.path_join("clothed_candidate.glb"),String(base.get("sha256","")),character_dir.path_join("validation.json"))
	if model==null:
		quit(1)
		return
	var reference := Assembly._find_skeleton(model)
	if reference==null:
		model.free()
		quit(1)
		return
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#363c40")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_energy=0.7
	world.environment=env
	root.add_child(world)
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(7,7)
	floor.mesh=plane
	floor.position.y=-0.015
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#777d80")
	floor.material_override=mat
	root.add_child(floor)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-58,-25,0)
	sun.light_energy=1.25
	sun.shadow_enabled=true
	root.add_child(sun)
	root.size=Vector2i(960,540)
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.4
	root.add_child(camera)
	camera.position=Vector3(2.5,2.2,4)
	camera.look_at(Vector3(0,0.8,0))
	camera.current=true
	var seen := []
	for row in report["clips"]:
		if row.get("id") not in expected or row.get("id") in seen:
			check(false,"Unexpected clip identity")
			continue
		seen.append(row["id"])
		await _review_clip(dir,row,reference,camera)
	model.free()
	print("V2_NATIVE_MOTION_REVIEW failures=",failures," clips=",seen.size()," approved=0")
	quit(0 if failures==0 else 1)
