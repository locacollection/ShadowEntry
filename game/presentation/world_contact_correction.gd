extends RefCounted
## Review-only periodic per-foot correction fitted against requested world travel.
## No runtime foot locks or production approval.
const FPS:=60.0
const MAX_OFFSET:=0.065
const MAX_STEP:=0.009
const MAX_LIFT:=0.04

static func fit(rows: Array[Dictionary],name: String,body_step: Vector2,smooth: float,regularize: float) -> PackedVector2Array:
	var n:=rows.size()-1
	var output:=PackedVector2Array()
	if n<20 or not body_step.is_finite() or smooth<=0.0 or regularize<=0.0:
		return output
	var minimum:=INF
	for row in rows:
		var p: Vector3=row[name]
		minimum=minf(minimum,p.y)
	var weights:=PackedFloat32Array()
	var targets:=PackedVector2Array()
	weights.resize(n)
	targets.resize(n)
	output.resize(n)
	for i in range(n):
		var a: Vector3=rows[i][name]
		var b: Vector3=rows[i+1][name]
		var contact:=maxf(a.y,b.y)<=minimum+0.035 and absf(b.y-a.y)*FPS<=0.35
		weights[i]=smooth+(1.0 if contact else 0.0)
		targets[i]=-(Vector2(b.x-a.x,b.z-a.z)+body_step) if contact else Vector2.ZERO
	# Cyclic least-squares: penalize excessive translation and changes in
	# swing intervals; endpoint correction remains identical to the start.
	for iteration in range(240):
		for i in range(n):
			var previous:=posmod(i-1,n)
			var next:=posmod(i+1,n)
			output[i]=(weights[previous]*output[previous]+weights[i]*output[next]+targets[previous]-targets[i])/(weights[previous]+weights[i]+regularize)
	var average:=Vector2.ZERO
	for p in output:
		average+=p
	average/=float(n)
	var peak:=0.0
	var step:=0.0
	for i in range(n):
		output[i]-=average
		peak=maxf(peak,output[i].length())
	for i in range(n):
		step=maxf(step,output[i].distance_to(output[(i+1)%n]))
	var factor:=minf(1.0,minf(MAX_OFFSET/maxf(peak,0.000001),MAX_STEP/maxf(step,0.000001)))
	for i in range(n):
		output[i]*=factor
	output.append(output[0])
	return output

## Local projection prevents a single noisy seam sample from shrinking the
## correction across an entire cycle. All original displacement limits apply.
static func _project_offsets(values: PackedVector2Array) -> PackedVector2Array:
	var n:=values.size()
	for sweep in range(8):
		for i in range(n):
			values[i]=values[i].limit_length(MAX_OFFSET)
		for j in range(n):
			var i:=j if sweep%2==0 else n-1-j
			var next: int=(i+1)%n
			var delta:=values[next]-values[i]
			var length:=delta.length()
			if length>MAX_STEP:
				var correction:=delta*(0.5*(length-MAX_STEP)/length)
				values[i]+=correction
				values[next]-=correction
	return values

