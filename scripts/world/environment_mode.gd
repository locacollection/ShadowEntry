extends RefCounted
# Session-only selection; original map is always default after app launch.
const CLASSIC := 0
const SAGE := 1
const SLATE := 2
const LABELS := ["Classic", "Blender / Sage", "Blender / Slate"]
const Layout = preload("res://scripts/world/interior_layout.gd")
static var selected: int = CLASSIC

static func palette(variant: int) -> String:
	return "slate" if variant == SLATE else "sage"

static func furniture(upper: bool, variant: int) -> Array:
	var original: Array = Layout.furniture_specs(upper)
	if variant == CLASSIC:
		return original
	var specs: Array = [
		{"id":"Bed","kind":"bed","bounds":Rect2(-422,-272,124,164)},
		{"id":"BedroomNightstand","kind":"nightstand","bounds":Rect2(-283,-272,44,44)},
		{"id":"BedroomCabinet","kind":"cabinet","bounds":Rect2(-81,-272,116,44)}
	]
	for spec in specs:
		spec["blender_palette"] = palette(variant)
	for spec in original:
		if String(spec["id"]) not in ["Bed","BedroomNightstand","BedroomCabinet"]:
			specs.append(spec)
	return specs

# Dedicated bedroom deployment points for the new room. All coordinates are
# checked against this environment's own walls and furniture.
static func preview_spawns(radius: float, variant: int) -> Array[Vector2]:
	var points: Array[Vector2] = [Vector2(-204,-181), Vector2(-116,-114)]
	for point in points:
		for spec in Layout.wall_specs() + furniture(false, variant):
			var bounds: Rect2 = spec["bounds"]
			if bounds.grow(radius).has_point(point):
				return []
	if points[0].distance_to(points[1]) < radius * 2.0 + 8.0:
		return []
	return points
