extends SceneTree
## Combined native review; does not register or publish a mission.
const Map = preload("res://game/maps/map_document.gd")
const Env = preload("res://game/environment/environment_document.gd")
const Rig = preload("res://game/environment/environment_rig.gd")
const Architecture = preload("res://game/maps/architecture_mesh.gd")
const Collision = preload("res://game/maps/map_collision.gd")
const Materials = preload("res://editor/review/candidate_materials.gd")
const Candidates = preload("res://editor/review/bedroom_candidates.gd")

func _initialize() -> void:
	call_deferred("_run")

func _capture() -> Image:
	for index in range(8):
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _fail(message: String) -> void:
	push_error(message)
	quit(1)

func _paint(color: Color,roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color=color
	mat.roughness=roughness
	return mat

func _run() -> void:
	var source := OS.get_environment("SE_BEDROOM_SOURCES")
	var output := OS.get_environment("SE_BEDROOM_REVIEW")
	if source.is_empty() or output.is_empty():
		_fail("Explicit review paths required")
		return
	var loaded := Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		_fail("Lighting layout invalid")
		return
	var original: Dictionary = loaded["document"]
	var placements: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/bedroom_placements.json"))
	var result := Candidates.build(original,output,placements)
	if not result["ok"]:
		_fail(result["error"])
		return
	var furniture: Node3D = result["root"]
	root.add_child(furniture)
	var map: Dictionary = result["map"]
	if furniture.get_child_count()!=3 or map["props"].size()!=3:
		_fail("Complete native candidate set required")
		return
	# Regression: invalid overlap and duplicate placements must fail closed.
	var invalid: Array = placements.duplicate(true)
	invalid[1]["center_m"]=invalid[0]["center_m"]
	var rejected := Candidates.build(original,output,invalid)
	if rejected["ok"]:
		rejected["root"].free()
		_fail("Overlapping furniture was accepted")
		return
	invalid=placements.duplicate(true)
	invalid[1]["asset_id"]=invalid[0]["asset_id"]
	rejected=Candidates.build(original,output,invalid)
	if rejected["ok"]:
		rejected["root"].free()
		_fail("Duplicate placement was accepted")
		return
	var env := Env.load_profile("res://editor/review/lighting_profile.json",map)
	var floor_mat := Materials.load_candidate(source.path_join("wood_floor"),"wood_floor",1.7)
	var wall_mat := Materials.load_candidate(source.path_join("plaster_grey_04"),"plaster_grey_04",2.0)
	if not env["ok"] or floor_mat==null or wall_mat==null:
		_fail("Verified materials or lighting profile invalid")
		return
	var profile: Dictionary = env["profile"]
	var glass := _paint(Color(0.70,0.83,0.89,0.20),0.18)
	glass.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var architecture := Architecture.build(map,floor_mat,wall_mat,_paint(Color("#444b50"),0.85))
	var details := Architecture.build_details(map,_paint(Color("#d9d5ca"),0.55),_paint(Color("#ddd9d0"),0.65),glass)
	var collision := Collision.build(map)
	var day := Rig.build(map,profile,"day")
	var night := Rig.build(map,profile,"night")
	if architecture==null or details==null or collision==null or day==null or night==null:
		for item in [architecture,details,collision,day,night]:
			if item!=null:
				item.free()
		_fail("Combined architecture, physics or lighting failed")
		return
	for item in [architecture,details,collision,day]:
		root.add_child(item)
	await physics_frame
	await physics_frame
	var space := root.find_world_3d().direct_space_state
	for prop in map["props"]:
		var area := Map.rect(prop["footprint_m"])
		var center := area.get_center()
		var query := PhysicsRayQueryParameters3D.create(Vector3(center.x,float(prop["height_m"])+0.2,center.y),Vector3(center.x,0.1,center.y),Collision.MOVEMENT_LAYER)
		var hit := space.intersect_ray(query)
		if hit.is_empty() or String(hit["collider"].name)!=prop["id"]:
			night.free()
			_fail("Furniture collision does not match derived footprint: "+String(prop["id"]))
			return
	root.size=Vector2i(960,540)
	var camera := Camera3D.new()
	camera.projection=Camera3D.PROJECTION_ORTHOGONAL
	camera.size=10.0
	root.add_child(camera)
	camera.position=Vector3(8,18,4)
	camera.look_at(Vector3(8,0,4),Vector3(0,0,-1))
	camera.current=true
	var top: Image = await _capture()
	furniture.hide()
	var empty: Image = await _capture()
	furniture.show()
	if top==null or empty==null or top.is_empty() or empty.is_empty():
		night.free()
		_fail("Combined render empty")
		return
	var changed := 0
	for x in range(5,top.get_width(),5):
		for y in range(5,top.get_height(),5):
			var a := top.get_pixel(x,y)
			var b := empty.get_pixel(x,y)
			if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.10:
				changed+=1
	if changed<30:
		night.free()
		_fail("Furniture not visibly contributing to native rendering")
		return
	camera.size=8.5
	camera.position=Vector3(8.5,14,11)
	camera.look_at(Vector3(3.6,0.4,4))
	var angled: Image = await _capture()
	day.free()
	root.add_child(night)
	var night_image: Image = await _capture()
	for frame in [{"name":"combined-top","image":top},{"name":"combined-angled","image":angled},{"name":"combined-night","image":night_image}]:
		var image: Image = frame["image"]
		if image==null or image.is_empty():
			_fail("Missing native review frame")
			return
		var colors := {}
		for x in range(10,image.get_width(),10):
			for y in range(10,image.get_height(),10):
				colors[image.get_pixel(x,y).to_html(false)]=true
		var path := output.path_join(String(frame["name"])+".png")
		if colors.size()<16 or image.save_png(path)!=OK:
			_fail("Blank or unsaved native review frame")
			return
		print("V2_COMBINED_FRAME ",frame["name"]," ",image.get_width(),"x",image.get_height()," colors=",colors.size()," sha256=",FileAccess.get_sha256(path))
	print("V2_COMBINED_BEDROOM PASS furniture=",furniture.get_child_count()," changed_samples=",changed," props=",map["props"].size())
	quit(0)
