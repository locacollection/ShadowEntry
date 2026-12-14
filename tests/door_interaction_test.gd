extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Definition=preload("res://game/maps/door_document.gd")
const Doors=preload("res://game/maps/door_runtime.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
const Actions=preload("res://game/planning/waypoint_actions.gd")
const DoorRoute=preload("res://game/planning/door_route_validator.gd")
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
	# Conditional plans are independent of the real leaf and other plans.
	var predictor:=DoorRoute.new(clearance,doors,0.3)
	var predicted:=Plan.new(far_side,clearance.segment_clear,predictor.validate)
	var unrelated:=Plan.new(far_side,clearance.segment_clear,predictor.validate)
	var before_action:=predicted.append(Vector2(5.3,3.7))
	var open_action: Array[Dictionary]=[{"type":"door","door_id":"door_a","target":"open"}]
	var close_action: Array[Dictionary]=[{"type":"door","door_id":"door_a","target":"closed"}]
	var empty_actions: Array[Dictionary]=[]
	check(before_action>0 and predicted.append(approach)<0,"Closed door requires earlier explicit opening")
	check(predicted.set_actions(before_action,open_action),"Plan opening at earlier node")
	var crossed:=predicted.append(approach)
	check(crossed>0,"Plan passage through predicted open leaf")
	check(doors.state("door_a")=="closed" and _ray(space,Collision.VISION_LAYER) and unrelated.append(approach)<0,"Prediction never changes physical door or unrelated route")
	var saved:=predicted.snapshot()
	check(not predicted.set_actions(before_action,empty_actions) and predicted.snapshot()==saved,"Reject removal of required opening atomically")
	check(not predicted.set_actions(before_action,close_action) and predicted.snapshot()==saved,"Reject incompatible action change atomically")
	check(not predicted.remove_node(before_action,true) and predicted.snapshot()==saved,"Reject deleting required action waypoint")
	check(not predicted.move_node(before_action,Vector2(4.2,3.7)) and predicted.snapshot()==saved,"Reject out-of-range action relocation")
	check(DoorRoute._distance(Vector2(0,0),Vector2(1,1),Vector2(1,0),Vector2(0,1))<0.00001,"Crossing segment distance")
	check(predicted.set_actions(crossed,close_action),"Plan final closing")
	check(predicted.append(far_side)<0,"Predicted closing rejects later crossing")
	var sequence:=Follower.new(far_side,clearance.segment_clear,predictor.validate)
	check(sequence.load_route(predicted,1.0) and sequence.resume(),"Load conditional full route")
	var action_runner:=Actions.new()
	positions=[{"point":far_side,"radius":0.3}]
	var saw_open:=false
	for i in range(500):
		doors.tick(1.0/60.0,true)
		var pending:=action_runner.tick(sequence,1.0/60.0,true,false,null,doors,0)
		if not pending:
			sequence.tick(1.0/60.0)
		positions[0]["point"]=sequence.position_m
		if doors.state("door_a")=="open":
			saw_open=true
		if sequence.position_m.x>6.1 and not saw_open:
			check(false,"Crossed before door opened")
			break
		await physics_frame
		if sequence.status=="completed":
			break
	await physics_frame
	await physics_frame
	check(saw_open and sequence.status=="completed" and sequence.position_m.distance_to(approach)<0.002 and doors.state("door_a")=="closed","One route opens, crosses and closes")
	check(not clearance.segment_clear(approach,far_side),"Actual collision remains authoritative")
	print("V2_CONDITIONAL_DOOR_PLAN failures=",failures)
	doors.free()
	collision.free()
	print("V2_DOOR_INTERACTION failures=",failures)
	quit(0 if failures==0 else 1)
