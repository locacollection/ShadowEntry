extends RefCounted
# Character-art deformation only. Reuse the existing world-clearance
# blend; do not alter actor transforms, aim, collisions or gameplay.
const Chain = preload("res://scripts/rendering/skeletal_foot_placement.gd")
const MAX_SHIFT := 0.085
const MAX_ERROR := 0.018
const EPS := 0.00001

static func hand_bone(rig: Skeleton3D, side: String) -> int:
	for i in range(rig.get_bone_count()):
		var normalized := String(rig.get_bone_name(i)).to_lower().replace(":", "").replace("_", "").replace(" ", "")
		if normalized.ends_with(side + "hand"):
			return i
	return -1


static func offset(forward: Vector3, amount: float) -> Vector3:
	if not is_finite(amount) or not forward.is_finite() or forward.length_squared() < EPS:
		return Vector3.ZERO
	return -forward.normalized() * MAX_SHIFT * clampf(amount, 0.0, 1.0)


static func _chain_indices(rig: Skeleton3D, hand: int) -> PackedInt32Array:
	if hand < 0 or hand >= rig.get_bone_count():
		return PackedInt32Array()
	var elbow := rig.get_bone_parent(hand)
	if elbow < 0:
		return PackedInt32Array()
	var shoulder := rig.get_bone_parent(elbow)
	if shoulder < 0:
		return PackedInt32Array()
	return PackedInt32Array([shoulder, elbow, hand])


# Both arms receive the same small visual offset to preserve their
# relationship. If either chain cannot reach the target, restore the
# original rotations rather than leave an asymmetric partial pose.
static func apply(rig: Skeleton3D, left: int, right: int, shift: Vector3) -> bool:
	if not is_instance_valid(rig) or not shift.is_finite() or shift.length() > MAX_SHIFT + EPS:
		return false
	if shift.length_squared() < EPS * EPS:
		return true
	var left_chain := _chain_indices(rig, left)
	var right_chain := _chain_indices(rig, right)
	if left_chain.size() != 3 or right_chain.size() != 3:
		return false
	var original: Dictionary = {}
	for chain in [left_chain, right_chain]:
		for bone in chain:
			if original.has(bone):
				return false
			original[bone] = rig.get_bone_pose_rotation(bone)
	var l_target := rig.global_transform * rig.get_bone_global_pose(left).origin + shift
	var r_target := rig.global_transform * rig.get_bone_global_pose(right).origin + shift
	var valid := Chain.correct_chain(rig, left, l_target)
	if valid:
		valid = Chain.correct_chain(rig, right, r_target)
	if valid:
		var l_actual := rig.global_transform * rig.get_bone_global_pose(left).origin
		var r_actual := rig.global_transform * rig.get_bone_global_pose(right).origin
		valid = l_actual.distance_to(l_target) <= MAX_ERROR and r_actual.distance_to(r_target) <= MAX_ERROR
	if not valid:
		for bone in original:
			rig.set_bone_pose_rotation(int(bone), original[bone])
		rig.force_update_all_bone_transforms()
	return valid