static func fit_constrained(rows: Array[Dictionary],name: String,body_step: Vector2,robust: bool,settings: Vector3=Vector3(0.10,0.012,0.003),iterations: int=180) -> PackedVector2Array:
	var n:=rows.size()-1
	var output:=PackedVector2Array()
	if n<20 or not body_step.is_finite() or not settings.is_finite() or settings.x<=0.0 or settings.y<=0.0 or settings.z<=0.0 or iterations<1 or iterations>480:
		return output
	var minimum:=INF
	for row in rows:
		var p: Vector3=row[name]
		minimum=minf(minimum,p.y)
	var contacts:=PackedByteArray()
	var desired:=PackedVector2Array()
	contacts.resize(n)
	desired.resize(n)
	output.resize(n)
	for i in range(n):
		var a: Vector3=rows[i][name]
		var b: Vector3=rows[i+1][name]
		contacts[i]=1 if maxf(a.y,b.y)<=minimum+0.035 and absf(b.y-a.y)*FPS<=0.35 else 0
		desired[i]=-(Vector2(b.x-a.x,b.z-a.z)+body_step)
	# Projected gradient on cyclic translation differences. Robust loss
	# caps the influence of isolated discontinuities but does not alter the
	# contact samples or the actual measurement used to accept a candidate.
	for iteration in range(iterations):
		var gradient:=PackedVector2Array()
		gradient.resize(n)
		for i in range(n):
			var next: int=(i+1)%n
			var delta:=output[next]-output[i]
			var g:=delta*settings.x
			if contacts[i]==1:
				var residual:=delta-desired[i]
				if robust:
					residual=residual.limit_length(settings.z)
				g+=residual
			gradient[i]-=g
			gradient[next]+=g
		for i in range(n):
			output[i]-=(gradient[i]+output[i]*settings.y)*0.20
		output=_project_offsets(output)
	# Remove global translation bias. Final common rescale is a strict
	# numerical guarantee after local projection, not the main constraint.
	var average:=Vector2.ZERO
	for p in output:
		average+=p
	average/=float(n)
	var peak:=0.0
	var max_step:=0.0
	for i in range(n):
		output[i]-=average
		peak=maxf(peak,output[i].length())
	for i in range(n):
		max_step=maxf(max_step,output[i].distance_to(output[(i+1)%n]))
	var factor:=minf(1.0,minf(MAX_OFFSET/maxf(peak,0.000001),MAX_STEP/maxf(max_step,0.000001)))
	for i in range(n):
		output[i]*=factor
	output.append(output[0])
	return output

static func floor_lift(rows: Array[Dictionary]) -> float:
	var minimum:=INF
	for row in rows:
		for name in ["ball_l","ball_r"]:
			var p: Vector3=row[name]
			minimum=minf(minimum,p.y)
	return clampf(-0.025-minimum,0.0,MAX_LIFT)

static func capture(s: Skeleton3D) -> Dictionary:
	var positions:=PackedVector3Array()
	var rotations: Array[Quaternion]=[]
	for i in range(s.get_bone_count()):
		positions.append(s.get_bone_pose_position(i))
		rotations.append(s.get_bone_pose_rotation(i))
	return {"positions":positions,"rotations":rotations}

static func restore(s: Skeleton3D,pose: Dictionary) -> void:
	for i in range(s.get_bone_count()):
		s.set_bone_pose_position(i,pose["positions"][i])
		s.set_bone_pose_rotation(i,pose["rotations"][i])
	s.force_update_all_bone_transforms()

static func _actor_vector(s: Skeleton3D,actor: Node3D,offset: Vector3) -> Vector3:
	return s.global_transform.basis.inverse()*actor.global_transform.basis*offset

static func _world_rotation(s: Skeleton3D,index: int) -> Quaternion:
	return s.get_bone_global_pose(index).basis.orthonormalized().get_rotation_quaternion().normalized()

static func _set_rotation(s: Skeleton3D,index: int,q: Quaternion) -> void:
	var parent:=s.get_bone_parent(index)
	var parent_rotation:=_world_rotation(s,parent) if parent>=0 else Quaternion.IDENTITY
	s.set_bone_pose_rotation(index,(parent_rotation.inverse()*q).normalized())
	s.force_update_all_bone_transforms()

static func _angular_distance(a: Quaternion,b: Quaternion) -> float:
	return 2.0*acos(clampf(absf(a.normalized().dot(b.normalized())),0.0,1.0))

static func lift_pelvis(s: Skeleton3D,actor: Node3D,lift: float) -> bool:
	if not is_finite(lift) or lift<0.0 or lift>MAX_LIFT+0.000001:
		return false
	if lift==0.0:
		return true
	var hip:=s.find_bone("pelvis")
	if hip<0:
		return false
	var delta:=_actor_vector(s,actor,Vector3(0,lift,0))
	var parent:=s.get_bone_parent(hip)
	if parent>=0:
		delta=s.get_bone_global_pose(parent).basis.inverse()*delta
	s.set_bone_pose_position(hip,s.get_bone_pose_position(hip)+delta)
	s.force_update_all_bone_transforms()
	return true

