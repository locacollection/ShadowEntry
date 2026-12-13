extends RefCounted
## Canonical architectural pieces: shared physical dimensions for future render and physics consumers.
## No material or placeholder art is generated.
const Document = preload("res://game/maps/map_document.gd")
const MOVEMENT_LAYER := 1
const VISION_LAYER := 2
const COVER_LAYER := 4

static func pieces(data: Dictionary, allow_incomplete: bool = false) -> Array[Dictionary]:
	var root: Array[Dictionary] = []
	if not Document.validate(data, allow_incomplete).is_empty():
		return root
	for room in data["rooms"]:
		var area := Document.rect(room["rect_m"])
		_add_box(root, room["id"] + "_floor", Vector3(area.get_center().x, -0.05, area.get_center().y), Vector3(area.size.x, 0.1, area.size.y), 0.0, MOVEMENT_LAYER)
	for wall in data["walls"]:
		var a := Document.point(wall["a"])
		var direction := (Document.point(wall["b"]) - a).normalized()
		var mask := _mask(wall["channels"])
		var height := float(wall["height_m"])
		var thickness := float(wall["thickness_m"])
		var i := 0
		for span in Document.wall_spans(wall):
			_wall_piece(root, wall["id"] + "_solid_" + str(i), a, direction, span, 0.0, height, thickness, mask)
			i += 1
		for opening in wall["openings"]:
			var span := Vector2(float(opening["start_m"]), float(opening["start_m"]) + float(opening["width_m"]))
			var sill := float(opening["sill_m"])
			var top := sill + float(opening["height_m"])
			if sill > Document.EPS:
				_wall_piece(root, opening["id"] + "_sill", a, direction, span, 0.0, sill, thickness, mask)
			if height - top > Document.EPS:
				_wall_piece(root, opening["id"] + "_header", a, direction, span, top, height - top, thickness, mask)
			if opening["kind"] == "window" and (mask & MOVEMENT_LAYER) != 0:
				# Independent movement-only query shape; windows are not walkable.
				_wall_piece(root, opening["id"] + "_walk_blocker", a, direction, span, sill, top - sill, thickness, MOVEMENT_LAYER)
	for prop in data["props"]:
		var area := Document.rect(prop["footprint_m"])
		var height := float(prop["height_m"])
		_add_box(root, prop["id"], Vector3(area.get_center().x, height * 0.5, area.get_center().y), Vector3(area.size.x, height, area.size.y), 0.0, _mask(prop["channels"]))
	return root

static func _mask(channels: Dictionary) -> int:
	return (MOVEMENT_LAYER if channels["movement"] else 0) | (VISION_LAYER if channels["vision"] else 0) | (COVER_LAYER if channels["cover"] else 0)

static func _wall_piece(root: Array[Dictionary], id: String, a: Vector2, direction: Vector2, span: Vector2, base: float, height: float, thickness: float, mask: int) -> void:
	var p := a + direction * ((span.x + span.y) * 0.5)
	_add_box(root, id, Vector3(p.x, base + height * 0.5, p.y), Vector3(span.y - span.x, height, thickness), -atan2(direction.y, direction.x), mask)

static func _add_box(root: Array[Dictionary], id: String, center: Vector3, size: Vector3, yaw: float, mask: int) -> void:
	root.append({"id": id, "center": center, "size": size, "yaw": yaw, "channels": mask})
