extends RefCounted
# C0.1: mission-independent building plan snapshot in shared map units.
# The existing InteriorLayout remains the authoritative runtime geometry
# until the data-driven map loader replaces the fixed two-floor scene.
const Layout = preload("res://scripts/world/interior_layout.gd")
const Scale = preload("res://scripts/world/world_scale.gd")
const LIGHTS = preload("res://scripts/rendering/map_lighting_profile.gd")
const VERSION := 1
const MAP_ID := "training_residence"

static func current_plan() -> Dictionary:
	var floors: Array = []
	for upper in [false, true]:
		var floor_id := "upper" if upper else "ground"
		floors.append({
			"id": floor_id,
			"elevation_metres": 3.0 if upper else 0.0,
			"rooms": Layout.ROOM_SPECS.duplicate(true),
			"walls": Layout.wall_specs(),
			"openings": Layout.OPENINGS.duplicate(true),
			"furniture": Layout.furniture_specs(upper),
			"lighting": LIGHTS.zones_for_rooms(Layout.ROOM_SPECS),
			"deployment": Layout.START_POINTS.duplicate() if not upper else []
		})
	return {
		"schema_version": VERSION,
		"id": MAP_ID,
		"units_per_metre": Scale.UNITS_PER_METER,
		"bounds": Rect2(-Layout.HALF_ROOM, Layout.HALF_ROOM * 2.0),
		"floors": floors,
		"floor_links": [{"from": "ground", "to": "upper", "position": Vector2(310, -180), "landing": Vector2(310, -125)}]
	}

static func validate(plan: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	if plan.get("schema_version", 0) != VERSION:
		errors.append("Unsupported building plan version")
	if float(plan.get("units_per_metre", 0)) <= 0.0:
		errors.append("Invalid world scale")
	var ids: Dictionary = {}
	for item in plan.get("floors", []):
		var floor: Dictionary = item
		var id := String(floor.get("id", ""))
		if id.is_empty() or ids.has(id):
			errors.append("Missing or duplicate floor ID: " + id)
		ids[id] = true
		var props: Dictionary = {}
		for category in ["walls", "furniture"]:
			for entry in floor.get(category, []):
				var bounds: Rect2 = entry.get("bounds", Rect2())
				var prop_id := String(entry.get("id", ""))
				if prop_id.is_empty() or props.has(prop_id) or not bounds.has_area():
					errors.append("Invalid solid: " + id + "/" + prop_id)
				props[prop_id] = true
		for point in floor.get("deployment", []):
			if not spawn_is_clear(plan, floor, point, Scale.OPERATOR_BODY_RADIUS + 2.0):
				errors.append("Blocked deployment on " + id)
	if ids.is_empty():
		errors.append("Plan requires at least one floor")
	for link in plan.get("floor_links", []):
		if not ids.has(link.get("from", "")) or not ids.has(link.get("to", "")) or link.get("from") == link.get("to"):
			errors.append("Invalid floor link")
	return errors

static func deployment_points(plan: Dictionary, floor_id: String) -> Array:
	for floor in plan.get("floors", []):
		if floor.get("id") == floor_id:
			return floor.get("deployment", []).duplicate()
	return []

# Validate against the supplied plan, not the training layout constants.
static func spawn_is_clear(plan: Dictionary, floor: Dictionary, point: Vector2, radius: float) -> bool:
	var bounds: Rect2 = plan.get("bounds", Rect2())
	if not bounds.grow(-radius).has_point(point):
		return false
	for category in ["walls", "furniture"]:
		for entry in floor.get(category, []):
			var solid: Rect2 = entry["bounds"]
			if solid.grow(radius).has_point(point):
				return false
	return true
