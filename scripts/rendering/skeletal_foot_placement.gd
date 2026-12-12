extends RefCounted
# Optional presentation-only two-bone foot correction. No change to actor,
# collision, root position, local bone translations or authored bone scale.
const MAX_CORRECTION_METERS := 0.10
const RELEASE_METERS := 0.18
const CONTACT_ENTER := 0.035
const CONTACT_EXIT := 0.075
const MAX_STANCE_WIDTH := 0.36
const MAX_STANCE_SHIFT := 0.06
const EPS := 0.00001


static func solve(hip: Vector3, knee: Vector3, foot: Vector3, target: Vector3) -> Dictionary:
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(foot)
	var delta := target - hip
	if minf(upper, lower) < EPS or delta.length_squared() < EPS * EPS:
		return {}
	var axis := delta.normalized()
	var distance := clampf(delta.length(), absf(upper - lower) + EPS, upper + lower - EPS)
	var pole := knee - hip
	pole -= axis * pole.dot(axis)
	if pole.length_squared() < EPS * EPS:
		# Do not guess a bend direction for a degenerate authored pose.
		return {}
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0, upper * upper - along * along))
	return {"knee": hip + axis * along + pole.normalized() * height, "foot": hip + axis * distance}


static func stance_shift(width: float) -> float:
	return clampf((absf(width) - MAX_STANCE_WIDTH) * 0.5, 0.0, MAX_STANCE_SHIFT)


# Keep a world-space contact target during a low-foot interval. Release
# it at lift-off, large discontinuity or clip transition. The small
# correction cap avoids stretching limbs or forcing a distant target.
static func contact_target(state: Dictionary, key: String, point: Vector3, lift: float) -> Vector3:
	if not is_finite(lift) or lift >= CONTACT_EXIT:
		state.erase(key)
		return point
	if not state.has(key):
		if lift > CONTACT_ENTER:
			return point
		state[key] = point
	var anchor: Vector3 = state[key]
	var correction := Vector3(anchor.x - point.x, 0.0, anchor.z - point.z)
	if correction.length() > RELEASE_METERS:
		state.erase(key)
		return point
	var weight := 1.0 - smoothstep(CONTACT_ENTER, CONTACT_EXIT, maxf(0.0, lift))
	return point + correction.limit_length(MAX_CORRECTION_METERS) * weight


static func _rotate_global(rig: Skeleton3D, bone: int, from: Vector3, to: Vector3) -> bool:
	if minf(from.length_squared(), to.length_squared()) < EPS * EPS:
		return false
	var world_pose := rig.get_bone_global_pose(bone)
	var rotation := Quaternion(from.normalized(), to.normalized())
	var desired := (Basis(rotation) * world_pose.basis).orthonormalized()
	var parent := rig.get_bone_parent(bone)
	if parent >= 0:
		desired = rig.get_bone_global_pose(parent).basis.orthonormalized().inverse() * desired
	rig.set_bone_pose_rotation(bone, desired.get_rotation_quaternion())
	rig.force_update_all_bone_transforms()
	return true


static func correct_leg(rig: Skeleton3D, foot_bone: int, target_world: Vector3) -> bool:
	if foot_bone < 0 or foot_bone >= rig.get_bone_count() or not target_world.is_finite():
		return false
	var shin := rig.get_bone_parent(foot_bone)
	if shin < 0:
		return false
	var thigh := rig.get_bone_parent(shin)
	if thigh < 0:
		return false
	var hip := rig.get_bone_global_pose(thigh).origin
	var knee := rig.get_bone_global_pose(shin).origin
	var foot := rig.get_bone_global_pose(foot_bone)
	var target := rig.global_transform.affine_inverse() * target_world
	if foot.origin.distance_squared_to(target) < EPS * EPS:
		return true
	var result := solve(hip, knee, foot.origin, target)
	if result.is_empty():
		return false
	var desired_knee: Vector3 = result["knee"]
	var desired_foot: Vector3 = result["foot"]
	if not _rotate_global(rig, thigh, knee - hip, desired_knee - hip):
		return false
	knee = rig.get_bone_global_pose(shin).origin
	var moved_foot := rig.get_bone_global_pose(foot_bone).origin
	if not _rotate_global(rig, shin, moved_foot - knee, desired_foot - knee):
		return false
	# Preserve authored ankle orientation, instead of pointing boots down
	# the shin when the knee adjusts. Local translations/scales are untouched.
	var parent_basis := rig.get_bone_global_pose(shin).basis.orthonormalized()
	rig.set_bone_pose_rotation(foot_bone, (parent_basis.inverse() * foot.basis.orthonormalized()).get_rotation_quaternion())
	rig.force_update_all_bone_transforms()
	return true


static func apply(rig: Skeleton3D, model: Node3D, left: int, right: int, mode: String, clip: Dictionary, state: Dictionary, locking: bool) -> void:
	if left < 0 or right < 0:
		state.clear()
		return
	var l := rig.global_transform * rig.get_bone_global_pose(left).origin
	var r := rig.global_transform * rig.get_bone_global_pose(right).origin
	var lateral := model.global_transform.basis.z.normalized()
	var signed_width := (r - l).dot(lateral)
	var shift := stance_shift(signed_width) if mode in ["walk", "walk_b", "idle"] else 0.0
	var l_target := l + lateral * signf(signed_width) * shift
	var r_target := r - lateral * signf(signed_width) * shift
	if locking and clip.has("left_min_y") and clip.has("right_min_y"):
		# Calibration measured ankle heights in normalized model metres.
		var to_model := model.global_transform.affine_inverse()
		var left_height := (to_model * l).y * model.scale.x
		var right_height := (to_model * r).y * model.scale.x
		l_target = contact_target(state, "left", l_target, left_height - float(clip["left_min_y"]))
		r_target = contact_target(state, "right", r_target, right_height - float(clip["right_min_y"]))
	else:
		state.clear()
	correct_leg(rig, left, l_target)
	correct_leg(rig, right, r_target)
