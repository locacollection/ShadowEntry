extends RefCounted
# Original layered 2D character renderer. Visual state never mutates movement.
const LOWER: Texture2D = preload("res://assets/characters/operative_lower.svg")
const UPPER: Texture2D = preload("res://assets/characters/operative_upper.svg")
const WorldScale = preload("res://scripts/world/world_scale.gd")
const SIZE := Vector2.ONE * WorldScale.OPERATOR_ART_METERS * WorldScale.UNITS_PER_METER
const DETAILED_SIZE := WorldScale.OPERATOR_ORTHO_METERS * WorldScale.UNITS_PER_METER
const SELECTION_RADIUS := WorldScale.OPERATOR_MARKER_METERS * WorldScale.UNITS_PER_METER
const GROUP_RADIUS := SELECTION_RADIUS + 4.0
const BODY_RECT := Rect2(-SIZE * 0.5, SIZE)


static func visual_heading(direction: Vector2) -> float:
	return direction.angle() if direction.length_squared() > 0.000001 else 0.0


static func draw_shadow(canvas: Node2D) -> void:
	for i in range(4, 0, -1):
		canvas.draw_circle(Vector2(5.0, 7.0), 17.0 + float(i) * 2.0, Color(0.02, 0.025, 0.03, 0.045), true, -1, true)
	canvas.draw_circle(Vector2(2.0, 3.0), 15.0, Color(0.0, 0.0, 0.0, 0.22), true, -1, true)



static func draw_body(canvas: Node2D, facing: Vector2, lower_heading: Vector2, gait = null, compact: float = 0.0) -> void:
	draw_shadow(canvas)
	var pose_scale := Vector2.ONE * lerpf(1.0, 0.72, compact)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(lower_heading), pose_scale)
	if gait == null:
		canvas.draw_texture_rect(LOWER, BODY_RECT, false)
	else:
		# Split the existing transparent lower atlas into two leg regions.
		# Independent offset, driven by actual travel, even during fixed facing.
		for side in [-1.0, 1.0]:
			var source := Rect2(0, 0 if side < 0.0 else 64, 128, 64)
			var dest := Rect2(-SIZE.x * 0.5, -SIZE.y * 0.5 if side < 0.0 else 0.0, SIZE.x, SIZE.y * 0.5)
			var shift: Vector2 = gait.foot_offset(side).rotated(-visual_heading(lower_heading)) * WorldScale.UNITS_PER_METER
			dest.position += shift
			canvas.draw_texture_rect_region(LOWER, dest, source)
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(facing), pose_scale)
	canvas.draw_texture_rect(UPPER, BODY_RECT, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
