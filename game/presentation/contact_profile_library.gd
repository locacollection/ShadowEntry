extends RefCounted
## Candidate-only direction interpolation. No fitting or asset loading per tick.
const Correction=preload("res://game/presentation/world_contact_correction.gd")
const LABELS=["forward","forward_positive_x","positive_x","back_positive_x","back","back_negative_x","negative_x","forward_negative_x"]
const AXES=[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(1,-1),Vector2(0,-1),Vector2(-1,-1),Vector2(-1,0),Vector2(-1,1)]
var profiles: Array[Dictionary]=[]

func load_report(report: Dictionary,identities: Dictionary) -> bool:
	profiles.clear()
	if int(report.get("schema",0))!=1 or report.get("approval")!=false or report.get("source_clips")!=identities:
		return false
	var rows: Variant=report.get("profiles")
	if not rows is Array or rows.size()!=8:
		return false
	var ordered: Array[Dictionary]=[]
	for i in range(8):
		var matches: Array=rows.filter(func(row): return row is Dictionary and row.get("direction")==LABELS[i])
		if matches.size()!=1:
			return false
		var p: Dictionary=matches[0]
		if not Correction.profile_valid(p):
			return false
		var axis: Variant=p.get("direction_xz")
		if not axis is Array or axis.size()!=2 or not Vector2(float(axis[0]),float(axis[1])).is_equal_approx(AXES[i].normalized()):
			return false
		var replay: Variant=p.get("replay")
		if not replay is Array or replay.size()!=2 or int(replay[0].get("actor",-1))!=0 or int(replay[1].get("actor",-1))!=1:
			return false
		for row in replay:
			if row.get("status")!="calibration_candidate":
				return false
		ordered.append(p.duplicate(true))
	profiles=ordered
	return true

func sector(local: Vector2) -> Dictionary:
	if profiles.size()!=8 or not local.is_finite() or local.length_squared()<0.00000001:
		return {}
	var angle:=fposmod(atan2(local.x,local.y),TAU)/(PI/4.0)
	var first:=posmod(floori(angle),8)
	var blend:=angle-floorf(angle)
	if blend<0.00001:
		blend=0.0
	elif blend>0.99999:
		first=(first+1)%8
		blend=0.0
	return {"first":first,"second":(first+1)%8,"blend":blend}

func sample(local: Vector2,phase: float) -> Dictionary:
	if not is_finite(phase):
		return {}
	var selection:=sector(local)
	if selection.is_empty():
		return {}
	var a: Dictionary=profiles[selection["first"]]
	var b: Dictionary=profiles[selection["second"]]
	var t:=float(selection["blend"])
	return {"left":Correction.profile_offset(a,"left",phase).lerp(Correction.profile_offset(b,"left",phase),t),"right":Correction.profile_offset(a,"right",phase).lerp(Correction.profile_offset(b,"right",phase),t),"lift":lerpf(float(a["lift_m"]),float(b["lift_m"]),t),"stride":lerpf(float(a["stride_scale"]),float(b["stride_scale"]),t),"blend":t,"first":selection["first"]}

## Each operator retains independent correction state. Bound changes across
## sudden direction changes; failed IK restores the complete original pose.
class Runtime:
	var left:=Vector2.ZERO
	var right:=Vector2.ZERO
	var lift:=0.0
	var applied_frames:=0
	var rejected_frames:=0

	func reset() -> void:
		left=Vector2.ZERO
		right=Vector2.ZERO
		lift=0.0

	func apply(skeleton: Skeleton3D,actor: Node3D,target: Dictionary,dt: float,envelope: float) -> bool:
		if target.is_empty() or not is_finite(dt) or dt<=0.0 or not is_finite(envelope):
			return false
		var weight:=clampf(envelope,0.0,1.0)
		var bound:=Correction.MAX_STEP*minf(dt*60.0,2.0)
		var desired_l: Vector2=target["left"]*weight
		var desired_r: Vector2=target["right"]*weight
		var next_l:=left.move_toward(desired_l,bound)
		var next_r:=right.move_toward(desired_r,bound)
		var next_lift:=move_toward(lift,float(target["lift"])*weight,0.003*minf(dt*60.0,2.0))
		if next_l.length_squared()+next_r.length_squared()<0.000000000001 and next_lift<0.000001:
			reset()
			return true
		var saved:=Correction.capture(skeleton)
		for factor in [1.0,0.5,0.25]:
			Correction.restore(skeleton,saved)
			if Correction.lift_pelvis(skeleton,actor,next_lift*factor) and Correction.leg(skeleton,actor,"l",next_l*factor) and Correction.leg(skeleton,actor,"r",next_r*factor):
				left=next_l*factor
				right=next_r*factor
				lift=next_lift*factor
				applied_frames+=1
				return true
		Correction.restore(skeleton,saved)
		reset()
		rejected_frames+=1
		return false
