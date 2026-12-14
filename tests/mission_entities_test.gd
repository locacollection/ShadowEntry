extends SceneTree
const Map=preload("res://game/maps/map_document.gd")
const Collision=preload("res://game/maps/map_collision.gd")
const Document=preload("res://game/maps/mission_entities_document.gd")
const Registry=preload("res://game/actors/mission_entities.gd")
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
	print("V2_MISSION_ENTITIES failures=",failures)
	quit(0 if failures==0 else 1)
