extends RefCounted
# Original layered 2D character renderer. Visual state never mutates movement.
const LOWER: Texture2D = preload("res://assets/characters/operative_lower.svg")
const UPPER: Texture2D = preload("res://assets/characters/operative_upper.svg")
const SIZE := Vector2(48.0, 48.0)
const DETAILED_SIZE := 84.0
const SELECTION_RADIUS := 27.0
const GROUP_RADIUS := 30.0
const BODY_RECT := Rect2(-SIZE * 0.5, SIZE)


static func visual_heading(direction: Vector2) -> float:
	return direction.angle() if direction.length_squared() > 0.000001 else 0.0


static func draw_shadow(canvas: Node2D) -> void:
	canvas.draw_circle(Vector2(2.0, 4.0), 18.0, Color(0.0, 0.0, 0.0, 0.14), true, -1, true)
	canvas.draw_circle(Vector2(1.5, 3.0), 14.5, Color(0.0, 0.0, 0.0, 0.19), true, -1, true)



static func draw_body(canvas: Node2D, facing: Vector2, lower_heading: Vector2, gait = null) -> void:
	draw_shadow(canvas)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(lower_heading), Vector2.ONE)
	if gait == null:
		canvas.draw_texture_rect(LOWER, BODY_RECT, false)
	else:
		# Split the existing transparent lower atlas into two leg regions.
		# Independent offset, driven by actual travel, even during fixed facing.
		for side in [-1.0, 1.0]:
			var source := Rect2(0, 0 if side < 0.0 else 64, 128, 64)
			var dest := Rect2(-SIZE.x * 0.5, -SIZE.y * 0.5 if side < 0.0 else 0.0, SIZE.x, SIZE.y * 0.5)
			var shift: Vector2 = gait.foot_offset(side).rotated(-visual_heading(lower_heading)) * 42.0
			dest.position += shift
			canvas.draw_texture_rect_region(LOWER, dest, source)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(facing), Vector2.ONE)
	canvas.draw_texture_rect(UPPER, BODY_RECT, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
