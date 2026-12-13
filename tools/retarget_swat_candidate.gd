extends SceneTree
# Offline candidate experiment: bake the existing licensed locomotion onto the
# replacement skeleton. Do not install or change any live game resources.
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
const Feet = preload("res://scripts/rendering/skeletal_foot_placement.gd")
const CLIPS := {"idle": "ready_idle", "walk": "mocap_walk_F", "walk_b": "mocap_walk_B", "strafe_l": "mocap_walk_L", "strafe_r": "mocap_walk_R"}
const REQUIRED := ["hips", "spine", "head", "leftupleg", "leftleg", "leftfoot", "rightupleg", "rightleg", "rightfoot", "leftarm", "leftforearm", "lefthand", "rightarm", "rightforearm", "righthand"]
const HEIGHT := 1.80
const SAMPLES := 24
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func fail(message: String) -> void:
	errors.append(message)
	push_error(message)

func role(value: String) -> String:
	var suffix := RegEx.new()
	suffix.compile("_[0-9]+$")
	return suffix.sub(value.to_lower(), "").replace("mixamorig", "").replace("_", "").replace(":", "").replace(" ", "")

func roles(rig: Skeleton3D) -> Dictionary:
	var found := {}
	for i in range(rig.get_bone_count()):
		var key := role(rig.get_bone_name(i))
		if found.has(key):
			fail("Ambiguous bone role: " + key)
		found[key] = i
	return found

func rig_of(model: Node3D) -> Skeleton3D:
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	return rigs[0] as Skeleton3D if rigs.size() == 1 else null

func instantiate_asset(file: String, parent: Node3D) -> Node3D:
	var packed := load("res://" + file) as PackedScene
	if packed == null:
		fail("Cannot load " + file)
		return null
	var model := packed.instantiate() as Node3D
	if model == null:
		fail("Missing model " + file)
		return null
	parent.add_child(model)
	return model

func reset_pose(rig: Skeleton3D) -> void:
	for i in range(rig.get_bone_count()):
		rig.set_bone_pose(i, rig.get_bone_rest(i))
	rig.force_update_all_bone_transforms()

# Infer both anatomical frames from homologous rest joints. This avoids
# assuming that the two author rigs have identical axes or bone rolls.
func anatomical_frame(rig: Skeleton3D, map: Dictionary) -> Basis:
	var x := (rig.get_bone_global_rest(int(map["rightupleg"])).origin - rig.get_bone_global_rest(int(map["leftupleg"])).origin).normalized()
	var up := (rig.get_bone_global_rest(int(map["head"])).origin - rig.get_bone_global_rest(int(map["hips"])).origin).normalized()
	var z := x.cross(up).normalized()
	var y := z.cross(x).normalized()
	return Basis(x, y, z)

func complete_rest_bounds(model: Node3D, mount: Node3D) -> AABB:
	var report := Compatibility.pose_snapshot(model, mount, true)
	var box: AABB = report["bounds"]
	if is_instance_valid(report["mount"]):
		report["mount"].free()
	if not bool(report["usable"]):
		fail("Invalid baked rest geometry: " + str(report["reason"]))
		return AABB()
	# Include non-skinned equipment in the same coordinate space.
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		if part.mesh == null or part.has_meta("diagnostic_valid_skin") or not part.is_visible_in_tree():
			continue
		var item: AABB = (mount.global_transform.affine_inverse() * part.global_transform) * part.get_aabb()
		if item.has_volume() and item.position.is_finite() and item.size.is_finite():
			box = box.merge(item)
	return box

func clip_name(player: AnimationPlayer, prefix: String) -> StringName:
	for clip in player.get_animation_list():
		if String(clip).get_file().begins_with(prefix):
			return clip
	return &""

func transfer_pose(source: Skeleton3D, target: Skeleton3D, pairs: Dictionary, alignment: Basis) -> void:
	reset_pose(target)
	# Parent-first order, local rotation only. The target retains its own
	# local translations, scale, limb lengths, and skin bind matrices.
	for i in range(target.get_bone_count()):
		if not pairs.has(i):
			continue
		var s: int = pairs[i]
		var before := source.get_bone_global_rest(s).basis.orthonormalized()
		var after := source.get_bone_global_pose(s).basis.orthonormalized()
		var delta := alignment * after * before.inverse() * alignment.inverse()
		var desired := (delta * target.get_bone_global_rest(i).basis.orthonormalized()).orthonormalized()
		var parent := target.get_bone_parent(i)
		var parent_basis := Basis.IDENTITY
		if parent >= 0:
			parent_basis = target.get_bone_global_pose(parent).basis.orthonormalized()
		var rotation := (parent_basis.inverse() * desired).orthonormalized().get_rotation_quaternion()
		target.set_bone_pose_rotation(i, rotation)
		target.force_update_all_bone_transforms()

