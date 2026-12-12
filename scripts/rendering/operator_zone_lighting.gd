extends RefCounted
# Presentation-only actor fill. Use reserved visual layers so these
# non-shadow-casting lights never affect the scenery or another actor.
const Scale = preload("res://scripts/world/world_scale.gd")
const FIRST_LAYER_BIT := 12
const MAX_ACTORS := 8
const BLEND_DISTANCE := 40.0
const OUTDOOR_COLOR := Color("#c4d5ed")
const OUTDOOR_ENERGY := 0.08
const ROOM_ENERGY_SCALE := 0.70

static func actor_layer(index: int) -> int:
	if index < 0 or index >= MAX_ACTORS:
		return 0
	return 1 << (FIRST_LAYER_BIT + index)


# Signed distance to room edges in map units. Continuous on both
# sides of a doorway; no hard layer switch at a room boundary.
static func room_weight(point: Vector2, bounds: Rect2) -> float:
	if not bounds.has_area():
		return 0.0
	var outside := Vector2(maxf(maxf(bounds.position.x - point.x, point.x - bounds.end.x), 0.0), maxf(maxf(bounds.position.y - point.y, point.y - bounds.end.y), 0.0))
	var distance := -outside.length()
	if bounds.has_point(point):
		distance = minf(minf(point.x - bounds.position.x, bounds.end.x - point.x), minf(point.y - bounds.position.y, bounds.end.y - point.y))
	return smoothstep(-BLEND_DISTANCE, BLEND_DISTANCE, distance)


static func sample(point: Vector2, zones: Array) -> Dictionary:
	var outdoor_position := Vector3(point.x / Scale.UNITS_PER_METER - 0.65, 2.7, point.y / Scale.UNITS_PER_METER + 0.45)
	var position_sum := Vector3.ZERO
	var color_sum := Vector3.ZERO
	var energy_sum := 0.0
	var range_sum := 0.0
	var total := 0.0
	for item in zones:
		var zone: Dictionary = item
		var bounds: Rect2 = zone["bounds"]
		var weight := room_weight(point, bounds)
		if weight <= 0.0:
			continue
		var center: Vector2 = zone["position"] / Scale.UNITS_PER_METER
		var color: Color = zone["color"]
		position_sum += Vector3(center.x, float(zone["height"]), center.y) * weight
		color_sum += Vector3(color.r, color.g, color.b) * weight
		energy_sum += clampf(float(zone["energy"]) * ROOM_ENERGY_SCALE, 0.0, 0.55) * weight
		range_sum += clampf(float(zone["range"]), 2.0, 8.0) * weight
		total += weight
	var outside := maxf(0.0, 1.0 - total)
	var divisor := maxf(1.0, total)
	position_sum += outdoor_position * outside
	color_sum += Vector3(OUTDOOR_COLOR.r, OUTDOOR_COLOR.g, OUTDOOR_COLOR.b) * outside
	energy_sum += OUTDOOR_ENERGY * outside
	range_sum += 4.0 * outside
	var rgb := color_sum / divisor
	return {"position": position_sum / divisor, "color": Color(rgb.x, rgb.y, rgb.z), "energy": energy_sum / divisor, "range": range_sum / divisor, "indoor": clampf(total, 0.0, 1.0)}


static func tag_meshes(root: Node3D, layer: int) -> void:
	if layer == 0:
		return
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		# Keep the existing sun/ambient and shadow rendering layers.
		mesh.layers |= layer


static func attach(parent: Node3D, layer: int) -> OmniLight3D:
	if layer == 0:
		return null
	var light := OmniLight3D.new()
	light.name = "OperatorZoneFill"
	light.light_cull_mask = layer
	light.light_energy = 0.0
	light.light_specular = 0.0
	light.omni_attenuation = 1.2
	light.shadow_enabled = false
	parent.add_child(light)
	return light


static func update(light: OmniLight3D, point: Vector2, zones: Array) -> void:
	if not is_instance_valid(light):
		return
	var profile := sample(point, zones)
	light.position = profile["position"]
	light.light_color = profile["color"]
	light.light_energy = profile["energy"]
	light.omni_range = profile["range"]
