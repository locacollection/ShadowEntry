extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Definition=preload("res://game/maps/door_document.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
const Actions=preload("res://game/planning/waypoint_actions.gd")
var failures:=0
var positions: Array[Dictionary]=[]

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _occupants() -> Array[Dictionary]:
	return positions

func _ray(space: PhysicsDirectSpaceState3D,mask: int) -> bool:
	var q:=PhysicsRayQueryParameters3D.create(Vector3(5.4,1.0,3.7),Vector3(7.25,1.0,3.7),mask)
	return not space.intersect_ray(q).is_empty()

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	var data: Dictionary=loaded["document"]
	var spec: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_doors.json"))
	var resolved:=Definition.resolve(data,spec)
	if not loaded["ok"] or not resolved["ok"]:
		check(false,"Door references real opening: "+str(resolved))
		quit(1)
		return
	check(Definition._valid_swing(1) and Definition._valid_swing(1.0) and Definition._valid_swing(-1) and Definition._valid_swing(-1.0),"Accept equivalent authored and JSON numeric swing")
	check(not Definition._valid_swing(true) and not Definition._valid_swing("1") and not Definition._valid_swing(0.5) and not Definition._valid_swing(NAN),"Reject malformed swing")
	var invalid: Dictionary=spec.duplicate(true)
	invalid["doors"][0]["opening_id"]="window_a"
	check(not Definition.resolve(data,invalid)["ok"],"Reject window as door")
	invalid=spec.duplicate(true)
	invalid["doors"].append(invalid["doors"][0].duplicate(true))
	check(not Definition.resolve(data,invalid)["ok"],"Reject duplicate door ID")
	var collision:=Collision.build(data)
	root.add_child(collision)
	var doors:=Doors.new()
	root.add_child(doors)
	if not doors.configure(data,spec,StandardMaterial3D.new(),_occupants):
		check(false,"Create native door")
		doors.free()
		collision.free()
		quit(1)
		return
	await physics_frame
	await physics_frame
	var space:=root.find_world_3d().direct_space_state
	var clearance:=Clearance.new(space,data,0.3,1.8)
	var approach:=Vector2(7.25,3.7)
	var far_side:=Vector2(5.4,3.7)
	check(doors.state("door_a")=="closed","Initial closed state")
	check(not clearance.segment_clear(approach,far_side),"Closed leaf blocks actual cylinder")
	check(_ray(space,Collision.VISION_LAYER),"Closed leaf blocks vision")
	check(not _ray(space,Collision.COVER_LAYER),"Door does not imply cover")
	check(doors.request("door_a","open",Vector2(8,4),0)=="out_of_range","Reject distant request")
	positions=[{"point":Vector2(6.5,3.7),"radius":0.3}]
	check(doors.request("door_a","open",approach,0)=="blocked","Reject occupied swing")
	check(doors.state("door_a")=="closed","Blocked request leaves state unchanged")
	var plan:=Plan.new(Vector2(7.7,3.7),clearance.segment_clear)
	var node:=plan.append(approach)
	var action: Array[Dictionary]=[{"type":"door","door_id":"door_a","target":"open"}]
	check(node>0 and plan.set_actions(node,action),"Door waypoint authored")
	check(plan.append(far_side)<0,"Cannot plan through closed leaf")
	var f:=Follower.new(Vector2(7.7,3.7),clearance.segment_clear)
	check(f.load_route(plan,1.0) and f.resume(),"Approach route loads")
	var runner:=Actions.new()
	positions=[{"point":f.position_m,"radius":0.3}]
	for i in range(40):
		f.tick(1.0/60.0)
		positions[0]["point"]=f.position_m
	check(f.status=="awaiting_action" and f.position_m.distance_to(approach)<0.002,"Stop at door waypoint")
	check(runner.tick(f,1.0/60.0,true,false,null,doors,0),"Door action begins")
	check(doors.state("door_a")=="opening","Door opening owns its timer")
	check(doors.request("door_a","closed",approach,1)=="busy","Second operator cannot steal door")
	for i in range(15):
		doors.tick(1.0/60.0,true)
		runner.tick(f,1.0/60.0,true,false,null,doors,0)
		await physics_frame
	var fraction: float=doors.doors["door_a"]["fraction"]
	check(fraction>0 and fraction<1,"Continuous door animation")
	for i in range(10):
		doors.tick(1.0/60.0,false)
		runner.tick(f,1.0/60.0,false,false,null,doors,0)
		await physics_frame
	check(doors.doors["door_a"]["fraction"]==fraction and f.position_m==approach and f.status=="awaiting_action","Pause holds door and waypoint")
	for i in range(80):
		doors.tick(1.0/60.0,true)
		runner.tick(f,1.0/60.0,true,false,null,doors,0)
		await physics_frame
		if f.status=="completed":
			break
	await physics_frame
	await physics_frame
	check(doors.state("door_a")=="open" and f.status=="completed","Action completes only when open")
	check(clearance.segment_clear(approach,far_side),"Opened actual leaf permits crossing")
	check(not _ray(space,Collision.VISION_LAYER),"Open doorway clears center vision ray")
	var across:=Plan.new(approach,clearance.segment_clear)
	check(across.append(far_side)>0,"New path through open door")
	var moving:=Follower.new(approach,clearance.segment_clear)
	check(moving.load_route(across,1.0) and moving.resume(),"Open route executes")
	for i in range(130):
		moving.tick(1.0/60.0)
		positions[0]["point"]=moving.position_m
		if moving.status=="completed":
			break
	check(moving.status=="completed" and moving.position_m.distance_to(far_side)<0.002,"Cross actual open doorway")
	check(doors.request("door_a","closed",far_side,0)=="started","Close from opposite side")
	for i in range(10):
		doors.tick(1.0/60.0,true)
		await physics_frame
	positions.append({"point":Vector2(6.45,3.5),"radius":0.3})
	for i in range(60):
		doors.tick(1.0/60.0,true)
		await physics_frame
		if doors.state("door_a")=="blocked":
			break
	check(doors.state("door_a")=="blocked","New occupant stops swing")
	check(doors.cancel("door_a",0),"Release obstructed request")
	positions.pop_back()
	check(doors.request("door_a","closed",far_side,0)=="started","Retry from retained partial pose")
	for i in range(80):
		doors.tick(1.0/60.0,true)
		await physics_frame
	await physics_frame
	await physics_frame
	check(doors.state("door_a")=="closed" and not clearance.segment_clear(approach,far_side),"Closed again blocks passage")
	check(_ray(space,Collision.VISION_LAYER) and not _ray(space,Collision.COVER_LAYER),"Independent channels restored")
	doors.free()
	collision.free()
	print("V2_DOOR_INTERACTION failures=",failures)
	quit(0 if failures==0 else 1)
