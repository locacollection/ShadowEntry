extends SceneTree
const Civilian=preload("res://game/actors/civilian_state.gd")
const Presentation=preload("res://game/presentation/entity_visibility.gd")
const Field=preload("res://game/environment/visibility_field.gd")
const Map=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
var failures:=0
var blocked:=false
var clearance: Clearance

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _clear(a: Vector2,b: Vector2) -> bool:
	return not blocked and clearance.segment_clear(a,b)

func _occupants() -> Array[Dictionary]:
	return []

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary=loaded["document"]
	var collision:=Collision.build(data)
	root.add_child(collision)
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_doors.json"))
	var doors:=Doors.new()
	root.add_child(doors)
	if not doors.configure(data,spec,StandardMaterial3D.new(),_occupants):
		quit(1)
		return
	await physics_frame
	await physics_frame
	var space:=root.find_world_3d().direct_space_state
	clearance=Clearance.new(space,data,0.3,1.8)
	var field:=Field.new()
	if not field.configure(space,data):
		quit(1)
		return
	var c:=Civilian.new()
	var invalid:=Civilian.new()
	check(not invalid.configure(PackedVector2Array([Vector2(5.4,3.7),Vector2(7.25,3.7)]),0.8,_clear),"Reject closed doorway path")
	check(not invalid.configure(PackedVector2Array([Vector2(5.4,3.7),Vector2(5.4,3.7)]),0.8,_clear),"Reject zero segment")
	check(c.configure(PackedVector2Array([Vector2(5.4,3.7),Vector2(5.1,3.7)]),0.8,_clear),"Valid independent civilian")
	var model:=Node3D.new()
	root.add_child(model)
	model.position=Vector3(c.position_m.x,0,c.position_m.y)
	var presentation:=Presentation.new()
	check(presentation.bind(model,1.8) and not model.visible,"Hidden until fresh sight")
	var rows: Array[Dictionary]=[{"point":Vector2(7.25,3.7),"yaw":-PI/2,"height":1.55}]
	check(field.refresh(rows),"Initial sampled floor")
	var before_cells:=field.cells.duplicate()
	var rays:=field.ray_count
	check(presentation.refresh(field,rows) and not model.visible,"Closed door occludes actual entity")
	var initial:=c.snapshot()
	for i in range(20):
		c.tick(0.05,false)
	check(c.snapshot()==initial,"Pause preserves entire state")
	for i in range(24):
		c.tick(0.05,true)
		model.position=Vector3(c.position_m.x,0,c.position_m.y)
		presentation.refresh(field,rows)
	check(c.distance_m>0.1 and c.arrivals>=1 and not model.visible,"Hidden civilian continues independent simulation")
	check(field.cells==before_cells and field.ray_count==rays,"Exact entity tests never mutate explored mask or floor ray budget")
	var stopped:=c.position_m
	blocked=true
	for i in range(80):
		c.tick(0.05,true)
	check(c.status=="blocked" and c.position_m==stopped,"Dynamic obstruction holds position")
	blocked=false
	for i in range(30):
		c.tick(0.05,true)
	check(c.position_m!=stopped or c.arrivals>1,"Resumes safely once obstruction clears")
	# Exact visibility of actual model transform with a real opening, no floor refresh.
	model.position=Vector3(5.4,0,3.7)
	check(doors.request("door_a","open",Vector2(7.25,3.7),0)=="started","Open door")
	for i in range(60):
		doors.tick(1.0/60.0,true)
		await physics_frame
	await physics_frame
	await physics_frame
	check(presentation.refresh(field,rows) and model.visible,"Opened doorway reveals model before floor refresh")
	var facing_away: Array[Dictionary]=[{"point":Vector2(7.25,3.7),"yaw":PI/2,"height":1.55}]
	var before:=c.snapshot()
	check(presentation.refresh(field,facing_away) and not model.visible,"Directional sight loss hides model")
	check(c.snapshot()==before and field.cells==before_cells,"Visibility changes no civilian or floor state")
	var both:=facing_away.duplicate(true)
	both.append(rows[0])
	check(presentation.refresh(field,both) and model.visible,"Second observer reveals model")
	check(presentation.refresh(field,[]) and not model.visible,"No observers hides entity")
	check(presentation.reveals>=2 and presentation.hides>=2,"Visibility transitions counted")
	print("V2_CIVILIAN_VISIBILITY failures=",failures," arrivals=",c.arrivals," reveals=",presentation.reveals," hides=",presentation.hides)
	quit(0 if failures==0 else 1)
