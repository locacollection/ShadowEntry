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

static func furniture_specs(upper: bool) -> Array:
	var u := WorldScale.UNITS_PER_METER
	return [
		{"id": "Bed", "kind": "bed", "bounds": Rect2(Vector2(-414, -272), Vector2(1.5, 2.0) * u)},
		{"id": "BedroomCabinet", "kind": "cabinet", "bounds": Rect2(Vector2(-75, -276), WorldScale.CABINET_METERS * u)},
		{"id": "KitchenCounter", "kind": "counter", "bounds": Rect2(Vector2(112, -280), Vector2(1.7, 0.60) * u)},
		{"id": "Sofa", "kind": "sofa", "bounds": Rect2(Vector2(-418, 38), Vector2(0.85, 1.85) * u)},
		{"id": "CoffeeTable", "kind": "table", "bounds": Rect2(Vector2(-280, 115), Vector2(1.10, 0.60) * u)},
		{"id": "Cabinet", "kind": "cabinet", "bounds": Rect2(Vector2(300, 224), WorldScale.CABINET_METERS * u)},
		{"id": "DiningTable", "kind": "table", "bounds": Rect2(Vector2(308 if upper else 288, 22), Vector2(1.40, 0.80) * u)},
		{"id": "DiningChair", "kind": "chair", "bounds": Rect2(Vector2(248 if upper else 228, 34), Vector2(0.55, 0.55) * u)}
	]
