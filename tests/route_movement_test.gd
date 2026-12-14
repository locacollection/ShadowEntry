extends SceneTree
const Document=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Plan=preload("res://game/planning/route_plan.gd")
const Follower=preload("res://game/actors/route_follower.gd")
var failures := 0
var dynamic_block := false

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	if not ok:
		failures+=1
		push_error(label)

func _dynamic_clear(_a: Vector2,_b: Vector2) -> bool:
	return not dynamic_block

func _run() -> void:
	var loaded := Document.load_document("res://tests/fixtures/map_contract.json")
	if not loaded["ok"]:
		check(false,"Fixture failed")
		quit(1)
		return
	var data: Dictionary = loaded["document"]
	var collision := Collision.build(data)
	root.add_child(collision)
	await physics_frame
	await physics_frame
	var space := root.find_world_3d().direct_space_state
	var clearance := Clearance.new(space,data,0.3,1.8)
	check(clearance.segment_clear(Vector2(3,2.7),Vector2(5,2.7)),"Valid one-metre doorway must pass full cylinder")
	check(not clearance.segment_clear(Vector2(3,1.5),Vector2(5,1.5)),"No crossing solid wall")
	check(not clearance.segment_clear(Vector2(3,2.35),Vector2(5,2.35)),"Reject doorway grazing jamb")
	check(clearance.segment_clear(Vector2(3.5,1),Vector2(3.5,2)),"Can move parallel near wall without sticking")
	check(not clearance.segment_clear(Vector2(0.7,1.5),Vector2(3,1.5)),"Reject swept prop intersection")
	check(not clearance.segment_clear(Vector2(3,3),Vector2(3,6)),"Reject leaving supported floor")
	check(not clearance.segment_clear(Vector2(3,3),Vector2(NAN,1)),"Reject nonfinite route point")
	var tall := Clearance.new(space,data,0.3,2.2)
	check(not tall.segment_clear(Vector2(3,2.7),Vector2(5,2.7)),"Respect doorway header height")
	var wide := Clearance.new(space,data,0.49,1.8)
	check(not wide.segment_clear(Vector2(3,2.7),Vector2(5,2.7)),"Respect actual doorway frame clearance")
	var plan := Plan.new(Vector2(3,3),clearance.segment_clear)
	var first := plan.append(Vector2(3.2,2.7))
	var second := plan.append(Vector2(5.1,2.7))
	var last := plan.append(Vector2(5.7,3.4))
	check(first>0 and second>first and last>second,"Free-angle route retains exact geometry")
	if first<0 or second<0 or last<0:
		quit(1)
		return
	var actions: Array[Dictionary]=[{"type":"test_marker"}]
	check(plan.set_actions(second,actions),"Store waypoint action")
	var before := plan.snapshot()
	check(not plan.move_node(second,Vector2(5,1.5)) and plan.snapshot()==before,"Invalid edit rolls back both segments")
	check(plan.move_node(last,Vector2(5.8,3.6)),"Valid edit")
	check(plan.snapshot()[2]["id"]==last and plan.snapshot()[1]["actions"]==actions,"Preserve ID and actions on edit")
	var inserted := plan.insert_before(second,Vector2(3.6,2.7))
	check(inserted>last and plan.snapshot()[2]["id"]==second,"Inserted ID is unique without renumbering")
	check(not plan.remove_node(second),"Cannot silently delete waypoint with actions")
	check(not plan.replace_points(PackedVector2Array([Vector2(3,4)])),"Cannot silently replace action-bearing route")
	check(plan.remove_node(inserted),"Valid intermediate removal")
	var invalid := Plan.new(Vector2(3,1.5),clearance.segment_clear)
	check(invalid.append(Vector2(5,1.5))==-1 and invalid.snapshot().is_empty(),"No automatic detour")
	var atomic := Plan.new(Vector2(3,3),clearance.segment_clear)
	check(atomic.append(Vector2(3,4))>0,"Existing path")
	var old := atomic.snapshot()
	check(not atomic.replace_points(PackedVector2Array([Vector2(3,2.7),Vector2(5,1.5)])) and atomic.snapshot()==old,"Invalid replacement is atomic")
	var follower := Follower.new(Vector2(3,3),clearance.segment_clear)
	check(follower.load_route(plan,1.0),"Load validated route")
	check(follower.set_fixed_facing(0.5),"Set independent facing")
	check(follower.tick(0.2)==0.0,"Planning pause prevents movement")
	check(follower.resume(),"Resume route")
	var travelled := follower.tick(0.2)
	check(absf(travelled-0.2)<0.001 and absf(follower.facing_rad-0.5)<0.001,"Continuous calibrated translation and independent facing")
	follower.pause()
	var position := follower.position_m
	check(follower.tick(0.5)==0.0 and follower.position_m==position,"Pause freezes position")
	follower.resume()
	for i in range(100):
		follower.tick(0.05)
		if follower.paused:
			break
	check(follower.status=="awaiting_action" and follower.pending_waypoint_id==second and follower.position_m.is_equal_approx(Vector2(5.1,2.7)),"Stop exactly at action node")
	check(not follower.resume() and not follower.acknowledge_waypoint(first),"No accidental action bypass")
	check(follower.acknowledge_waypoint(second) and follower.resume(),"Explicit action handoff")
	for i in range(100):
		follower.tick(0.05)
		if follower.paused:
			break
	check(follower.status=="completed" and follower.position_m.is_equal_approx(Vector2(5.8,3.6)),"No overshoot at final waypoint")
	# Verify interrupted route suffix preserves actions and monotonic IDs.
	var paused_plan:=Plan.new(Vector2.ZERO,_dynamic_clear)
	var consumed_id:=paused_plan.append(Vector2(0.2,0))
	var future_id:=paused_plan.append(Vector2(1,0))
	check(paused_plan.set_actions(future_id,actions),"Future action assigned")
	var interrupted:=Follower.new(Vector2.ZERO,_dynamic_clear)
	check(interrupted.load_route(paused_plan,1.0) and interrupted.resume(),"Interrupted route loads")
	interrupted.tick(0.4)
	interrupted.pause()
	var remaining:=interrupted.remaining_nodes()
	check(remaining.size()==1 and int(remaining[0]["id"])==future_id,"Only future waypoint remains")
	var unchanged:=paused_plan.snapshot()
	var tampered:=remaining.duplicate(true)
	tampered[0]["actions"]=[]
	check(not paused_plan.rebase_remaining(interrupted.position_m,tampered) and paused_plan.snapshot()==unchanged,"Reject changed action data on rebase")
	check(paused_plan.rebase_remaining(interrupted.position_m,remaining),"Rebase valid suffix")
	check(paused_plan.anchor().is_equal_approx(Vector2(0.4,0)) and paused_plan.snapshot()[0]["actions"]==actions,"Current anchor and action preserved")
	var fresh_id:=paused_plan.insert_before(future_id,Vector2(0.7,0))
	check(fresh_id>future_id and fresh_id>consumed_id,"Never recycle consumed waypoint IDs")
	check(interrupted.load_route(paused_plan,1.0) and interrupted.resume(),"Edited suffix can resume")
	interrupted.tick(0.7)
	check(interrupted.status=="awaiting_action" and interrupted.pending_waypoint_id==future_id,"Edited route preserves pending action handoff")
	var dynamic_plan := Plan.new(Vector2.ZERO,_dynamic_clear)
	dynamic_plan.append(Vector2(1,0))
	var moving := Follower.new(Vector2.ZERO,_dynamic_clear)
	check(moving.load_route(dynamic_plan,1.0) and moving.resume(),"Dynamic obstruction control")
	moving.tick(0.1)
	var safe := moving.position_m
	dynamic_block=true
	check(moving.tick(0.1)==0.0 and moving.position_m==safe and moving.status=="blocked","New obstruction stops execution without teleport")
	collision.free()
	print("V2_ROUTE_MOVEMENT failures=",failures)
	quit(0 if failures==0 else 1)
