extends "res://retarget_swat_candidate.gd"
# Isolated direction-constrained lower-body experiment. The existing compact
# upper-body pose is retained; no production animation resources are replaced.
const SEGMENTS := [["LeftUpLeg", "LeftLeg"], ["LeftLeg", "LeftFoot"], ["LeftFoot", "LeftToeBase"], ["RightUpLeg", "RightLeg"], ["RightLeg", "RightFoot"], ["RightFoot", "RightToeBase"]]

# Profile-specific inputs are separate from the normalized recorded motion.
# An alternate model must supply its own compatible stance library.
const DEFAULT_PROFILE := {"character_id": "swat_operator", "stance_id": "standing_ready", "model": "mobile-balanced.glb", "stance_library": "retargeted_swat_library.res", "stance_clip": "idle", "height_m": 1.80, "output": "accad_target_pilot.res", "bone_aliases": {}}

# Stance overlay amplitudes control motion, not the character's dimensions.
# Arms remain restrained by default for an equipment-ready pose.
const MOTION_DEFAULTS := {"pelvis": 0.55, "torso": 0.60, "head": 0.25, "arms": 0.12}
func read_profile(args: PackedStringArray) -> Dictionary:
	var profile := DEFAULT_PROFILE.duplicate(true)
	if args.size() == 2:
		var supplied: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if not supplied is Dictionary:
			fail("Invalid character/stance profile JSON")
			return {}
		# Require a complete identity and asset binding rather than silently
		# borrowing the SWAT stance for a different character.
		for key in DEFAULT_PROFILE:
			if not supplied.has(key):
				fail("Missing character/stance profile field " + key)
				return {}
			profile[key] = supplied[key]
	for key in ["character_id", "stance_id", "model", "stance_library", "stance_clip", "output"]:
		if not profile[key] is String or String(profile[key]).strip_edges().is_empty():
			fail("Invalid profile string " + key)
			return {}
	for key in ["model", "stance_library", "output"]:
		var file := String(profile[key])
		if file.contains("/") or file.contains("\\") or file.contains(".."):
			fail("Profile paths must be fixture-local filenames")
			return {}
	if not (profile["height_m"] is float or profile["height_m"] is int) or not is_finite(float(profile["height_m"])) or float(profile["height_m"]) < 1.2 or float(profile["height_m"]) > 2.2:
		fail("Invalid profile target height")
		return {}
	if not profile["bone_aliases"] is Dictionary:
		fail("Invalid profile bone mapping")
		return {}
	if not String(profile["model"]).ends_with(".glb") or not String(profile["stance_library"]).ends_with(".res") or not String(profile["output"]).ends_with(".res") or profile["output"] == profile["stance_library"]:
		fail("Invalid model/library format or output collision")
		return {}
	profile["motion"] = MOTION_DEFAULTS.duplicate()
	if args.size() == 2:
		var settings: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		if settings.has("motion"):
			if not settings["motion"] is Dictionary:
				fail("Invalid stance motion settings")
				return {}
			for key in settings["motion"]:
				var value: Variant = settings["motion"][key]
				if not MOTION_DEFAULTS.has(key) or not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0 or float(value) > 1.0:
					fail("Invalid stance motion amplitude")
					return {}
				profile["motion"][key] = float(value)
	return profile

func profile_roles(rig: Skeleton3D, aliases: Dictionary) -> Dictionary:
	var found := {}
	for i in range(rig.get_bone_count()):
		var key := role(rig.get_bone_name(i))
		if aliases.has(key):
			continue
		if found.has(key):
			fail("Ambiguous rig role " + key)
		found[key] = i
	for key in aliases:
		if not aliases[key] is String or not key is String:
			fail("Invalid role alias")
			continue
		var index := rig.find_bone(String(aliases[key]))
		if index < 0:
			fail("Profile bone missing: " + String(key))
			continue
		found[key] = index
	var assigned := {}
	for key in REQUIRED + ["lefttoebase", "righttoebase"]:
		if not found.has(key):
			fail("Missing profile bone role " + key)
		elif assigned.has(found[key]):
			fail("Two required roles map to the same bone")
		else:
			assigned[found[key]] = true
	return found

func validate_stance(stance: Animation, rig: Skeleton3D, target_path: NodePath) -> bool:
	if stance == null or stance.length <= 0.0:
		return false
	var prefix := String(target_path) + ":"
	var rotations := 0
	for track in range(stance.get_track_count()):
		var path := String(stance.track_get_path(track))
		if not path.begins_with(prefix) or rig.find_bone(path.trim_prefix(prefix)) < 0:
			return false
		if stance.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			rotations += 1
	return rotations >= 15

func vec(raw: Array) -> Vector3:
	return Vector3(float(raw[0]), float(raw[1]), float(raw[2]))

func point(frame: Array, indices: Dictionary, name: String) -> Vector3:
	return vec(frame[int(indices[name])])

func aim_segment(rig: Skeleton3D, bone: int, child: int, direction: Vector3) -> float:
	var current := (rig.get_bone_global_pose(child).origin - rig.get_bone_global_pose(bone).origin).normalized()
	if current.length_squared() < 0.9 or direction.length_squared() < 0.9:
		return -1.0
	var desired := Quaternion(current, direction)
	var global_rotation := rig.get_bone_global_pose(bone).basis.orthonormalized()
	var parent := rig.get_bone_parent(bone)
	var parent_basis := Basis.IDENTITY
	if parent >= 0:
		parent_basis = rig.get_bone_global_pose(parent).basis.orthonormalized()
	rig.set_bone_pose_rotation(bone, (parent_basis.inverse() * Basis(desired) * global_rotation).get_rotation_quaternion())
	rig.force_update_all_bone_transforms()
	return (rig.get_bone_global_pose(child).origin - rig.get_bone_global_pose(bone).origin).normalized().dot(direction)

