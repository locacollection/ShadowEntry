extends RefCounted
# Original layered 2D character renderer. Visual state never mutates movement.
const LOWER: Texture2D = preload("res://assets/characters/operative_lower.svg")
const UPPER: Texture2D = preload("res://assets/characters/operative_upper.svg")
const TORSO: Texture2D = preload("res://assets/characters/operative_torso.svg")
const ARM_LEFT: Texture2D = preload("res://assets/characters/operative_arm_left.svg")
const ARM_RIGHT: Texture2D = preload("res://assets/characters/operative_arm_right.svg")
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
	canvas.draw_set_transform(Vector2.ZERO, visual_heading(lower_heading), Vector2.ONE)
	if gait == null:
		canvas.draw_texture_rect(LOWER, BODY_RECT, false)
	else:
		# Split the existing transparent lower atlas into two leg regions.
		# Independent offset, driven by actual travel, even during fixed facing.
		for side in [-1.0, 1.0]:
			var source := Rect2(0, 0 if side < 0.0 else 64, 128, 64)
			var dest := Rect2(-SIZE.x * 0.5, -SIZE.y * 0.5 if side < 0.0 else 0.0, SIZE.x, SIZE.y * 0.5)
			var shift: Vector2 = gait.foot_offset(side).rotated(-visual_heading(lower_heading)) * WorldScale.UNITS_PER_METER * (1.0 - compact * 0.4)
			dest.position += shift
			canvas.draw_texture_rect_region(LOWER, dest, source)
	# Separate arm artwork pivots around fixed shoulders at native draw size.
	var heading := visual_heading(facing)
	for side in [-1.0, 1.0]:
		var arm_texture := ARM_LEFT if side < 0.0 else ARM_RIGHT
		var pivot := Vector2(-14.0, side * 30.0) * SIZE.x / 128.0
		canvas.draw_set_transform(pivot.rotated(heading), heading - side * 0.45 * clampf(compact, 0.0, 1.0), Vector2.ONE)
		canvas.draw_texture_rect(arm_texture, Rect2(BODY_RECT.position - pivot, SIZE), false)
	canvas.draw_set_transform(Vector2.ZERO, heading, Vector2.ONE)
	canvas.draw_texture_rect(TORSO, BODY_RECT, false)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
