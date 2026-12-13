extends RefCounted
## Original V2 map schema. X/Z metres, Y vertical. Pure data validation.
const EPS := 0.0001
const MAX_ITEMS := 2048

static func load_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["Map file missing"], "document": {}}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "errors": ["Invalid map JSON"], "document": {}}
	var data: Variant = json.data
	var errors := validate(data)
	return {"ok": errors.is_empty(), "errors": errors, "document": data if errors.is_empty() else {}}

static func _number(v: Variant, lo: float, hi: float) -> bool:
	return (v is float or v is int) and is_finite(float(v)) and float(v) >= lo and float(v) <= hi

static func _vector(v: Variant, size: int) -> bool:
	if not v is Array or v.size() != size:
		return false
	for component in v:
		if not _number(component, -1000.0, 1000.0):
			return false
	return true

static func point(v: Array) -> Vector2:
	return Vector2(float(v[0]), float(v[1]))

static func rect(v: Array) -> Rect2:
	return Rect2(point(v), Vector2(float(v[2]) - float(v[0]), float(v[3]) - float(v[1])))

static func _rect_valid(v: Variant) -> bool:
	return _vector(v, 4) and float(v[2]) - float(v[0]) > EPS and float(v[3]) - float(v[1]) > EPS

static func _id(v: Variant) -> bool:
	if not v is String or v.is_empty() or v.length() > 64:
		return false
	for c in v:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_-".contains(c):
			return false
	return true

static func _register(item: Dictionary, ids: Dictionary, errors: Array[String]) -> bool:
	var id: Variant = item.get("id")
	if not _id(id) or ids.has(id):
		errors.append("Missing, invalid or duplicate ID: " + str(id))
		return false
	ids[id] = true
	return true

static func _channels(v: Variant) -> bool:
	return v is Dictionary and v.size() == 3 and v.get("movement") is bool and v.get("vision") is bool and v.get("cover") is bool

static func _inside(area: Rect2, p: Vector2) -> bool:
	return p.x >= area.position.x - EPS and p.y >= area.position.y - EPS and p.x <= area.end.x + EPS and p.y <= area.end.y + EPS

static func _rect_inside(outer: Rect2, inner: Rect2) -> bool:
	return _inside(outer, inner.position) and _inside(outer, inner.end)

static func _circle_inside(area: Rect2, p: Vector2, radius: float) -> bool:
	return p.x - radius >= area.position.x - EPS and p.y - radius >= area.position.y - EPS and p.x + radius <= area.end.x + EPS and p.y + radius <= area.end.y + EPS

static func _distance_to_rect(p: Vector2, area: Rect2) -> float:
	var nearest := Vector2(clampf(p.x, area.position.x, area.end.x), clampf(p.y, area.position.y, area.end.y))
	return p.distance_to(nearest)

static func _wall_corners_inside(area: Rect2, a: Vector2, b: Vector2, half: float) -> bool:
	var normal := (b - a).normalized().orthogonal() * half
	return _inside(area, a + normal) and _inside(area, a - normal) and _inside(area, b + normal) and _inside(area, b - normal)

## Valid wall intervals excluding the openings, sorted from start to end.
## Only call on an already validated wall.
static func wall_spans(wall: Dictionary) -> Array[Vector2]:
	var length_m := point(wall["a"]).distance_to(point(wall["b"]))
	var spans: Array[Vector2] = []
	var cursor := 0.0
	var openings: Array = wall["openings"].duplicate()
	openings.sort_custom(func(a: Dictionary, b: Dictionary): return float(a["start_m"]) < float(b["start_m"]))
	for opening in openings:
		var start := float(opening["start_m"])
		if start > cursor + EPS:
			spans.append(Vector2(cursor, start))
		cursor = start + float(opening["width_m"])
	if cursor < length_m - EPS:
		spans.append(Vector2(cursor, length_m))
	return spans

