extends RefCounted
# G2.1: restrained idle-only torso correction on the original rig.
# Never scale bones, alter translations, or move the simulation root.
const TARGET_LEAN_DEGREES := 12.0
const MAX_CORRECTION_DEGREES := 10.0
const MAX_VALID_LEAN_DEGREES := 60.0
const MIN_TORSO_LENGTH := 0.12

static func _normalized_name(rig: Skeleton3D, index: int) -> String:
	return String(rig.get_bone_name(index)).to_lower().replace(":", "").replace("_", "").replace(" ", "")

static func resolve(rig: Skeleton3D) -> Vector2i:
	var neck := -1
	var head := -1
	for i in range(rig.get_bone_count()):
		var label := _normalized_name(rig, i)
		if label.ends_with("neck") or label.ends_with("neck1"):
			neck = i
		elif label.ends_with("head"):
			head = i
	var upper := neck if neck >= 0 else head
	if upper < 0:
		return Vector2i(-1, -1)
	# Select the lowest named spine ancestor, not a pelvis or arm bone.
	var spine := -1
	var parent := rig.get_bone_parent(upper)
	while parent >= 0:
		var label := _normalized_name(rig, parent)
		if label.ends_with("spine") or label.ends_with("spine1") or label.ends_with("spine01") or label.ends_with("spine2") or label.ends_with("spine02") or label.ends_with("spine3"):
			spine = parent
		parent = rig.get_bone_parent(parent)
	return Vector2i(spine, upper)

static func corrected_direction(torso: Vector3) -> Vector3:
	if not torso.is_finite() or torso.length() < MIN_TORSO_LENGTH:
		return torso
	var lean := torso.normalized().angle_to(Vector3.UP)
	if lean <= deg_to_rad(TARGET_LEAN_DEGREES) or lean > deg_to_rad(MAX_VALID_LEAN_DEGREES):
		return torso
	var correction := minf(lean - deg_to_rad(TARGET_LEAN_DEGREES), deg_to_rad(MAX_CORRECTION_DEGREES))
	return torso.slerp(Vector3.UP * torso.length(), correction / lean)

static func apply(rig: Skeleton3D, pair: Vector2i) -> bool:
	if pair.x < 0 or pair.y < 0 or maxi(pair.x, pair.y) >= rig.get_bone_count():
		return false
	var spine_pose := rig.get_bone_global_pose(pair.x)
	var upper_pose := rig.get_bone_global_pose(pair.y)
	var torso := rig.global_transform.basis * (upper_pose.origin - spine_pose.origin)
	var target := corrected_direction(torso)
	if torso.is_equal_approx(target):
		return false
	var inverse_basis := rig.global_transform.basis.inverse()
	var from := (inverse_basis * torso).normalized()
	var to := (inverse_basis * target).normalized()
	var rotated := (Basis(Quaternion(from, to)) * spine_pose.basis).orthonormalized()
	var parent := rig.get_bone_parent(pair.x)
	if parent >= 0:
		rotated = rig.get_bone_global_pose(parent).basis.orthonormalized().inverse() * rotated
	rig.set_bone_pose_rotation(pair.x, rotated.get_rotation_quaternion())
	rig.force_update_all_bone_transforms()
	return true
