extends RefCounted
# Library-only, artist-authored candidate. No gameplay actor references.
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
const Feet = preload("res://scripts/rendering/skeletal_foot_placement.gd")
const IDLE_WIDTH := 0.27
const IDLE_STAGGER := 0.10
const MODEL := "res://assets/characters/swat_preview/mobile-balanced.glb"
const LIBRARY := "res://assets/characters/swat_preview/retargeted_swat_library.res"
const ACCAD_LIBRARY := "res://assets/characters/swat_preview/accad_target_pilot.res"
const ACCAD_MODES := ["accad_walk", "accad_walk_b"]
const ACCAD_LOOP_LIBRARY := "res://assets/characters/swat_preview/accad_target_pilot_loops.res"
const ACCAD_LOOP_MODES := ["accad_loop_walk", "accad_loop_walk_b"]
const ACCAD_CREDIT := "ACCAD / The Ohio State University Open Motion Project, CC BY 3.0. Recorded Male1 walking cycles, retargeted by Shadow Entry. https://accad.osu.edu/research/motion-lab/mocap-system-and-data | https://creativecommons.org/licenses/by/3.0/"
const HEIGHT := 1.80
const MODES := ["idle", "walk", "walk_b", "strafe_l", "strafe_r"]
const CREDIT := "S.W.A.T. Operator by Mateusz Woliński (jeandiz), CC BY 4.0. Mesh simplified and textures resized by Shadow Entry. Motion: Quaternius (CC0), 100STYLE by Ian Mason, Sebastian Starke and Taku Komura (CC BY 4.0), adapted via cktang88/3d-fps."
const SOURCE := "https://sketchfab.com/3d-models/swat-operator-9e82fabf26194896b5ad4a364d864eab"
const MOTION_SOURCE := "https://zenodo.org/records/8127870 | https://quaternius.com/ | https://github.com/cktang88/3d-fps"
const LICENSE := "https://creativecommons.org/licenses/by/4.0/"

static func available() -> bool:
	return ResourceLoader.exists(MODEL, "PackedScene") and ResourceLoader.exists(LIBRARY, "AnimationLibrary")

static func reset_rest(rig: Skeleton3D) -> void:
	for i in range(rig.get_bone_count()):
		rig.set_bone_pose(i, rig.get_bone_rest(i))
	rig.force_update_all_bone_transforms()

