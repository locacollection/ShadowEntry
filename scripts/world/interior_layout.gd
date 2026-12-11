extends RefCounted
# Fictional game layout. All wall openings and prop transforms share these data.
const WorldScale = preload("res://scripts/world/world_scale.gd")
const WALL := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER
const OPENING := WorldScale.INTEGRATED_DOOR_SIZE.y
const HALF_OPENING := OPENING * 0.5
const HALF_ROOM := WorldScale.BUILDING_METERS * WorldScale.UNITS_PER_METER * 0.5
const ROOM_SPECS := [
	{"bounds": Rect2(-446, -296, 512, 242), "material": "wood"},
	{"bounds": Rect2(94, -296, 352, 242), "material": "tile"},
	{"bounds": Rect2(-446, -26, 512, 322), "material": "wood"},
	{"bounds": Rect2(94, -26, 352, 322), "material": "wood"}
]
const OPENINGS := [
	{"id": "door", "label": "Bedroom door", "position": Vector2(-180, -40), "horizontal": true, "locked": false, "open": false},
	{"id": "kitchen_door", "label": "Kitchen door", "position": Vector2(250, -40), "horizontal": true, "locked": false, "open": true},
	{"id": "locked_door", "label": "Connecting door", "position": Vector2(80, -160), "horizontal": false, "locked": true, "open": false},
	{"id": "living_door", "label": "Living room door", "position": Vector2(80, 130), "horizontal": false, "locked": false, "open": true},
	{"id": "window", "label": "Bedroom window", "position": Vector2(-180, -310), "horizontal": true, "locked": false, "open": false}
]

static func wall_specs() -> Array:
	var result: Array = []
	# Explicit runs are split at the centers of actual props, not painted over.
	_add_run(result, "North", true, -HALF_ROOM.y, -HALF_ROOM.x, HALF_ROOM.x, [-180.0])
	_add_run(result, "South", true, HALF_ROOM.y, -HALF_ROOM.x, HALF_ROOM.x, [])
	_add_run(result, "West", false, -HALF_ROOM.x, -HALF_ROOM.y, HALF_ROOM.y, [])
	_add_run(result, "East", false, HALF_ROOM.x, -HALF_ROOM.y, HALF_ROOM.y, [])
	_add_run(result, "Cross", true, -40.0, -446.0, 446.0, [-180.0, 250.0])
	_add_run(result, "Center", false, 80.0, -296.0, 296.0, [-160.0, 130.0])
	return result

static func _add_run(result: Array, prefix: String, horizontal: bool, fixed: float, first: float, last: float, gaps: Array) -> void:
	var cursor := first
	var index := 0
	for center in gaps:
		var edge: float = float(center) - HALF_OPENING
		_add_segment(result, prefix, index, horizontal, fixed, cursor, edge)
		cursor = float(center) + HALF_OPENING
		index += 1
	_add_segment(result, prefix, index, horizontal, fixed, cursor, last)

static func _add_segment(result: Array, prefix: String, index: int, horizontal: bool, fixed: float, first: float, last: float) -> void:
	if last <= first:
		return
	var bounds := Rect2(first, fixed - WALL * 0.5, last - first, WALL) if horizontal else Rect2(fixed - WALL * 0.5, first, WALL, last - first)
	result.append({"id": prefix + str(index), "bounds": bounds})

# Dimensions in metres; original meshes, collision and depth bounds share these
# footprints. The legacy fixture remains unchanged in TacticalFloor.
const BED_METERS := Vector2(0.87, 1.99)
const NIGHTSTAND_METERS := Vector2(0.52, 0.53)
const SOFA_METERS := Vector2(0.95, 2.10)
const COFFEE_TABLE_METERS := Vector2(1.35, 0.75)
const DINING_TABLE_METERS := Vector2(1.60, 0.90)
const CHAIR_METERS := Vector2(0.70, 0.70)
const CABINET_METERS := Vector2(1.80, 0.65)
const BEDROOM_CABINET_METERS := Vector2(1.16, 0.50)
const COUNTER_METERS := Vector2(2.00, 0.65)
const START_POINTS := [Vector2(-105, 75), Vector2(-105, 220)]

static func furniture_specs(upper: bool) -> Array:
	var u := WorldScale.UNITS_PER_METER
	return [
		{"id": "Bed", "kind": "bed", "bounds": Rect2(Vector2(-414, -272), BED_METERS * u), "room_trial": true},
		{"id": "BedroomNightstand", "kind": "nightstand", "bounds": Rect2(Vector2(-334, -272), NIGHTSTAND_METERS * u), "room_trial": true},
		{"id": "BedroomCabinet", "kind": "cabinet", "bounds": Rect2(Vector2(-90, -276), BEDROOM_CABINET_METERS * u), "room_trial": true},
		{"id": "KitchenCounter", "kind": "counter", "bounds": Rect2(Vector2(112, -280), COUNTER_METERS * u)},
		{"id": "Sofa", "kind": "sofa", "bounds": Rect2(Vector2(-418, 38), SOFA_METERS * u)},
		{"id": "CoffeeTable", "kind": "table", "bounds": Rect2(Vector2(-280, 115), COFFEE_TABLE_METERS * u)},
		{"id": "Cabinet", "kind": "cabinet", "bounds": Rect2(Vector2(280, 224), CABINET_METERS * u)},
		{"id": "DiningTable", "kind": "table", "bounds": Rect2(Vector2(308 if upper else 300, 30), DINING_TABLE_METERS * u)},
		{"id": "DiningChair", "kind": "chair", "bounds": Rect2(Vector2(232 if upper else 224, 38), CHAIR_METERS * u)}
	]

# Conservative clearance for spawn placement: reserve the swept body margin
# from every solid footprint on the floor, not only its center.
static func spawn_is_clear(point: Vector2, upper: bool, radius: float, reserved: Array = []) -> bool:
	var room := Rect2(-HALF_ROOM, HALF_ROOM * 2.0).grow(-radius - WALL * 0.5)
	if not room.has_point(point):
		return false
	for spec in wall_specs() + furniture_specs(upper):
		var bounds: Rect2 = spec["bounds"]
		if bounds.grow(radius).has_point(point):
			return false
	for other in reserved:
		if point.distance_to(other) < radius * 2.0 + 8.0:
			return false
	return true

static func find_clear_spawn(preferred: Vector2, upper: bool, radius: float, reserved: Array = []) -> Vector2:
	if spawn_is_clear(preferred, upper, radius, reserved):
		return preferred
	var best := Vector2(INF, INF)
	var best_distance := INF
	# Search the whole playable floor on a 0.2 m grid, in stable order.
	for y in range(-272, 273, 16):
		for x in range(-416, 417, 16):
			var candidate := Vector2(x, y)
			var distance := candidate.distance_squared_to(preferred)
			if distance < best_distance and spawn_is_clear(candidate, upper, radius, reserved):
				best = candidate
				best_distance = distance
	return best
