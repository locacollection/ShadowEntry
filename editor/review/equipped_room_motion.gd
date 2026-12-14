extends RefCounted
## Candidate-only playback in the existing furnished room. No catalog promotion.
const Assembly = preload("res://editor/review/character_assembly.gd")
const Collision = preload("res://game/maps/map_collision.gd")
const IDS := ["crouch_walk","walk_forward"]
const SAMPLE_HZ := 30.0
const STEPS := 36

static func _player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var found := _player(child)
		if found!=null:
			return found
	return null

static func _failure(message: String, sources: Array[Node3D]) -> String:
	for source in sources:
		source.free()
	return message

static func _mount_local(assembled: Dictionary, component: String) -> Transform3D:
	var s: Skeleton3D = assembled["skeleton"]
	var entry: Dictionary = assembled["mounts"][component]
	var mount: Node3D = entry["node"]
	var bone := s.global_transform*s.get_bone_global_pose(int(entry["bone_index"]))
	return bone.affine_inverse()*mount.global_transform

static func _rest_map(source: Skeleton3D, target: Skeleton3D) -> PackedInt32Array:
	var indices := PackedInt32Array()
	if source.get_bone_count()!=53 or target.get_bone_count()!=53:
		return indices
	for i in range(target.get_bone_count()):
		var j := source.find_bone(target.get_bone_name(i))
		if j<0:
			return PackedInt32Array()
		var a := source.get_bone_rest(j)
		var b := target.get_bone_rest(i)
		if a.origin.distance_to(b.origin)>0.002 or (a.basis.x-b.basis.x).length()>0.01 or (a.basis.y-b.basis.y).length()>0.01 or (a.basis.z-b.basis.z).length()>0.01:
			return PackedInt32Array()
		indices.append(j)
	return indices

static func _sample(player: AnimationPlayer, clip: Animation, source: Skeleton3D, target: Skeleton3D, indices: PackedInt32Array, seconds: float) -> void:
	player.seek(fposmod(seconds,clip.length),true)
	source.force_update_all_bone_transforms()
	for i in range(indices.size()):
		var j := indices[i]
		target.set_bone_pose_position(i,source.get_bone_pose_position(j))
		target.set_bone_pose_rotation(i,source.get_bone_pose_rotation(j))
	target.force_update_all_bone_transforms()

static func _clear(space: PhysicsDirectSpaceState3D, point: Vector3, height: float, radius: float) -> bool:
	var shape := CylinderShape3D.new()
	shape.radius=radius
	shape.height=height-0.02
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.transform=Transform3D(Basis.IDENTITY,point+Vector3.UP*(height+0.02)*0.5)
	query.collision_mask=Collision.MOVEMENT_LAYER
	return space.intersect_shape(query,1).is_empty()