func bake_clip(source_player: AnimationPlayer, source: Skeleton3D, target: Skeleton3D, pairs: Dictionary, alignment: Basis, target_path: NodePath, prefix: String, looped: bool) -> Animation:
	var clip := clip_name(source_player, prefix)
	if clip.is_empty():
		fail("Missing source clip " + prefix)
		return null
	var original := source_player.get_animation(clip)
	var output := Animation.new()
	output.length = original.length
	output.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	var tracks := {}
	for key in pairs:
		var i: int = key
		var track := output.add_track(Animation.TYPE_ROTATION_3D)
		output.track_set_path(track, NodePath(str(target_path) + ":" + String(target.get_bone_name(i))))
		tracks[i] = track
	for step in range(SAMPLES + 1):
		# Explicitly close locomotion loops using the first source sample.
		var time_value := output.length * float(step) / float(SAMPLES)
		var source_time := 0.0 if looped and step == SAMPLES else time_value
		reset_pose(source)
		source_player.play(clip)
		source_player.seek(source_time, true)
		source.force_update_all_bone_transforms()
		transfer_pose(source, target, pairs, alignment)
		for key in tracks:
			var i: int = key
			var rotation := target.get_bone_pose_rotation(i)
			if not rotation.is_finite():
				fail("Nonfinite retarget rotation " + prefix)
				return null
			output.rotation_track_insert_key(int(tracks[i]), time_value, rotation)
	return output

# Measure the actual deformed skinned geometry in actor metres.
# This is an offline vertical grounding pass, not horizontal foot locking.
const GROUND_SAMPLES := 48
const GROUND_LIMIT := 0.18
const GROUND_TOLERANCE := 0.035

func posed_bottom(model: Node3D, mount: Node3D) -> float:
	var report := Compatibility.pose_snapshot(model, mount, false)
	var frozen := report["mount"] as Node3D
	if not bool(report["usable"]) or not is_instance_valid(frozen):
		return INF
	var bottom := INF
	for node in frozen.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var mesh := part.mesh as ArrayMesh
		if mesh == null:
			continue
		var transform := mount.global_transform.affine_inverse() * part.global_transform
		for surface in range(mesh.get_surface_count()):
			var arrays := mesh.surface_get_arrays(surface)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				bottom = minf(bottom, (transform * vertex).y)
	frozen.free()
	return bottom

func ground_locomotion(player: AnimationPlayer, target: Skeleton3D, model: Node3D, mount: Node3D, hips: int, mode: String, clip: Animation, target_path: NodePath) -> Dictionary:
	var offsets: Array[Vector3] = []
	var before := 0.0
	var max_offset := 0.0
	var rest_position := target.get_bone_rest(hips).origin
	for step in range(GROUND_SAMPLES):
		reset_pose(target)
		player.play(StringName(mode))
		player.seek(clip.length * float(step) / float(GROUND_SAMPLES), true)
		target.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom) or absf(bottom) > GROUND_LIMIT:
			fail("Grounding exceeds safe correction budget: " + mode + " " + str(bottom))
			return {}
		before = maxf(before, absf(bottom))
		max_offset = maxf(max_offset, absf(bottom))
		# Translate only the pelvis, along world up. Preserve all joint
		# rotations, other local translations, and the original limb scale.
		var parent := target.get_bone_parent(hips)
		var parent_basis := target.global_transform.basis
		if parent >= 0:
			parent_basis *= target.get_bone_global_pose(parent).basis
		var local_delta := parent_basis.inverse() * Vector3(0.0, -bottom, 0.0)
		offsets.append(rest_position + local_delta)
	# Add the translation only after sampling the uncorrected source.
	var track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(track, NodePath(str(target_path) + ":" + String(target.get_bone_name(hips))))
	for step in range(GROUND_SAMPLES + 1):
		clip.position_track_insert_key(track, clip.length * float(step) / float(GROUND_SAMPLES), offsets[step % GROUND_SAMPLES])
	# Force the player to rebuild animation track caches, then verify the
	# interpolated result at twice the bake sampling rate.
	player.stop()
	player.clear_caches()
	var after := 0.0
	for step in range(GROUND_SAMPLES * 2):
		reset_pose(target)
		player.play(StringName(mode))
		player.seek(clip.length * float(step) / float(GROUND_SAMPLES * 2), true)
		target.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom):
			fail("Nonfinite grounded mesh: " + mode)
			return {}
		after = maxf(after, absf(bottom))
		for bone in range(target.get_bone_count()):
			if bone != hips and target.get_bone_pose_position(bone).distance_to(target.get_bone_rest(bone).origin) > 0.0001:
				fail("Grounding changed a non-pelvis joint translation")
	if after > GROUND_TOLERANCE:
		fail("Grounded clip exceeds 3.5cm mesh floor tolerance: " + mode + " " + str(after))
	print("SWAT_GROUND ", JSON.stringify({"mode": mode, "before_max_m": before, "after_max_m": after, "max_correction_m": max_offset}))
	return {"mode": mode, "before_max_m": before, "after_max_m": after}