## Solve in skeleton space. Preserve foot orientation and both bone lengths.
## If unreachable, the caller restores the original complete pose.
static func leg(s: Skeleton3D,actor: Node3D,side: String,offset: Vector2) -> bool:
	if not offset.is_finite() or offset.length()>MAX_OFFSET+0.000001:
		return false
	if offset.length_squared()<0.000000000001:
		return true
	var thigh:=s.find_bone("thigh_"+side)
	var calf:=s.find_bone("calf_"+side)
	var foot:=s.find_bone("foot_"+side)
	if mini(thigh,mini(calf,foot))<0 or s.get_bone_parent(calf)!=thigh or s.get_bone_parent(foot)!=calf:
		return false
	var a:=s.get_bone_global_pose(thigh).origin
	var b:=s.get_bone_global_pose(calf).origin
	var c:=s.get_bone_global_pose(foot).origin
	var goal:=c+_actor_vector(s,actor,Vector3(offset.x,0,offset.y))
	var upper:=a.distance_to(b)
	var lower:=b.distance_to(c)
	var d:=a.distance_to(goal)
	if d<=absf(upper-lower)+0.001 or d>=upper+lower-0.001:
		return false
	var axis:=(goal-a).normalized()
	var bend:=b-a-axis*(b-a).dot(axis)
	if bend.length()<0.005:
		return false
	var along:=(upper*upper+d*d-lower*lower)/(2.0*d)
	var height:=sqrt(maxf(0.0,upper*upper-along*along))
	var knee:=a+axis*along+bend.normalized()*height
	var thigh_before:=_world_rotation(s,thigh)
	var calf_before:=_world_rotation(s,calf)
	var foot_before:=_world_rotation(s,foot)
	var q: Quaternion=Quaternion((b-a).normalized(),(knee-a).normalized())*thigh_before
	if _angular_distance(q,thigh_before)>deg_to_rad(25.0):
		return false
	_set_rotation(s,thigh,q)
	b=s.get_bone_global_pose(calf).origin
	c=s.get_bone_global_pose(foot).origin
	q=Quaternion((c-b).normalized(),(goal-b).normalized())*_world_rotation(s,calf)
	if _angular_distance(q,calf_before)>deg_to_rad(30.0):
		return false
	_set_rotation(s,calf,q)
	_set_rotation(s,foot,foot_before)
	var actual:=s.get_bone_global_pose(foot).origin
	var error:=actor.global_transform.basis.inverse()*s.global_transform.basis*(actual-goal)
	return error.length()<0.002


const Review=preload("res://game/presentation/blend_contact_review.gd")

