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
	var axes={"forward":Vector2.DOWN,"back":Vector2.UP,"left":Vector2.RIGHT,"right":Vector2.LEFT}
	var speeds={"forward":0.7,"back":0.5,"left":0.45,"right":0.42}
	for x in [-1.0,1.0]:
		for z in [-1.0,1.0]:
			var direction:=Vector2(x,z).normalized()
			var mix:=Blend.directional_mix(direction,0.0,axes,speeds)
			check(mix["weights"].size()==2,"Adjacent cardinal pair")
			var velocity:=Vector2.ZERO
			for key in mix["weights"]:
				velocity+=axes[key]*float(speeds[key])*float(mix["weights"][key])
			check(velocity.is_equal_approx(direction*float(mix["speed"])),"Velocity aligned blend")
	check(Blend.directional_mix(Vector2.RIGHT,PI/2.0,axes,speeds)["weights"].has("forward"),"Facing-relative blend")
	var source_b:=_rig()
	var player_b:=AnimationPlayer.new()
	root.add_child(player_b)
	var library_b:=AnimationLibrary.new()
	var clip_b:=Animation.new()
	clip_b.length=2.0
	library_b.add_animation(&"fixture",clip_b)
	player_b.add_animation_library(&"",library_b)
	player_b.play(&"fixture")
	player_b.pause()
	source.set_bone_pose_position(0,Vector3(0,0.2,0))
	source_b.set_bone_pose_position(0,Vector3(0,0.6,0))
	source_b.set_bone_pose_rotation(0,Quaternion(Vector3.UP,1.0))
	var first_state: Dictionary={"source":source,"mapping":mapping,"player":player,"clip":clip,"weight":0.5,"speed":0.6,"offset":0.0}
	var second_state: Dictionary={"source":source_b,"mapping":mapping,"player":player_b,"clip":clip_b,"weight":0.5,"speed":0.4,"offset":0.25}
	var pair: Array[Dictionary]=[first_state,second_state]
	check(state.advance_directional(pair,target,0.18,0.07),"Two-source pose blend")
	check(absf(target.get_bone_pose_position(0).y-0.4)<0.001,"Weighted skeleton position")
	check(absf(target.get_bone_pose_rotation(0).get_angle()-0.5)<0.001,"Weighted quaternion")
	check(absf(state.phase-0.1)<0.001,"Distance normalized shared phase")
	var transitions:=state.transition_count
	first_state["weight"]=1.0
	var single: Array[Dictionary]=[first_state]
	check(state.advance_directional(single,target,0.1,0.06),"Continue into cardinal")
	check(absf(state.phase-0.2)<0.001 and state.transition_count==transitions,"Axis crossing retains phase")
	check(absf(player_b.current_animation_position-0.7)<0.001,"Measured offset used for sampling")
	# A hard corner must preserve the gait clock and the displayed pose.
	check(state.prepare_direction(target,Vector2.DOWN),"Initialize displayed direction")
	var before_corner:=target.get_bone_pose_position(0)
	var before_phase:=state.phase
	check(state.prepare_direction(target,Vector2.UP),"Prepare reversal")
	check(state.phase==before_phase and state.elapsed==0.0 and state.direction_transition_count==1,"Reversal preserves gait phase and starts blend")
	second_state["weight"]=1.0
	var reverse: Array[Dictionary]=[second_state]
	check(state.advance_directional(reverse,target,0.0,0.0),"Sample reversal at transition start")
	check(target.get_bone_pose_position(0).is_equal_approx(before_corner),"No immediate pose jump")
	check(state.advance_directional(reverse,target,0.09,0.04),"Advance reversal")
	check(absf(target.get_bone_pose_position(0).y-0.4)<0.001 and absf(state.phase-before_phase-0.05)<0.001,"Smooth reversal with continuous phase")
	check(state.prepare_direction(target,Vector2(0.1,-1)) and state.direction_transition_count==1,"Small heading change does not restart transition")
	check(state.advance_directional(reverse,target,0.09,0.04),"Complete reversal")
	check(absf(target.get_bone_pose_position(0).y-0.6)<0.001,"Reversal reaches destination pose")
	check(not state.prepare_direction(target,Vector2.ZERO),"Reject zero direction")
	print("V2_POSE_TRANSITION failures=",failures)
	quit(0 if failures==0 else 1)
