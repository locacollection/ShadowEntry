extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Document=preload("res://game/maps/mission_entities_document.gd")
const Registry=preload("res://game/actors/mission_entities.gd")
const Field=preload("res://game/environment/visibility_field.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
var failures:=0
var external: Array[Dictionary]=[]

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _occupants() -> Array[Dictionary]:
	return external

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary=loaded["document"]
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_entities.json"))
	check(Document.resolve(data,spec)["ok"],"Valid authored entity document")
	var invalid:=spec.duplicate(true)
	invalid["entities"][1]["id"]="civilian_a"
	check(not Document.resolve(data,invalid)["ok"],"Reject duplicate entity IDs")
	invalid=spec.duplicate(true)
	invalid["map_id"]="unrelated"
	check(not Document.resolve(data,invalid)["ok"],"Reject unrelated map")
	invalid=spec.duplicate(true)
	invalid["entities"][0]["loop_m"][1]=[100,100]
	check(not Document.resolve(data,invalid)["ok"],"Reject out-of-bounds point")
	var collision:=Collision.build(data)
	root.add_child(collision)
	var registry:=Registry.new()
	root.add_child(registry)
	await physics_frame
	await physics_frame
	var space:=root.find_world_3d().direct_space_state
	if not registry.configure(space,data,spec,0.8,1.8,_occupants):
		check(false,"Initialize population")
		quit(1)
		return
	check(registry.ids()==["civilian_a","civilian_b"],"Stable sorted IDs")
	# Independently verify observer fixtures at both ends of each authored
	# loop. The old northern observer at z=1 is inside the north wall.
	var field:=Field.new()
	var sight_clearance:=Clearance.new(space,data,0.3,1.8)
	check(field.configure(space,data),"Entity fixture visibility field")
	var resolved:=Document.resolve(data,spec)
	for id in registry.ids():
		for point in resolved["entities"][id]["points"]:
			var target_point: Vector2=point
			var offset:=Vector2(0,-1) if id=="civilian_a" else Vector2(0,1)
			var eye_point:=target_point+offset
			var direction:=target_point-eye_point
			var heading:=atan2(direction.x,direction.y)
			var targets:=PackedVector3Array([Vector3(target_point.x,1.116,target_point.y),Vector3(target_point.x,1.584,target_point.y)])
			var rows: Array[Dictionary]=[{"point":eye_point,"yaw":heading,"height":1.55}]
			check(sight_clearance.segment_clear(eye_point,eye_point),"Observer stands inside clear hall: "+id)
			check(field.visible_samples(rows,targets),"Interior observer reveals target: "+id)
			rows[0]["yaw"]=wrapf(heading+PI,-PI,PI)
			check(not field.visible_samples(rows,targets),"Facing away hides target: "+id)
			if id=="civilian_b":
				var old_point:=target_point+Vector2(0,-1)
				rows[0]={"point":old_point,"yaw":0.0,"height":1.55}
				check(not sight_clearance.segment_clear(old_point,old_point),"Old observer intersects wall")
				check(not field.visible_samples(rows,targets),"Wall still blocks observer inside solid geometry")

	check(registry.state("missing")==null and registry.occupants().is_empty(),"Unknown ID and inactive occupancy")
	var initial:=registry.snapshot()
	registry.active=true
	check(registry.occupants().size()==2,"Both active occupants")
	check(not registry.reset(),"Reject reset during active simulation")
	for i in range(80):
		registry.tick(0.05,false)
	check(registry.snapshot()==initial,"Pause all entities exactly")
	# Block only one entity using the same native occupancy callback as gameplay.
	external=[{"point":Vector2(9.85,5.8),"radius":0.3}]
	for i in range(80):
		registry.tick(0.05,true)
	check(registry.state("civilian_a").status=="blocked" and registry.state("civilian_a").distance_m<0.01,"Independent obstruction")
	check(registry.state("civilian_b").distance_m>0.5,"Unblocked entity continues")
	external.clear()
	for i in range(80):
		registry.tick(0.05,true)
	check(registry.state("civilian_a").distance_m>0.5,"Resume after obstruction")
	registry.active=false
	var saved:=registry.snapshot()
	external=[{"point":Vector2(9.3,5.8),"radius":0.3}]
	check(not registry.reset() and registry.snapshot()==saved,"Failed reset preserves entire population")
	external.clear()
	check(registry.reset() and registry.snapshot()==initial,"Restore authored population and stable IDs")
	var rejected:=Registry.new()
	root.add_child(rejected)
	invalid=spec.duplicate(true)
	invalid["entities"][1]["loop_m"]=invalid["entities"][0]["loop_m"].duplicate(true)
	check(not rejected.configure(space,data,invalid,0.8,1.8,_occupants) and rejected.ids().is_empty(),"Reject overlapping population atomically")
	# Check-in requires the requesting observer, not another observer or fog.
	registry.active=true
	var entity:=registry.state("civilian_a")
	var position:=entity.position_m
	var eye:=position+Vector2(0,-1)
	var observer: Dictionary={"point":eye,"yaw":PI,"height":1.55}
	var untouched:=registry.snapshot()
	check(registry.check_in("missing",observer,field)=="invalid","Unknown civilian rejected")
	check(registry.check_in("civilian_a",observer,field)=="not_visible" and registry.snapshot()==untouched,"Facing away cannot check in")
	observer["point"]=position+Vector2(0,-2)
	observer["yaw"]=0.0
	check(registry.check_in("civilian_a",observer,field)=="out_of_range" and registry.snapshot()==untouched,"Distant interaction rejected")
	observer["point"]=eye
	check(registry.check_in("civilian_a",observer,field)=="done" and entity.checked_in,"Visible nearby check-in completes")
	check(registry.check_in("civilian_a",observer,field)=="done","Repeated valid check-in idempotent")
	var held:=entity.snapshot()
	for i in range(80):
		registry.tick(0.05,true)
	check(entity.snapshot()==held and not registry.state("civilian_b").checked_in and registry.state("civilian_b").distance_m>0.5,"Checked-in civilian holds; other continues")
	registry.active=false
	check(registry.reset() and not registry.state("civilian_a").checked_in,"Reset clears check-in")
	invalid=spec.duplicate(true)
	invalid["entities"][0]["dwell_s"]=-1
	check(not Document.resolve(data,invalid)["ok"],"Reject invalid authored dwell")
	var one_way:=Registry.new()
	root.add_child(one_way)
	var behavior_spec:=spec.duplicate(true)
	behavior_spec["entities"][0]["behavior"]="once"
	behavior_spec["entities"][0]["dwell_s"]=0.2
	check(one_way.configure(space,data,behavior_spec,0.8,1.8,_occupants),"Authored one-way behavior")
	one_way.active=true
	for i in range(120):
		one_way.tick(0.05,true)
	var arrived:=one_way.state("civilian_a")
	check(arrived.arrived and arrived.status=="arrived" and arrived.arrivals==1 and arrived.position_m.distance_to(Vector2(10.2,5.8))<0.001,"One-way actor holds at final point")
	var arrived_state:=arrived.snapshot()
	for i in range(80):
		one_way.tick(0.05,true)
	check(arrived.snapshot()==arrived_state and one_way.state("civilian_b").arrivals>1,"Final arrival independent of looping actor")
	one_way.active=false
	check(one_way.reset() and not one_way.state("civilian_a").arrived,"Reset clears arrival")
	invalid=spec.duplicate(true)
	invalid["entities"][0]["behavior"]="unsupported"
	check(not Document.resolve(data,invalid)["ok"],"Reject invalid behavior mode")
	var stationary_spec:=spec.duplicate(true)
	stationary_spec["entities"][0]["behavior"]="stationary"
	stationary_spec["entities"][0]["loop_m"]=[spec["entities"][0]["loop_m"][0]]
	stationary_spec["entities"][0]["facing_deg"]=90.0
	check(Document.resolve(data,stationary_spec)["ok"],"Single authored stationary point")
	invalid=stationary_spec.duplicate(true)
	invalid["entities"][0]["loop_m"]=spec["entities"][0]["loop_m"].duplicate(true)
	check(not Document.resolve(data,invalid)["ok"],"Reject stationary route with extra points")
	invalid=stationary_spec.duplicate(true)
	invalid["entities"][0]["behavior"]="loop"
	invalid["entities"][0].erase("facing_deg")
	check(not Document.resolve(data,invalid)["ok"],"Moving mode still requires two points")
	invalid=stationary_spec.duplicate(true)
	invalid["entities"][0]["facing_deg"]=181.0
	check(not Document.resolve(data,invalid)["ok"],"Reject out-of-range stationary facing")
	invalid=spec.duplicate(true)
	invalid["entities"][0]["facing_deg"]=90.0
	check(not Document.resolve(data,invalid)["ok"],"Moving facing remains route-derived")
	var stationary:=Registry.new()
	root.add_child(stationary)
	if not stationary.configure(space,data,stationary_spec,0.8,1.8,_occupants):
		check(false,"Initialize stationary population")
		quit(1)
		return
	var stationary_initial:=stationary.snapshot()
	var still:=stationary.state("civilian_a")
	check(is_equal_approx(still.yaw,PI/2.0),"Stationary authored facing applied")
	stationary.active=true
	for i in range(120):
		stationary.tick(0.05,true)
	check(still.snapshot()==stationary_initial["civilian_a"] and still.status=="stationary" and still.distance_m==0.0 and not still.arrived,"Stationary state remains exact")
	check(stationary.state("civilian_b").distance_m>0.5 and stationary.occupants().size()==2,"Stationary occupant does not stop independent moving civilian")
	var stationary_observer: Dictionary={"point":still.position_m+Vector2(0,-1),"yaw":0.0,"height":1.55}
	check(stationary.check_in("civilian_a",stationary_observer,field)=="done" and still.checked_in,"Stationary civilian accepts valid check-in")
	stationary.active=false
	external=[{"point":still.position_m,"radius":0.3}]
	var stationary_held:=stationary.snapshot()
	check(not stationary.reset() and stationary.snapshot()==stationary_held,"Stationary reset rejects occupied spawn atomically")
	external.clear()
	check(stationary.reset() and stationary.snapshot()==stationary_initial,"Stationary reset restores authored state")
	var speed_spec:=spec.duplicate(true)
	speed_spec["entities"][0]["speed_m_s"]=0.4
	speed_spec["entities"][1]["speed_m_s"]=1.2
	for row in speed_spec["entities"]:
		row["dwell_s"]=0.2
	invalid=speed_spec.duplicate(true)
	invalid["entities"][0]["speed_m_s"]=2.0
	check(not Document.resolve(data,invalid)["ok"],"Reject excessive authored speed")
	invalid=speed_spec.duplicate(true)
	invalid["entities"][0]["speed_m_s"]="fast"
	check(not Document.resolve(data,invalid)["ok"],"Reject malformed authored speed")
	var speed_registry:=Registry.new()
	root.add_child(speed_registry)
	if not speed_registry.configure(space,data,speed_spec,0.8,1.8,_occupants):
		check(false,"Initialize authored speed population")
		quit(1)
		return
	var speed_initial:=speed_registry.snapshot()
	speed_registry.active=true
	for i in range(5):
		speed_registry.tick(0.1,true)
	var slow_distance: float=speed_registry.state("civilian_a").distance_m
	var fast_distance: float=speed_registry.state("civilian_b").distance_m
	check(slow_distance>0.0 and is_equal_approx(fast_distance,slow_distance*3.0),"Independent authored speeds")
	speed_registry.active=false
	check(speed_registry.reset() and speed_registry.snapshot()==speed_initial,"Speed fixture resets exactly")
	print("V2_NPC_AUTHORED_SETTINGS failures=",failures)
	print("V2_STATIONARY_NPC failures=",failures)
	print("V2_NPC_BEHAVIOR failures=",failures)
	print("V2_CIVILIAN_CHECK_IN failures=",failures)
	print("V2_MISSION_ENTITIES failures=",failures)
	quit(0 if failures==0 else 1)
