extends RefCounted
# Presentation-only gait state, driven by actual movement rather than route intent.
const STRIDE_CYCLE := 50.0
const WorldScale = preload("res://scripts/world/world_scale.gd")
# Half a cycle is grounded. At full blend the planted foot moves back
# by the exact distance the body advances on a straight level segment.
const STANCE_HALF_TRAVEL := STRIDE_CYCLE / WorldScale.UNITS_PER_METER * 0.25
const SWING_HEIGHT := 0.065
var phase := 0.0
var travel_distance_m := 0.0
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
		travel_distance_m += displacement.length() / WorldScale.UNITS_PER_METER
	var pivoting := mode == "idle" and absf(turn) > 0.0001
	if pivoting:
		pivot_sign = signf(turn)
		pivot_phase = fposmod(pivot_phase + absf(turn) / PIVOT_CYCLE_RADIANS * TAU, TAU)
	pivot_blend = move_toward(pivot_blend, 1.0 if pivoting else 0.0, maxf(delta, 0.0) * 10.0)
	if is_zero_approx(pivot_blend):
		pivot_phase = 0.0
	blend = move_toward(blend, 0.0 if mode == "idle" else 1.0, delta * 8.0)
	idle_phase = fposmod(idle_phase + delta * 2.2, TAU)


static func step_sample(cycle_phase: float, side: float) -> Vector2:
	# X is distance along travel (metres), Y is height above the ground.
	var t := fposmod(cycle_phase / TAU - 0.25 + (0.5 if side < 0.0 else 0.0), 1.0)
	if t < 0.5:
		return Vector2(lerpf(STANCE_HALF_TRAVEL, -STANCE_HALF_TRAVEL, t * 2.0), 0.0)
	var swing := (t - 0.5) * 2.0
	return Vector2(lerpf(-STANCE_HALF_TRAVEL, STANCE_HALF_TRAVEL, smoothstep(0.0, 1.0, swing)), sin(swing * PI) * SWING_HEIGHT)


func foot_offset(side: float) -> Vector2:
	var travel := travel_heading * step_sample(phase, side).x * blend
	var pivot := last_facing * sin(pivot_phase) * side * -pivot_sign * pivot_blend * PIVOT_STEP_METERS
	return travel + pivot * (1.0 - blend)


func foot_lift(side: float) -> float:
	var travel := step_sample(phase, side).y * blend
	var pivot := maxf(0.0, sin(pivot_phase) * side) * pivot_blend * 0.035
	return travel + pivot * (1.0 - blend)


func bob() -> float:
	return (1.0 - blend) * sin(idle_phase) * 0.007 + absf(sin(phase)) * blend * 0.025
