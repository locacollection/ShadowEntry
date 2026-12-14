extends SceneTree
const Correction=preload("res://game/presentation/world_contact_correction.gd")
const Review=preload("res://game/presentation/blend_contact_review.gd")
const FloorGuard=preload("res://game/presentation/transition_floor_guard.gd")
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
	# Both constrained solvers must retain the same periodic bounds, even
	# when a single large velocity error would shrink a global-scale fit.
	var original:=Review.measure(rows,Vector2(0.005,0))
	for robust in [false,true]:
		var left:=Correction.fit_constrained(rows,"ball_l",Vector2(0.005,0),robust)
		var right:=Correction.fit_constrained(rows,"ball_r",Vector2(0.005,0),robust)
		check(left.size()==rows.size() and right.size()==rows.size(),"Constrained cycle length")
		for seq in [left,right]:
			check(seq[0].is_equal_approx(seq[-1]),"Constrained periodic seam")
			for i in range(seq.size()):
				check(seq[i].length()<=Correction.MAX_OFFSET+0.000001,"Constrained offset limit")
				if i>0:
					check(seq[i].distance_to(seq[i-1])<=Correction.MAX_STEP+0.000001,"Constrained velocity limit")
		var corrected: Array[Dictionary]=[]
		for i in range(rows.size()):
			var row: Dictionary={}
			for name in Review.FEET:
				var delta: Vector2=left[i] if name.ends_with("_l") else right[i]
				var point: Vector3=rows[i][name]
				row[name]=point+Vector3(delta.x,0,delta.y)
			corrected.append(row)
		var measured:=Review.measure(corrected,Vector2(0.005,0))
		check(float(measured["median_world_slip_mps"])<float(original["median_world_slip_mps"]),"Constrained solver reduces measured synthetic slip")
	
	# Low-regularization refinement is optional and obeys the same
	# offset and per-sample speed limits as the default standing fitter.
	for robust in [false,true]:
		var refined:=Correction.fit_constrained(rows,"ball_l",Vector2(0.005,0),robust,Vector3(0.025,0.002,0.0015),360)
		check(refined.size()==rows.size(),"Refinement cycle length")
		check(refined[0].is_equal_approx(refined[-1]),"Refinement seam")
		for i in range(refined.size()):
			check(refined[i].is_finite() and refined[i].length()<=Correction.MAX_OFFSET+0.000001,"Refined offset limit")
			if i>0:
				check(refined[i].distance_to(refined[i-1])<=Correction.MAX_STEP+0.000001,"Refined step limit")
	check(Correction.fit_constrained(rows,"ball_l",Vector2(0.005,0),true,Vector3.ZERO,360).is_empty(),"Reject invalid refinement settings")
	check(Correction.fit_constrained(rows,"ball_l",Vector2(0.005,0),true,Vector3(0.025,0.002,0.0015),481).is_empty(),"Reject unbounded refinement iterations")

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
	# Add a second leg to exercise the actual two-foot transition guard.
	for i in range(4):
		var index:=s.get_bone_count()
		s.add_bone(["thigh_r","calf_r","foot_r","ball_r"][i])
		s.set_bone_parent(index,0 if i==0 else index-1)
		var origin:=origins[i+1]
		if i==0:
			origin.x=0.20
		s.set_bone_rest(index,Transform3D(Basis.IDENTITY,origin))
		s.set_bone_pose_position(index,origin)
		s.set_bone_pose_rotation(index,Quaternion.IDENTITY)
	s.set_bone_pose_position(0,Vector3(0,0.84,0))
	s.force_update_all_bone_transforms()
	var raw:=Correction.capture(s)
	var low_before: float=Review.sample(s,actor)["ball_l"].y
	var guard:=FloorGuard.new()
	var independent:=FloorGuard.new()
	for i in range(20):
		Correction.restore(s,raw)
		check(guard.apply(s,actor,1.0/60.0),"Fresh pose floor guard")
	check(guard.lift_m>0.0 and guard.lift_m<=FloorGuard.MAX_LIFT+0.000001,"Bounded floor correction")
	check(guard.peak_change_m<=FloorGuard.MAX_STEP+0.000001,"Rate-limited floor correction")
	var corrected_feet:=Review.sample(s,actor)
	check(float(corrected_feet["ball_l"].y)>low_before,"Floor correction raises measured toe")
	check(absf(float(corrected_feet["ball_l"].y)-FloorGuard.TARGET_Y)<0.002,"Floor correction reaches target")
	check(independent.lift_m==0.0,"Independent actor guard state")
	for i in range(20):
		Correction.restore(s,raw)
		s.set_bone_pose_position(0,Vector3(0,0.90,0))
		s.force_update_all_bone_transforms()
		check(guard.apply(s,actor,1.0/60.0),"Release floor correction smoothly")
	check(guard.lift_m<0.000001,"No lingering floor lift")
	check(not guard.apply(s,actor,0.0),"Reject invalid sampling delta")
	actor.free()
	print("V2_WORLD_CONTACT_TEST failures=",failures)
	quit(0 if failures==0 else 1)
