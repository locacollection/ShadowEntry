extends RefCounted
# Licensed photographic diffuse maps from Poly Haven (CC0). See asset credits.
# Static canvas rendering; texture scale is separate from collision geometry.
const CONCRETE: Texture2D = preload("res://assets/environment/licensed/concrete_floor.jpg")
const WOOD: Texture2D = preload("res://assets/environment/licensed/wood_floor_worn.jpg")
const TILE: Texture2D = preload("res://assets/environment/licensed/floor_tiles_06.jpg")
const WALL: Texture2D = preload("res://assets/environment/licensed/concrete_wall_003.jpg")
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


static func draw_wall(canvas: Node2D, bounds: Rect2) -> void:
	# Cutaway cap and inset edge stay inside the exact collision rectangle.
	canvas.draw_rect(bounds, INK)
	canvas.draw_rect(bounds.grow(-2.0), Color("#646b69"))
	draw_surface(canvas, bounds.grow(-5.0), WALL, Color("#c4c8be"), 180.0)
	canvas.draw_line(bounds.position + Vector2(3, 3), Vector2(bounds.end.x - 3, bounds.position.y + 3), Color("#c1c5b9"), 2.0)
	canvas.draw_line(Vector2(bounds.position.x + 3, bounds.end.y - 4), bounds.end - Vector2(3, 4), Color("#494f4d"), 3.0)


static func draw_rug(canvas: Node2D, bounds: Rect2, tint: Color) -> void:
	canvas.draw_rect(bounds, tint.darkened(0.30))
	canvas.draw_rect(bounds.grow(-3.0), tint)
	canvas.draw_rect(bounds.grow(-7.0), tint.lightened(0.12), false, 2.0)
	canvas.draw_rect(bounds.grow(-11.0), tint.darkened(0.12), false, 1.0)
	for i in range(8):
		var x := bounds.position.x + 8.0 + (bounds.size.x - 16.0) * float(i) / 7.0
		canvas.draw_line(Vector2(x, bounds.position.y + 4), Vector2(x, bounds.position.y + 8), tint.lightened(0.28), 1.5)


static func draw_furniture(canvas: Node2D, bounds: Rect2, kind: String) -> void:
	# Footprint is shared with a real StaticBody2D. A shallow shaded edge
	# suggests height without extending the solid visible silhouette.
	canvas.draw_rect(bounds, INK)
	var inside := bounds.grow(-2.0)
	if kind == "cabinet":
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
		canvas.draw_rect(inside, Color("#465953"))
		canvas.draw_rect(Rect2(inside.position, Vector2(10.0, inside.size.y)), Color("#788980"))
		canvas.draw_rect(Rect2(inside.position + Vector2(9, 0), Vector2(inside.size.x - 9, 10)), Color("#708279"))
		canvas.draw_rect(Rect2(Vector2(inside.position.x + 9, inside.end.y - 10), Vector2(inside.size.x - 9, 10)), Color("#708279"))
		for i in range(3):
			var y := inside.position.y + 12.0 + float(i) * (inside.size.y - 24.0) / 3.0
			var cushion := Rect2(Vector2(inside.position.x + 12, y), Vector2(inside.size.x - 15, (inside.size.y - 24.0) / 3.0 - 2.0))
			canvas.draw_rect(cushion, Color("#82938b"))
			canvas.draw_rect(cushion.grow(-2.0), Color("#a0ada2"), false, 1.0)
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
