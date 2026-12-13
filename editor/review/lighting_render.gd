extends SceneTree
## Compare real rendered day/night images and a diagnostic roof-off control.
const Map = preload("res://game/maps/map_document.gd")
const Env = preload("res://game/environment/environment_document.gd")
const Rig = preload("res://game/environment/environment_rig.gd")
const Architecture = preload("res://game/maps/architecture_mesh.gd")
const Materials = preload("res://editor/review/candidate_materials.gd")

func _initialize() -> void:
	call_deferred("_run")

func _capture() -> Image:
	for index in range(6):
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _luminance(c: Color) -> float:
	return 0.2126*c.r+0.7152*c.g+0.0722*c.b

func _run() -> void:
	var source := OS.get_environment("SE_ARCHITECTURE_SOURCES")
	var output := OS.get_environment("SE_LIGHTING_OUTPUT")
	if source.is_empty() or output.is_empty():
		push_error("Lighting review requires explicit source and output directories")
		quit(1)
		return
	var loaded := Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		push_error("Lighting layout invalid")
		quit(1)
		return
	var map: Dictionary = loaded["document"]
	var result := Env.load_profile("res://editor/review/lighting_profile.json",map)
	var floor_mat := Materials.load_candidate(source.path_join("wood_floor"),"wood_floor",1.7)
	var wall_mat := Materials.load_candidate(source.path_join("plaster_grey_04"),"plaster_grey_04",2.0)
	if not result["ok"] or floor_mat==null or wall_mat==null:
		push_error("Lighting profile or verified materials invalid")
		quit(1)
		return
	var profile: Dictionary = result["profile"]
	var architecture := Architecture.build(map,floor_mat,wall_mat)
	var day_rig := Rig.build(map,profile,"day")
	var night_rig := Rig.build(map,profile,"night")
	if architecture==null or day_rig==null or night_rig==null:
		for item in [architecture,day_rig,night_rig]:
			if item!=null:
				item.free()
		push_error("Unable to build review world")
		quit(1)
		return
	root.size=Vector2i(960,540)
	root.add_child(architecture)
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=10.0
	root.add_child(camera)
	camera.position=Vector3(8,18,4)
	camera.look_at(Vector3(8,0,4),Vector3(0,0,-1))
	camera.current=true
	root.add_child(day_rig)
	var day: Image = await _capture()
	var roofs := day_rig.get_node("RoofOccluders") as Node3D
	roofs.hide()
	var roof_off: Image = await _capture()
	roofs.show()
	day_rig.free()
	root.add_child(night_rig)
	var night: Image = await _capture()
	if day==null or roof_off==null or night==null or day.is_empty() or roof_off.is_empty() or night.is_empty():
		push_error("Lighting renderer returned empty image")
		quit(1)
		return
	if day.get_size()!=night.get_size() or day.get_size()!=roof_off.get_size():
		push_error("Lighting image dimensions changed")
		quit(1)
		return
	var day_colors := {}
	var night_colors := {}
	var roof_delta := 0
	var night_delta := 0
	var night_darker := 0
	for x in range(10,day.get_width(),10):
		for y in range(10,day.get_height(),10):
			var d := day.get_pixel(x,y)
			var n := night.get_pixel(x,y)
			var unroofed := roof_off.get_pixel(x,y)
			day_colors[d.to_html(false)]=true
			night_colors[n.to_html(false)]=true
			if _luminance(unroofed)-_luminance(d)>0.04:
				roof_delta+=1
			if absf(_luminance(d)-_luminance(n))>0.06:
				night_delta+=1
			if _luminance(d)-_luminance(n)>0.06:
				night_darker+=1
	if day_colors.size()<16 or night_colors.size()<16 or roof_delta<12 or night_delta<40 or night_darker<20:
		push_error("Lighting evidence insufficient: day=%d night=%d roof=%d change=%d darker=%d"%[day_colors.size(),night_colors.size(),roof_delta,night_delta,night_darker])
		quit(1)
		return
	var day_path := output.path_join("lighting-day.png")
	var night_path := output.path_join("lighting-night.png")
	if day.save_png(day_path)!=OK or night.save_png(night_path)!=OK:
		push_error("Cannot write lighting evidence")
		quit(1)
		return
	print("V2_LIGHTING_RENDER ",day.get_width(),"x",day.get_height()," roof_shadow_samples=",roof_delta," changed_samples=",night_delta," darker_night_samples=",night_darker," day_colors=",day_colors.size()," night_colors=",night_colors.size())
	print("V2_LIGHTING_EVIDENCE day=",FileAccess.get_sha256(day_path)," night=",FileAccess.get_sha256(night_path))
	quit(0)