static func run(tree: SceneTree, assemblies: Array[Dictionary], map: Dictionary, directory: String, character_dir: String, output: String) -> String:
	var report := Assembly._read(directory.path_join("retarget_report.json"))
	var quality := Assembly._read(directory.path_join("locomotion_quality_report.json"))
	var base := Assembly._read(character_dir.path_join("clothed_report.json"))
	var sources: Array[Node3D] = []
	if report.get("approval")!=false or quality.get("approval")!=false or report.get("target_sha256")!=base.get("sha256") or assemblies.size()!=2:
		return "Unverified candidate motion inputs"
	if not report.get("clips") is Array or not quality.get("clips") is Array:
		return "Missing motion and quality rows"
	var states: Array[Dictionary] = []
	var space := tree.root.find_world_3d().direct_space_state
	# Distinct routes from the existing verified spawns, no auto detours.
	var directions := [Vector3.BACK,Vector3.RIGHT]
	for i in range(2):
		var id: String = IDS[i]
		var rows: Array = report["clips"].filter(func(row): return row.get("id")==id)
		var scores: Array = quality["clips"].filter(func(row): return row.get("id")==id)
		if rows.size()!=1 or scores.size()!=1:
			return _failure("Missing unique motion identity: "+id,sources)
		var score: Dictionary = scores[0]
		if score.get("status")!="calibration_candidate" or score.get("approval")!=false or not score.get("reasons",["missing"]).is_empty():
			return _failure("Blocked motion cannot enter room review: "+id,sources)
		var speed := float(score.get("estimated_speed_mps",0))
		var forward: Variant = score.get("direction_xz")
		if speed<=0.0 or speed>2.0 or not forward is Array or forward.size()!=2:
			return _failure("Invalid candidate speed/direction: "+id,sources)
		var source := Assembly._verified_model(directory.path_join(id+".glb"),String(rows[0]["sha256"]),directory.path_join(id+"-validation.json"))
		if source==null:
			return _failure("Motion import failed: "+id,sources)
		sources.append(source)
		tree.root.add_child(source)
		source.hide()
		var skeleton := Assembly._find_skeleton(source)
		var player := _player(source)
		var target: Skeleton3D = assemblies[i]["skeleton"]
		if skeleton==null or player==null:
			return _failure("Missing playback skeleton: "+id,sources)
		var indices := _rest_map(skeleton,target)
		if indices.size()!=53:
			return _failure("Motion target rest mismatch: "+id,sources)
		var names := player.get_animation_list()
		var playable: Array[StringName] = []
		for name in names:
			if name!=&"RESET":
				playable.append(name)
		if playable.size()!=1:
			return _failure("Unexpected clip count: "+id,sources)
		var clip := player.get_animation(playable[0])
		if clip.length<=0.0:
			return _failure("Empty motion: "+id,sources)
		player.play(playable[0])
		player.pause()
		var actor: Node3D = assemblies[i]["root"]
		var start := actor.position
		var heading: Vector3 = directions[i]
		var local_heading := Vector3(float(forward[0]),0,float(forward[1])).normalized()
		actor.rotation.y=atan2(heading.x,heading.z)-atan2(local_heading.x,local_heading.z)
		var offsets := {}
		for component in Assembly.COMPONENTS:
			offsets[component]=_mount_local(assemblies[i],component)
		states.append({"actor":actor,"source":skeleton,"target":target,"player":player,"clip":clip,"indices":indices,"start":start,"heading":heading,"speed":speed,"offsets":offsets,"radius":float(map["spawns"][i]["radius_m"]),"height":float(assemblies[i]["height_m"])})
	# The same collision query must reject a position inside the partition wall.
	if _clear(space,Vector3(6,0,5.5),float(states[0]["height"]),float(states[0]["radius"])):
		return _failure("Movement collision negative control failed",sources)
	for step in range(STEPS+1):
		var seconds := float(step)/SAMPLE_HZ
		for state in states:
			var actor: Node3D = state["actor"]
			var start: Vector3 = state["start"]
			var heading: Vector3 = state["heading"]
			var point := start+heading*float(state["speed"])*seconds
			if not _clear(space,point,float(state["height"]),float(state["radius"])):
				return _failure("Candidate route intersected world collision at "+str(point),sources)
			actor.position=point
			_sample(state["player"],state["clip"],state["source"],state["target"],state["indices"],seconds)
			if actor.scale!=Vector3.ONE:
				return _failure("Actor resized during playback",sources)
		if step in [0,18,36]:
			for frame in range(4):
				await tree.process_frame
			for i in range(2):
				for component in Assembly.COMPONENTS:
					var actual := _mount_local(assemblies[i],component)
					var expected: Transform3D = states[i]["offsets"][component]
					if actual.origin.distance_to(expected.origin)>0.025 or (actual.basis.x-expected.basis.x).length()>0.04 or (actual.basis.y-expected.basis.y).length()>0.04:
						return _failure("Gear detached from animated bone: "+component,sources)
			await RenderingServer.frame_post_draw
			var image := tree.root.get_texture().get_image()
			var path := output.path_join("equipped-motion-"+str(step)+".png")
			if image==null or image.is_empty() or image.save_png(path)!=OK:
				return _failure("Missing integrated motion frame",sources)
			print("V2_EQUIPPED_MOTION_FRAME step=",step," sha256=",FileAccess.get_sha256(path))
	for i in range(2):
		var actor: Node3D = states[i]["actor"]
		var start: Vector3 = states[i]["start"]
		var expected := float(states[i]["speed"])*float(STEPS)/SAMPLE_HZ
		if absf(actor.position.distance_to(start)-expected)>0.002:
			return _failure("Candidate translation mismatch",sources)
		print("V2_EQUIPPED_ROUTE ",IDS[i]," distance_m=",expected," speed_mps=",states[i]["speed"])
	for source in sources:
		source.free()
	print("V2_EQUIPPED_MOTION PASS actors=2 frames=3 approved=0")
	return ""