static func rest_bounds(model: Node3D, parent: Node3D) -> AABB:
	var snapshot := Compatibility.pose_snapshot(model, parent, true)
	var bounds: AABB = snapshot["bounds"]
	if is_instance_valid(snapshot["mount"]):
		snapshot["mount"].free()
	if not bool(snapshot["usable"]):
		return AABB()
	for child in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if mesh.mesh == null or mesh.has_meta("diagnostic_valid_skin") or not mesh.is_visible_in_tree():
			continue
		var box: AABB = (parent.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		if box.has_volume() and box.position.is_finite() and box.size.is_finite():
			bounds = bounds.merge(box)
	return bounds

# Candidate-specific standing pose. Keep the upper-body animation, but
# rebuild the lower body from the artist rig's rest pose.
static func bone_role(rig: Skeleton3D, wanted: String) -> int:
	var suffix := RegEx.new()
	suffix.compile("_[0-9]+$")
	for i in range(rig.get_bone_count()):
		var key := suffix.sub(String(rig.get_bone_name(i)).to_lower(), "").replace("mixamorig", "").replace("_", "").replace(":", "")
		if key == wanted:
			return i
	return -1

static func world_ankle(rig: Skeleton3D, bone: int) -> Vector3:
	return rig.global_transform * rig.get_bone_global_pose(bone).origin

static func neutral_boot(rig: Skeleton3D, bone: int) -> void:
	var parent := rig.get_bone_parent(bone)
	if parent < 0:
		return
	var rest_basis := rig.get_bone_global_rest(bone).basis.orthonormalized()
	var parent_basis := rig.get_bone_global_pose(parent).basis.orthonormalized()
	rig.set_bone_pose_rotation(bone, (parent_basis.inverse() * rest_basis).get_rotation_quaternion())
	rig.force_update_all_bone_transforms()

static func compact_idle(rig: Skeleton3D, player: AnimationPlayer, model: Node3D, mount: Node3D) -> Animation:
	var left := bone_role(rig, "leftfoot")
	var right := bone_role(rig, "rightfoot")
	var hips := bone_role(rig, "hips")
	var left_toe := bone_role(rig, "lefttoebase")
	var right_toe := bone_role(rig, "righttoebase")
	if mini(mini(left, right), mini(hips, mini(left_toe, right_toe))) < 0:
		return null
	reset_rest(rig)
	var rest_l := world_ankle(rig, left)
	var rest_r := world_ankle(rig, right)
	var lateral := rest_r - rest_l
	lateral.y = 0.0
	lateral = lateral.normalized()
	var forward := (world_ankle(rig, left_toe) - rest_l + world_ankle(rig, right_toe) - rest_r) * 0.5
	forward.y = 0.0
	forward -= lateral * forward.dot(lateral)
	forward = forward.normalized()
	if forward.length_squared() < 0.9 or lateral.length_squared() < 0.9:
		return null
	player.speed_scale = 0.0
	player.play(&"idle")
	player.seek(0.0, true)
	rig.set_bone_pose(hips, rig.get_bone_rest(hips))
	for foot in [left, right]:
		var bone: int = foot
		for _step in range(3):
			rig.set_bone_pose(bone, rig.get_bone_rest(bone))
			bone = rig.get_bone_parent(bone)
	for toe in [left_toe, right_toe]:
		rig.set_bone_pose(toe, rig.get_bone_rest(toe))
	rig.force_update_all_bone_transforms()
	var midpoint := (rest_l + rest_r) * 0.5
	var goal_l := midpoint - lateral * IDLE_WIDTH * 0.5 + forward * IDLE_STAGGER * 0.5
	var goal_r := midpoint + lateral * IDLE_WIDTH * 0.5 - forward * IDLE_STAGGER * 0.5
	goal_l.y = rest_l.y
	goal_r.y = rest_r.y
	var parent := rig.get_bone_parent(hips)
	var parent_basis := rig.global_transform.basis
	if parent >= 0:
		parent_basis *= rig.get_bone_global_pose(parent).basis
	rig.set_bone_pose_position(hips, rig.get_bone_rest(hips).origin + parent_basis.inverse() * Vector3(0.0, -0.035, 0.0))
	rig.force_update_all_bone_transforms()
	if not Feet.correct_chain(rig, left, goal_l, forward) or not Feet.correct_chain(rig, right, goal_r, forward):
		return null
	neutral_boot(rig, left)
	neutral_boot(rig, right)
	var actual_l := world_ankle(rig, left)
	var actual_r := world_ankle(rig, right)
	var width := absf((actual_r - actual_l).dot(lateral))
	var stagger := absf((actual_r - actual_l).dot(forward))
	if actual_l.distance_to(goal_l) > 0.035 or actual_r.distance_to(goal_r) > 0.035:
		return null
	if width < 0.20 or width > 0.34 or stagger > 0.17:
		return null
	var baked := Compatibility.pose_snapshot(model, mount, false)
	if is_instance_valid(baked["mount"]):
		baked["mount"].free()
	var bounds: AABB = baked["bounds"]
	if not bool(baked["usable"]) or bounds.size.y < 1.45 or bounds.size.y > 1.90 or absf(bounds.position.y) > 0.09:
		return null
	var clip := Animation.new()
	clip.length = 1.0
	clip.loop_mode = Animation.LOOP_LINEAR
	var path := String(model.get_path_to(rig)) + ":"
	for i in range(rig.get_bone_count()):
		var rotation := rig.get_bone_pose_rotation(i)
		if not rotation.is_finite():
			return null
		var track := clip.add_track(Animation.TYPE_ROTATION_3D)
		clip.track_set_path(track, NodePath(path + String(rig.get_bone_name(i))))
		clip.rotation_track_insert_key(track, 0.0, rotation)
		clip.rotation_track_insert_key(track, 1.0, rotation)
	var position_track := clip.add_track(Animation.TYPE_POSITION_3D)
	clip.track_set_path(position_track, NodePath(path + String(rig.get_bone_name(hips))))
	clip.position_track_insert_key(position_track, 0.0, rig.get_bone_pose_position(hips))
	clip.position_track_insert_key(position_track, 1.0, rig.get_bone_pose_position(hips))
	mount.set_meta("compact_idle_metrics", {"width": width, "stagger": stagger, "bounds": bounds})
	print("SWAT_COMPACT_IDLE width=", width, " stagger=", stagger, " bounds=", bounds)
	return clip

static func attach(parent: Node3D) -> Node3D:
	if not available():
		return null
	var packed := load(MODEL) as PackedScene
	var library := load(LIBRARY) as AnimationLibrary
	if packed == null or library == null:
		return null
	for mode in MODES:
		if not library.has_animation(StringName(mode)):
			return null
	var mount := Node3D.new()
	mount.name = "SWATCandidatePreview"
	parent.add_child(mount)
	var wrapper := Node3D.new()
	mount.add_child(wrapper)
	var model := packed.instantiate() as Node3D
	if model == null:
		mount.free()
		return null
	wrapper.add_child(model)
	var rigs := model.find_children("*", "Skeleton3D", true, false)
	if rigs.size() != 1:
		mount.free()
		return null
	var rig := rigs[0] as Skeleton3D
	for node in model.find_children("*", "AnimationPlayer", true, false):
		var original := node as AnimationPlayer
		original.stop()
		original.active = false
	reset_rest(rig)
	var skin := Compatibility.prepare(model)
	if not bool(skin["usable"]):
		mount.free()
		return null
	var raw := rest_bounds(model, mount)
	if not raw.has_volume() or raw.size.y < 0.5 or raw.size.y > 3.5:
		mount.free()
		return null
	var factor := HEIGHT / raw.size.y
	wrapper.scale = Vector3.ONE * factor
	wrapper.position = -Vector3(raw.get_center().x, raw.position.y, raw.get_center().z) * factor
	var fit := rest_bounds(model, mount)
	if absf(fit.size.y - HEIGHT) > 0.015 or absf(fit.position.y) > 0.015:
		mount.free()
		return null
	var player := AnimationPlayer.new()
	player.name = "RetargetedPreviewAnimations"
	model.add_child(player)
	player.root_node = NodePath("..")
	player.process_mode = Node.PROCESS_MODE_ALWAYS
	player.add_animation_library(&"", library)
	# Verify all baked tracks resolve against the actual imported skeleton.
	var expected_path := String(model.get_path_to(rig)) + ":"
	for mode in MODES:
		var clip := library.get_animation(StringName(mode))
		if clip.get_track_count() < 15 or clip.length <= 0.0:
			mount.free()
			return null
		for track in range(clip.get_track_count()):
			var track_path := String(clip.track_get_path(track))
			if not track_path.begins_with(expected_path) or rig.find_bone(track_path.trim_prefix(expected_path)) < 0:
				mount.free()
				return null
	# Keep the original resource immutable. Only the preview uses this clip.
	var corrected := compact_idle(rig, player, model, mount)
	if corrected == null:
		push_warning("SWAT compact idle did not meet acceptance bounds; showing original for comparison.")
		mount.set_meta("compact_idle_ready", false)
	else:
		var local_library := AnimationLibrary.new()
		for mode in MODES:
			local_library.add_animation(StringName(mode), corrected if mode == "idle" else library.get_animation(StringName(mode)))
		player.stop()
		player.remove_animation_library(&"")
		player.add_animation_library(&"", local_library)
		mount.set_meta("compact_idle_ready", true)
	# Optional comparison library; leave the original five clips unchanged.
	if ResourceLoader.exists(ACCAD_LIBRARY, "AnimationLibrary"):
		var comparison := load(ACCAD_LIBRARY) as AnimationLibrary
		var valid := comparison != null
		if valid:
			for mode in ["walk", "walk_b"]:
				if not comparison.has_animation(StringName(mode)):
					valid = false
					break
				var clip := comparison.get_animation(StringName(mode))
				var ground: Dictionary = clip.get_meta("accad_grounding", {})
				if clip.loop_mode != Animation.LOOP_NONE or float(ground.get("after_max_m", INF)) > 0.035:
					valid = false
					break
				for track in range(clip.get_track_count()):
					var track_path := String(clip.track_get_path(track))
					if not track_path.begins_with(expected_path) or rig.find_bone(track_path.trim_prefix(expected_path)) < 0:
						valid = false
		if valid:
			var combined := AnimationLibrary.new()
			for mode in MODES:
				combined.add_animation(StringName(mode), player.get_animation(StringName(mode)))
			for mode in ["walk", "walk_b"]:
				combined.add_animation(StringName("accad_" + mode), comparison.get_animation(StringName(mode)))
			player.stop()
			player.remove_animation_library(&"")
			player.add_animation_library(&"", combined)
			mount.set_meta("accad_comparison_ready", true)
	# Closed loops are optional diagnostics. Validate actual rig bindings and
	# retain the recorded one-shot comparisons even if a loop is rejected.
	var ready_loops: Array[String] = []
	if bool(mount.get_meta("accad_comparison_ready", false)) and ResourceLoader.exists(ACCAD_LOOP_LIBRARY, "AnimationLibrary"):
		var loops := load(ACCAD_LOOP_LIBRARY) as AnimationLibrary
		if loops != null:
			var local_library := player.get_animation_library(&"")
			for mode in ["walk", "walk_b"]:
				if not loops.has_animation(StringName(mode)):
					continue
				var clip := loops.get_animation(StringName(mode))
				var trial: Dictionary = clip.get_meta("accad_loop_trial", {})
				var contact: Dictionary = clip.get_meta("accad_contact", {})
				var ground: Dictionary = clip.get_meta("accad_grounding", {})
				var valid_loop := clip.loop_mode == Animation.LOOP_LINEAR and bool(trial.get("accepted", false)) and contact.has("left") and contact.has("right") and float(ground.get("after_max_m", INF)) <= 0.035
				for track in range(clip.get_track_count()):
					var path := String(clip.track_get_path(track))
					if not path.begins_with(expected_path) or rig.find_bone(path.trim_prefix(expected_path)) < 0:
						valid_loop = false
				if valid_loop:
					var name := "accad_loop_" + String(mode)
					local_library.add_animation(StringName(name), clip)
					ready_loops.append(name)
	mount.set_meta("accad_loop_modes", ready_loops)
	mount.set_meta("preview_player", player)
	mount.set_meta("preview_rig", rig)
	mount.set_meta("reference_bounds", fit)
	mount.set_meta("source", SOURCE)
	sample(mount, "idle", 0.0)
	return mount

static func player_of(mount: Node3D) -> AnimationPlayer:
	return mount.get_meta("preview_player", null) as AnimationPlayer

static func sample(mount: Node3D, mode: String, fraction: float) -> void:
	mount.set_meta("direction_sequence", [])
	var player := player_of(mount)
	if player == null or not player.has_animation(StringName(mode)):
		return
	mount.set_meta("accad_travel_mode", "")
	mount.set_meta("accad_elapsed", 0.0)
	var rig := mount.get_meta("preview_rig", null) as Skeleton3D
	player.stop()
	if rig != null:
		reset_rest(rig)
	player.speed_scale = 0.0
	player.play(StringName(mode))
	player.seek(clampf(fraction, 0.0, 0.999) * player.get_animation(StringName(mode)).length, true)
	if rig != null:
		rig.force_update_all_bone_transforms()

static func play(mount: Node3D, mode: String) -> void:
	var player := player_of(mount)
	if player == null or not player.has_animation(StringName(mode)):
		return
	sample(mount, mode, 0.0)
	player.speed_scale = 1.0
	if mode in ACCAD_MODES or mode in ACCAD_LOOP_MODES:
		mount.set_meta("accad_travel_mode", mode)


# Switch running preview clips without resetting the pose between them.
# All five local clips supply pelvis position keys and skeleton rotations.
static func transition(mount: Node3D, mode: String) -> bool:
	var player := player_of(mount)
	if player == null or not player.has_animation(StringName(mode)) or not player.is_playing() or player.speed_scale <= 0.0:
		return false
	if mode in ACCAD_MODES or mode in ACCAD_LOOP_MODES or String(player.current_animation) in ACCAD_MODES or String(player.current_animation) in ACCAD_LOOP_MODES or not String(mount.get_meta("accad_travel_mode", "")).is_empty():
		return false
	if player.current_animation != mode:
		player.play(StringName(mode), 0.16)
	return true


# Travel is presentation-only. The calibrated velocity is expressed in
# preview mount coordinates, not a gameplay speed or navigation command.
static func travel_velocity(mount: Node3D, mode: String) -> Vector3:
	var player := player_of(mount)
	if player == null or mode == "idle" or not player.has_animation(StringName(mode)):
		return Vector3.ZERO
	var clip := player.get_animation(StringName(mode))
	if mode in ACCAD_MODES or mode in ACCAD_LOOP_MODES:
		var distance: Vector3 = clip.get_meta("accad_travel", Vector3.ZERO)
		var speed := distance / maxf(clip.length, 0.001)
		return speed if speed.is_finite() and speed.length() >= 0.05 and speed.length() <= 2.5 else Vector3.ZERO
	var calibration: Dictionary = clip.get_meta("support_calibration", {})
	var velocity := Vector3(float(calibration.get("travel_x", 0.0)), 0.0, float(calibration.get("travel_z", 0.0)))
	if not velocity.is_finite() or velocity.length() < 0.05 or velocity.length() > 2.5:
		return Vector3.ZERO
	return velocity

static func reset_travel(mount: Node3D) -> void:
	mount.set_meta("direction_sequence", [])
	mount.set_meta("direction_index", 0)
	mount.set_meta("direction_elapsed", 0.0)
	mount.position = Vector3.ZERO
	mount.set_meta("travel_distance", 0.0)
	mount.set_meta("accad_travel_mode", "")
	mount.set_meta("accad_elapsed", 0.0)

# A finite diagnostic sequence. Existing licensed lateral clips are used
# without pretending they are newly captured ACCAD lateral recordings.
# Each leg starts and stops through a short idle blend. Sequence playback
# has its own clock so one-shot and standalone loop comparisons are unchanged.
const DIRECTION_BLEND := 0.20

static func direction_sequence_active(mount: Node3D) -> bool:
	var sequence: Array = mount.get_meta("direction_sequence", [])
	return not sequence.is_empty()

static func start_direction_sequence(mount: Node3D) -> bool:
	var player := player_of(mount)
	if player == null:
		return false
	var modes := ["accad_loop_walk", "strafe_l", "accad_loop_walk_b", "strafe_r"]
	for mode in modes:
		if not player.has_animation(StringName(mode)) or travel_velocity(mount, mode).is_zero_approx():
			return false
	reset_travel(mount)
	play(mount, "idle")
	mount.set_meta("direction_sequence", modes)
	mount.set_meta("direction_index", 0)
	mount.set_meta("direction_elapsed", 0.0)
	mount.set_meta("direction_phase", "start")
	return true

# The smoothstep integral yields frame-rate-independent displacement.
static func ramp_integral(t: float, duration: float) -> float:
	var x := clampf(t / maxf(duration, 0.001), 0.0, 1.0)
	return duration * (x * x * x - 0.5 * x * x * x * x)

static func advance_direction_sequence(mount: Node3D, delta: float, translated: bool) -> bool:
	var player := player_of(mount)
	var sequence: Array = mount.get_meta("direction_sequence", [])
	if player == null or sequence.is_empty() or not is_finite(delta) or delta <= 0.0:
		return false
	var index := int(mount.get_meta("direction_index", 0))
	var phase := String(mount.get_meta("direction_phase", "start"))
	var elapsed := float(mount.get_meta("direction_elapsed", 0.0))
	var remaining := minf(delta, 30.0)
	while remaining > 0.000001 and index < sequence.size():
		var mode := String(sequence[index])
		var clip := player.get_animation(StringName(mode))
		var velocity := travel_velocity(mount, mode)
		var duration := DIRECTION_BLEND if phase != "move" else clip.length
		if phase == "start" and elapsed <= 0.000001:
			player.play(StringName(mode), DIRECTION_BLEND)
		elif phase == "stop" and elapsed <= 0.000001:
			player.play(&"idle", DIRECTION_BLEND)
		var step := minf(remaining, maxf(duration - elapsed, 0.0))
		var distance_time := step
		if phase == "start":
			distance_time = ramp_integral(elapsed + step, duration) - ramp_integral(elapsed, duration)
		elif phase == "stop":
			distance_time = step - (ramp_integral(elapsed + step, duration) - ramp_integral(elapsed, duration))
		elif phase == "settle":
			distance_time = 0.0
		if translated:
			var displacement := velocity * distance_time
			mount.position += displacement
			mount.set_meta("travel_distance", float(mount.get_meta("travel_distance", 0.0)) + displacement.length())
		elapsed += step
		remaining -= step
		if elapsed >= duration - 0.000001:
			elapsed = 0.0
			match phase:
				"start": phase = "move"
				"move": phase = "stop"
				"stop": phase = "settle"
				"settle":
					index += 1
					phase = "start"
		else:
			break
	mount.set_meta("direction_index", index)
	mount.set_meta("direction_phase", phase)
	mount.set_meta("direction_elapsed", elapsed)
	if index >= sequence.size():
		mount.set_meta("direction_sequence", [])
		player.play(&"idle", DIRECTION_BLEND)
		return true
	return false

static func direction_sequence_label(mount: Node3D) -> String:
	var sequence: Array = mount.get_meta("direction_sequence", [])
	var index := int(mount.get_meta("direction_index", 0))
	if sequence.is_empty() or index >= sequence.size():
		return "Complete"
	var names := {"accad_loop_walk": "Forward", "strafe_l": "Left strafe", "accad_loop_walk_b": "Backward", "strafe_r": "Right strafe"}
	return "%s (%d/4) | %s" % [names.get(sequence[index], sequence[index]), index + 1, mount.get_meta("direction_phase", "start")]

# Move across a fixed reference floor, then stop; never silently teleport.
# Return true when the bounded demonstration has reached its endpoint.
static func advance_travel(mount: Node3D, delta: float) -> bool:
	var player := player_of(mount)
	if player == null or player.speed_scale <= 0.0:
		return false
	var pilot := String(mount.get_meta("accad_travel_mode", ""))
	if pilot in ACCAD_MODES or pilot in ACCAD_LOOP_MODES:
		var duration := player.get_animation(StringName(pilot)).length * (3.0 if pilot in ACCAD_LOOP_MODES else 1.0)
		var elapsed := float(mount.get_meta("accad_elapsed", 0.0))
		var advance := minf(maxf(delta, 0.0) * player.speed_scale, maxf(duration - elapsed, 0.0))
		var displacement := travel_velocity(mount, pilot) * advance
		mount.position += displacement
		mount.set_meta("travel_distance", float(mount.get_meta("travel_distance", 0.0)) + displacement.length())
		mount.set_meta("accad_elapsed", elapsed + advance)
		if elapsed + advance >= duration - 0.00001:
			mount.set_meta("accad_travel_mode", "")
			player.play(&"idle", 0.24)
			return true
		return false
	if not player.is_playing():
		return false
	var velocity := travel_velocity(mount, String(player.current_animation))
	if velocity.is_zero_approx():
		return false
	var travelled := float(mount.get_meta("travel_distance", 0.0))
	var distance := minf(maxf(0.0, delta) * player.speed_scale * velocity.length(), maxf(0.0, 1.6 - travelled))
	mount.position += velocity.normalized() * distance
	travelled += distance
	mount.set_meta("travel_distance", travelled)
	if travelled >= 1.5999:
		# Finish in the compact standing pose instead of freezing a lifted
		# swing foot. The mount remains exactly at its endpoint.
		player.speed_scale = 1.0
		player.play(&"idle", 0.24)
		return true
	return false
