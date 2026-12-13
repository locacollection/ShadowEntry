extends SceneTree
## Native dressed-character review, not a mission or an animation library.
const Assembly = preload("res://editor/review/character_assembly.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func _settle() -> void:
	for i in range(6):
		await process_frame

func _capture() -> Image:
	await _settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _pose_test(first: Dictionary,second: Dictionary) -> void:
	var a: Skeleton3D = first["skeleton"]
	var b: Skeleton3D = second["skeleton"]
	check(a!=b,"Character instances must have independent skeletons")
	var initial := {}
	var untouched := {}
	for component in Assembly.COMPONENTS:
		var m: Node3D = first["mounts"][component]["node"]
		var other: Node3D = second["mounts"][component]["node"]
		initial[component]=m.global_transform
		untouched[component]=other.global_transform
	var head := a.find_bone("head")
	var torso := a.find_bone("spine_03")
	var head_rest := a.get_bone_pose_rotation(head)
	var torso_rest := a.get_bone_pose_rotation(torso)
	a.set_bone_pose_rotation(head,head_rest*Quaternion(Vector3.UP,0.24))
	a.set_bone_pose_rotation(torso,torso_rest*Quaternion(Vector3.RIGHT,0.12))
	await _settle()
	for component in Assembly.COMPONENTS:
		var m: Node3D = first["mounts"][component]["node"]
		var other: Node3D = second["mounts"][component]["node"]
		var start: Transform3D = initial[component]
		var other_start: Transform3D = untouched[component]
		check((m.global_transform.basis.x-start.basis.x).length()>0.02 or (m.global_transform.basis.y-start.basis.y).length()>0.02,"Equipment follows native bone pose: "+component)
		check(other.global_transform.is_equal_approx(other_start),"Pose does not affect second character: "+component)
		check(m.scale==Vector3.ONE,"No attachment resizing during pose")
	a.set_bone_pose_rotation(head,head_rest)
	a.set_bone_pose_rotation(torso,torso_rest)
	await _settle()
	for component in Assembly.COMPONENTS:
		var m: Node3D = first["mounts"][component]["node"]
		var start: Transform3D = initial[component]
		check(m.global_transform.origin.distance_to(start.origin)<0.001 and (m.global_transform.basis.x-start.basis.x).length()<0.001 and (m.global_transform.basis.y-start.basis.y).length()<0.001,"Mount restores its original transform: "+component)

func _run() -> void:
	var character_dir := OS.get_environment("SE_CHARACTER_REVIEW")
	var kit_dir := OS.get_environment("SE_KIT_REVIEW")
	if character_dir.is_empty() or kit_dir.is_empty():
		push_error("Explicit candidate paths required")
		quit(1)
		return
	var first := Assembly.build(character_dir,kit_dir,"navy")
	var second_dir := OS.get_environment("SE_CHARCOAL_REVIEW")
	if second_dir.is_empty():
		second_dir=character_dir
	var second := Assembly.build(second_dir,kit_dir,"charcoal")
	if not first["ok"] or not second["ok"]:
		for item in [first,second]:
			if item["ok"]:
				item["root"].free()
		push_error("Native assembly failed: "+str(first["error"])+"; "+str(second["error"]))
		quit(1)
		return
	var a: Node3D = first["root"]
	var b: Node3D = second["root"]
	root.add_child(a)
	root.add_child(b)
	a.position=Vector3(-0.75,0,0)
	b.position=Vector3(0.75,0,0)
	await _settle()
	for item in [first,second]:
		var problem := Assembly.verify_rest(item)
		check(problem.is_empty(),problem)
	if failures>0:
		quit(1)
		return
	await _pose_test(first,second)
	if failures>0:
		quit(1)
		return
	var rejected := Assembly.build(character_dir,kit_dir,"unsupported")
	check(not rejected["ok"],"Reject unsupported palette")
	var floor := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(9,9)
	floor.mesh=plane
	floor.position.y=-0.03
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#777d80")
	mat.roughness=0.85
	floor.material_override=mat
	root.add_child(floor)
	var env := Environment.new()
	env.background_mode=Environment.BG_COLOR
	env.background_color=Color("#363c40")
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("#e1e6ec")
	env.ambient_light_energy=0.65
	var world := WorldEnvironment.new()
	world.environment=env
	root.add_child(world)
	var light := DirectionalLight3D.new()
	light.rotation_degrees=Vector3(-58,-25,0)
	light.light_energy=1.25
	light.shadow_enabled=true
	root.add_child(light)
	root.size=Vector2i(960,540)
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=2.25
	root.add_child(camera)
	camera.position=Vector3(1.8,2.5,5.0)
	camera.look_at(Vector3(0,0.85,0))
	camera.current=true
	var front: Image = await _capture()
	for item in [first,second]:
		for component in Assembly.COMPONENTS:
			var mount: Node3D = item["mounts"][component]["node"]
			mount.hide()
	var control: Image = await _capture()
	for item in [first,second]:
		for component in Assembly.COMPONENTS:
			var mount: Node3D = item["mounts"][component]["node"]
			mount.show()
	if front==null or control==null or front.is_empty() or control.is_empty():
		push_error("Missing native character frame")
		quit(1)
		return
	var changed := 0
	for x in range(5,front.get_width(),5):
		for y in range(5,front.get_height(),5):
			var p := front.get_pixel(x,y)
			var q := control.get_pixel(x,y)
			if absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)>0.10:
				changed+=1
	check(changed>=20,"Mounted gear must visibly contribute to frame")
	camera.position=Vector3(1.8,6,2.8)
	camera.look_at(Vector3(0,0.6,0))
	camera.size=2.5
	var top: Image = await _capture()
	for frame in [{"name":"assembled-front","image":front},{"name":"assembled-top","image":top}]:
		var image: Image = frame["image"]
		if image==null or image.is_empty():
			check(false,"Missing review frame")
			continue
		var colors := {}
		for x in range(10,image.get_width(),10):
			for y in range(10,image.get_height(),10):
				colors[image.get_pixel(x,y).to_html(false)]=true
		var path := character_dir.path_join(String(frame["name"])+".png")
		check(colors.size()>=16 and image.save_png(path)==OK,"Nonblank character render")
		print("V2_CHARACTER_FRAME ",frame["name"]," ",image.get_width(),"x",image.get_height()," colors=",colors.size()," sha256=",FileAccess.get_sha256(path))
	print("V2_CHARACTER_ASSEMBLY failures=",failures," characters=2 gear_changed_samples=",changed)
	quit(0 if failures==0 else 1)