func bake_accad(data: Dictionary, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, target_path: NodePath, model: Node3D, mount: Node3D, profile: Dictionary) -> Animation:
	var frames: Array = data["positions_leg_lengths"]
	var joints: Array = data["joints"]
	var indices := {}
	for i in range(joints.size()):
		indices[joints[i]["name"]] = i
	for pair in SEGMENTS:
		for name in pair:
			if not indices.has(name) or not mapping.has(role(name)):
				fail("Missing ACCAD segment " + str(name))
				return null
	if not indices.has("Hips") or frames.size() < 3:
		fail("Missing ACCAD root or samples")
		return null
	var first: Array = frames[0]
	var last: Array = frames[-1]
	var x := point(first, indices, "RightUpLeg") - point(first, indices, "LeftUpLeg")
	x.y = 0.0
	x = x.normalized()
	if x.length_squared() < 0.9:
		fail("Degenerate source heading")
		return null
	var source_frame := Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized())
	var alignment := anatomical_frame(rig, mapping) * source_frame.inverse()
	var leg := 0.0
	for side in ["left", "right"]:
		leg += rig.get_bone_global_rest(int(mapping[side + "upleg"])).origin.distance_to(rig.get_bone_global_rest(int(mapping[side + "leg"])).origin)
		leg += rig.get_bone_global_rest(int(mapping[side + "leg"])).origin.distance_to(rig.get_bone_global_rest(int(mapping[side + "foot"])).origin)
	leg *= 0.5
	if leg <= 0.0001 or not is_finite(leg):
		fail("Invalid target leg length")
		return null
	var hips: int = mapping["hips"]
	var start := point(first, indices, "Hips")
	var displacement := point(last, indices, "Hips") - start
	var horizontal_travel := Vector3(displacement.x, 0.0, displacement.z)
	var clip := Animation.new()
	var dt := float(data["frame_time"])
	clip.length = float(frames.size() - 1) * dt
	# Keep the genuine last sample; inspect the seam before enabling looping.
	clip.loop_mode = Animation.LOOP_NONE
	var tracks: Array[int] = []
	for i in range(rig.get_bone_count()):
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath(str(target_path) + ":" + String(rig.get_bone_name(i))))
		tracks.append(track)
	var position_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(position_track, NodePath(str(target_path) + ":" + String(rig.get_bone_name(hips))))
	var lowest_dot := 1.0
	var floor_min := INF
	var floor_max := -INF
	var pelvis_min := INF
	var pelvis_max := -INF
	for step in range(frames.size()):
		var frame: Array = frames[step]
		var fraction := float(step) / float(frames.size() - 1)
		reset_pose(rig)
		player.play(StringName(profile["stance_clip"]))
		player.seek(0.0, true)
		rig.force_update_all_bone_transforms()
		var pelvis := alignment * (point(frame, indices, "Hips") - start - horizontal_travel * fraction) * leg
		var parent := rig.get_bone_parent(hips)
		var parent_basis := Basis.IDENTITY
		if parent >= 0:
			parent_basis = rig.get_bone_global_pose(parent).basis
		rig.set_bone_pose_position(hips, rig.get_bone_pose_position(hips) + parent_basis.inverse() * pelvis)
		rig.force_update_all_bone_transforms()
		pelvis_min = minf(pelvis_min, pelvis.y)
		pelvis_max = maxf(pelvis_max, pelvis.y)
		for pair in SEGMENTS:
			var a: String = pair[0]
			var b: String = pair[1]
			var direction := (alignment * (point(frame, indices, b) - point(frame, indices, a))).normalized()
			lowest_dot = minf(lowest_dot, aim_segment(rig, int(mapping[role(a)]), int(mapping[role(b)]), direction))
		for i in range(rig.get_bone_count()):
			var rotation := rig.get_bone_pose_rotation(i)
			if not rotation.is_finite() or not rig.get_bone_global_pose(i).is_finite():
				fail("Nonfinite ACCAD target pose")
				return null
			if i != hips and rig.get_bone_pose_position(i).distance_to(rig.get_bone_rest(i).origin) > 0.0001:
				fail("Unexpected non-pelvis translation")
				return null
			clip.rotation_track_insert_key(tracks[i], step * dt, rotation)
		clip.position_track_insert_key(position_track, step * dt, rig.get_bone_pose_position(hips))
		if step % 5 == 0 or step == frames.size() - 1:
			var bottom := posed_bottom(model, mount)
			if not is_finite(bottom):
				fail("Invalid deformed ACCAD mesh")
				return null
			floor_min = minf(floor_min, bottom)
			floor_max = maxf(floor_max, bottom)
	if lowest_dot < 0.995:
		fail("Target failed source segment-direction fidelity")
		return null
	var travel := rig.global_transform.basis * (alignment * horizontal_travel * leg)
	var report := {"mode": data["mode"], "source_sha256": data["source_sha256"], "frames": frames.size(), "duration": clip.length, "min_segment_direction_dot": lowest_dot, "pelvis_y_span_rig_units": pelvis_max - pelvis_min, "floor_min_m": floor_min, "floor_max_m": floor_max, "travel_m": str(travel), "source_metrics": data["metrics"], "status": "direction fidelity only; twist, contact, looping and device acceptance pending"}
	report["character_id"] = profile["character_id"]
	report["stance_id"] = profile["stance_id"]
	report["target_height_m"] = profile["height_m"]
	report["stance_clip"] = profile["stance_clip"]
	clip.set_meta("accad_pilot", report)
	clip.set_meta("accad_travel", Vector3(travel.x, 0.0, travel.z))
	print("ACCAD_TARGET ", JSON.stringify(report))
	return clip

# Preserve measured pelvis motion, correcting only its vertical floor error.
# Use the existing pelvis position track rather than adding a competing track.
func ground_pilot(clip: Animation, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D) -> bool:
	var hips: int = mapping["hips"]
	var track := -1
	for i in range(clip.get_track_count()):
		if clip.track_get_type(i) == Animation.TYPE_POSITION_3D:
			track = i
	if track < 0:
		return false
	var key_count := clip.track_get_key_count(track)
	var offsets: Array[Vector3] = []
	var before := 0.0
	player.stop()
	player.clear_caches()
	for i in range(key_count):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(clip.track_get_key_time(track, i), true)
		rig.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom) or absf(bottom) > 0.12:
			return false
		before = maxf(before, absf(bottom))
		var parent := rig.get_bone_parent(hips)
		var parent_basis := rig.global_transform.basis
		if parent >= 0:
			parent_basis *= rig.get_bone_global_pose(parent).basis
		var original: Vector3 = clip.track_get_key_value(track, i)
		offsets.append(original + parent_basis.inverse() * Vector3(0.0, -bottom, 0.0))
	for i in range(key_count):
		clip.track_set_key_value(track, i, offsets[i])
	player.stop()
	player.clear_caches()
	var after := 0.0
	for i in range((key_count - 1) * 2 + 1):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(clip.length * float(i) / float((key_count - 1) * 2), true)
		rig.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom):
			return false
		after = maxf(after, absf(bottom))
	var result := {"before_max_m": before, "after_max_m": after, "samples": (key_count - 1) * 2 + 1}
	clip.set_meta("accad_grounding", result)
	print("ACCAD_GROUND ", JSON.stringify(result))
	return after <= 0.035 and after <= before + 0.001

