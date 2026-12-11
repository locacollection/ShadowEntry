extends SceneTree
# Technical playback evidence only: sample imported skeletal poses on the actual model.
const ROLES = ["idle", "walk_forward", "jog_forward", "crouch_idle", "crouch_forward"]
const WATCH = ["pelvis", "Head", "foot_l", "foot_r", "hand_l", "hand_r"]
const SAMPLES = 25
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("_inspect")

func _inspect() -> void:
	var args = OS.get_cmdline_user_args()
	if args.size() != 2:
		push_error("Expected resource path and report path")
		quit(1)
		return
	var packed = load(args[0])
	if not packed is PackedScene:
		push_error("Missing candidate scene")
		quit(1)
		return
	var character = packed.instantiate()
	root.add_child(character)
	var rigs = character.find_children("*", "Skeleton3D", true, false)
	var players = character.find_children("*", "AnimationPlayer", true, false)
	if rigs.size() != 1 or players.size() != 1:
		push_error("Expected one skeleton and one player")
		quit(1)
		return
	var rig: Skeleton3D = rigs[0]
	var player: AnimationPlayer = players[0]
	if rig.get_bone_count() != 65:
		failures.append("Unexpected bone count")
	var watch: Dictionary = {}
	for name in WATCH:
		var index = rig.find_bone(name)
		if index < 0:
			failures.append("Missing bone: " + name)
		else:
			watch[name] = index
	var meshes = character.find_children("*", "MeshInstance3D", true, false)
	var skinned_meshes = 0
	for mesh in meshes:
		if mesh.skin != null and mesh.get_node_or_null(mesh.skeleton) == rig:
			skinned_meshes += 1
	if skinned_meshes == 0:
		failures.append("No skin linked to skeleton")
	var report: Array = []
	for role in ROLES:
		if not player.has_animation(role):
			failures.append("Missing clip: " + role)
			continue
		var clip = player.get_animation(role)
		if clip.length <= 0.0:
			failures.append("Empty clip: " + role)
			continue
		rig.reset_bone_poses()
		player.play(role)
		player.advance(0.0)
		var first: Array[Quaternion] = []
		var pelvis_heights: Array[float] = []
		var max_rotation = 0.0
		var max_length_error = 0.0
		var pose_samples: Array = []
		for i in range(SAMPLES):
			var time = clip.length * float(i) / float(SAMPLES - 1)
			player.seek(time, true)
			rig.force_update_all_bone_transforms()
			var row: Dictionary = {"time_s": time}
			for j in range(rig.get_bone_count()):
				var pose = rig.get_bone_pose(j)
				var global_pose = rig.get_bone_global_pose(j)
				if not pose.is_finite() or not global_pose.is_finite():
					failures.append("Nonfinite pose: " + role)
					continue
				var q = pose.basis.get_rotation_quaternion()
				if i == 0:
					first.append(q)
				elif j < first.size():
					max_rotation = maxf(max_rotation, q.angle_to(first[j]))
				var parent = rig.get_bone_parent(j)
				if parent >= 0 and rig.get_bone_name(j) != "pelvis":
					var rest_length = rig.get_bone_rest(j).origin.length()
					var actual_length = (global_pose.origin - rig.get_bone_global_pose(parent).origin).length()
					max_length_error = maxf(max_length_error, absf(actual_length - rest_length))
			for name in watch:
				var point = rig.get_bone_global_pose(watch[name]).origin
				row[name] = [point.x, point.y, point.z]
			pose_samples.append(row)
			if watch.has("pelvis"):
				pelvis_heights.append(rig.get_bone_global_pose(watch["pelvis"]).origin.y)
		player.stop()
		if role.begins_with("crouch") and not pelvis_heights.is_empty():
			var pelvis_rest = rig.get_bone_global_rest(watch["pelvis"]).origin.y
			if pelvis_heights.max() > pelvis_rest - 0.15:
				failures.append("Crouch pelvis did not lower sufficiently: " + role)
		if max_rotation < 0.001:
			failures.append("No animated pose variation: " + role)
		if max_length_error > 0.002:
			failures.append("Bone length drift: " + role)
		report.append({"role":role,"duration_s":clip.length,"sample_count":SAMPLES,"max_pose_rotation_rad":max_rotation,"max_bone_length_error_m":max_length_error,"pelvis_height_samples_m":pelvis_heights,"joint_positions":pose_samples})
	var output = FileAccess.open(args[1], FileAccess.WRITE)
	if output == null:
		push_error("Could not create playback report")
		quit(1)
		return
	output.store_string(JSON.stringify({"approval":false,"render_reviewed":false,"bone_count":rig.get_bone_count(),"skinned_meshes":skinned_meshes,"clips":report,"failures":failures}, "\t"))
	output.close()
	print(JSON.stringify({"clips_sampled":report.size(),"skinned_meshes":skinned_meshes,"failures":failures,"approval":false}))
	character.queue_free()
	quit(0 if failures.is_empty() and report.size() == ROLES.size() else 1)
