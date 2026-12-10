extends RefCounted
# Licensed photographic diffuse maps from Poly Haven (CC0). See asset credits.
# Static canvas rendering; texture scale is separate from collision geometry.
const CONCRETE: Texture2D = preload("res://assets/environment/licensed/concrete_floor.jpg")
const WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const TILE: Texture2D = preload("res://assets/environment/licensed/floor_tiles_06.jpg")
const WALL: Texture2D = preload("res://assets/environment/licensed/grey_plaster_03_diff_1k.jpg")
const MaterialCache = preload("res://scripts/rendering/shared_furniture_scene.gd")
const CARPET: Texture2D = preload("res://assets/environment/licensed/dirty_carpet_diff_1k.jpg")
const INK := Color("#20292b")


static func bounds_for_shape(shape_node: CollisionShape2D) -> Rect2:
	var shape := shape_node.shape as RectangleShape2D
	return Rect2(shape_node.position - shape.size * 0.5, shape.size)


static func material_scale(material: Texture2D, repeat_size: float = 200.0) -> Vector2:
	# Source pixels are not world units. Scale both axes consistently so
	# importing a higher-resolution photo does not enlarge the pattern.
	return Vector2.ONE * repeat_size / float(maxi(material.get_width(), 1))


static func draw_surface(canvas: Node2D, bounds: Rect2, material: Texture2D, tint: Color = Color.WHITE, repeat_size: float = 200.0) -> void:
	var scale := material_scale(material, repeat_size)
	canvas.draw_set_transform(bounds.position, 0.0, scale)
	canvas.draw_texture_rect(material, Rect2(Vector2.ZERO, bounds.size / scale), true, tint)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# G4.1: an orthographic-looking cutaway profile inside the actual footprint.
# Inward direction selects the prominent room-facing edge; the end faces
# remain visible, so horizontal and vertical walls share one rendering rule.
static func wall_profile(bounds: Rect2, inward: Vector2 = Vector2(1, 1)) -> Dictionary:
	var depth := minf(12.0, minf(bounds.size.x, bounds.size.y) * 0.43)
	var trim := minf(3.0, depth * 0.25)
	var left := depth if inward.x < 0.0 else trim
	var right := depth if inward.x >= 0.0 else trim
	var top := depth if inward.y < 0.0 else trim
	var bottom := depth if inward.y >= 0.0 else trim
	var cap := Rect2(bounds.position + Vector2(left, top), bounds.size - Vector2(left + right, top + bottom))
	var a := bounds.position
	var b := Vector2(bounds.end.x, bounds.position.y)
	var c := bounds.end
	var d := Vector2(bounds.position.x, bounds.end.y)
	var e := cap.position
	var f := Vector2(cap.end.x, cap.position.y)
	var g := cap.end
	var h := Vector2(cap.position.x, cap.end.y)
	return {"base": bounds, "cap": cap, "faces": [
		PackedVector2Array([a, b, f, e]),
		PackedVector2Array([b, c, g, f]),
		PackedVector2Array([c, d, h, g]),
		PackedVector2Array([d, a, e, h])
	]}


static func draw_contact_shadow(canvas: Node2D, bounds: Rect2, width: float = 12.0) -> void:
	# Static contact shading only; no collision changes, dynamic light passes,
	# or extra render targets. Draw all shadows before any solid geometry.
	for step in range(4, 0, -1):
		var spread := width * float(step) / 4.0
		canvas.draw_rect(bounds.grow(spread), Color(0.025, 0.044, 0.052, 0.055 + (4 - step) * 0.021))


static func _draw_wall_face(canvas: Node2D, quad: PackedVector2Array, tint: Color) -> void:
	# Texture coordinates use world-scale distances, not source pixel size.
	var uv := PackedVector2Array()
	var span := quad[0].distance_to(quad[1]) / 180.0
	var depth := quad[0].distance_to(quad[3]) / 90.0
	uv.append(Vector2.ZERO)
	uv.append(Vector2(span, 0))
	uv.append(Vector2(span, depth))
	uv.append(Vector2(0, depth))
	canvas.draw_colored_polygon(quad, tint, uv, WALL)


