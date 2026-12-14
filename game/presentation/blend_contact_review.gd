extends RefCounted
## Actual displayed skeleton trajectories over a full constant-direction cycle.
## No inferred foot contacts are treated as visual approval.
const FEET=["foot_l","foot_r","ball_l","ball_r"]
const FPS:=60

static func sample(skeleton: Skeleton3D,actor: Node3D) -> Dictionary:
	var result: Dictionary={}
	for name in FEET:
		var index:=skeleton.find_bone(name)
		if index<0:
			return {}
		var p:=actor.to_local(skeleton.to_global(skeleton.get_bone_global_pose(index).origin))
		if not p.is_finite():
			return {}
		result[name]=p
	return result

static func _median(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var ordered:=values.duplicate()
	ordered.sort()
	var n:=ordered.size()
	var mid:=floori(float(n)*0.5)
	return (ordered[mid-1]+ordered[mid])*0.5 if n%2==0 else ordered[mid]

static func measure(rows: Array[Dictionary],body_step: Vector2) -> Dictionary:
	if rows.size()<20 or not body_step.is_finite():
		return {}
	var reasons: Array[String]=[]
	var diagnostics: Dictionary={}
	var errors: Array[float]=[]
	for name in FEET:
		var minimum:=INF
		var maximum:=-INF
		var peak:=0.0
		for i in range(rows.size()):
			var p: Vector3=rows[i][name]
			minimum=minf(minimum,p.y)
			maximum=maxf(maximum,p.y)
			if i>0:
				var previous: Vector3=rows[i-1][name]
				peak=maxf(peak,p.distance_to(previous))
		var a: Vector3=rows[0][name]
		var b: Vector3=rows[-1][name]
		var seam:=a.distance_to(b)
		var slip: Array[float]=[]
		if name.begins_with("ball"):
			for i in range(1,rows.size()):
				a=rows[i-1][name]
				b=rows[i][name]
				if maxf(a.y,b.y)<=minimum+0.035 and absf(b.y-a.y)*FPS<=0.35:
					slip.append((Vector2(b.x-a.x,b.z-a.z)+body_step).length()*FPS)
			if slip.size()<3:
				reasons.append(name+":insufficient_contact")
			errors.append_array(slip)
			if minimum< -0.04:
				reasons.append(name+":ground_penetration")
			if minimum>0.06:
				reasons.append(name+":floating")
			if maximum-minimum>0.35:
				reasons.append(name+":excessive_lift")
			if seam>0.12:
				reasons.append(name+":loop_discontinuity")
		if peak>0.18:
			reasons.append(name+":abrupt_pose_step")
		diagnostics[name]={"minimum_y_m":minimum,"lift_m":maximum-minimum,"peak_step_m":peak,"seam_m":seam,"contact_samples":slip.size(),"median_world_slip_mps":_median(slip)}
	var residual:=_median(errors)
	if errors.is_empty() or residual>maxf(0.15,body_step.length()*FPS*0.35):
		reasons.append("world_contact_slip")
	return {"status":"calibration_candidate" if reasons.is_empty() else "blocked","reasons":reasons,"feet":diagnostics,"median_world_slip_mps":residual,"body_speed_mps":body_step.length()*FPS,"contact_samples":errors.size(),"approval":false}
