extends RefCounted
## Canonical architectural pieces: shared physical dimensions for future render and physics consumers.
## Physical geometry is independent of visual materials.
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
		_add_box(root, room["id"] + "_floor", Vector3(area.get_center().x, -0.05, area.get_center().y), Vector3(area.size.x, 0.1, area.size.y), 0.0, MOVEMENT_LAYER, "floor")
	for wall in data["walls"]:
		var a := Document.point(wall["a"])
		var direction := (Document.point(wall["b"]) - a).normalized()
		var mask := _mask(wall["channels"])
		var height := float(wall["height_m"])
		var thickness := float(wall["thickness_m"])
		var i := 0
		for span in Document.wall_spans(wall):
			_wall_piece(root, wall["id"] + "_solid_" + str(i), a, direction, span, 0.0, height, thickness, mask, "wall")
			i += 1
		for opening in wall["openings"]:
			var span := Vector2(float(opening["start_m"]), float(opening["start_m"]) + float(opening["width_m"]))
			var sill := float(opening["sill_m"])
			var top := sill + float(opening["height_m"])
			if sill > Document.EPS:
				_wall_piece(root, opening["id"] + "_sill", a, direction, span, 0.0, sill, thickness, mask, "wall")
			if height - top > Document.EPS:
				_wall_piece(root, opening["id"] + "_header", a, direction, span, top, height - top, thickness, mask, "wall")
			if opening["kind"] == "window" and (mask & MOVEMENT_LAYER) != 0:
				# Independent movement-only query shape; windows are not walkable.
				_wall_piece(root, opening["id"] + "_walk_blocker", a, direction, span, sill, top - sill, thickness, MOVEMENT_LAYER, "blocker")
	for prop in data["props"]:
		var area := Document.rect(prop["footprint_m"])
		var height := float(prop["height_m"])
		_add_box(root, prop["id"], Vector3(area.get_center().x, height * 0.5, area.get_center().y), Vector3(area.size.x, height, area.size.y), 0.0, _mask(prop["channels"]), "prop")
	return root

static func _mask(channels: Dictionary) -> int:
	return (MOVEMENT_LAYER if channels["movement"] else 0) | (VISION_LAYER if channels["vision"] else 0) | (COVER_LAYER if channels["cover"] else 0)

static func _wall_piece(root: Array[Dictionary], id: String, a: Vector2, direction: Vector2, span: Vector2, base: float, height: float, thickness: float, mask: int, kind: String) -> void:
	var p := a + direction * ((span.x + span.y) * 0.5)
	_add_box(root, id, Vector3(p.x, base + height * 0.5, p.y), Vector3(span.y - span.x, height, thickness), -atan2(direction.y, direction.x), mask, kind)

static func _add_box(root: Array[Dictionary], id: String, center: Vector3, size: Vector3, yaw: float, mask: int, kind: String) -> void:
	root.append({"id": id, "center": center, "size": size, "yaw": yaw, "channels": mask, "kind": kind})

## Return a rectangle's plan footprint in the same coordinate system as the map.
static func footprint(piece: Dictionary) -> PackedVector2Array:
	var center: Vector3 = piece["center"]
	var extent: Vector3 = piece["size"] * 0.5
	var yaw := -float(piece["yaw"])
	var result := PackedVector2Array()
	for p in [Vector2(-extent.x,-extent.z), Vector2(extent.x,-extent.z), Vector2(extent.x,extent.z), Vector2(-extent.x,extent.z)]:
		result.append(Vector2(center.x,center.z) + p.rotated(yaw))
	return result

## Connected endpoints share a bounded miter patch in both rendering and collision.
## Identical positions are matched at schema tolerance. The patch height is the
## shorter wall height; physics channels are the shared channels only.
static func junctions(data: Dictionary, allow_incomplete: bool = false) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not Document.validate(data, allow_incomplete).is_empty():
		return result
	var groups: Dictionary = {}
	for wall in data["walls"]:
		var a := Document.point(wall["a"])
		var b := Document.point(wall["b"])
		var length_m := a.distance_to(b)
		var spans := Document.wall_spans(wall)
		if spans.is_empty():
			continue
		for index in range(2):
			# Do not seal an aperture that reaches the endpoint.
			if index == 0 and spans[0].x > Document.EPS:
				continue
			if index == 1 and spans[-1].y < length_m - Document.EPS:
				continue
			var p := a if index == 0 else b
			var direction := (b-a).normalized() if index == 0 else (a-b).normalized()
			var key := Vector2i(roundi(p.x / Document.EPS),roundi(p.y / Document.EPS))
			if not groups.has(key):
				groups[key] = []
			groups[key].append({"p":p,"direction":direction,"half":float(wall["thickness_m"])*0.5,"height":float(wall["height_m"]),"mask":_mask(wall["channels"]),"id":wall["id"]})
	var bounds := Document.rect(data["bounds_m"])
	for key in groups:
		var ends: Array = groups[key]
		if ends.size() < 2:
			continue
		for i in range(ends.size()):
			for j in range(i+1,ends.size()):
				var first: Dictionary = ends[i]
				var second: Dictionary = ends[j]
				var d1: Vector2 = first["direction"]
				var d2: Vector2 = second["direction"]
				if absf(d1.cross(d2)) < 0.0001:
					continue
				var p: Vector2 = first["p"]
				var q: Vector2 = second["p"]
				var n1 := d1.orthogonal()*float(first["half"])
				var n2 := d2.orthogonal()*float(second["half"])
				var corners := PackedVector2Array([p+n1,p-n1,q+n2,q-n2,p,q])
				var limit := 2.0*maxf(float(first["half"]),float(second["half"]))
				for sign1 in [-1.0,1.0]:
					for sign2 in [-1.0,1.0]:
						var origin1: Vector2 = p+n1*float(sign1)
						var origin2: Vector2 = q+n2*float(sign2)
						var intersection: Variant = Geometry2D.line_intersects_line(origin1,d1,origin2,d2)
						if intersection is Vector2 and p.distance_to(intersection) <= limit+Document.EPS:
							corners.append(intersection)
				var polygon := Geometry2D.convex_hull(corners)
				if polygon.size() > 1 and polygon[0].is_equal_approx(polygon[-1]):
					polygon.remove_at(polygon.size()-1)
				# Prevent a corner extension beyond the authored map bounds.
				var clipped := Geometry2D.intersect_polygons(polygon,PackedVector2Array([bounds.position,Vector2(bounds.end.x,bounds.position.y),bounds.end,Vector2(bounds.position.x,bounds.end.y)]))
				if clipped.size()!=1 or clipped[0].size()<3:
					continue
				result.append({"id":"joint_%s_%s_%d_%d"%[first["id"],second["id"],key.x,key.y],"polygon":clipped[0],"height":minf(float(first["height"]),float(second["height"])),"channels":int(first["mask"]) & int(second["mask"])})
	return result