# Separate experimental cycle closure from the genuine one-shot capture.
# Reject large discrepancies rather than hiding them with an abrupt reset.
# Diagnose contact drift in translated actor space, not a stationary walk.
# Low-toe height is a contact proxy, not a force-plate measurement.
func measure_loop_contact(clip: Animation, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, fixed_contacts: Dictionary = {}) -> Dictionary:
	# The caller keeps the grounded candidate registered as "pilot".
	# Never remove the assigned animation or switch temporary names mid-sample.
	if not player.has_animation(&"pilot") or player.get_animation(&"pilot") != clip:
		return {}
	player.stop()
	player.clear_caches()
	var count := 72
	var dt := clip.length / float(count)
	var travel: Vector3 = clip.get_meta("accad_travel", Vector3.ZERO)
	var velocity := travel / clip.length
	var frames: Array[Array] = []
	var lows := [INF, INF]
	for index in range(count + 1):
		reset_pose(rig)
		player.play(&"pilot")
		if player.current_animation != "pilot":
			return {}
		player.seek(float(index) * dt, true)
		rig.force_update_all_bone_transforms()
		var toes: Array[Vector3] = []
		for side in ["left", "right"]:
			var toe := rig.global_transform * rig.get_bone_global_pose(int(mapping[side + "toebase"])).origin
			toes.append(toe)
			var slot := toes.size() - 1
			lows[slot] = minf(lows[slot], toe.y)
		frames.append(toes)
	player.stop()
	var report := {}
	for side in range(2):
		var sum_squared := 0.0
		var peak := 0.0
		var contact_count := 0
		var mask: Array[int] = []
		var key := "left" if side == 0 else "right"
		for index in range(count):
			var a: Vector3 = frames[index][side]
			var b: Vector3 = frames[index + 1][side]
			if fixed_contacts.has(key):
				if not fixed_contacts[key].has(index):
					continue
			elif maxf(a.y, b.y) > float(lows[side]) + 0.025:
				continue
			mask.append(index)
			var drift := b - a + velocity * dt
			drift.y = 0.0
			var speed := drift.length() / dt
			sum_squared += speed * speed
			peak = maxf(peak, speed)
			contact_count += 1
		var start: Vector3 = frames[0][side]
		var next: Vector3 = frames[1][side]
		var end: Vector3 = frames[count][side]
		var previous: Vector3 = frames[count - 1][side]
		var jump := ((next - start) - (end - previous)).length() / dt
		report[key] = {"contact_indices": mask, "low_toe_steps": contact_count, "horizontal_drift_rms_mps": sqrt(sum_squared / float(maxi(1, contact_count))), "horizontal_drift_peak_mps": peak, "seam_velocity_jump_mps": jump}
		if contact_count < 2 or not is_finite(peak) or not is_finite(jump) or not is_finite(sum_squared):
			return {}
	report["mode"] = clip.get_meta("accad_pilot", {}).get("mode", "")
	report["status"] = "diagnostic only; low-toe contact proxy, no drift correction or approval"
	return report

# Retain the original clip if a bounded rotation-only trial does not improve
# the same low-toe contact samples. Target offsets are calculated in metres
# from recorded travel, never from a fixed SWAT step length.
func trial_contact_correction(clip: Animation, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D, before: Dictionary, shift_limit: float = 0.06) -> Dictionary:
	var result := {"accepted": false, "mode": before.get("mode", ""), "reason": "", "max_shift_m": 0.0}
	var feet: Array[int] = [int(mapping["leftfoot"]), int(mapping["rightfoot"])]
	var toes: Array[int] = [int(mapping["lefttoebase"]), int(mapping["righttoebase"])]
	var tracks := {}
	var saved := {}
	var corrected := {}
	for side in range(2):
		var bone := feet[side]
		for link in range(3):
			var suffix := ":" + String(rig.get_bone_name(bone))
			for track in range(clip.get_track_count()):
				if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(track)).ends_with(suffix):
					tracks[bone] = track
					saved[bone] = []
					corrected[bone] = []
					for k in range(clip.track_get_key_count(track)):
						saved[bone].append(clip.track_get_key_value(track, k))
					break
			bone = rig.get_bone_parent(bone)
	if tracks.size() != 6:
		result["reason"] = "missing leg tracks"
		return result
	var count := clip.track_get_key_count(int(tracks[feet[0]])) - 1
	if count < 3:
		result["reason"] = "insufficient source keys"
		return result
	for bone in tracks:
		if clip.track_get_key_count(int(tracks[bone])) != count + 1:
			result["reason"] = "inconsistent leg track sampling"
			return result
	var dt := clip.length / float(count)
	var travel: Vector3 = clip.get_meta("accad_travel", Vector3.ZERO)
	var velocity := travel / clip.length
	var samples: Array[Dictionary] = []
	var lows := Vector2(INF, INF)
	for i in range(count):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(i * dt, true)
		rig.force_update_all_bone_transforms()
		var points: Array[Vector3] = []
		var heights: Array[float] = []
		for side in range(2):
			var toe := rig.global_transform * rig.get_bone_global_pose(toes[side]).origin
			points.append(toe)
			heights.append(toe.y)
			lows[side] = minf(lows[side], toe.y)
		samples.append({"points": points, "heights": heights})
	var weights: Array[Vector2] = []
	for sample_value in samples:
		var heights: Array = sample_value["heights"]
		weights.append(Vector2(1.0 - smoothstep(0.015, 0.045, float(heights[0]) - lows.x), 1.0 - smoothstep(0.015, 0.045, float(heights[1]) - lows.y)))
	var max_shift := 0.0
	for i in range(count):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(i * dt, true)
		rig.force_update_all_bone_transforms()
		for side in range(2):
			var foot := feet[side]
			var offset := support_offset(samples, weights, i, side, Vector2(velocity.x, velocity.z), dt).limit_length(shift_limit)
			if offset.length() < 0.0001:
				continue
			var old := rig.global_transform * rig.get_bone_global_pose(foot).origin
			var goal := old + Vector3(offset.x, 0.0, offset.y)
			var chain: Array[int] = [foot, rig.get_bone_parent(foot), rig.get_bone_parent(rig.get_bone_parent(foot))]
			var rotations: Array[Quaternion] = []
			for bone in chain:
				rotations.append(rig.get_bone_pose_rotation(bone))
			var solved := Feet.correct_chain(rig, foot, goal)
			var actual := rig.global_transform * rig.get_bone_global_pose(foot).origin
			if not solved or not actual.is_finite() or actual.distance_to(goal) > 0.012 or absf(actual.y - old.y) > 0.006 or actual.distance_to(old) > shift_limit + 0.005:
				for k in range(chain.size()):
					rig.set_bone_pose_rotation(chain[k], rotations[k])
				rig.force_update_all_bone_transforms()
			else:
				max_shift = maxf(max_shift, actual.distance_to(old))
		for bone in tracks:
			corrected[bone].append(rig.get_bone_pose_rotation(int(bone)))
	player.stop()
	for bone in tracks:
		for k in range(count + 1):
			clip.track_set_key_value(int(tracks[bone]), k, corrected[bone][k % count])
	player.clear_caches()
	var fixed := {"left": before["left"]["contact_indices"], "right": before["right"]["contact_indices"]}
	var after := measure_loop_contact(clip, rig, mapping, player, fixed)
	var floor_error := 0.0
	for i in range(count * 2 + 1):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(clip.length * float(i) / float(count * 2), true)
		rig.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom):
			floor_error = INF
			break
		floor_error = maxf(floor_error, absf(bottom))
	result["max_shift_m"] = max_shift
	result["trial_floor_error_m"] = floor_error if is_finite(floor_error) else -1.0
	var improved := not after.is_empty() and floor_error <= 0.035 and max_shift > 0.0001
	var total_before := 0.0
	var total_after := 0.0
	for side in ["left", "right"]:
		var baseline: Dictionary = before[side]
		var previous := float(baseline["horizontal_drift_rms_mps"])
		result[side + "_before_mps"] = previous
		if after.is_empty():
			continue
		var measured: Dictionary = after[side]
		var current := float(measured["horizontal_drift_rms_mps"])
		result[side + "_trial_mps"] = current
		total_before += previous * previous
		total_after += current * current
		if current > previous * 1.02 + 0.001 or float(measured["seam_velocity_jump_mps"]) > float(baseline["seam_velocity_jump_mps"]) + 0.15:
			improved = false
	improved = improved and total_after < total_before * 0.98
	player.stop()
	if improved:
		result["accepted"] = true
		result["reason"] = "fixed-mask drift improved within correction limits"
	else:
		for bone in tracks:
			for k in range(count + 1):
				clip.track_set_key_value(int(tracks[bone]), k, saved[bone][k])
		result["reason"] = "trial rejected; original rotations restored"
	player.clear_caches()
	return result