# In-place motion is not stationary-foot motion. Estimate the constant
# horizontal travel that best cancels the low-foot motion, then correct
# only residual contact drift, not the intended backward support sweep.
const SUPPORT_LIMIT := 0.06
const SUPPORT_RADIUS := 5

func support_samples(player: AnimationPlayer, rig: Skeleton3D, mode: String, clip: Animation, feet: Array[int], toes: Array[int]) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for step in range(GROUND_SAMPLES):
		reset_pose(rig)
		player.play(StringName(mode))
		player.seek(clip.length * float(step) / float(GROUND_SAMPLES), true)
		rig.force_update_all_bone_transforms()
		var points: Array[Vector3] = []
		var heights: Array[float] = []
		for side in range(2):
			var ankle := rig.global_transform * rig.get_bone_global_pose(feet[side]).origin
			var toe := rig.global_transform * rig.get_bone_global_pose(toes[side]).origin
			points.append(ankle)
			heights.append(toe.y)
		samples.append({"points": points, "heights": heights})
	return samples

func support_weights(samples: Array[Dictionary]) -> Array[Vector2]:
	var lows := Vector2(INF, INF)
	for sample_value in samples:
		var heights: Array = sample_value["heights"]
		lows.x = minf(lows.x, float(heights[0]))
		lows.y = minf(lows.y, float(heights[1]))
	var result: Array[Vector2] = []
	for sample_value in samples:
		var heights: Array = sample_value["heights"]
		result.append(Vector2(
			1.0 - smoothstep(0.018, 0.055, float(heights[0]) - lows.x),
			1.0 - smoothstep(0.018, 0.055, float(heights[1]) - lows.y)))
	return result

func horizontal(point: Vector3) -> Vector2:
	return Vector2(point.x, point.z)

func fit_support_velocity(samples: Array[Dictionary], weights: Array[Vector2], dt: float) -> Vector2:
	var sum := Vector2.ZERO
	var total := 0.0
	for i in range(samples.size()):
		var next := (i + 1) % samples.size()
		for side in range(2):
			var weight := minf(weights[i][side], weights[next][side])
			var a: Vector3 = samples[i]["points"][side]
			var b: Vector3 = samples[next]["points"][side]
			sum -= (horizontal(b) - horizontal(a)) * weight / dt
			total += weight
	return sum / total if total >= 4.0 else Vector2.ZERO

func support_drift(samples: Array[Dictionary], weights: Array[Vector2], velocity: Vector2, dt: float) -> float:
	var total := 0.0
	var sum := 0.0
	for i in range(samples.size()):
		var next := (i + 1) % samples.size()
		for side in range(2):
			var weight := minf(weights[i][side], weights[next][side])
			var a: Vector3 = samples[i]["points"][side]
			var b: Vector3 = samples[next]["points"][side]
			var residual := horizontal(b) - horizontal(a) + velocity * dt
			sum += residual.length_squared() * weight
			total += weight
	return sqrt(sum / maxf(total, 0.00001))

