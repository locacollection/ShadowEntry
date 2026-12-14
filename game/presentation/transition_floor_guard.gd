extends RefCounted
## Per-actor, candidate-only correction of brief floor penetration in sampled poses.
## Call once after fresh animation/contact sampling, never on a held pose.
const Correction=preload("res://game/presentation/world_contact_correction.gd")
const Review=preload("res://game/presentation/blend_contact_review.gd")
const TARGET_Y: float=-0.015
const MAX_LIFT: float=0.035
const MAX_STEP: float=0.003
var lift_m: float=0.0
var peak_lift_m: float=0.0
var peak_change_m: float=0.0
var applied_frames: int=0
var rejected_frames: int=0
var minimum_raw_toe_m: float=INF

func reset() -> void:
	lift_m=0.0

func apply(s: Skeleton3D,actor: Node3D,dt: float) -> bool:
	if not is_finite(dt) or dt<=0.0:
		return false
	var rows:=Review.sample(s,actor)
	if rows.is_empty():
		rejected_frames+=1
		return false
	var left: Vector3=rows["ball_l"]
	var right: Vector3=rows["ball_r"]
	var low:=minf(left.y,right.y)
	minimum_raw_toe_m=minf(minimum_raw_toe_m,low)
	var wanted:=clampf(TARGET_Y-low,0.0,MAX_LIFT)
	var next:=move_toward(lift_m,wanted,MAX_STEP*minf(dt*60.0,2.0))
	if next>0.000001:
		var saved:=Correction.capture(s)
		if not Correction.lift_pelvis(s,actor,next):
			Correction.restore(s,saved)
			rejected_frames+=1
			return false
		var actual:=Review.sample(s,actor)
		if actual.is_empty():
			Correction.restore(s,saved)
			rejected_frames+=1
			return false
		for name in Review.FEET:
			var expected: Vector3=rows[name]+Vector3(0,next,0)
			var measured: Vector3=actual[name]
			if measured.distance_to(expected)>0.002:
				Correction.restore(s,saved)
				rejected_frames+=1
				return false
		applied_frames+=1
	peak_change_m=maxf(peak_change_m,absf(next-lift_m))
	lift_m=next
	peak_lift_m=maxf(peak_lift_m,lift_m)
	return true