static func draw_wall(canvas: Node2D, bounds: Rect2, inward: Vector2 = Vector2(1, 1)) -> void:
	var profile := wall_profile(bounds, inward)
	var cap: Rect2 = profile["cap"]
	var faces: Array = profile["faces"]
	canvas.draw_rect(bounds, INK)
	var tints := [Color("#819097"), Color("#687779"), Color("#c1bbaa"), Color("#a7b4b4")]
	for i in range(faces.size()):
		_draw_wall_face(canvas, faces[i], tints[i])
	# Raised cut edge: narrow, brighter photographic top with restrained
	# cross-section lines. These are geometry markings, not generated textures.
	draw_surface(canvas, cap, WALL, Color("#e1ddd0"), 128.0)
	canvas.draw_rect(cap, Color("#c9c5b7"), false, 1.0)
	if cap.size.x > cap.size.y:
		var x := cap.position.x + 4.0
		while x + 4.0 < cap.end.x:
			canvas.draw_line(Vector2(x, cap.end.y - 1.0), Vector2(x + 4.0, cap.position.y + 1.0), Color(0.18, 0.22, 0.23, 0.30), 0.8, true)
			x += 7.0
	else:
		var y := cap.position.y + 4.0
		while y + 4.0 < cap.end.y:
			canvas.draw_line(Vector2(cap.position.x + 1.0, y + 4.0), Vector2(cap.end.x - 1.0, y), Color(0.18, 0.22, 0.23, 0.30), 0.8, true)
			y += 7.0
	canvas.draw_rect(bounds.grow(-0.5), Color("#39413e"), false, 1.0)


static func draw_rug(canvas: Node2D, bounds: Rect2, tint: Color) -> void:
	canvas.draw_rect(bounds, tint.darkened(0.30))
	canvas.draw_rect(bounds.grow(-3.0), tint)
	# Preserve the base dye; the photographic carpet supplies subtle wear.
	var carpet_tint := tint.lightened(0.65)
	carpet_tint.a = 0.24
	draw_surface(canvas, bounds.grow(-3.0), MaterialCache.mipmapped(CARPET), carpet_tint, 180.0)
	canvas.draw_rect(bounds.grow(-7.0), tint.lightened(0.12), false, 2.0)
	canvas.draw_rect(bounds.grow(-11.0), tint.darkened(0.12), false, 1.0)
	for i in range(8):
		var x := bounds.position.x + 8.0 + (bounds.size.x - 16.0) * float(i) / 7.0
		canvas.draw_line(Vector2(x, bounds.position.y + 4), Vector2(x, bounds.position.y + 8), tint.lightened(0.28), 1.5)


# Continuous per-room edge-to-center ambient gradient. Unlike stacked
# rectangles, these four non-overlapping strips cannot show banding.
static func draw_room_light(canvas: Node2D, bounds: Rect2, tint: Color) -> void:
	var inset := minf(bounds.size.x, bounds.size.y) * 0.20
	var inner := bounds.grow(-inset)
	if not inner.has_area():
		return
	var outer_points := PackedVector2Array([bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end, Vector2(bounds.position.x, bounds.end.y)])
	var inner_points := PackedVector2Array([inner.position, Vector2(inner.end.x, inner.position.y), inner.end, Vector2(inner.position.x, inner.end.y)])
	var edge_color := Color(0.08, 0.10, 0.12, 0.17)
	var transparent_edge := Color(edge_color.r, edge_color.g, edge_color.b, 0.0)
	for i in range(4):
		var next := (i + 1) % 4
		canvas.draw_polygon(PackedVector2Array([outer_points[i], outer_points[next], inner_points[next], inner_points[i]]), PackedColorArray([edge_color, edge_color, transparent_edge, transparent_edge]))
	# Wide subtle warm/cool light, fading toward the room perimeter.
	var clear_light := Color(tint.r, tint.g, tint.b, 0.0)
	for i in range(4):
		var next := (i + 1) % 4
		canvas.draw_polygon(PackedVector2Array([outer_points[i], outer_points[next], bounds.get_center()]), PackedColorArray([clear_light, clear_light, tint]))


