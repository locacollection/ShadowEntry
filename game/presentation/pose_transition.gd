extends RefCounted
## Per-actor transition state, independent of imported AnimationPlayer ownership.
## Source clips are sampled on a verified matching rig; only position/rotation
## are copied. Scale and rest transforms are never altered.
const DURATION:=0.18
var clip_id:=""
var phase:=0.0
var elapsed:=DURATION
var transition_count:=0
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
