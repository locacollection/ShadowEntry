extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Catalog=preload("res://game/maps/developer_mission_catalog.gd")
const Session=preload("res://game/actors/mission_session.gd")
const Mission=preload("res://game/actors/mission_state.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))

func _run() -> void:
	var loaded:=Map.load_document("res://editor/review/lighting_layout.json")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary=loaded["document"]
	var manifest:=_read("res://editor/review/lighting_missions.json")
	var documents: Dictionary={"room_inspection":_read("res://editor/review/lighting_mission.json"),"hall_review":_read("res://editor/review/lighting_mission_hall.json"),"civilian_assistance":_read("res://editor/review/lighting_mission_assistance.json"),"civilian_arrival_review":_read("res://editor/review/lighting_mission_arrival.json"),"deadline_review":_read("res://editor/review/lighting_mission_deadline.json")}
	var population:=_read("res://editor/review/lighting_entities.json")
	var overrides: Dictionary={"civilian_arrival_review":_read("res://editor/review/lighting_entities_arrival.json")}
	var invalid:=manifest.duplicate(true)
	invalid["missions"][1]["id"]="room_inspection"
	check(not Catalog.new().configure(data,invalid,documents,population,overrides),"Duplicate catalog ID rejected")
	invalid=manifest.duplicate(true)
	invalid["default_id"]="missing"
	check(not Catalog.new().configure(data,invalid,documents,population,overrides),"Unknown default rejected")
	var wrong:=documents.duplicate(true)
	wrong["hall_review"]["id"]="room_inspection"
	check(not Catalog.new().configure(data,manifest,wrong,population,overrides),"Document identity mismatch rejected")
	var catalog:=Catalog.new()
	if not catalog.configure(data,manifest,documents,population,overrides):
		quit(1)
		return
	check(catalog.ids()==["room_inspection","hall_review","civilian_assistance","civilian_arrival_review","deadline_review"],"Authored order retained")
	check(catalog.population("room_inspection")==population and catalog.population("civilian_arrival_review")==overrides["civilian_arrival_review"],"Mission-specific population isolation")
	var population_copy:=catalog.population("civilian_arrival_review")
	population_copy["entities"].clear()
	check(catalog.population("civilian_arrival_review")["entities"].size()==2,"Population returns independent copy")
	check(not Catalog.new().configure(data,manifest,documents,population),"Arrival requires matching population override")
	var extra:=overrides.duplicate(true)
	extra["missing"]=population
	check(not Catalog.new().configure(data,manifest,documents,population,extra),"Unknown population override rejected")
	var copy:=catalog.document("hall_review")
	copy["objectives"].clear()
	check(catalog.document("hall_review")["objectives"].size()==2,"Catalog returns independent document")
	var session:=Session.new()
	var room:=Mission.new()
	check(session.configure(catalog) and room.configure(data,catalog.document("room_inspection")),"Default mission starts")
	check(session.attempt_id==1 and session.selected_id=="room_inspection","Default attempt identity")
	check(not session.begin("missing",room) and session.attempt_id==1,"Invalid selection does not mutate session")
	check(not session.record(room),"Planning attempt is not a result")
	check(room.start(),"Start first mission")
	room.tick(0.5,{"spawn_b":Vector2(7.25,3.7)},{"door_a":"closed"})
	room.tick(0.5,{},{"door_a":"open"})
	room.tick(0.5,{"spawn_b":Vector2(5.4,3.7)},{"door_a":"open"})
	room.tick(0.5,{},{"door_a":"closed"})
	check(session.record(room) and not session.record(room),"Terminal result recorded exactly once")
	check(session.best_seconds("room_inspection")==2.0 and session.best_seconds("hall_review")==-1.0,"Independent best times")
	check(session.begin("room_inspection",room) and session.attempt_id==2 and session.history().size()==1,"Replay retains prior result")
	var replay:=Mission.new()
	check(replay.configure(data,catalog.document("room_inspection")),"Fresh replay")
	check(session.begin("hall_review",replay) and session.attempt_id==3 and session.history().size()==1,"Switch without started replay adds no result")
	check(not session.record(room),"Stale mission rejected")
	var hall:=Mission.new()
	check(hall.configure(data,catalog.document("hall_review")) and hall.start(),"Second mission independent")
	hall.tick(0.5,{"spawn_b":Vector2(8.8,4)}, {})
	hall.pause()
	check(session.begin("hall_review",hall),"Abandon active attempt on confirmed reload")
	check(session.history().size()==2 and session.history()[1]["status"]=="abandoned" and session.best_seconds("hall_review")==-1.0,"Abandoned attempt is not best time")
	var complete:=Mission.new()
	check(complete.configure(data,catalog.document("hall_review")) and complete.start(),"Fresh second mission")
	complete.tick(0.25,{"spawn_b":Vector2(8.8,4)}, {})
	complete.tick(0.25,{"spawn_b":Vector2(8.8,4.8)}, {})
	check(session.record(complete) and session.best_seconds("hall_review")==0.5,"Second mission records success")
	check(session.begin("civilian_assistance",complete),"Third mission selected")
	var assistance:=Mission.new()
	check(assistance.configure(data,catalog.document("civilian_assistance"),population) and assistance.start(),"Interaction mission configured")
	assistance.tick(0.2,{"spawn_b":Vector2(8.8,4)},{},{})
	assistance.tick(0.2,{},{},{"civilian_a":{"checked_in":true}})
	assistance.tick(0.2,{},{},{"civilian_a":{"checked_in":true},"civilian_b":{"checked_in":true}})
	check(assistance.status=="succeeded" and session.record(assistance),"Interaction result independent")
	var history:=session.history()
	history.clear()
	check(session.history().size()==4,"History copies do not mutate records")
	check(session.begin("deadline_review",assistance),"Deadline selection")
	var deadline:=Mission.new()
	check(deadline.configure(data,catalog.document("deadline_review")) and deadline.start(),"Deadline mission configured")
	deadline.tick(1.0,{"spawn_b":Vector2(8.8,4)}, {})
	for i in range(4):
		deadline.tick(1.0,{}, {})
	check(deadline.status=="failed" and deadline.failure_reason()=="time_limit" and deadline.completed==1,"Deadline records explicit reason")
	check(session.record(deadline) and not session.record(deadline) and session.best_seconds("deadline_review")==-1.0,"Failed result not best")
	check(session.begin("deadline_review",deadline),"Retry failed mission")
	var fresh:=Mission.new()
	check(fresh.configure(data,catalog.document("deadline_review")) and fresh.start(),"Retry starts fresh")
	fresh.tick(0.5,{"spawn_b":Vector2(8.8,4)}, {})
	fresh.tick(0.5,{"spawn_b":Vector2(8.8,4.8)}, {})
	check(session.record(fresh) and session.best_seconds("deadline_review")==1.0,"Retry success records best")
	var deadline_results:=session.history()
	check(deadline_results.size()==6 and deadline_results[4]["failure_reason"]=="time_limit" and deadline_results[5]["failure_reason"]=="","Preserve failure and success records independently")
	print("V2_MISSION_SESSION failures=",failures)
	quit(0 if failures==0 else 1)
