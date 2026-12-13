extends RefCounted
# A single calibrated idle pose, built from the licensed rig at runtime.
# It replaces the imported wide idle stance in normal gameplay, while
# raw-animation diagnostics still show the original clip unchanged.
const Feet = preload("res://scripts/rendering/skeletal_foot_placement.gd")
const Posture = preload("res://scripts/rendering/skeletal_idle_posture.gd")
const WIDTH := 0.28
const STAGGER := 0.14
const TARGET_ERROR := 0.035
const CACHE_KEY := "calibrated_standing_pose"

static func capture(rig: Skeleton3D) -> Array[Transform3D]:
	var poses: Array[Transform3D] = []
	for bone in range(rig.get_bone_count()):
		poses.append(rig.get_bone_pose(bone))
	return poses

static func restore(rig: Skeleton3D, poses: Array[Transform3D]) -> void:
	if poses.size() != rig.get_bone_count():
		return
	for bone in range(poses.size()):
		rig.set_bone_pose(bone, poses[bone])
	rig.force_update_all_bone_transforms()

static func ankle(rig: Skeleton3D, bone: int) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(bone).origin

static func target_pair(left: Vector3, right: Vector3, forward: Vector3, lateral: Vector3) -> Array[Vector3]:
	var midpoint := (left + right) * 0.5
	var delta := right - left
	var width := signf(delta.dot(lateral)) * WIDTH
	var stagger := signf(delta.dot(forward)) * STAGGER
	var half := (lateral * width + forward * stagger) * 0.5
	var l := midpoint - half
	var r := midpoint + half
	l.y = left.y
	r.y = right.y
	return [l, r]

# Use the artist's neutral boot orientation, not the outward-twisted
# ankle rotation of the rejected ready_idle pose.
static func neutral_boot(rig: Skeleton3D, bone: int) -> void:
	var parent := rig.get_bone_parent(bone)
	if parent < 0:
		return
	var rest_basis := rig.get_bone_global_rest(bone).basis.orthonormalized()
	var parent_basis := rig.get_bone_global_pose(parent).basis.orthonormalized()
	rig.set_bone_pose_rotation(bone, (parent_basis.inverse() * rest_basis).get_rotation_quaternion())
	rig.force_update_all_bone_transforms()

# Caller supplies a clean source idle sample on first use. Cache only a
# validated complete pose, never a partially solved leg or failed target.
static func apply(model: Node3D, rig: Skeleton3D, left: int, right: int, posture: Vector2i) -> bool:
	if model.has_meta(CACHE_KEY):
		var cached: Array[Transform3D] = model.get_meta(CACHE_KEY)
		if cached.size() == rig.get_bone_count():
			restore(rig, cached)
			return true
	if left < 0 or right < 0 or maxi(left, right) >= rig.get_bone_count() or left == right:
		return false
	var original := capture(rig)
	var l := ankle(rig, left)
	var r := ankle(rig, right)
	var forward := model.global_transform.basis.x.normalized()
	var lateral := model.global_transform.basis.z.normalized()
	var targets := target_pair(l, r, forward, lateral)
	if not Feet.correct_chain(rig, left, targets[0], forward) or not Feet.correct_chain(rig, right, targets[1], forward):
		restore(rig, original)
		return false
	if ankle(rig, left).distance_to(targets[0]) > TARGET_ERROR or ankle(rig, right).distance_to(targets[1]) > TARGET_ERROR:
		restore(rig, original)
		return false
	neutral_boot(rig, left)
	neutral_boot(rig, right)
	Posture.apply(rig, posture)
	var result := capture(rig)
	for pose in result:
		if not pose.is_finite():
			restore(rig, original)
			return false
	model.set_meta(CACHE_KEY, result)
	print("CALIBRATED_STANDING width=", absf((ankle(rig, right) - ankle(rig, left)).dot(lateral)), " stagger=", absf((ankle(rig, right) - ankle(rig, left)).dot(forward)))
	return true