# BVH matrices are row-major; Godot Basis takes column vectors.
func captured_basis(rows: Array) -> Basis:
	return Basis(Vector3(float(rows[0][0]), float(rows[1][0]), float(rows[2][0])),
		Vector3(float(rows[0][1]), float(rows[1][1]), float(rows[2][1])),
		Vector3(float(rows[0][2]), float(rows[1][2]), float(rows[2][2]))).orthonormalized()

func projected_normal(up: Vector3, axis: Vector3) -> Vector3:
	return (up - axis * up.dot(axis)).normalized()

func set_global_rotation(rig: Skeleton3D, bone: int, desired: Basis) -> void:
	var parent := rig.get_bone_parent(bone)
	var local := desired
	if parent >= 0:
		local = rig.get_bone_global_pose(parent).basis.orthonormalized().inverse() * desired
	rig.set_bone_pose_rotation(bone, local.orthonormalized().get_rotation_quaternion())
	rig.force_update_all_bone_transforms()

# Orientation trial uses captured foot rotations, not an invented universal
# boot angle. Retain target rest-axis calibration and original segment lengths.
func trial_foot_orientation(clip: Animation, data: Dictionary, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D, before: Dictionary) -> Dictionary:
	var result := {"accepted": false, "reason": "", "max_ankle_twist_deg": 0.0, "max_toe_pitch_deg": 0.0, "mode": data["mode"]}
	var frames: Array = data["global_rotation_matrices"]
	var positions: Array = data["positions_leg_lengths"]
	var joints: Array = data["joints"]
	var indices := {}
	for i in range(joints.size()):
		indices[joints[i]["name"]] = i
	var count := frames.size() - 1
	if count < 3 or positions.size() != frames.size():
		result["reason"] = "invalid source orientation samples"
		return result
	var x := point(positions[0], indices, "RightUpLeg") - point(positions[0], indices, "LeftUpLeg")
	x.y = 0.0
	x = x.normalized()
	var alignment := anatomical_frame(rig, mapping) * Basis(x, Vector3.UP, x.cross(Vector3.UP).normalized()).inverse()
	var tracks := {}
	var saved := {}
	var corrected := {}
	var calibration := {}
	for side in ["Left", "Right"]:
		var foot: int = mapping[side.to_lower() + "foot"]
		var toe: int = mapping[side.to_lower() + "toebase"]
		var source_foot: int = indices[side + "Foot"]
		var source_toe: int = indices[side + "ToeBase"]
		var source_forward := vec(joints[source_toe]["offset"]).normalized()
		var source_up := projected_normal(Vector3.UP, source_forward)
		var target_forward := (rig.get_bone_global_rest(toe).origin - rig.get_bone_global_rest(foot).origin).normalized()
		var target_up := projected_normal(anatomical_frame(rig, mapping).y, target_forward)
		if minf(source_up.length_squared(), target_up.length_squared()) < 0.9:
			result["reason"] = "degenerate foot axis calibration"
			return result
		calibration[foot] = {"source_foot": source_foot, "source_toe": source_toe, "source_forward": source_forward, "source_up": source_up, "target_local_up": rig.get_bone_global_rest(foot).basis.orthonormalized().inverse() * target_up}
		for bone in [foot, toe]:
			var suffix := ":" + String(rig.get_bone_name(bone))
			for track in range(clip.get_track_count()):
				if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(track)).ends_with(suffix):
					if clip.track_get_key_count(track) != count + 1:
						result["reason"] = "orientation key count mismatch"
						return result
					tracks[bone] = track
					saved[bone] = []
					corrected[bone] = []
					for k in range(count + 1):
						saved[bone].append(clip.track_get_key_value(track, k))
					break
	if tracks.size() != 4:
		result["reason"] = "missing ankle or toe rotation track"
		return result
	var error_before := 0.0
	var error_after := 0.0
	var max_twist := 0.0
	var max_pitch := 0.0
	var dt := clip.length / float(count)
	for k in range(count):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(k * dt, true)
		rig.force_update_all_bone_transforms()
		for side in ["left", "right"]:
			var foot: int = mapping[side + "foot"]
			var toe: int = mapping[side + "toebase"]
			var cal: Dictionary = calibration[foot]
			var captured_foot := captured_basis(frames[k][int(cal["source_foot"])])
			var captured_toe := captured_basis(frames[k][int(cal["source_toe"])])
			var source_up: Vector3 = cal["source_up"]
			var source_forward: Vector3 = cal["source_forward"]
			var target_local_up: Vector3 = cal["target_local_up"]
			var foot_basis := rig.get_bone_global_pose(foot).basis.orthonormalized()
			var axis := (rig.get_bone_global_pose(toe).origin - rig.get_bone_global_pose(foot).origin).normalized()
			var current_up := projected_normal(foot_basis * target_local_up, axis)
			var desired_up := projected_normal(alignment * captured_foot * source_up, axis)
			if minf(current_up.length_squared(), desired_up.length_squared()) < 0.9:
				result["reason"] = "degenerate orientation sample"
				return result
			var angle := current_up.signed_angle_to(desired_up, axis)
			var correction := clampf(angle, -deg_to_rad(12.0), deg_to_rad(12.0))
			# Preserve the ankle-to-toe direction while changing axial twist.
			set_global_rotation(rig, foot, Basis(axis, correction) * foot_basis)
			error_before += angle * angle
			error_after += (angle - correction) * (angle - correction)
			max_twist = maxf(max_twist, absf(rad_to_deg(correction)))
			# Toe flex is measured relative to the captured ankle, not world up.
			var relative := captured_foot.inverse() * captured_toe
			var flexed := relative * source_forward
			var pitch := clampf(atan2(flexed.dot(source_up), flexed.dot(source_forward)), -deg_to_rad(10.0), deg_to_rad(10.0))
			var sole_up := projected_normal(rig.get_bone_global_pose(foot).basis.orthonormalized() * target_local_up, axis)
			var lateral := axis.cross(sole_up).normalized()
			if lateral.length_squared() > 0.9:
				set_global_rotation(rig, toe, Basis(lateral, pitch) * rig.get_bone_global_pose(toe).basis.orthonormalized())
				max_pitch = maxf(max_pitch, absf(rad_to_deg(pitch)))
		for bone in tracks:
			corrected[bone].append(rig.get_bone_pose_rotation(int(bone)))
	player.stop()
	for bone in tracks:
		for k in range(count + 1):
			clip.track_set_key_value(int(tracks[bone]), k, corrected[bone][k % count])
	player.clear_caches()
	var fixed := {"left": before["left"]["contact_indices"], "right": before["right"]["contact_indices"]}
	var after := measure_loop_contact(clip, rig, mapping, player, fixed)
	var floor_error := 0.0
	for k in range(count * 2 + 1):
		reset_pose(rig)
		player.play(&"pilot")
		player.seek(clip.length * float(k) / float(count * 2), true)
		rig.force_update_all_bone_transforms()
		var bottom := posed_bottom(model, mount)
		if not is_finite(bottom):
			floor_error = INF
			break
		floor_error = maxf(floor_error, absf(bottom))
	result["max_ankle_twist_deg"] = max_twist
	result["max_toe_pitch_deg"] = max_pitch
	result["orientation_before_rms_deg"] = rad_to_deg(sqrt(error_before / float(count * 2)))
	result["orientation_trial_rms_deg"] = rad_to_deg(sqrt(error_after / float(count * 2)))
	result["trial_floor_error_m"] = floor_error if is_finite(floor_error) else -1.0
	var accepted := not after.is_empty() and floor_error <= 0.035 and error_after < error_before * 0.98
	for side in ["left", "right"]:
		if after.is_empty():
			break
		var old := float(before[side]["horizontal_drift_rms_mps"])
		var measured := float(after[side]["horizontal_drift_rms_mps"])
		result[side + "_before_mps"] = old
		result[side + "_trial_mps"] = measured
		if measured > old * 1.02 + 0.001 or float(after[side]["seam_velocity_jump_mps"]) > float(before[side]["seam_velocity_jump_mps"]) + 0.15:
			accepted = false
	player.stop()
	if accepted:
		result["accepted"] = true
		result["reason"] = "captured orientation improved within contact and floor limits"
	else:
		for bone in tracks:
			for k in range(count + 1):
				clip.track_set_key_value(int(tracks[bone]), k, saved[bone][k])
		result["reason"] = "orientation trial rejected; previous rotations restored"
	player.clear_caches()
	return result

