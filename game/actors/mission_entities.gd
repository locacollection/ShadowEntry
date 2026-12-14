extends Node
## Simulation registry; independent from renderer, fog, and operator selection.
const Document=preload("res://game/maps/mission_entities_document.gd")
const Map=preload("res://game/maps/map_document.gd")
const Civilian=preload("res://game/actors/civilian_state.gd")
const Clearance=preload("res://game/planning/route_clearance.gd")
const Field=preload("res://game/environment/visibility_field.gd")
const CHECK_RANGE:=1.5
var active:=false
var _entries: Dictionary={}
var _definitions: Dictionary={}
var _external: Callable
var _configured:=false
var _speed:=0.0
var _height:=0.0
var _map: Dictionary={}
var _space: PhysicsDirectSpaceState3D

func configure(space: PhysicsDirectSpaceState3D,map: Dictionary,document: Variant,speed: float,height: float,external: Callable) -> bool:
	if _configured or space==null or not external.is_valid() or not is_finite(speed) or speed<0.1 or speed>1.5 or not is_finite(height) or height<1.0 or height>2.5:
		return false
	var resolved:=Document.resolve(map,document)
	if not resolved["ok"]:
		return false
	_space=space
	_map=map.duplicate(true)
	_definitions=resolved["entities"]
	_external=external
	_speed=speed
	_height=height
	if not reset():
		_definitions={}
		_entries={}
		return false
	_configured=true
	return true

func ids() -> Array:
	var result:=_entries.keys()
	result.sort()
	return result

func state(id: String) -> Civilian:
	return _entries[id]["state"] if _entries.has(id) else null

func occupants() -> Array[Dictionary]:
	var result: Array[Dictionary]=[]
	if active:
		for id in ids():
			var entry: Dictionary=_entries[id]
			result.append({"point":entry["state"].position_m,"radius":entry["radius"]})
	return result

func _clear(a: Vector2,b: Vector2,id: String) -> bool:
	if not _entries.has(id):
		return false
	var entry: Dictionary=_entries[id]
	if not entry["clearance"].segment_clear(a,b):
		return false
	var external: Variant=_external.call()
	if not external is Array:
		return false
	var others: Array=external.duplicate()
	for other in ids():
		if other==id:
			continue
		var item: Dictionary=_entries[other]
		others.append({"point":item["state"].position_m,"radius":item["radius"]})
	for row in others:
		if not row is Dictionary or not row.get("point") is Vector2 or not row["point"].is_finite() or not Map._number(row.get("radius"),0.05,2.0):
			return false
		var p: Vector2=row["point"]
		var closest:=a if a.distance_squared_to(b)<0.00000001 else Geometry2D.get_closest_point_to_segment(p,a,b)
		if closest.distance_to(p)<float(entry["radius"])+float(row["radius"]):
			return false
	return true

## Transactional reset against current physical geometry and occupancy.
## Existing simulation is retained if the authored starts cannot be restored.
func reset() -> bool:
	if active or _space==null or not _external.is_valid():
		return false
	var previous:=_entries
	_entries={}
	var keys:=_definitions.keys()
	keys.sort()
	for id in keys:
		var definition: Dictionary=_definitions[id]
		var radius:=float(definition["radius"])
		_entries[id]={"state":Civilian.new(),"radius":radius,"clearance":Clearance.new(_space,_map,radius,_height)}
		var entity: Civilian=_entries[id]["state"]
		if not entity.configure(definition["points"],float(definition.get("speed_m_s",_speed)),_clear.bind(id),float(definition["dwell_s"]),String(definition["behavior"]),float(definition["stationary_yaw"])):
			_entries=previous
			return false
	return true

func tick(delta: float,playing: bool) -> Dictionary:
	var distances: Dictionary={}
	if not active:
		return distances
	for id in ids():
		var entity: Civilian=_entries[id]["state"]
		distances[id]=entity.tick(delta,playing)
	return distances

## Check-in is a fictional non-combat interaction. Require the actual
## requesting observer's fresh sight, not shared or explored visibility.
func check_in(id: String,observer: Dictionary,field: Field) -> String:
	if not active or not _entries.has(id) or field==null or not Field.valid_observer(observer):
		return "invalid"
	var entity:=state(id)
	if Vector2(observer["point"]).distance_to(entity.position_m)>CHECK_RANGE:
		return "out_of_range"
	var p:=entity.position_m
	var targets:=PackedVector3Array([Vector3(p.x,_height*0.62,p.y),Vector3(p.x,_height*0.88,p.y)])
	var observers: Array[Dictionary]=[observer]
	if not field.visible_samples(observers,targets):
		return "not_visible"
	entity.check_in()
	return "done"

func snapshot() -> Dictionary:
	var result: Dictionary={}
	for id in ids():
		result[id]=state(id).snapshot()
	return result