func support_offset(samples: Array[Dictionary], weights: Array[Vector2], index: int, side: int, velocity: Vector2, dt: float) -> Vector2:
	var center: Vector3 = samples[index]["points"][side]
	var sum := Vector2.ZERO
	var total := 0.0
	for direction in [-1, 1]:
		for distance in range(1, SUPPORT_RADIUS + 1):
			var delta: int = distance * direction
			var other := posmod(index + delta, samples.size())
			# Never average across a swing interval.
			var weight := weights[other][side]
			if weight < 0.2:
				break
			var point: Vector3 = samples[other]["points"][side]
			var residual := horizontal(point) - horizontal(center) + velocity * float(delta) * dt
			var influence := weight * (1.0 - float(distance) / float(SUPPORT_RADIUS + 1))
			sum += residual * influence
			total += influence
	if total <= 0.00001:
		return Vector2.ZERO
	return (sum / total).limit_length(SUPPORT_LIMIT) * weights[index][side]

func refine_support(player: AnimationPlayer, rig: Skeleton3D, model: Node3D, mount: Node3D, map: Dictionary, mode: String, original: Animation) -> Dictionary:
	var foot_indices: Array[int] = [int(map["leftfoot"]), int(map["rightfoot"])]
	if not map.has("lefttoebase") or not map.has("righttoebase"):
		return {"mode": mode, "accepted": false, "reason": "missing toe roles"}
	var toe_indices: Array[int] = [int(map["lefttoebase"]), int(map["righttoebase"])]
	var baseline := support_samples(player, rig, mode, original, foot_indices, toe_indices)
	var weights := support_weights(baseline)
	var dt := original.length / float(GROUND_SAMPLES)
	var velocity := fit_support_velocity(baseline, weights, dt)
	var before := support_drift(baseline, weights, velocity, dt)
	var result := {"mode": mode, "accepted": false, "travel_x": velocity.x, "travel_z": velocity.y,
		"speed_mps": velocity.length(), "before_step_rms_m": before, "after_step_rms_m": before, "max_shift_m": 0.0}
	if not velocity.is_finite() or velocity.length() < 0.05 or velocity.length() > 2.5 or before < 0.0001:
		result["reason"] = "insufficient reliable support motion"
		return result
	var trial := original.duplicate(true) as Animation
	var tracks := {}
	var frames := {}
	for foot in foot_indices:
		var bone := foot
		for _link in range(3):
			var suffix := ":" + String(rig.get_bone_name(bone))
			for track in range(trial.get_track_count()):
				if trial.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(trial.track_get_path(track)).ends_with(suffix):
					tracks[bone] = track
					frames[bone] = []
					break
			bone = rig.get_bone_parent(bone)
	if tracks.size() != 6:
		result["reason"] = "missing leg rotation tracks"
		return result
	var max_shift := 0.0
	for i in range(GROUND_SAMPLES):
		reset_pose(rig)
		player.play(StringName(mode))
		player.seek(original.length * float(i) / float(GROUND_SAMPLES), true)
		rig.force_update_all_bone_transforms()
		for side in range(2):
			var foot := foot_indices[side]
			var offset := support_offset(baseline, weights, i, side, velocity, dt)
			if offset.length() < 0.0001:
				continue
			var old_point := rig.global_transform * rig.get_bone_global_pose(foot).origin
			var goal := old_point + Vector3(offset.x, 0.0, offset.y)
			var saved: Array[Quaternion] = []
			var chain: Array[int] = [foot, rig.get_bone_parent(foot), rig.get_bone_parent(rig.get_bone_parent(foot))]
			for bone in chain:
				saved.append(rig.get_bone_pose_rotation(bone))
			var solved := Feet.correct_chain(rig, foot, goal)
			var actual := rig.global_transform * rig.get_bone_global_pose(foot).origin
			if not solved or actual.distance_to(goal) > 0.012 or absf(actual.y - old_point.y) > 0.006 or actual.distance_to(old_point) > SUPPORT_LIMIT + 0.005:
				for k in range(chain.size()):
					rig.set_bone_pose_rotation(chain[k], saved[k])
				rig.force_update_all_bone_transforms()
			else:
				max_shift = maxf(max_shift, actual.distance_to(old_point))
		for bone in tracks:
			frames[bone].append(rig.get_bone_pose_rotation(int(bone)))
	for bone in tracks:
		var track: int = tracks[bone]
		while trial.track_get_key_count(track) > 0:
			trial.track_remove_key(track, trial.track_get_key_count(track) - 1)
		for i in range(GROUND_SAMPLES + 1):
			trial.rotation_track_insert_key(track, original.length * float(i) / float(GROUND_SAMPLES), frames[bone][i % GROUND_SAMPLES])
	var library := player.get_animation_library(&"")
	player.stop()
	library.remove_animation(StringName(mode))
	library.add_animation(StringName(mode), trial)
	player.clear_caches()
	var corrected := support_samples(player, rig, mode, trial, foot_indices, toe_indices)
	var after := support_drift(corrected, weights, velocity, dt)
	var ground_error := 0.0
	var valid := true
	for step in range(GROUND_SAMPLES * 2):
		reset_pose(rig)
		player.play(StringName(mode))
		player.seek(trial.length * float(step) / float(GROUND_SAMPLES * 2), true)
		rig.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom):
			valid = false
			break
		ground_error = maxf(ground_error, absf(bottom))
		for bone in range(rig.get_bone_count()):
			if bone != int(map["hips"]) and rig.get_bone_pose_position(bone).distance_to(rig.get_bone_rest(bone).origin) > 0.0001:
				valid = false
	result["trial_step_rms_m"] = after
	result["trial_ground_error_m"] = ground_error
	result["max_shift_m"] = max_shift
	if valid and ground_error <= GROUND_TOLERANCE and after < before * 0.995 and max_shift > 0.0001:
		result["accepted"] = true
		result["after_step_rms_m"] = after
		trial.set_meta("support_calibration", result)
	else:
		player.stop()
		library.remove_animation(StringName(mode))
		library.add_animation(StringName(mode), original)
		player.clear_caches()
		result["reason"] = "trial did not improve drift within grounding and limb limits"
	return result

