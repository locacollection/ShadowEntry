extends SceneTree
const Correction=preload("res://game/presentation/world_contact_correction.gd")
const Review=preload("res://game/presentation/blend_contact_review.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var rows: Array[Dictionary]=[]
	for i in range(61):
		var row: Dictionary={}
		for side in ["l","r"]:
			var phase:=fposmod(float(i)/60.0+(0.5 if side=="r" else 0.0),1.0)
			var wobble:=0.04*sin(float(i)/60.0*TAU)
			var x: float
			var y: float
			if phase<0.5:
				x=-0.3*phase
				y=-0.05
			else:
				x=-0.15+0.3*(phase-0.5)
				y=-0.05+0.15*sin((phase-0.5)*TAU)
			var point:=Vector3(x+wobble,y,0.0)
			row["foot_"+side]=point
			row["ball_"+side]=point
		rows.append(row)
	var offsets:=Correction.fit(rows,"ball_l",Vector2(0.005,0),0.12,0.015)
	check(offsets.size()==rows.size(),"Periodic fit length")
	check(offsets[0].is_equal_approx(offsets[-1]),"Periodic offset endpoints")
	var peak:=0.0
	var max_step:=0.0
	for i in range(offsets.size()):
		peak=maxf(peak,offsets[i].length())
		if i>0:
			max_step=maxf(max_step,offsets[i].distance_to(offsets[i-1]))
	check(peak>0.001 and peak<=Correction.MAX_OFFSET+0.000001,"Bounded nonzero offset")
	check(max_step<=Correction.MAX_STEP+0.000001,"Bounded offset velocity")
	check(absf(Correction.floor_lift(rows)-0.025)<0.0001,"Ground lift from measured toe height")
	var actor:=Node3D.new()
	root.add_child(actor)
	var s:=Skeleton3D.new()
	actor.add_child(s)
	var names:=["pelvis","thigh_l","calf_l","foot_l","ball_l"]
	var origins: Array[Vector3]=[Vector3(0,0.9,0),Vector3.ZERO,Vector3(0,-0.43,0.12),Vector3(0,-0.43,-0.12),Vector3(0,-0.03,0.10)]
	for i in range(names.size()):
		s.add_bone(names[i])
		if i>0:
			s.set_bone_parent(i,i-1)
		s.set_bone_rest(i,Transform3D(Basis.IDENTITY,origins[i]))
		s.set_bone_pose_position(i,origins[i])
		s.set_bone_pose_rotation(i,Quaternion.IDENTITY)
	s.force_update_all_bone_transforms()
	var initial:=Correction.capture(s)
	var foot:=s.get_bone_global_pose(3)
	var toe:=s.get_bone_global_pose(4)
	var before_upper:=s.get_bone_global_pose(1).origin.distance_to(s.get_bone_global_pose(2).origin)
	var before_lower:=s.get_bone_global_pose(2).origin.distance_to(foot.origin)
	check(Correction.leg(s,actor,"l",Vector2(0.025,0.015)),"Reachable two-segment IK")
	var after:=s.get_bone_global_pose(3)
	check(after.origin.distance_to(foot.origin+Vector3(0.025,0,0.015))<0.002,"Measured foot target")
	check(after.basis.is_equal_approx(foot.basis),"Preserve foot basis")
	check(s.get_bone_global_pose(4).origin.distance_to(toe.origin+Vector3(0.025,0,0.015))<0.002,"Toe follows foot without orientation change")
	check(absf(s.get_bone_global_pose(1).origin.distance_to(s.get_bone_global_pose(2).origin)-before_upper)<0.0001,"Preserve thigh length")
	check(absf(s.get_bone_global_pose(2).origin.distance_to(after.origin)-before_lower)<0.0001,"Preserve shin length")
	Correction.restore(s,initial)
	check(s.get_bone_global_pose(3).origin.is_equal_approx(foot.origin),"Restore original pose")
	check(not Correction.leg(s,actor,"l",Vector2(0.2,0)),"Reject excessive offset")
	check(Correction.lift_pelvis(s,actor,0.025),"Bounded pelvis lift")
	check(s.get_bone_global_pose(4).origin.distance_to(toe.origin+Vector3(0,0.025,0))<0.002,"Ground lift translates complete leg")
	check(not Correction.lift_pelvis(s,actor,0.1),"Reject excessive ground lift")
	actor.free()
	print("V2_WORLD_CONTACT_TEST failures=",failures)
	quit(0 if failures==0 else 1)