static func validate(data: Variant, allow_incomplete: bool = false) -> Array[String]:
	var errors: Array[String] = []
	if not data is Dictionary:
		return ["Map document must be an object"]
	if data.get("schema") != 1 or not _id(data.get("id")) or not data.get("title") is String or String(data.get("title", "")).strip_edges().is_empty():
		errors.append("Invalid schema, map ID or title")
	if not _rect_valid(data.get("bounds_m")):
		errors.append("Invalid map bounds")
		return errors
	var bounds := rect(data["bounds_m"])
	if bounds.size.x > 200.0 or bounds.size.y > 200.0:
		errors.append("Map exceeds schema 1 size budget")
	for key in ["rooms", "walls", "props", "spawns"]:
		var items: Variant = data.get(key)
		if not items is Array or items.size() > MAX_ITEMS:
			errors.append("Invalid collection: " + key)
	if not errors.is_empty():
		return errors
	var ids := {}
	var rooms := {}
	var walls: Array[Dictionary] = []
	var props: Array[Dictionary] = []
	for item in data["rooms"]:
		if not item is Dictionary:
			errors.append("Invalid room")
			continue
		var room: Dictionary = item
		if not _register(room, ids, errors) or not _rect_valid(room.get("rect_m")):
			errors.append("Invalid room rectangle or ID")
			continue
		var area := rect(room["rect_m"])
		if not _rect_inside(bounds, area):
			errors.append("Room outside map: " + room["id"])
			continue
		for existing in rooms.values():
			var previous: Rect2 = existing
			if previous.intersects(area):
				errors.append("Room interiors overlap: " + room["id"])
		rooms[room["id"]] = area
	if rooms.is_empty() and not allow_incomplete:
		errors.append("Map needs at least one room")
	for item in data["walls"]:
		if not item is Dictionary:
			errors.append("Invalid wall")
			continue
		var wall: Dictionary = item
		if not _register(wall, ids, errors) or not _vector(wall.get("a"), 2) or not _vector(wall.get("b"), 2) or not _number(wall.get("thickness_m"), 0.02, 2.0) or not _number(wall.get("height_m"), 0.2, 10.0) or not _channels(wall.get("channels")) or not wall.get("openings") is Array:
			errors.append("Invalid wall fields")
			continue
		var a := point(wall["a"])
		var b := point(wall["b"])
		var length_m := a.distance_to(b)
		if length_m < 0.05 or not _wall_corners_inside(bounds, a, b, float(wall["thickness_m"]) * 0.5):
			errors.append("Degenerate or out-of-bounds wall: " + wall["id"])
			continue
		var intervals: Array[Vector2] = []
		var opening_ok: bool = wall["openings"].size() <= 128
		for entry in wall["openings"]:
			if not entry is Dictionary:
				opening_ok = false
				continue
			var opening: Dictionary = entry
			if not _register(opening, ids, errors) or opening.get("kind") not in ["doorway", "window", "passage"] or not _number(opening.get("start_m"), 0.0, length_m) or not _number(opening.get("width_m"), 0.05, length_m) or not _number(opening.get("height_m"), 0.05, float(wall["height_m"])) or not _number(opening.get("sill_m"), 0.0, float(wall["height_m"])):
				opening_ok = false
				continue
			var start := float(opening["start_m"])
			var end := start + float(opening["width_m"])
			if end > length_m + EPS or float(opening["height_m"]) + float(opening["sill_m"]) > float(wall["height_m"]) + EPS:
				opening_ok = false
				continue
			if opening["kind"] != "window" and float(opening["sill_m"]) > EPS:
				opening_ok = false
			for interval in intervals:
				if start < interval.y - EPS and end > interval.x + EPS:
					opening_ok = false
			intervals.append(Vector2(start, end))
		if not opening_ok:
			errors.append("Invalid or overlapping wall openings: " + wall["id"])
			continue
		walls.append(wall)
	for item in data["props"]:
		if not item is Dictionary:
			errors.append("Invalid prop")
			continue
		var prop: Dictionary = item
		if not _register(prop, ids, errors) or not _id(prop.get("asset_id")) or not _rect_valid(prop.get("footprint_m")) or not _number(prop.get("height_m"), 0.01, 10.0) or not _channels(prop.get("channels")):
			errors.append("Invalid prop fields")
			continue
		if not _rect_inside(bounds, rect(prop["footprint_m"])):
			errors.append("Prop outside map: " + prop["id"])
			continue
		props.append(prop)
	var accepted: Array[Dictionary] = []
	for item in data["spawns"]:
		if not item is Dictionary:
			errors.append("Invalid spawn")
			continue
		var spawn: Dictionary = item
		if not _register(spawn, ids, errors) or not _id(spawn.get("room_id")) or not rooms.has(spawn["room_id"]) or not _vector(spawn.get("position_m"), 2) or not _number(spawn.get("radius_m"), 0.05, 1.0) or not _number(spawn.get("facing_deg"), -360.0, 360.0):
			errors.append("Invalid spawn fields")
			continue
		var p := point(spawn["position_m"])
		var radius := float(spawn["radius_m"])
		if not _circle_inside(rooms[spawn["room_id"]], p, radius):
			errors.append("Spawn outside its room clearance: " + spawn["id"])
		for wall in walls:
			if not bool(wall["channels"]["movement"]):
				continue
			var a := point(wall["a"])
			var direction := (point(wall["b"]) - a).normalized()
			var half := float(wall["thickness_m"]) * 0.5
			var blocking_spans := wall_spans(wall)
			for opening in wall["openings"]:
				# Windows and any elevated sill remain movement obstacles.
				if float(opening["sill_m"]) > EPS or opening["kind"] == "window":
					blocking_spans.append(Vector2(float(opening["start_m"]), float(opening["start_m"]) + float(opening["width_m"])))
				elif opening["kind"] == "doorway":
					var start := float(opening["start_m"])
					var width := float(opening["width_m"])
					var jamb := jamb_width(width,float(opening["height_m"]))
					blocking_spans.append(Vector2(start,start+jamb))
					blocking_spans.append(Vector2(start+width-jamb,start+width))
			for span in blocking_spans:
				var near := Geometry2D.get_closest_point_to_segment(p, a + direction * span.x, a + direction * span.y)
				if near.distance_to(p) < radius + half - EPS:
					errors.append("Spawn intersects movement wall: " + spawn["id"])
					break
		for prop in props:
			if bool(prop["channels"]["movement"]) and _distance_to_rect(p, rect(prop["footprint_m"])) < radius - EPS:
				errors.append("Spawn intersects prop: " + spawn["id"])
		for other in accepted:
			if p.distance_to(point(other["position_m"])) < radius + float(other["radius_m"]) - EPS:
				errors.append("Spawn overlaps another spawn: " + spawn["id"])
		accepted.append(spawn)
	if accepted.is_empty() and not allow_incomplete:
		errors.append("Map needs at least one valid spawn")
	return errors

## Shared physical frame profile; small apertures use a proportionately smaller jamb.
static func jamb_width(width: float,height: float) -> float:
	return minf(0.025,minf(width,height)*0.12)
