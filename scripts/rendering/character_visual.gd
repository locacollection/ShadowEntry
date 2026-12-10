extends RefCounted
# Original layered 2D character renderer. Visual state never mutates movement.
const LOWER: Texture2D = preload("res://assets/characters/operative_lower.svg")
const UPPER: Texture2D = preload("res://assets/characters/operative_upper.svg")
const SIZE := Vector2(36.0, 36.0)
const BODY_RECT := Rect2(-SIZE * 0.5, SIZE)


static func visual_heading(direction: Vector2) -> float:
	return direction.angle() if direction.length_squared() > 0.000001 else 0.0


static func draw_body(canvas: Node2D, facing: Vector2, lower_heading: Vector2) -> void:
	# One small soft shadow + two imported textures. No per-character
	# SubViewport, skeletal mesh, dynamic light or new physics geometry.
	canvas.draw_circle(Vector2(1.5, 3.0), 13.0, Color(0.0, 0.0, 0.0, 0.14), true, -1, true)
	canvas.draw_circle(Vector2(1.0, 2.0), 10.5, Color(0.0, 0.0, 0.0, 0.19), true, -1, true)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(lower_heading), Vector2.ONE)
	canvas.draw_texture_rect(LOWER, BODY_RECT, false)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(facing), Vector2.ONE)
	canvas.draw_texture_rect(UPPER, BODY_RECT, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