## Evaluate every attempted pose on the actual target skeleton. A trial may
## fail because of reach, orientation, or a newly introduced quality reason.
static func evaluate(s: Skeleton3D,actor: Node3D,rows: Array[Dictionary],poses: Array[Dictionary],body_step: Vector2,baseline: Dictionary,refine: bool=false) -> Dictionary:
	var best: Dictionary=baseline.duplicate(true)
	var metadata: Dictionary={"applied":false,"trials":0,"rejected_ik":0,"rejected_quality":0,"lift_m":0.0,"max_offset_m":0.0,"max_pose_error_m":0.0,"stride_scale":1.0,"method":"unchanged","constrained_trials":0}
	if rows.size()!=poses.size() or baseline.is_empty():
		return {}
	var profile: Dictionary={"left":[],"right":[],"lift_m":0.0,"stride_scale":1.0,"samples":rows.size(),"approval":false}
	for i in range(rows.size()):
		profile["left"].append([0.0,0.0])
		profile["right"].append([0.0,0.0])
	if baseline["status"]=="calibration_candidate":
		return {"result":best,"correction":metadata,"profile":profile}
	var lift:=floor_lift(rows)
	var zero:=PackedVector2Array()
	zero.resize(rows.size())
	var trials: Array[Dictionary]=[]
	if lift>0.000001:
		trials.append({"left":zero,"right":zero,"factor":0.0,"lift":lift})
	for settings in [Vector2(0.12,0.015),Vector2(0.45,0.045),Vector2(1.0,0.12)]:
		var left:=fit(rows,"ball_l",body_step,settings.x,settings.y)
		var right:=fit(rows,"ball_r",body_step,settings.x,settings.y)
		if left.size()!=rows.size() or right.size()!=rows.size():
			return {}
		for factor in [1.0,0.65,0.35]:
			trials.append({"left":left,"right":right,"factor":factor,"lift":lift})
	# Rank additional trials using predicted translations only to save IK work.
	# Actual pose and original classifier remain the acceptance authority.
	var advanced: Array[Dictionary]=[]
	for scale in [1.0,0.925,0.85,1.075,1.15]:
		var trial_step: Vector2=body_step*float(scale)
		for robust in [false,true]:
			var left:=fit_constrained(rows,"ball_l",trial_step,robust)
			var right:=fit_constrained(rows,"ball_r",trial_step,robust)
			if left.size()!=rows.size() or right.size()!=rows.size():
				return {}
			var predicted: Array[Dictionary]=[]
			for i in range(rows.size()):
				var sample: Dictionary={}
				for name in Review.FEET:
					var offset: Vector2=left[i] if name.ends_with("_l") else right[i]
					var point: Vector3=rows[i][name]
					sample[name]=point+Vector3(offset.x,lift,offset.y)
				predicted.append(sample)
			var score:=Review.measure(predicted,trial_step)
			if score.is_empty():
				return {}
			advanced.append({"left":left,"right":right,"factor":1.0,"lift":lift,"stride_scale":scale,"method":"robust_projected" if robust else "projected","rank":float(score["median_world_slip_mps"])+0.05*float(score["reasons"].size())+0.02*absf(float(scale)-1.0)})
	# Additional review-only hypotheses for the last blocked crouch
	# diagonal. Standing callers retain exactly the original search.
	if refine:
		for scale in [0.85,0.875,0.90,0.925,0.95,1.0]:
			var trial_step: Vector2=body_step*float(scale)
			for settings in [Vector3(0.025,0.002,0.0015),Vector3(0.04,0.004,0.003),Vector3(0.06,0.002,0.006),Vector3(0.025,0.006,0.004)]:
				for robust in [false,true]:
					var left:=fit_constrained(rows,"ball_l",trial_step,robust,settings,360)
					var right:=fit_constrained(rows,"ball_r",trial_step,robust,settings,360)
					if left.size()!=rows.size() or right.size()!=rows.size():
						return {}
					var predicted: Array[Dictionary]=[]
					for i in range(rows.size()):
						var sample: Dictionary={}
						for name in Review.FEET:
							var offset: Vector2=left[i] if name.ends_with("_l") else right[i]
							var point: Vector3=rows[i][name]
							sample[name]=point+Vector3(offset.x,lift,offset.y)
						predicted.append(sample)
					var measured:=Review.measure(predicted,trial_step)
					if measured.is_empty():
						return {}
					advanced.append({"left":left,"right":right,"factor":1.0,"lift":lift,"stride_scale":scale,"method":"crouch_diagonal_refined","rank":float(measured["median_world_slip_mps"])+0.05*float(measured["reasons"].size())+0.02*absf(float(scale)-1.0),"fit_settings":[settings.x,settings.y,settings.z],"robust":robust})
	advanced.sort_custom(func(a,b): return float(a["rank"])<float(b["rank"]))
	trials.append_array(advanced)
	for trial in trials:
		var is_advanced: bool=trial.has("stride_scale")
		if is_advanced and best["status"]=="calibration_candidate":
			break
		metadata["trials"]+=1
		if is_advanced:
			metadata["constrained_trials"]+=1
		var stride_scale:=float(trial.get("stride_scale",1.0))
		var trial_step:=body_step*stride_scale
		var measured: Array[Dictionary]=[]
		var valid:=true
		var max_offset:=0.0
		var max_error:=0.0
		var trial_lift:=float(trial["lift"])
		var factor:=float(trial["factor"])
		for i in range(rows.size()):
			restore(s,poses[i])
			var l: Vector2=trial["left"][i]*factor
			var r: Vector2=trial["right"][i]*factor
			max_offset=maxf(max_offset,maxf(l.length(),r.length()))
			if not lift_pelvis(s,actor,trial_lift) or not leg(s,actor,"l",l) or not leg(s,actor,"r",r):
				valid=false
				break
			var actual:=Review.sample(s,actor)
			if actual.is_empty():
				valid=false
				break
			for name in Review.FEET:
				var delta:=l if name.ends_with("_l") else r
				var expected: Vector3=rows[i][name]+Vector3(delta.x,trial_lift,delta.y)
				var error: float=actual[name].distance_to(expected)
				max_error=maxf(max_error,error)
				if error>0.003:
					valid=false
					break
			if not valid:
				break
			measured.append(actual)
		if not valid:
			metadata["rejected_ik"]+=1
			continue
		var result:=Review.measure(measured,trial_step)
		if result.is_empty():
			return {}
		var new_reason:=false
		for reason in result["reasons"]:
			if reason not in baseline["reasons"]:
				new_reason=true
		var improved: bool=result["reasons"].size()<best["reasons"].size() or (result["reasons"].size()==best["reasons"].size() and float(result["median_world_slip_mps"])<float(best["median_world_slip_mps"])-0.00001)
		# A higher calibrated speed cannot "pass" merely because its
		# allowed relative error is higher. Keep the original absolute gate.
		var original_gate:=maxf(0.15,body_step.length()*FPS*0.35)
		var speed_only_pass: bool=result["status"]=="calibration_candidate" and float(result["median_world_slip_mps"])>original_gate
		if new_reason or not improved or (is_advanced and speed_only_pass):
			metadata["rejected_quality"]+=1
			continue
		best=result
		metadata["applied"]=true
		metadata["lift_m"]=trial_lift
		metadata["max_offset_m"]=max_offset
		metadata["max_pose_error_m"]=max_error
		metadata["stride_scale"]=stride_scale
		metadata["method"]=trial.get("method","periodic_least_squares")
		metadata["fit_settings"]=trial.get("fit_settings",[])
		metadata["robust"]=trial.get("robust",false)
		profile["left"]=[]
		profile["right"]=[]
		for i in range(rows.size()):
			var l: Vector2=trial["left"][i]*factor
			var r: Vector2=trial["right"][i]*factor
			profile["left"].append([l.x,l.y])
			profile["right"].append([r.x,r.y])
		profile["lift_m"]=trial_lift
		profile["stride_scale"]=stride_scale
	restore(s,poses[-1])
	return {"result":best,"correction":metadata,"profile":profile}