# A phase-relative rotation overlay retains the authored stance's mean pose.
# Source-local rotation deltas avoid applying pelvis movement twice.
func source_local_basis(frame: Array, joints: Array, index: int) -> Basis:
	var value := captured_basis(frame[index])
	var parent: int = joints[index]["parent"]
	if parent >= 0:
		value = captured_basis(frame[parent]).inverse() * value
	return value.orthonormalized()

func contact_guard(before: Dictionary, after: Dictionary) -> bool:
	if after.is_empty():
		return false
	for side in ["left", "right"]:
		var previous := float(before[side]["horizontal_drift_rms_mps"])
		if float(after[side]["horizontal_drift_rms_mps"]) > previous * 1.02 + 0.001:
			return false
		if float(after[side]["seam_velocity_jump_mps"]) > float(before[side]["seam_velocity_jump_mps"]) + 0.15:
			return false
	return true

func fixed_contact_mask(contact: Dictionary) -> Dictionary:
	return {"left": contact["left"]["contact_indices"], "right": contact["right"]["contact_indices"]}

# Try pelvis, spine, head and arm motion together; fallback to upper body
# only if the pelvis overlay cannot preserve the already corrected feet.
func trial_body_motion(clip: Animation, data: Dictionary, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D, before: Dictionary, profile: Dictionary) -> Dictionary:
	var result := {"accepted": false, "reason": "", "mode": data["mode"], "max_delta_deg": 0.0, "pelvis_applied": false, "motion": profile["motion"]}
	var frames: Array = data["global_rotation_matrices"]
	var joints: Array = data["joints"]
	var positions: Array = data["positions_leg_lengths"]
	var count := frames.size() - 1
	if count < 3:
		result["reason"] = "missing body capture"
		return result
	var indices := {}
	for i in range(joints.size()):
		indices[role(joints[i]["name"])] = i
	var source_lateral := vec(positions[0][int(indices["rightupleg"])]) - vec(positions[0][int(indices["leftupleg"])])
	source_lateral.y = 0.0
	source_lateral = source_lateral.normalized()
	var alignment := anatomical_frame(rig, mapping) * Basis(source_lateral, Vector3.UP, source_lateral.cross(Vector3.UP).normalized()).inverse()
	var groups := {"hips": "pelvis", "spine": "torso", "spine1": "torso", "spine2": "torso", "neck": "head", "head": "head", "leftarm": "arms", "rightarm": "arms", "leftforearm": "arms", "rightforearm": "arms"}
	var body := {}
	var tracks := {}
	var original := {}
	for bone in range(rig.get_bone_count()):
		var suffix := ":" + String(rig.get_bone_name(bone))
		for track in range(clip.get_track_count()):
			if clip.track_get_type(track) == Animation.TYPE_ROTATION_3D and String(clip.track_get_path(track)).ends_with(suffix):
				if clip.track_get_key_count(track) != count + 1:
					result["reason"] = "body key count mismatch"
					return result
				tracks[bone] = track
				original[bone] = []
				for k in range(count + 1):
					original[bone].append(clip.track_get_key_value(track, k))
				break
	for key in groups:
		if not indices.has(key) or not mapping.has(key):
			continue
		var bone: int = mapping[key]
		var source: int = indices[key]
		var group: String = groups[key]
		var reference := source_local_basis(frames[0], joints, source)
		var parent: int = joints[source]["parent"]
		var source_parent := Basis.IDENTITY if parent < 0 else captured_basis(frames[0][parent])
		var target_parent := rig.get_bone_parent(bone)
		var target_basis := Basis.IDENTITY if target_parent < 0 else rig.get_bone_global_rest(target_parent).basis.orthonormalized()
		var conversion := target_basis.inverse() * alignment * source_parent
		body[bone] = {"source": source, "reference": reference, "conversion": conversion, "group": group, "weight": float(profile["motion"][group])}
	if body.size() < 2 or tracks.size() != rig.get_bone_count():
		result["reason"] = "insufficient mapped body tracks"
		return result
	var dt := clip.length / float(count)
	for include_pelvis in [true, false]:
		var baked := {}
		for bone in tracks:
			baked[bone] = []
		var maximum := 0.0
		var max_foot_error := 0.0
		for k in range(count):
			reset_pose(rig)
			player.play(&"pilot")
			player.seek(k * dt, true)
			rig.force_update_all_bone_transforms()
			var feet := {}
			for side in ["left", "right"]:
				var foot: int = mapping[side + "foot"]
				feet[foot] = rig.get_bone_global_pose(foot)
			for bone in range(rig.get_bone_count()):
				if not body.has(bone):
					continue
				var item: Dictionary = body[bone]
				if item["group"] == "pelvis" and not include_pelvis:
					continue
				var reference: Basis = item["reference"]
				var conversion: Basis = item["conversion"]
				var delta := conversion * source_local_basis(frames[k], joints, int(item["source"])) * reference.inverse() * conversion.inverse()
				var rotation := delta.orthonormalized().get_rotation_quaternion().normalized()
				if rotation.w < 0.0:
					rotation = -rotation
				var angle := Quaternion.IDENTITY.angle_to(rotation)
				var cap := deg_to_rad(8.0 if item["group"] == "pelvis" else 12.0)
				var phase := float(k) / float(count)
				var seam_weight := smoothstep(0.0, 0.15, minf(phase, 1.0 - phase))
				var weight := minf(float(item["weight"]), cap / maxf(angle, 0.0001)) * seam_weight
				var applied := Quaternion.IDENTITY.slerp(rotation, weight).normalized()
				rig.set_bone_pose_rotation(bone, (applied * rig.get_bone_pose_rotation(bone)).normalized())
				maximum = maxf(maximum, rad_to_deg(Quaternion.IDENTITY.angle_to(applied)))
			rig.force_update_all_bone_transforms()
			if include_pelvis and body.has(int(mapping["hips"])) and k > 0:
				for foot in feet:
					var old: Transform3D = feet[foot]
					var goal := rig.global_transform * old.origin
					var solved := Feet.correct_chain(rig, int(foot), goal)
					if not solved:
						max_foot_error = maxf(max_foot_error, 1.0)
					set_global_rotation(rig, int(foot), old.basis.orthonormalized())
					max_foot_error = maxf(max_foot_error, (rig.global_transform * rig.get_bone_global_pose(int(foot)).origin).distance_to(goal))
			for bone in tracks:
				baked[bone].append(rig.get_bone_pose_rotation(int(bone)))
		player.stop()
		for bone in tracks:
			for k in range(count + 1):
				clip.track_set_key_value(int(tracks[bone]), k, baked[bone][k % count])
		player.clear_caches()
		var after := measure_loop_contact(clip, rig, mapping, player, fixed_contact_mask(before))
		var floor_error := 0.0
		for k in range(count * 2 + 1):
			reset_pose(rig)
			player.play(&"pilot")
			player.seek(clip.length * float(k) / float(count * 2), true)
			rig.force_update_all_bone_transforms()
			var bottom := posed_bottom(model, mount)
			if not is_finite(bottom):
				floor_error = INF
				break
			floor_error = maxf(floor_error, absf(bottom))
		player.stop()
		result["max_delta_deg"] = maximum
		result["max_foot_error_m"] = max_foot_error
		result["trial_floor_error_m"] = floor_error if is_finite(floor_error) else -1.0
		if maximum > 0.1 and max_foot_error <= 0.012 and floor_error <= 0.035 and contact_guard(before, after):
			result["accepted"] = true
			result["pelvis_applied"] = include_pelvis
			result["reason"] = "captured body motion retained within contact limits"
			return result
		for bone in tracks:
			for k in range(count + 1):
				clip.track_set_key_value(int(tracks[bone]), k, original[bone][k])
		player.clear_caches()
	result["reason"] = "body overlay rejected; previous loop retained"
	return result

