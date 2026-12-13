extends SceneTree
## Real renderer review harness, not the shipped lighting system or a mission.
const Document=preload("res://game/maps/map_document.gd")
const Architecture=preload("res://game/maps/architecture_mesh.gd")
const Materials=preload("res://editor/review/candidate_materials.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var source_root := OS.get_environment("SE_ARCHITECTURE_SOURCES")
	var output := OS.get_environment("SE_ARCHITECTURE_OUTPUT")
	if source_root.is_empty() or output.is_empty():
		push_error("Review requires explicit staged sources and output")
		quit(1)
		return
	# Provisional repeat scales for review; not approved physical material calibration.
	var floor_mat := Materials.load_candidate(source_root.path_join("wood_floor"),"wood_floor",1.7)
	var wall_mat := Materials.load_candidate(source_root.path_join("plaster_grey_04"),"plaster_grey_04",2.0)
	var loaded := Document.load_document("res://editor/review/architecture_layout.json")
	if floor_mat==null or wall_mat==null or not loaded["ok"]:
		push_error("Source verification or layout failed")
		quit(1)
		return
	# Original painted finishes and translucent glazing, not random per-object light hacks.
	var frame_mat := StandardMaterial3D.new()
	frame_mat.albedo_color=Color("#d9d5ca")
	frame_mat.roughness=0.55
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color=Color("#ddd9d0")
	trim_mat.roughness=0.65
	var glass_mat := StandardMaterial3D.new()
	glass_mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.albedo_color=Color(0.70,0.83,0.89,0.20)
	glass_mat.roughness=0.18
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color=Color("#444b50")
	cap_mat.roughness=0.85
	var architecture := Architecture.build(loaded["document"],floor_mat,wall_mat,cap_mat)
	var details := Architecture.build_details(loaded["document"],frame_mat,trim_mat,glass_mat)
	if architecture==null or details==null:
		if architecture!=null:
			architecture.free()
		if details!=null:
			details.free()
		push_error("Architecture generation failed")
		quit(1)
		return
	root.size=Vector2i(960,640)
	root.add_child(architecture)
	root.add_child(details)
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=14.0
	root.add_child(camera)
	camera.position=Vector3(6,14,10)
	camera.look_at(Vector3(6,0,4))
	camera.current=true
	var environment := Environment.new()
	environment.background_mode=Environment.BG_COLOR
	environment.background_color=Color("#252c31")
	environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color=Color("#dbe1e4")
	environment.ambient_light_energy=0.55
	var world_env := WorldEnvironment.new()
	world_env.environment=environment
	root.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees=Vector3(-55,-35,0)
	sun.light_energy=1.0
	sun.shadow_enabled=true
	root.add_child(sun)
	for index in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image==null or image.is_empty():
		push_error("No rendered review frame")
		quit(1)
		return
	var colors := {}
	for x in range(20,image.get_width(),20):
		for y in range(20,image.get_height(),20):
			colors[image.get_pixel(x,y).to_html(false)]=true
	if colors.size()<16 or image.save_png(output)!=OK:
		push_error("Review frame blank or could not be saved")
		quit(1)
		return
	print("V2_ARCHITECTURE_RENDER ",image.get_width(),"x",image.get_height()," sampled_colors=",colors.size()," sha256=",FileAccess.get_sha256(output))
	quit(0)
