extends RefCounted
# Presentation-only gait state, driven by actual movement rather than route intent.
const STRIDE_CYCLE := 50.0
var phase := 0.0
var blend := 0.0
var travel_heading := Vector2.RIGHT
var mode := "idle"
var idle_phase := 0.0


static func classify(displacement: Vector2, facing: Vector2) -> String:
	if displacement.length_squared() < 0.0001:
		return "idle"
	var relative := displacement.normalized().rotated(-facing.angle())
	if absf(relative.x) >= absf(relative.y):
		return "walk" if relative.x >= 0.0 else "walk_b"
	return "strafe_r" if relative.y > 0.0 else "strafe_l"


func advance(displacement: Vector2, facing: Vector2, delta: float, paused: bool) -> void:
	if paused:
		return
	mode = classify(displacement, facing)
	if mode != "idle":
		travel_heading = displacement.normalized()
		phase = fposmod(phase + displacement.length() / STRIDE_CYCLE * TAU, TAU)
	blend = move_toward(blend, 0.0 if mode == "idle" else 1.0, delta * 8.0)
	idle_phase = fposmod(idle_phase + delta * 2.2, TAU)


func foot_offset(side: float) -> Vector2:
	return travel_heading * sin(phase) * side * blend * 0.12


func foot_lift(side: float) -> float:
	return maxf(0.0, cos(phase) * side) * blend * 0.065


func bob() -> float:
	return (1.0 - blend) * sin(idle_phase) * 0.007 + absf(sin(phase)) * blend * 0.025