# Align measured travel to the target rest foot heading only if the same
# contact mask demonstrates no substantial regression. No forced yaw.
func trial_straight_heading(clip: Animation, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D, before: Dictionary) -> Dictionary:
	var travel: Vector3 = clip.get_meta("accad_travel", Vector3.ZERO)
	var forward := Vector3.ZERO
	for side in ["left", "right"]:
		forward += rig.global_transform.basis * (rig.get_bone_global_rest(int(mapping[side + "toebase"])).origin - rig.get_bone_global_rest(int(mapping[side + "foot"])).origin)
	forward.y = 0.0
	forward = forward.normalized()
	var result := {"accepted": false, "reason": "", "before_lateral_m": 0.0, "after_lateral_m": 0.0, "additional_support": {}, "contact_recalibrated": false}
	if forward.length_squared() < 0.9 or travel.length() < 0.05:
		result["reason"] = "invalid heading"
		return result
	var projected := forward * travel.dot(forward)
	var lateral := (travel - projected).length()
	result["before_lateral_m"] = lateral
	result["after_lateral_m"] = lateral
	if projected.length() < 0.05 or lateral < 0.001 or projected.length() < travel.length() * 0.85:
		result["reason"] = "heading correction outside useful range"
		return result
	# Preserve every original rotation key before changing travel. A second
	# small IK pass may compensate for the changed horizontal velocity.
	var saved := {}
	for track in range(clip.get_track_count()):
		if clip.track_get_type(track) != Animation.TYPE_ROTATION_3D:
			continue
		var values: Array[Quaternion] = []
		for k in range(clip.track_get_key_count(track)):
			values.append(clip.track_get_key_value(track, k))
		saved[track] = values
	clip.set_meta("accad_travel", projected)
	var after := measure_loop_contact(clip, rig, mapping, player, fixed_contact_mask(before))
	if not after.is_empty() and not contact_guard(before, after):
		var recalibrated := trial_contact_correction(clip, rig, mapping, player, model, mount, after, 0.03)
		result["additional_support"] = recalibrated
		result["contact_recalibrated"] = bool(recalibrated.get("accepted", false))
		after = measure_loop_contact(clip, rig, mapping, player, fixed_contact_mask(before))
	if contact_guard(before, after):
		result["accepted"] = true
		result["after_lateral_m"] = 0.0
		result["reason"] = "straight travel accepted with contact preserved"
		if bool(result["contact_recalibrated"]):
			var support: Dictionary = result["additional_support"]
			result["trial_floor_error_m"] = support["trial_floor_error_m"]
	else:
		player.stop()
		for track in saved:
			var keys: Array = saved[track]
			for k in range(keys.size()):
				clip.track_set_key_value(int(track), k, keys[k])
		player.clear_caches()
		clip.set_meta("accad_travel", travel)
		result["reason"] = "heading and contact recalibration rejected; previous motion restored"
		result["contact_recalibrated"] = false
		# Refine residual sliding at the original heading instead, using the
		# identical contact mask and smaller additional displacement limit.
		var refinement := trial_contact_correction(clip, rig, mapping, player, model, mount, before, 0.03)
		result["residual_support"] = refinement
		if bool(refinement.get("accepted", false)):
			result["trial_floor_error_m"] = refinement["trial_floor_error_m"]
	return result

