extends RefCounted
# Visual-only directional shadow projection. The key light points down and
# toward +X/-Z; floor coordinates map directly onto the 3D X/Z plane.
const DRIFT := Vector2(0.40, -0.57)

static func rect_polygon(bounds: Rect2) -> PackedVector2Array:
	return PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])

static func hull(points: PackedVector2Array) -> PackedVector2Array:
	if points.size() < 3:
		return PackedVector2Array()
	var result := Geometry2D.convex_hull(points)
	# Godot returns a closed hull; draw_polygon expects no duplicate endpoint.
	if result.size() > 1 and result[0].is_equal_approx(result[result.size() - 1]):
		result.remove_at(result.size() - 1)
	return result

static func wall(bounds: Rect2, height: float) -> PackedVector2Array:
	var points := rect_polygon(bounds)
	for p in rect_polygon(bounds):
		points.append(p + DRIFT * height)
	return hull(points)

static func mesh_parts(parts: Array, units_per_metre: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	for part in parts:
		var box: AABB = part
		for x in [box.position.x, box.end.x]:
			for z in [box.position.z, box.end.z]:
				for y in [box.position.y, box.end.y]:
					points.append((Vector2(float(x), float(z)) + DRIFT * float(y)) * units_per_metre)
	return hull(points)

static func clip_to_room(polygon: PackedVector2Array, room: Rect2) -> Array[PackedVector2Array]:
	if polygon.size() < 3:
		return []
	return Geometry2D.intersect_polygons(polygon, rect_polygon(room))
