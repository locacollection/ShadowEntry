extends RefCounted
## Per-actor transition state, independent of imported AnimationPlayer ownership.
## Source clips are sampled on a verified matching rig; only position/rotation
## are copied. Scale and rest transforms are never altered.
const DURATION:=0.18
var clip_id:=""
var phase:=0.0
var elapsed:=DURATION
var transition_count:=0
var direction_transition_count:=0
var _previous_direction:=Vector2.ZERO
const DIRECTION_JUMP:=PI/6.0
var _from_position:=PackedVector3Array()
var _from_rotation: Array[Quaternion]=[]

func _capture(target: Skeleton3D) -> void:
	_from_position.resize(target.get_bone_count())
	_from_rotation.resize(target.get_bone_count())
	for i in range(target.get_bone_count()):
		_from_position[i]=target.get_bone_pose_position(i)
		_from_rotation[i]=target.get_bone_pose_rotation(i)

## An interrupted transition begins at the currently displayed pose.
## Playback time and blend time are separate; movement cadence can follow distance.
func advance(id: String,source: Skeleton3D,target: Skeleton3D,indices: PackedInt32Array,player: AnimationPlayer,clip: Animation,dt: float,phase_dt: float) -> bool:
	if not is_finite(dt) or not is_finite(phase_dt) or dt<0 or phase_dt<0 or clip.length<=0 or indices.size()!=target.get_bone_count():
		return false
	for j in indices:
		if j<0 or j>=source.get_bone_count():
			return false
	if clip_id!=id:
		_previous_direction=Vector2.ZERO
		_capture(target)
		elapsed=DURATION if clip_id.is_empty() else 0.0
		if not clip_id.is_empty():
			transition_count+=1
		clip_id=id
		phase=0.0
	phase=fposmod(phase+phase_dt,clip.length)
	elapsed=minf(DURATION,elapsed+dt)
	player.seek(phase,true)
	source.force_update_all_bone_transforms()
	var weight:=smoothstep(0.0,1.0,elapsed/DURATION)
	for i in range(indices.size()):
		var j:=indices[i]
		var p:=source.get_bone_pose_position(j)
		var q:=source.get_bone_pose_rotation(j).normalized()
		target.set_bone_pose_position(i,_from_position[i].lerp(p,weight))
		target.set_bone_pose_rotation(i,_from_rotation[i].slerp(q,weight).normalized())
	target.force_update_all_bone_transforms()
	return true

## Sector IDs are requirements for dedicated directional clips, not fallbacks.
## Positive local x = right; positive local z = forward.
static func direction_id(displacement: Vector2,facing: float) -> String:
	if not displacement.is_finite() or not is_finite(facing) or displacement.length_squared()<0.00000001:
		return "idle"
	var relative:=angle_difference(facing,atan2(displacement.x,displacement.y))
	var sector:=posmod(roundi(relative/(PI/4.0)),8)
	return ["walk_forward","walk_forward_right","walk_right","walk_back_right","walk_back","walk_back_left","walk_left","walk_forward_left"][sector]


## Blend adjacent native cardinal axes. Weights are nonnegative and sum to one.
## The calibrated axes are the actual rig axes, not an assumed handedness.
static func directional_mix(displacement: Vector2,facing: float,axes: Dictionary,speeds: Dictionary) -> Dictionary:
	if not displacement.is_finite() or not is_finite(facing) or displacement.length_squared()<0.00000001:
		return {}
	var local:=displacement.normalized().rotated(facing)
	var weights: Dictionary={}
	var total:=0.0
	for id in axes:
		var axis: Vector2=axes[id]
		var speed:=float(speeds.get(id,0.0))
		if not axis.is_finite() or absf(axis.length()-1.0)>0.001 or not is_finite(speed) or speed<=0.0:
			return {}
		var contribution:=maxf(0.0,local.dot(axis))
		if contribution>0.00001:
			weights[id]=contribution/speed
			total+=float(weights[id])
	if weights.is_empty() or weights.size()>2 or total<=0.0:
		return {}
	for id in weights:
		weights[id]=float(weights[id])/total
	return {"weights":weights,"speed":1.0/total}

## Preserve gait phase while crossfading an abrupt change in requested
## direction from the currently displayed pose, including prior corrections.
## A normal continuous turn does not restart the crossfade every frame.
func prepare_direction(target: Skeleton3D,local: Vector2) -> bool:
	if not local.is_finite() or local.length_squared()<0.00000001:
		return false
	var direction:=local.normalized()
	if clip_id=="directional" and _previous_direction.length_squared()>0.5 and absf(_previous_direction.angle_to(direction))>=DIRECTION_JUMP:
		_capture(target)
		elapsed=0.0
		direction_transition_count+=1
	_previous_direction=direction
	return true

## One phase clock is shared by all moving clips, so crossing an axis or
## changing the blend weights does not restart a foot cycle.
func advance_directional(states: Array[Dictionary],target: Skeleton3D,dt: float,distance: float) -> bool:
	if states.is_empty() or states.size()>2 or not is_finite(dt) or not is_finite(distance) or dt<0 or distance<0:
		return false
	var sum_weights:=0.0
	var stride:=0.0
	for state in states:
		var source: Skeleton3D=state["source"]
		var indices: PackedInt32Array=state["mapping"]
		var clip: Animation=state["clip"]
		var weight:=float(state["weight"])
		var speed:=float(state["speed"])
		var offset:=float(state["offset"])
		if indices.size()!=target.get_bone_count() or clip.length<=0 or not is_finite(weight) or weight<0 or not is_finite(speed) or speed<=0 or not is_finite(offset) or offset<0 or offset>=1:
			return false
		for j in indices:
			if j<0 or j>=source.get_bone_count():
				return false
		stride+=weight*speed*clip.length
		sum_weights+=weight
	if absf(sum_weights-1.0)>0.001 or stride<=0.0:
		return false
	if clip_id!="directional":
		_capture(target)
		elapsed=DURATION if clip_id.is_empty() else 0.0
		if not clip_id.is_empty():
			transition_count+=1
		clip_id="directional"
		phase=0.0
	phase=fposmod(phase+distance/stride,1.0)
	elapsed=minf(DURATION,elapsed+dt)
	var transition:=smoothstep(0.0,1.0,elapsed/DURATION)
	for state in states:
		var player: AnimationPlayer=state["player"]
		var clip: Animation=state["clip"]
		var source: Skeleton3D=state["source"]
		player.seek(fposmod(phase+float(state["offset"]),1.0)*clip.length,true)
		source.force_update_all_bone_transforms()
	for i in range(target.get_bone_count()):
		var a: Skeleton3D=states[0]["source"]
		var ai: int=states[0]["mapping"][i]
		var p:=a.get_bone_pose_position(ai)
		var q:=a.get_bone_pose_rotation(ai).normalized()
		if states.size()==2:
			var b: Skeleton3D=states[1]["source"]
			var bi: int=states[1]["mapping"][i]
			var w:=float(states[1]["weight"])
			p=p.lerp(b.get_bone_pose_position(bi),w)
			q=q.slerp(b.get_bone_pose_rotation(bi).normalized(),w).normalized()
		target.set_bone_pose_position(i,_from_position[i].lerp(p,transition))
		target.set_bone_pose_rotation(i,_from_rotation[i].slerp(q,transition).normalized())
	target.force_update_all_bone_transforms()
	return true
