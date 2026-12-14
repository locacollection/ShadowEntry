extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const Field=preload("res://game/environment/visibility_field.gd")
const Fog=preload("res://game/presentation/fog_overlay.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _occupants() -> Array[Dictionary]:
	return []

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary=loaded["document"]
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_doors.json"))
	var collision:=Collision.build(data)
	root.add_child(collision)
	var doors:=Doors.new()
	root.add_child(doors)
	if not doors.configure(data,spec,StandardMaterial3D.new(),_occupants):
		quit(1)
		return
	await physics_frame
	await physics_frame
	var field:=Field.new()
	if not field.configure(root.find_world_3d().direct_space_state,data):
		quit(1)
		return
	var fog:=Fog.new()
	root.add_child(fog)
	if not fog.configure(field,data):
		quit(1)
		return
	var viewer: Array[Dictionary]=[{"point":Vector2(7.25,3.7),"yaw":-PI/2,"height":1.55}]
	var hidden:=Vector2(5.375,3.625)
	var near:=Vector2(6.875,3.625)
	var target:=Vector3(hidden.x,1.0,hidden.y)
	check(field.refresh(viewer) and fog.update_mask(),"Initial field")
	check(not field.visible_target(target) and field.state_at(hidden)==Field.UNKNOWN,"Closed door blocks target and floor sample")
	check(field.state_at(near)==Field.VISIBLE and fog.alpha_at(near)<0.01,"Nearby visible floor")
	check(fog.alpha_at(hidden)>0.9,"Unknown floor mask")
	check(not field.visible_target(Vector3(7.8,1,3.7)),"Behind observer outside cone")
	check(not field.visible_target(Vector3(5.4,1,5.5)),"Wall occlusion")
	check(not field.visible_target(Vector3(NAN,1,1)),"Reject invalid target")
	check(doors.request("door_a","open",Vector2(7.25,3.7),0)=="started","Open door fixture")
	for i in range(60):
		doors.tick(1.0/60.0,true)
		await physics_frame
	await physics_frame
	await physics_frame
	check(doors.state("door_a")=="open","Physical open state")
	check(field.refresh(viewer) and fog.update_mask(),"Refresh open door")
	check(field.visible_target(target) and field.state_at(hidden)==Field.VISIBLE and fog.alpha_at(hidden)<0.01,"Open doorway reveals actual target and floor")
	check(not field.visible_target(Vector3(5.4,1,5.5)),"Opening does not remove wall occlusion")
	var both:=viewer.duplicate(true)
	both.append({"point":Vector2(3.5,5.5),"yaw":PI/2,"height":1.30})
	check(field.refresh(both),"Shared observer union")
	check(field.visible_target(Vector3(4.5,1,5.5)) and field.visible_target(target),"Independent contributions")
	check(field.refresh(viewer),"Return to one observer")
	check(doors.request("door_a","closed",Vector2(7.25,3.7),0)=="started","Close door fixture")
	for i in range(60):
		doors.tick(1.0/60.0,true)
		await physics_frame
	await physics_frame
	await physics_frame
	check(field.refresh(viewer) and fog.update_mask(),"Refresh closed door")
	check(not field.visible_target(target) and field.state_at(hidden)==Field.EXPLORED,"Previously visible target hidden immediately on new query, explored floor retained")
	check(fog.alpha_at(hidden)>0.5 and fog.alpha_at(hidden)<0.6,"Explored floor mask")
	var previous:=field.cells.duplicate()
	var bad: Array[Dictionary]=[{"point":Vector2(NAN,0),"yaw":0.0,"height":1.55}]
	check(not field.refresh(bad) and field.cells==previous,"Invalid observers leave field unchanged")
	check(field.refresh([]) and fog.update_mask(),"No observers")
	var counts:=field.counts()
	check(counts["visible"]==0 and counts["explored"]>0 and counts["supported"]==counts["unknown"]+counts["explored"],"No observers preserve only explored memory")
	check(field.ray_count==0,"No queries without observers")
	print("V2_VISIBILITY_FIELD failures=",failures," counts=",counts," cells=",field.cells.size())
	quit(0 if failures==0 else 1)
