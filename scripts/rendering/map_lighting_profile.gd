extends RefCounted
# Original lighting profile. Map units are used for region boundaries;
# light heights and ranges are metres. No gameplay geometry is changed.
const OUTSIDE_LAYER := 1
const ARCHITECTURE_LAYER := 2
const COMMON_AMBIENT := 0.30
const OUTDOOR := {"color": Color("#c4d5ed"), "energy": 0.16}
const INDOOR := {"color": Color("#dddcd5"), "energy": 0.18}
const SUN := {"color": Color("#f3eee5"), "energy": 0.57, "rotation": Vector3(-62, -35, 0)}
const ROOM_LIGHTS := [
	{"id": "Bedroom", "color": Color("#f4e3cf"), "energy": 0.53, "range": 5.2, "height": 2.15},
	{"id": "Kitchen", "color": Color("#e0edfa"), "energy": 0.57, "range": 4.8, "height": 2.15},
	{"id": "Living", "color": Color("#ffead6"), "energy": 0.48, "range": 5.8, "height": 2.15},
	{"id": "Dining", "color": Color("#fff0dc"), "energy": 0.43, "range": 5.0, "height": 2.15}
]

static func zones_for_rooms(rooms: Array) -> Array:
	var result: Array = []
	for i in range(rooms.size()):
		var room: Dictionary = rooms[i]
		var bounds: Rect2 = room["bounds"]
		var config: Dictionary = ROOM_LIGHTS[i % ROOM_LIGHTS.size()].duplicate()
		config["bounds"] = bounds
		config["position"] = bounds.get_center()
		config["layer"] = 1 << (i + 2)
		result.append(config)
	return result

static func layer_at(point: Vector2, zones: Array) -> int:
	for zone in zones:
		var bounds: Rect2 = zone["bounds"]
		if bounds.has_point(point):
			return int(zone["layer"])
	return OUTSIDE_LAYER

# The frustum is overhead. Keep its depth range close to the actual scene
# instead of spending cascades on empty air above the roof.
static func camera_depth(height: float, tallest: float) -> Vector2:
	return Vector2(maxf(0.1, height - tallest - 1.5), height + 2.0)

static func shadow_distance(height: float) -> float:
	return height + 2.0
