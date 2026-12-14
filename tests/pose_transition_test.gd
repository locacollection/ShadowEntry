extends SceneTree
const Blend=preload("res://game/presentation/pose_transition.gd")
var failures:=0

func check(ok: bool,message: String) -> void:
	if not ok:
		failures+=1
		push_error(message)

func _initialize() -> void:
	call_deferred("_run")

func _rig() -> Skeleton3D:
	var rig:=Skeleton3D.new()
	rig.add_bone("hip")
	root.add_child(rig)
	return rig

func _run() -> void:
	var ids:=["walk_forward","walk_forward_right","walk_right","walk_back_right","walk_back","walk_back_left","walk_left","walk_forward_left"]
	for i in range(8):
		var a:=float(i)*PI/4.0
		check(Blend.direction_id(Vector2(sin(a),cos(a)),0.0)==ids[i],"Direction sector "+str(i))
	check(Blend.direction_id(Vector2.RIGHT,PI/2.0)=="walk_forward","Facing-relative movement")
	check(Blend.direction_id(Vector2.ZERO,0.0)=="idle","Stationary movement")
	var source:=_rig()
	var target:=_rig()
	var other:=_rig()
	var player:=AnimationPlayer.new()
	root.add_child(player)
	var clip:=Animation.new()
	clip.length=1.0
	var library:=AnimationLibrary.new()
	library.add_animation(&"fixture",clip)
	player.add_animation_library(&"",library)
	player.play(&"fixture")
	player.pause()
	var mapping:=PackedInt32Array([0])
	var state:=Blend.new()
	var independent:=Blend.new()
	check(state.advance("idle",source,target,mapping,player,clip,0.0,0.0),"Initialize idle")
	check(independent.advance("idle",source,other,mapping,player,clip,0.0,0.0),"Independent idle")
	source.set_bone_pose_position(0,Vector3(0,0.2,0))
	source.set_bone_pose_rotation(0,Quaternion(Vector3.UP,1.0))
	check(state.advance("walk",source,target,mapping,player,clip,0.09,0.03),"Half blend")
	check(absf(target.get_bone_pose_position(0).y-0.1)<0.001 and absf(target.get_bone_pose_rotation(0).get_angle()-0.5)<0.001,"Position and quaternion interpolation")
	check(absf(state.phase-0.03)<0.001 and independent.phase==0.0 and other.get_bone_pose_position(0)==Vector3.ZERO,"Independent phase and pose")
	var held:=target.get_bone_pose_position(0)
	source.set_bone_pose_position(0,Vector3.ZERO)
	source.set_bone_pose_rotation(0,Quaternion.IDENTITY)
	check(state.advance("idle",source,target,mapping,player,clip,0.0,0.0) and target.get_bone_pose_position(0).is_equal_approx(held),"Interrupted blend begins at displayed pose")
	check(state.advance("idle",source,target,mapping,player,clip,0.18,0.1) and target.get_bone_pose_position(0).is_equal_approx(Vector3.ZERO),"Complete interrupted blend")
	check(target.get_bone_pose_scale(0).is_equal_approx(Vector3.ONE),"No animated scale")
	check(not state.advance("idle",source,target,PackedInt32Array([2]),player,clip,0.1,0.1),"Reject invalid mapping")
	print("V2_POSE_TRANSITION failures=",failures)
	quit(0 if failures==0 else 1)
