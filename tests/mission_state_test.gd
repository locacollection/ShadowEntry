extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Document=preload("res://game/maps/mission_objectives_document.gd")
const Mission=preload("res://game/actors/mission_state.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary=loaded["document"]
	var spec: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_mission.json"))
	check(not Document.resolve(data,spec).is_empty(),"Valid authored mission")
	var invalid:=spec.duplicate(true)
	invalid["objectives"][0]["actor_id"]="missing"
	check(Document.resolve(data,invalid).is_empty(),"Unknown actor rejected")
	invalid=spec.duplicate(true)
	invalid["objectives"][0]["point_m"]=[6.01,3.7]
	check(Document.resolve(data,invalid).is_empty(),"Checkpoint outside room clearance rejected")
	invalid=spec.duplicate(true)
	invalid["objectives"][1]["door_id"]="window_a"
	check(Document.resolve(data,invalid).is_empty(),"Window is not a door objective")
	invalid=spec.duplicate(true)
	invalid["objectives"][1]["id"]=invalid["objectives"][0]["id"]
	check(Document.resolve(data,invalid).is_empty(),"Duplicate objective rejected")
	var mission:=Mission.new()
	if not mission.configure(data,spec):
		quit(1)
		return
	var initial:=mission.snapshot()
	mission.tick(1.0,{"spawn_b":Vector2(7.25,3.7)},{"door_a":"open"})
	check(mission.snapshot()==initial,"Planning never advances objective or time")
	check(mission.start(),"Start mission")
	mission.tick(0.1,{"spawn_a":Vector2(7.25,3.7),"spawn_b":Vector2(5.4,3.7)},{"door_a":"open"})
	check(mission.completed==0,"Correct actor and ordered goal required")
	mission.tick(0.1,{"spawn_b":Vector2(7.25,3.7)},{"door_a":"closed"})
	check(mission.completed==1,"First checkpoint completed")
	mission.pause()
	var paused:=mission.snapshot()
	mission.tick(1.0,{"spawn_b":Vector2(7.25,3.7)},{"door_a":"open"})
	check(mission.snapshot()==paused,"Pause freezes objectives and time")
	check(mission.start(),"Resume mission")
	mission.tick(0.1,{},{"door_a":"opening"})
	check(mission.completed==1,"Partial door state cannot complete goal")
	mission.tick(0.1,{},{"door_a":"open"})
	check(mission.completed==2,"Actual open state completes door objective")
	mission.tick(0.1,{"spawn_b":Vector2(5.4,3.7)},{"door_a":"open"})
	check(mission.completed==3,"Second checkpoint completed")
	mission.tick(0.1,{},{"door_a":"closing"})
	check(mission.completed==3,"Partial close not sufficient")
	mission.tick(0.1,{},{"door_a":"closed"})
	check(mission.status=="succeeded" and mission.failure_reason()=="" and mission.completed==4,"All goals succeed")
	var terminal:=mission.snapshot()
	mission.tick(1.0,{},{})
	mission.pause()
	check(not mission.start() and mission.snapshot()==terminal,"Success is terminal")
	var failed:=Mission.new()
	var short:=spec.duplicate(true)
	short["time_limit_s"]=5.0
	check(failed.configure(data,short) and failed.start(),"Timed fixture")
	for i in range(4):
		failed.tick(1.0,{},{"door_a":"closed"})
	failed.tick(1.0,{"spawn_b":Vector2(7.25,3.7)},{"door_a":"open"})
	check(failed.status=="failed" and failed.failure_reason()=="time_limit" and failed.completed==0 and failed.remaining_s()==0.0,"Deadline precedes objective completion")
	var frozen:=failed.snapshot()
	failed.tick(1.0,{},{})
	check(not failed.start() and failed.snapshot()==frozen,"Failure is terminal")
	var restarted:=Mission.new()
	check(restarted.configure(data,spec) and restarted.snapshot()==initial,"Fresh mission state is deterministic")
	var population: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_entities.json"))
	var assistance: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://editor/review/lighting_mission_assistance.json"))
	check(Document.resolve(data,assistance).is_empty(),"Interaction objective requires population")
	var bad:=assistance.duplicate(true)
	bad["objectives"][1]["entity_id"]="missing"
	check(Document.resolve(data,bad,population).is_empty(),"Unknown civilian objective rejected")
	var interaction:=Mission.new()
	check(interaction.configure(data,assistance,population) and interaction.start(),"Valid assistance objective")
	interaction.tick(0.1,{},{},{"civilian_a":{"checked_in":true}})
	check(interaction.completed==0,"Interaction cannot skip first checkpoint")
	interaction.tick(0.1,{"spawn_b":Vector2(8.8,4)},{},{})
	check(interaction.completed==1,"Hall checkpoint first")
	interaction.tick(0.1,{},{},{"civilian_b":{"checked_in":true}})
	check(interaction.completed==1,"Wrong entity cannot complete objective")
	interaction.tick(0.1,{},{},{"civilian_a":{"checked_in":1}})
	check(interaction.completed==1,"Reject malformed interaction state")
	interaction.pause()
	interaction.tick(0.1,{},{},{"civilian_a":{"checked_in":true}})
	check(interaction.completed==1,"Pause blocks interaction progress")
	interaction.start()
	interaction.tick(0.1,{},{},{"civilian_a":{"checked_in":true}})
	interaction.tick(0.1,{},{},{"civilian_b":{"checked_in":true}})
	check(interaction.status=="succeeded" and interaction.completed==3,"All interaction objectives complete")
	var arrival_spec:=assistance.duplicate(true)
	arrival_spec["objectives"]=[{"id":"arrival_a","label":"Civilian A arrives","type":"civilian_arrival","entity_id":"civilian_a"}]
	check(Document.resolve(data,arrival_spec,population).is_empty(),"Looping civilian cannot have terminal arrival goal")
	var arrival_population:=population.duplicate(true)
	arrival_population["entities"][0]["behavior"]="once"
	var arrival_mission:=Mission.new()
	if not arrival_mission.configure(data,arrival_spec,arrival_population):
		check(false,"Valid one-way arrival objective")
		quit(1)
		return
	check(arrival_mission.start(),"Start arrival mission")
	arrival_mission.tick(0.1,{},{},{"civilian_b":{"behavior":"once","arrived":true}})
	arrival_mission.tick(0.1,{},{},{"civilian_a":{"behavior":"once","arrived":1}})
	arrival_mission.tick(0.1,{},{},{"civilian_a":{"behavior":"loop","arrived":true}})
	arrival_mission.tick(0.1,{},{},{"civilian_a":{"behavior":"once","arrived":false,"checked_in":true}})
	check(arrival_mission.completed==0,"Wrong entity, malformed state, wrong behavior and check-in cannot complete arrival")
	arrival_mission.pause()
	arrival_mission.tick(0.1,{},{},{"civilian_a":{"behavior":"once","arrived":true}})
	check(arrival_mission.completed==0,"Pause blocks arrival progress")
	arrival_mission.start()
	arrival_mission.tick(0.1,{},{},{"civilian_a":{"behavior":"once","arrived":true}})
	check(arrival_mission.status=="succeeded" and arrival_mission.completed==1,"Matching terminal arrival completes goal")
	print("V2_ARRIVAL_OBJECTIVES failures=",failures)
	print("V2_INTERACTION_OBJECTIVES failures=",failures)
	print("V2_MISSION_STATE failures=",failures)
	quit(0 if failures==0 else 1)