## Sample a persisted candidate correction without rerunning optimization.
static func profile_valid(profile: Dictionary) -> bool:
	var count:=int(profile.get("samples",0))
	var lift:=float(profile.get("lift_m",-1.0))
	var stride:=float(profile.get("stride_scale",0.0))
	if profile.get("approval")!=false or count<20 or count>241 or not is_finite(lift) or lift<0 or lift>MAX_LIFT or not is_finite(stride) or stride<0.85-0.000001 or stride>1.15+0.000001:
		return false
	for key in ["left","right"]:
		var seq: Variant=profile.get(key)
		if not seq is Array or seq.size()!=count:
			return false
		var previous:=Vector2.ZERO
		for i in range(count):
			var pair: Variant=seq[i]
			if not pair is Array or pair.size()!=2 or not (pair[0] is float or pair[0] is int) or not (pair[1] is float or pair[1] is int):
				return false
			var p:=Vector2(float(pair[0]),float(pair[1]))
			if not p.is_finite() or p.length()>MAX_OFFSET+0.000001 or (i>0 and p.distance_to(previous)>MAX_STEP+0.000001):
				return false
			previous=p
		if previous.distance_to(Vector2(float(seq[0][0]),float(seq[0][1])))>0.000001:
			return false
	return true

static func profile_offset(profile: Dictionary,key: String,phase: float) -> Vector2:
	var seq: Array=profile[key]
	var index:=fposmod(phase,1.0)*float(seq.size()-1)
	var i:=mini(floori(index),seq.size()-2)
	var a:=Vector2(float(seq[i][0]),float(seq[i][1]))
	var b:=Vector2(float(seq[i+1][0]),float(seq[i+1][1]))
	return a.lerp(b,index-float(i))
