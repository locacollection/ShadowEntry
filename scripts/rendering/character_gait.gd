extends RefCounted
# Presentation-only gait state, driven by actual movement rather than route intent.
const STRIDE_CYCLE := 50.0
var phase := 0.0
var blend := 0.0
var travel_heading := Vector2.RIGHT
var mode := "idle"
var idle_phase := 0.0
# Small alternating pivot steps, purely visual. No actor translation.
const PIVOT_CYCLE_RADIANS := PI
const PIVOT_STEP_METERS := 0.065
var pivot_phase := 0.0
var pivot_blend := 0.0
var pivot_sign := 1.0
var last_facing := Vector2.RIGHT


static func classify(displacement: Vector2, facing: Vector2) -> String:
	if displacement.length_squared() < 0.0001:
		return "idle"
	var relative := displacement.normalized().rotated(-facing.angle())
	if absf(relative.x) >= absf(relative.y):
		return "walk" if relative.x >= 0.0 else "walk_b"
	return "strafe_r" if relative.y > 0.0 else "strafe_l"


func advance(displacement: Vector2, facing: Vector2, delta: float, paused: bool, previous_facing: Vector2 = Vector2.ZERO) -> void:
	if paused:
		return
	var before := previous_facing if previous_facing.length_squared() > 0.0001 else last_facing
	var turn := before.angle_to(facing) if facing.length_squared() > 0.0001 else 0.0
	last_facing = facing if facing.length_squared() > 0.0001 else before
	mode = classify(displacement, facing)
	if mode != "idle":
		travel_heading = displacement.normalized()
		phase = fposmod(phase + displacement.length() / STRIDE_CYCLE * TAU, TAU)
	var pivoting := mode == "idle" and absf(turn) > 0.0001
	if pivoting:
		pivot_sign = signf(turn)
		pivot_phase = fposmod(pivot_phase + absf(turn) / PIVOT_CYCLE_RADIANS * TAU, TAU)
	pivot_blend = move_toward(pivot_blend, 1.0 if pivoting else 0.0, maxf(delta, 0.0) * 10.0)
	if is_zero_approx(pivot_blend):
		pivot_phase = 0.0
	blend = move_toward(blend, 0.0 if mode == "idle" else 1.0, delta * 8.0)
	idle_phase = fposmod(idle_phase + delta * 2.2, TAU)


func foot_offset(side: float) -> Vector2:
	var travel := travel_heading * sin(phase) * side * blend * 0.12
	var pivot := last_facing * sin(pivot_phase) * side * -pivot_sign * pivot_blend * PIVOT_STEP_METERS
	return travel + pivot * (1.0 - blend)


func foot_lift(side: float) -> float:
	var travel := maxf(0.0, cos(phase) * side) * blend * 0.065
	var pivot := maxf(0.0, sin(pivot_phase) * side) * pivot_blend * 0.035
	return travel + pivot * (1.0 - blend)


func bob() -> float:
	return (1.0 - blend) * sin(idle_phase) * 0.007 + absf(sin(phase)) * blend * 0.025
