extends RefCounted
# Optional presentation-only two-bone foot correction. No change to actor,
# collision, root position, local bone translations or authored bone scale.
const MAX_CORRECTION_METERS := 0.10
const RELEASE_METERS := 0.18
const CONTACT_ENTER := 0.035
const CONTACT_EXIT := 0.075
const MAX_STANCE_WIDTH := 0.36
const MAX_STANCE_SHIFT := 0.06
# G2.2: compact but staggered stationary stance in normalized world metres.
const IDLE_STANCE_WIDTH := 0.27
const IDLE_MAX_STAGGER := 0.24
const IDLE_MAX_SHIFT := 0.16
const PIVOT_REACH := 0.045
const PIVOT_LIFT := 0.035
const PIVOT_SUPPORT_LIMIT := 0.065
const EPS := 0.00001


static func solve(hip: Vector3, knee: Vector3, foot: Vector3, target: Vector3, bend_hint: Vector3 = Vector3.ZERO) -> Dictionary:
	var upper := hip.distance_to(knee)
	var lower := knee.distance_to(foot)
	var delta := target - hip
	if minf(upper, lower) < EPS or delta.length_squared() < EPS * EPS:
		return {}
	var axis := delta.normalized()
	var distance := clampf(delta.length(), absf(upper - lower) + EPS, upper + lower - EPS)
	var pole := bend_hint if bend_hint.length_squared() > EPS * EPS else knee - hip
	pole -= axis * pole.dot(axis)
	if pole.length_squared() < EPS * EPS:
		# Do not guess a bend direction for a degenerate authored pose.
		return {}
	var along := (upper * upper - lower * lower + distance * distance) / (2.0 * distance)
	var height := sqrt(maxf(0.0, upper * upper - along * along))
	return {"knee": hip + axis * along + pole.normalized() * height, "foot": hip + axis * distance}


static func stance_shift(width: float) -> float:
	return clampf((absf(width) - MAX_STANCE_WIDTH) * 0.5, 0.0, MAX_STANCE_SHIFT)


# Keep the authored stance centre, ankle heights and foot ordering.
# Limit horizontal displacement jointly instead of stacking separate clamps.
static func idle_targets(left: Vector3, right: Vector3, forward: Vector3, lateral: Vector3, weight: float = 1.0) -> Dictionary:
	var delta := right - left
	var width := delta.dot(lateral)
	var stagger := delta.dot(forward)
	var shift := lateral * signf(width) * maxf(absf(width) - IDLE_STANCE_WIDTH, 0.0) * 0.5
	shift += forward * signf(stagger) * maxf(absf(stagger) - IDLE_MAX_STAGGER, 0.0) * 0.5
	shift.y = 0.0
	shift = shift.limit_length(IDLE_MAX_SHIFT) * clampf(weight, 0.0, 1.0)
	return {"left": left + shift, "right": right - shift}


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


# Generic rotation-only two-link correction; usable for legs or arms.
static func correct_chain(rig: Skeleton3D, foot_bone: int, target_world: Vector3, bend_world: Vector3 = Vector3.ZERO) -> bool:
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
	if foot.origin.distance_squared_to(target) < EPS * EPS and bend_world.is_zero_approx():
		return true
	var bend_local := rig.global_transform.basis.inverse() * bend_world
	var result := solve(hip, knee, foot.origin, target, bend_local)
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


# Angular phase follows the actual simulated turn. Alternate a small
# lifted step with a bounded horizontal world-space support correction.
# No translation or rotation is applied to the actor root.
static func pivot_targets(left: Vector3, right: Vector3, forward: Vector3, lateral: Vector3, pivot: Vector3, state: Dictionary) -> Dictionary:
	var weight := clampf(pivot.y, 0.0, 1.0)
	var wave := sin(pivot.x)
	var direction := signf(pivot.z)
	if weight <= EPS or direction == 0.0:
		state.clear()
		return {"left": left, "right": right}
	var support := "right" if wave >= 0.0 else "left"
	var support_point := right if support == "right" else left
	var swing_point := left if support == "right" else right
	if state.get("pivot_support", "") != support or float(state.get("pivot_direction", 0.0)) != direction:
		state.clear()
		state["pivot_support"] = support
		state["pivot_direction"] = direction
		state["pivot_anchor"] = support_point
	var anchor: Vector3 = state["pivot_anchor"]
	var correction := Vector3(anchor.x - support_point.x, 0.0, anchor.z - support_point.z)
	if correction.length() > RELEASE_METERS:
		state["pivot_anchor"] = support_point
		correction = Vector3.ZERO
	var amount := absf(wave) * weight
	support_point += correction.limit_length(PIVOT_SUPPORT_LIMIT) * amount
	# The lateral foot position sets the tangent of its small yaw step.
	var side := signf((swing_point - support_point).dot(lateral))
	swing_point += forward * (-direction * side * PIVOT_REACH * amount) + Vector3.UP * PIVOT_LIFT * amount
	return {"left": swing_point, "right": support_point} if support == "right" else {"left": support_point, "right": swing_point}


static func apply(rig: Skeleton3D, model: Node3D, left: int, right: int, mode: String, clip: Dictionary, state: Dictionary, locking: bool, pivot: Vector3 = Vector3.ZERO, idle_weight: float = 1.0) -> void:
	if left < 0 or right < 0 or maxi(left, right) >= rig.get_bone_count():
		state.clear()
		return
	var l := rig.global_transform * rig.get_bone_global_pose(left).origin
	var r := rig.global_transform * rig.get_bone_global_pose(right).origin
	var lateral := model.global_transform.basis.z.normalized()
	var signed_width := (r - l).dot(lateral)
	var shift := stance_shift(signed_width) if mode in ["walk", "walk_b"] else 0.0
	var l_target := l + lateral * signf(signed_width) * shift
	var r_target := r - lateral * signf(signed_width) * shift
	if mode == "idle":
		var forward := model.global_transform.basis.x.normalized()
		var stance := idle_targets(l, r, forward, lateral, idle_weight * (1.0 - clampf(pivot.y, 0.0, 1.0) * 0.5))
		l_target = stance["left"]
		r_target = stance["right"]
	if mode == "idle" and pivot.y > EPS:
		var targets := pivot_targets(l_target, r_target, model.global_transform.basis.x.normalized(), lateral, pivot, state)
		l_target = targets["left"]
		r_target = targets["right"]
	elif locking and clip.has("left_min_y") and clip.has("right_min_y"):
		if state.has("pivot_support"):
			state.clear()
		# Calibration measured ankle heights in normalized model metres.
		var to_model := model.global_transform.affine_inverse()
		var left_height := (to_model * l).y * model.scale.x
		var right_height := (to_model * r).y * model.scale.x
		l_target = contact_target(state, "left", l_target, left_height - float(clip["left_min_y"]))
		r_target = contact_target(state, "right", r_target, right_height - float(clip["right_min_y"]))
	else:
		state.clear()
	correct_chain(rig, left, l_target)
	correct_chain(rig, right, r_target)