func _run() -> void:
	var mount := Node3D.new()
	root.add_child(mount)
	var donor := instantiate_asset("soldier.glb", mount)
	var wrapper := Node3D.new()
	mount.add_child(wrapper)
	var model := instantiate_asset("mobile-balanced.glb", wrapper)
	if donor == null or model == null:
		quit(1)
		return
	var source := rig_of(donor)
	var target := rig_of(model)
	if source == null or target == null:
		fail("Expected exactly one skeleton in each scene")
		quit(1)
		return
	var source_roles := roles(source)
	var target_roles := roles(target)
	for key in REQUIRED:
		if not source_roles.has(key) or not target_roles.has(key):
			fail("Missing homologous role " + key)
	if not errors.is_empty():
		quit(1)
		return
	var skin := Compatibility.prepare(model)
	if not bool(skin["usable"]):
		fail("Candidate skin validation failed")
		quit(1)
		return
	reset_pose(target)
	var raw := complete_rest_bounds(model, mount)
	if not raw.has_volume() or raw.size.y < 0.5 or raw.size.y > 3.5:
		fail("Unexpected complete rest geometry")
		quit(1)
		return
	var factor := HEIGHT / raw.size.y
	wrapper.scale = Vector3.ONE * factor
	wrapper.position = -Vector3(raw.get_center().x, raw.position.y, raw.get_center().z) * factor
	var fit := complete_rest_bounds(model, mount)
	if absf(fit.size.y - HEIGHT) > 0.015 or absf(fit.position.y) > 0.015:
		fail("Complete rest geometry is not grounded at the target height: " + str(fit))
	var pairs := {}
	for key in target_roles:
		if source_roles.has(key) and key != "gltfcreated0rootjoint":
			pairs[int(target_roles[key])] = int(source_roles[key])
	var from_frame := anatomical_frame(source, source_roles)
	var to_frame := anatomical_frame(target, target_roles)
	if absf(from_frame.determinant() - 1.0) > 0.01 or absf(to_frame.determinant() - 1.0) > 0.01:
		fail("Invalid anatomical alignment")
		quit(1)
		return
	var alignment := to_frame * from_frame.inverse()
	var donors := donor.find_children("*", "AnimationPlayer", true, false)
	if donors.is_empty():
		fail("No donor player")
		quit(1)
		return
	var source_player := donors[0] as AnimationPlayer
	# Disable the source candidate's showcase clip, not the donor clips.
	for node in model.find_children("*", "AnimationPlayer", true, false):
		(node as AnimationPlayer).stop()
		(node as AnimationPlayer).active = false
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.root_node = NodePath("..")
	var library := AnimationLibrary.new()
	var report := []
	var target_path := model.get_path_to(target)
	for mode in CLIPS:
		var clip := bake_clip(source_player, source, target, pairs, alignment, target_path, String(CLIPS[mode]), mode != "idle")
		if clip != null:
			library.add_animation(StringName(mode), clip)
	player.add_animation_library(&"", library)
	for mode in CLIPS:
		if not player.has_animation(StringName(mode)):
			continue
		var clip := player.get_animation(StringName(mode))
		var feet_min := Vector3(INF, INF, INF)
		var feet_max := Vector3(-INF, -INF, -INF)
		var span_min := Vector3(INF, INF, INF)
		var span_max := Vector3(-INF, -INF, -INF)
		var left: int = target_roles["leftfoot"]
		var right: int = target_roles["rightfoot"]
		for step in range(SAMPLES):
			reset_pose(target)
			player.play(StringName(mode))
			player.seek(clip.length * float(step) / float(SAMPLES), true)
			target.force_update_all_bone_transforms()
			for i in range(target.get_bone_count()):
				if not target.get_bone_global_pose(i).is_finite() or target.get_bone_pose_position(i).distance_to(target.get_bone_rest(i).origin) > 0.0001:
					fail("Invalid pose or changed target limb translation " + String(mode))
			var l := target.global_transform * target.get_bone_global_pose(left).origin
			var r := target.global_transform * target.get_bone_global_pose(right).origin
			feet_min = feet_min.min(l).min(r)
			feet_max = feet_max.max(l).max(r)
			span_min = span_min.min(l)
			span_max = span_max.max(l)
			if step % 8 == 0:
				var pose := Compatibility.pose_snapshot(model, mount, false)
				if not bool(pose["usable"]):
					fail("Unusable animated skin " + String(mode))
				if is_instance_valid(pose["mount"]):
					pose["mount"].free()
		if mode != "idle" and (span_max - span_min).length() < 0.025:
			fail("Locomotion clip did not move the left foot: " + String(mode))
		report.append({"mode": mode, "duration": clip.length, "rotation_tracks": clip.get_track_count(), "feet_min": str(feet_min), "feet_max": str(feet_max), "left_foot_range": str(span_max - span_min)})
	var grounding: Array[Dictionary] = []
	for mode in CLIPS:
		if mode == "idle" or not player.has_animation(StringName(mode)):
			continue
		var clip := player.get_animation(StringName(mode))
		var result := ground_locomotion(player, target, model, mount, int(target_roles["hips"]), String(mode), clip, target_path)
		if not result.is_empty():
			grounding.append(result)
	if grounding.size() != 4:
		fail("Expected four grounded directional clips")
	var support: Array[Dictionary] = []
	for mode in CLIPS:
		if mode == "idle" or not player.has_animation(StringName(mode)):
			continue
		var result := refine_support(player, target, model, mount, target_roles, String(mode), player.get_animation(StringName(mode)))
		player.get_animation(StringName(mode)).set_meta("support_calibration", result)
		support.append(result)
		print("SWAT_SUPPORT ", JSON.stringify(result))
	if support.size() != 4:
		fail("Expected support calibration for all four movement clips")
	var path := "res://retargeted_swat_library.res"
	if ResourceSaver.save(library, path) != OK:
		fail("Could not save offline animation library")
	var reloaded := load(path) as AnimationLibrary
	if reloaded == null or reloaded.get_animation_list().size() != CLIPS.size():
		fail("Retarget library roundtrip failed")
	print("SWAT_RETARGET ", JSON.stringify({"reference_height": fit.size.y, "reference_ground": fit.position.y, "normalization_scale": factor, "matched_bones": pairs.size(), "clips": report, "grounding": grounding, "support": support, "status": "grounded preview with guarded horizontal drift trials; device acceptance pending"}))
	print("SWAT_RETARGET_RESULT failures=", errors.size())
	mount.free()
	quit(0 if errors.is_empty() else 1)
