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
