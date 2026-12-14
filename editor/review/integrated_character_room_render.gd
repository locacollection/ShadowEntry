extends SceneTree
## Integrated candidate-only scale, clearance and native rendering review.
const Assembly = preload("res://editor/review/character_assembly.gd")
const EquippedMotion = preload("res://editor/review/equipped_room_motion.gd")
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
	var character_dir := OS.get_environment("SE_CHARACTER_REVIEW")
	var kit_dir := OS.get_environment("SE_KIT_REVIEW")
	if character_dir.is_empty() or kit_dir.is_empty() or map["spawns"].size()!=2:
		night.free()
		_fail("Explicit verified character sources and two spawns required")
		return
	var operators: Array[Node3D] = []
	var assemblies: Array[Dictionary] = []
	for i in range(2):
		var spawn: Dictionary = map["spawns"][i]
		var variant_dir := character_dir
		if i==1 and not OS.get_environment("SE_CHARCOAL_REVIEW").is_empty():
			variant_dir=OS.get_environment("SE_CHARCOAL_REVIEW")
		var assembled := Assembly.build(variant_dir,kit_dir,Assembly.PALETTES[i])
		if not assembled["ok"]:
			night.free()
			_fail(assembled["error"])
			return
		var actor: Node3D = assembled["root"]
		var h := float(assembled["height_m"])
		var point := Map.point(spawn["position_m"])
		var radius := float(spawn["radius_m"])
		var bounds := Candidates.native_bounds(actor)
		if h<1.45 or h>2.1 or actor.scale!=Vector3.ONE or bounds.size.y<1.35 or bounds.size.y>2.25:
			actor.free()
			night.free()
			_fail("Character scale or imported bounds outside review range")
			return
		var shape := CylinderShape3D.new()
		shape.radius=radius
		# Contact with the supporting floor at y=0 is valid; test the volume
		# above a 2 cm sole tolerance while preserving the original top height.
		const SOLE_TOLERANCE_M := 0.02
		shape.height=h-SOLE_TOLERANCE_M
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape=shape
		query.transform=Transform3D(Basis.IDENTITY,Vector3(point.x,(h+SOLE_TOLERANCE_M)*0.5,point.y))
		query.collision_mask=Collision.MOVEMENT_LAYER
		var hits := space.intersect_shape(query,8)
		if not hits.is_empty():
			var names: Array[String] = []
			for hit in hits:
				names.append(String(hit["collider"].name))
			actor.free()
			night.free()
			_fail("Spawn volume intersects world collision: "+String(spawn["id"])+" colliders="+str(names))
			return
		# Positive obstruction control: the very same query must reject
		# a position inside the verified bed footprint.
		var bed_center := Map.rect(map["props"][0]["footprint_m"]).get_center()
		query.transform.origin=Vector3(bed_center.x,(h+SOLE_TOLERANCE_M)*0.5,bed_center.y)
		var blocked := false
		for hit in space.intersect_shape(query,8):
			if String(hit["collider"].name)==String(map["props"][0]["id"]):
				blocked=true
		if not blocked:
			actor.free()
			night.free()
			_fail("Spawn collision regression: furniture obstruction not detected")
			return
		root.add_child(actor)
		actor.position=Vector3(point.x,0,point.y)
		actor.rotation.y=deg_to_rad(float(spawn["facing_deg"]))
		operators.append(actor)
		assemblies.append(assembled)
		print("V2_INTEGRATED_SPAWN ",spawn["id"]," source_height_m=",h," mesh_height_m=",bounds.size.y," radius_m=",radius)
	for i in range(4):
		await process_frame
	for assembled in assemblies:
		var issue := Assembly.verify_rest(assembled)
		if not issue.is_empty():
			night.free()
			_fail(issue)
			return
	if assemblies[0]["skeleton"]==assemblies[1]["skeleton"]:
		night.free()
		_fail("Character instances share a skeleton")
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
	if top==null or top.is_empty():
		night.free()
		_fail("Missing populated review frame")
		return
	for actor in operators:
		actor.hide()
		var no_actor: Image = await _capture()
		actor.show()
		if no_actor==null or no_actor.is_empty():
			night.free()
			_fail("Missing character control frame")
			return
		var visible_samples := 0
		for x in range(3,top.get_width(),3):
			for y in range(3,top.get_height(),3):
				var a := top.get_pixel(x,y)
				var b := no_actor.get_pixel(x,y)
				if absf(a.r-b.r)+absf(a.g-b.g)+absf(a.b-b.b)>0.10:
					visible_samples+=1
		if visible_samples<8:
			night.free()
			_fail("Character does not visibly contribute at map camera scale")
			return
		print("V2_INTEGRATED_CHARACTER visible_samples=",visible_samples)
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
	for frame in [{"name":"integrated-top","image":top},{"name":"integrated-angled","image":angled},{"name":"integrated-night","image":night_image}]:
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
		print("V2_INTEGRATED_FRAME ",frame["name"]," ",image.get_width(),"x",image.get_height()," colors=",colors.size()," sha256=",FileAccess.get_sha256(path))
	var motion_dir := OS.get_environment("SE_ROOM_MOTION_REVIEW")
	if not motion_dir.is_empty():
		night.free()
		var motion_day := Rig.build(map,profile,"day")
		if motion_day==null:
			_fail("Motion review lighting unavailable")
			return
		root.add_child(motion_day)
		camera.size=10.0
		camera.position=Vector3(8,18,4)
		camera.look_at(Vector3(8,0,4),Vector3(0,0,-1))
		await physics_frame
		var motion_issue := await EquippedMotion.run(self,assemblies,map,motion_dir,character_dir,output)
		if not motion_issue.is_empty():
			_fail(motion_issue)
			return
	print("V2_INTEGRATED_ROOM PASS characters=2 furniture=",furniture.get_child_count()," changed_samples=",changed," props=",map["props"].size())
	quit(0)