# The furniture top and its visible apron occupy the same solid footprint.
# Small props use a proportionate bevel; no overhang into walkable space.
static func furniture_profile(bounds: Rect2) -> Dictionary:
	var depth := minf(6.0, minf(bounds.size.x, bounds.size.y) * 0.12)
	var top := Rect2(bounds.position + Vector2(2, 2), bounds.size - Vector2(4, depth + 2))
	var apron := Rect2(Vector2(top.position.x, top.end.y), Vector2(top.size.x, depth - 1.0))
	return {"top": top, "apron": apron}


static func draw_furniture(canvas: Node2D, bounds: Rect2, kind: String) -> void:
	# Footprint is shared with a real StaticBody2D. A shallow shaded edge
	# suggests height without extending the solid visible silhouette.
	canvas.draw_rect(bounds, INK)
	var profile := furniture_profile(bounds)
	var inside: Rect2 = profile["top"]
	var apron: Rect2 = profile["apron"]
	var wooden := kind == "bed" or kind == "table" or kind == "cabinet"
	if wooden:
		draw_surface(canvas, apron, WOOD, Color("#67584b"), 100.0)
	else:
		canvas.draw_rect(apron, Color("#36433e") if kind == "sofa" else Color("#565d5a"))
	canvas.draw_line(apron.position, Vector2(apron.end.x, apron.position.y), Color(0.04, 0.05, 0.05, 0.50), 1.0)
	if kind == "bed":
		draw_surface(canvas, inside, WOOD, Color("#9b8064"), 100.0)
		var mattress := inside.grow(-5.0)
		canvas.draw_rect(mattress, Color("#d0cec1"))
		var blanket := Rect2(mattress.position + Vector2(0, 37), Vector2(mattress.size.x, mattress.size.y - 37))
		canvas.draw_rect(blanket, Color("#647c82"))
		canvas.draw_rect(blanket.grow(-4.0), Color("#748c91"), false, 2.0)
		var folded_edge := Rect2(blanket.position + Vector2(2, 2), Vector2(blanket.size.x - 4, 9))
		canvas.draw_rect(folded_edge, Color("#8d9da0"))
		canvas.draw_line(Vector2(folded_edge.position.x, folded_edge.end.y), folded_edge.end, Color("#465c63"), 1.5)
		for i in range(2):
			var pillow := Rect2(mattress.position + Vector2(5 + i * mattress.size.x * 0.5, 5), Vector2(mattress.size.x * 0.5 - 10, 26))
			canvas.draw_rect(pillow, Color("#e0ded3"))
			canvas.draw_rect(pillow.grow(-2.0), Color("#b6b8ad"), false, 1.0)
	elif kind == "table":
		draw_surface(canvas, inside, WOOD, Color("#c6b398"), 100.0)
		canvas.draw_rect(inside.grow(-4.0), Color("#d5bd96"), false, 1.0)
		canvas.draw_line(inside.position + Vector2(3, 3), Vector2(inside.end.x - 3, inside.position.y + 3), Color(1, 1, 1, 0.22), 1.0)
	elif kind == "counter":
		draw_surface(canvas, inside, TILE, Color("#b8c0bd"), 96.0)
		var sink := Rect2(inside.position + Vector2(12, 7), Vector2(34, inside.size.y - 14))
		canvas.draw_rect(sink, Color("#3e4c51"))
		canvas.draw_rect(sink.grow(-3.0), Color("#829397"))
		canvas.draw_circle(sink.get_center(), 3.0, Color("#35444a"))
		canvas.draw_line(sink.position + Vector2(3, 3), Vector2(sink.end.x - 3, sink.position.y + 3), Color("#b9c4c7"), 1.2)
		canvas.draw_arc(Vector2(sink.get_center().x, sink.position.y + 1), 4.0, 0, PI, 12, Color("#c6cbd0"), 2.0, true)
		var hob := Rect2(Vector2(inside.end.x - 43, inside.position.y + 5), Vector2(37, inside.size.y - 10))
		canvas.draw_rect(hob, Color("#292e31"))
		for x in [0.25, 0.75]:
			for y in [0.25, 0.75]:
				var burner := hob.position + hob.size * Vector2(x, y)
				var radius := minf(6.0, hob.size.y * 0.20)
				canvas.draw_arc(burner, radius, 0, TAU, 16, Color("#697276"), 1.0, true)
				canvas.draw_circle(burner, radius * 0.33, Color("#454b4e"))
	elif kind == "cabinet":
		draw_surface(canvas, inside, WOOD, Color("#e0c8ad"), 90.0)
		canvas.draw_rect(inside.grow(-3.0), Color("#a38a6d"), false, 2.0)
		for i in range(3):
			var x := inside.position.x + inside.size.x * float(i) / 3.0
			if i > 0:
				canvas.draw_line(Vector2(x, inside.position.y), Vector2(x, inside.end.y), Color("#55463b"), 2.0)
			canvas.draw_line(Vector2(x + 12.0, inside.end.y - 6.0), Vector2(x + 21.0, inside.end.y - 6.0), Color("#c1c5bf"), 2.0)
		canvas.draw_rect(Rect2(inside.position + Vector2(8, 5), Vector2(18, 12)), Color("#d4c9ae"))
		canvas.draw_rect(Rect2(inside.position + Vector2(32, 5), Vector2(13, 17)), Color("#455660"))
	else:
		canvas.draw_rect(inside, Color("#35443e"))
		# Raised upholstered back and arms, dark seams, subtle weave-like
		# shading from geometry only; no generated texture maps.
		canvas.draw_rect(Rect2(inside.position + Vector2(3, 3), Vector2(inside.size.x - 6, inside.size.y - 6)), Color("#53665d"))
		canvas.draw_rect(Rect2(inside.position, Vector2(10.0, inside.size.y)), Color("#788980"))
		canvas.draw_rect(Rect2(inside.position + Vector2(9, 0), Vector2(inside.size.x - 9, 10)), Color("#708279"))
		canvas.draw_rect(Rect2(Vector2(inside.position.x + 9, inside.end.y - 10), Vector2(inside.size.x - 9, 10)), Color("#708279"))
		for i in range(3):
			var y := inside.position.y + 12.0 + float(i) * (inside.size.y - 24.0) / 3.0
			var cushion := Rect2(Vector2(inside.position.x + 12, y), Vector2(inside.size.x - 15, (inside.size.y - 24.0) / 3.0 - 2.0))
			canvas.draw_rect(cushion, Color("#45564e"))
			canvas.draw_rect(cushion.grow(-1.5), Color("#819188"))
			canvas.draw_rect(cushion.grow(-4.0), Color("#8b9b91"))
			canvas.draw_rect(cushion.grow(-2.0), Color("#a0ada2"), false, 1.0)
			canvas.draw_line(cushion.position + Vector2(4, 5), Vector2(cushion.end.x - 4, cushion.position.y + 5), Color(1, 1, 1, 0.15), 1.0)
			canvas.draw_line(Vector2(cushion.position.x + 3, cushion.end.y - 4), cushion.end - Vector2(3, 4), Color(0, 0, 0, 0.23), 1.5)
	canvas.draw_line(inside.position + Vector2(1, 1), Vector2(inside.end.x - 1, inside.position.y + 1), Color(1, 1, 1, 0.22), 1.5)
	canvas.draw_line(Vector2(inside.position.x, inside.end.y - 1), inside.end - Vector2(0, 1), Color(0, 0, 0, 0.35), 2.0)


static func draw_stairs(canvas: Node2D, center: Vector2, ground: bool) -> void:
	var bounds := Rect2(center - Vector2(27, 25), Vector2(54, 50))
	canvas.draw_rect(bounds, INK)
	canvas.draw_rect(bounds.grow(-2.0), Color("#4e605f"))
	for i in range(6):
		var y := center.y - 22.0 + 8.0 * i
		var value := 0.37 + float(i if ground else 5 - i) * 0.043
		canvas.draw_rect(Rect2(center.x - 23.0, y, 46, 7), Color(value, value + 0.055, value + 0.045))
		canvas.draw_line(Vector2(center.x - 23, y), Vector2(center.x + 23, y), Color("#b5c2b9"), 1.0)
	canvas.draw_arc(center, 18, 0, TAU, 32, Color("#8ccee8"), 2.0, true)
	canvas.draw_string(ThemeDB.fallback_font, center + Vector2(-38, -32), "STAIRS UP" if ground else "STAIRS DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color("#c4dfe7"))