func try_loop(source: Animation, data: Dictionary, profile: Dictionary, rig: Skeleton3D, mapping: Dictionary, player: AnimationPlayer, model: Node3D, mount: Node3D) -> Animation:
	var candidate := source.duplicate(true) as Animation
	var largest_angle := 0.0
	var largest_position := 0.0
	var hips: int = mapping["hips"]
	var parent := rig.get_bone_parent(hips)
	var parent_basis := rig.global_transform.basis
	if parent >= 0:
		parent_basis *= rig.get_bone_global_pose(parent).basis
	for track in range(candidate.get_track_count()):
		var count := candidate.track_get_key_count(track)
		if count < 2:
			return null
		if candidate.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var first: Quaternion = candidate.track_get_key_value(track, 0)
			var last: Quaternion = candidate.track_get_key_value(track, count - 1)
			largest_angle = maxf(largest_angle, rad_to_deg(first.angle_to(last)))
		elif candidate.track_get_type(track) == Animation.TYPE_POSITION_3D:
			var first: Vector3 = candidate.track_get_key_value(track, 0)
			var last: Vector3 = candidate.track_get_key_value(track, count - 1)
			largest_position = maxf(largest_position, (parent_basis * (last - first)).length())
	var report := {"mode": source.get_meta("accad_pilot", {}).get("mode", ""), "max_raw_rotation_deg": largest_angle, "max_raw_pelvis_seam_m": largest_position, "accepted": false}
	if largest_angle > 35.0 or largest_position > 0.07:
		report["reason"] = "source endpoint mismatch outside correction budget"
		source.set_meta("accad_loop_trial", report)
		print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
		return null
	# Blend both ends toward a common midpoint, with a smooth falloff over
	# 20% of each end. Mid-cycle samples retain their recorded values.
	for track in range(candidate.get_track_count()):
		var count := candidate.track_get_key_count(track)
		var kind := candidate.track_get_type(track)
		var first: Variant = candidate.track_get_key_value(track, 0)
		var last: Variant = candidate.track_get_key_value(track, count - 1)
		var midpoint: Variant
		if kind == Animation.TYPE_ROTATION_3D:
			var first_rotation: Quaternion = first
			var last_rotation: Quaternion = last
			midpoint = first_rotation.slerp(last_rotation, 0.5).normalized()
		elif kind == Animation.TYPE_POSITION_3D:
			var first_position: Vector3 = first
			var last_position: Vector3 = last
			midpoint = first_position.lerp(last_position, 0.5)
		else:
			return null
		for index in range(count):
			var phase := candidate.track_get_key_time(track, index) / candidate.length
			var edge := minf(phase, 1.0 - phase)
			var weight := 1.0 - smoothstep(0.0, 0.2, edge)
			if weight <= 0.0:
				continue
			var original: Variant = candidate.track_get_key_value(track, index)
			var corrected: Variant
			if kind == Animation.TYPE_ROTATION_3D:
				var rotation: Quaternion = original
				var target_rotation: Quaternion = midpoint
				corrected = rotation.slerp(target_rotation, weight).normalized()
			else:
				var position: Vector3 = original
				var target_position: Vector3 = midpoint
				corrected = position.lerp(target_position, weight)
			candidate.track_set_key_value(track, index, corrected)
	var library := player.get_animation_library(&"")
	library.add_animation(&"pilot", candidate)
	var grounded := ground_pilot(candidate, rig, mapping, player, model, mount)
	var contact := measure_loop_contact(candidate, rig, mapping, player) if grounded else {}
	if not contact.is_empty():
		var support := trial_contact_correction(candidate, rig, mapping, player, model, mount, contact)
		candidate.set_meta("accad_support_trial", support)
		print("ACCAD_SUPPORT_TRIAL ", JSON.stringify(support))
		if bool(support.get("accepted", false)):
			contact = measure_loop_contact(candidate, rig, mapping, player, fixed_contact_mask(contact))
			var ground: Dictionary = candidate.get_meta("accad_grounding", {})
			ground["after_max_m"] = support["trial_floor_error_m"]
			candidate.set_meta("accad_grounding", ground)
	if not contact.is_empty():
		var orientation := trial_foot_orientation(candidate, data, rig, mapping, player, model, mount, contact)
		candidate.set_meta("accad_orientation_trial", orientation)
		print("ACCAD_ORIENTATION_TRIAL ", JSON.stringify(orientation))
		if bool(orientation.get("accepted", false)):
			contact = measure_loop_contact(candidate, rig, mapping, player, fixed_contact_mask(contact))
			var ground: Dictionary = candidate.get_meta("accad_grounding", {})
			ground["after_max_m"] = orientation["trial_floor_error_m"]
			candidate.set_meta("accad_grounding", ground)
	if not contact.is_empty():
		var body_trial := trial_body_motion(candidate, data, rig, mapping, player, model, mount, contact, profile)
		candidate.set_meta("accad_body_trial", body_trial)
		print("ACCAD_BODY_TRIAL ", JSON.stringify(body_trial))
		if bool(body_trial.get("accepted", false)):
			contact = measure_loop_contact(candidate, rig, mapping, player, fixed_contact_mask(contact))
			var ground: Dictionary = candidate.get_meta("accad_grounding", {})
			ground["after_max_m"] = body_trial["trial_floor_error_m"]
			candidate.set_meta("accad_grounding", ground)
		if not contact.is_empty():
			var heading := trial_straight_heading(candidate, rig, mapping, player, model, mount, contact)
			candidate.set_meta("accad_heading_trial", heading)
			print("ACCAD_HEADING_TRIAL ", JSON.stringify(heading))
			if bool(heading.get("accepted", false)) or bool(heading.get("residual_support", {}).get("accepted", false)):
				contact = measure_loop_contact(candidate, rig, mapping, player, fixed_contact_mask(contact))
				if heading.has("trial_floor_error_m"):
					var ground: Dictionary = candidate.get_meta("accad_grounding", {})
					ground["after_max_m"] = heading["trial_floor_error_m"]
					candidate.set_meta("accad_grounding", ground)
	player.stop()
	library.remove_animation(&"pilot")
	player.clear_caches()
	if not grounded:
		report["reason"] = "loop correction failed floor tolerance"
		source.set_meta("accad_loop_trial", report)
		print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
		return null
	var final_seam := 0.0
	for track in range(candidate.get_track_count()):
		var count := candidate.track_get_key_count(track)
		if candidate.track_get_type(track) == Animation.TYPE_POSITION_3D:
			var first: Vector3 = candidate.track_get_key_value(track, 0)
			var last: Vector3 = candidate.track_get_key_value(track, count - 1)
			final_seam = maxf(final_seam, (parent_basis * (last - first)).length())
		elif candidate.track_get_type(track) == Animation.TYPE_ROTATION_3D:
			var first: Quaternion = candidate.track_get_key_value(track, 0)
			var last: Quaternion = candidate.track_get_key_value(track, count - 1)
			if first.angle_to(last) > deg_to_rad(0.1):
				report["reason"] = "rotation endpoint did not close"
				source.set_meta("accad_loop_trial", report)
				print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
				return null
	report["closed_pelvis_seam_m"] = final_seam
	if final_seam > 0.002:
		report["reason"] = "grounded pelvis endpoint did not close"
		source.set_meta("accad_loop_trial", report)
		print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
		return null
	if contact.is_empty():
		report["reason"] = "contact diagnostic invalid"
		source.set_meta("accad_loop_trial", report)
		print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
		return null
	candidate.set_meta("accad_contact", contact)
	print("ACCAD_CONTACT ", JSON.stringify(contact))
	report["accepted"] = true
	report["status"] = "experimental closed cycle with guarded contact, orientation, body and heading trials; device acceptance pending"
	source.set_meta("accad_loop_trial", report)
	candidate.set_meta("accad_loop_trial", report)
	candidate.loop_mode = Animation.LOOP_LINEAR
	print("ACCAD_LOOP_TRIAL ", JSON.stringify(report))
	return candidate

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 1 or args.size() > 2:
		fail("Provide extracted cycles directory and optional character/stance profile JSON")
		quit(1)
		return
	var profile := read_profile(args)
	if profile.is_empty():
		quit(1)
		return
	var mount := Node3D.new()
	root.add_child(mount)
	var wrapper := Node3D.new()
	mount.add_child(wrapper)
	var model := instantiate_asset(String(profile["model"]), wrapper)
	if model == null:
		quit(1)
		return
	var rig := rig_of(model)
	if rig == null:
		fail("Expected one target skeleton")
		quit(1)
		return
	var mapping := profile_roles(rig, profile["bone_aliases"])
	if not errors.is_empty():
		quit(1)
		return
	for node in model.find_children("*", "AnimationPlayer", true, false):
		(node as AnimationPlayer).stop()
		(node as AnimationPlayer).active = false
	if not bool(Compatibility.prepare(model)["usable"]):
		fail("Target skin unusable")
		quit(1)
		return
	reset_pose(rig)
	var bounds := complete_rest_bounds(model, mount)
	if not bounds.has_volume() or bounds.size.y < 0.5:
		fail("Invalid target bounds")
		quit(1)
		return
	var factor := float(profile["height_m"]) / bounds.size.y
	wrapper.scale = Vector3.ONE * factor
	wrapper.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * factor
	var baseline := load("res://" + String(profile["stance_library"])) as AnimationLibrary
	var stance := StringName(profile["stance_clip"])
	if baseline == null or not baseline.has_animation(stance) or baseline.has_animation(&"pilot") or not validate_stance(baseline.get_animation(stance), rig, model.get_path_to(rig)):
		fail("Missing or incompatible profile-specific stance")
		quit(1)
		return
	var player := AnimationPlayer.new()
	model.add_child(player)
	player.root_node = NodePath("..")
	player.add_animation_library(&"", baseline)
	var output := AnimationLibrary.new()
	var loop_output := AnimationLibrary.new()
	for mode in ["walk", "walk_b"]:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[0].path_join(mode + ".json")))
		if not parsed is Dictionary:
			fail("Missing cycle " + mode)
			continue
		var data: Dictionary = parsed
		if data.get("mode") != mode:
			fail("Wrong mode " + mode)
			continue
		var clip := bake_accad(data, rig, mapping, player, model.get_path_to(rig), model, mount, profile)
		if clip != null:
			# Named library would change the playback key; temporarily use the
			# existing local library and remove the diagnostic clip afterward.
			baseline.add_animation(&"pilot", clip)
			if ground_pilot(clip, rig, mapping, player, model, mount):
				output.add_animation(StringName(mode), clip)
			else:
				fail("ACCAD floor correction failed: " + mode)
			player.stop()
			baseline.remove_animation(&"pilot")
			player.clear_caches()
			if output.has_animation(StringName(mode)):
				var loop := try_loop(clip, data, profile, rig, mapping, player, model, mount)
				if loop != null:
					loop_output.add_animation(StringName(mode), loop)
	if output.get_animation_list().size() != 2:
		fail("Expected two target pilot clips")
	if errors.is_empty():
		var output_path := "res://" + String(profile["output"])
		if ResourceSaver.save(output, output_path) != OK:
			fail("Could not save pilot")
		else:
			var reloaded := load(output_path) as AnimationLibrary
			if reloaded == null or reloaded.get_animation_list().size() != 2:
				fail("Pilot roundtrip failed")
	if errors.is_empty() and not loop_output.get_animation_list().is_empty():
		var loop_path := "res://" + String(profile["output"]).trim_suffix(".res") + "_loops.res"
		if loop_path == "res://" + String(profile["stance_library"]) or ResourceSaver.save(loop_output, loop_path) != OK:
			fail("Could not save isolated loop experiment")
		else:
			var reloaded := load(loop_path) as AnimationLibrary
			if reloaded == null or reloaded.get_animation_list().size() != loop_output.get_animation_list().size():
				fail("Loop experiment roundtrip failed")
	print("ACCAD_PROFILE_RESULT ", JSON.stringify({"character_id": profile["character_id"], "stance_id": profile["stance_id"], "height_m": profile["height_m"], "single_cycles": output.get_animation_list().size(), "loop_candidates": loop_output.get_animation_list().size()}))
	print("ACCAD_TARGET_RESULT failures=", errors.size())
	mount.free()
	quit(0 if errors.is_empty() else 1)
