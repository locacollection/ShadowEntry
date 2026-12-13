extends SceneTree
const Preview = preload("res://scripts/assets/swat_candidate_preview.gd")
const Browser = preload("res://scripts/assets/asset_browser.gd")
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	check(Preview.available(), "Exportable SWAT preview resources must exist")
	var browser := Browser.new()
	root.add_child(browser)
	check(not browser.entries.is_empty() and String(browser.entries[0]["id"]) == "licensed.swat_operator.preview", "SWAT preview first in library")
	check(browser.selected.get("category", "") == "swat_candidate", "New asset selected")
	var mount: Node3D = browser.current
	check(is_instance_valid(mount), "Actual Asset Library must attach the candidate")
	if is_instance_valid(mount):
		var bounds: AABB = mount.get_meta("reference_bounds")
		check(absf(bounds.size.y - 1.8) <= 0.015 and absf(bounds.position.y) <= 0.015, "Baked rest scale and ground")
		check(bool(mount.get_meta("compact_idle_ready", false)), "Candidate-specific compact idle must pass geometry checks")
		if bool(mount.get_meta("compact_idle_ready", false)):
			var metrics: Dictionary = mount.get_meta("compact_idle_metrics")
			check(float(metrics["width"]) >= 0.20 and float(metrics["width"]) <= 0.34, "Compact idle ankle separation")
			check(float(metrics["stagger"]) <= 0.17, "Compact idle fore-aft separation")
			var posed: AABB = metrics["bounds"]
			check(absf(posed.position.y) <= 0.09, "Compact idle grounded mesh")
		var player := Preview.player_of(mount)
		var loop_modes: Array = mount.get_meta("accad_loop_modes", [])
		check(player != null and player.get_animation_list().size() == 7 + loop_modes.size(), "Original and separate recorded comparison clips available")
		check(bool(mount.get_meta("accad_comparison_ready", false)), "Recorded comparison library attached")
		check(browser.probe_pose.item_count == 8 + loop_modes.size(), "Comparison options exposed in actual asset browser")
		check(loop_modes.size() == 2, "Both verified closed experimental loops packaged")
		var rig := mount.get_meta("preview_rig") as Skeleton3D
		var model := player.get_parent() as Node3D
		var hips := Preview.bone_role(rig, "hips")
		check(hips >= 0, "Pelvis role resolved")
		for mode in ["walk", "walk_b", "strafe_l", "strafe_r"]:
			var animation := player.get_animation(StringName(mode))
			check(animation.has_meta("support_calibration"), "Packaged clip carries support calibration result")
			var calibration: Dictionary = animation.get_meta("support_calibration", {})
			check(String(calibration.get("mode", "")) == mode, "Support calibration matches selected clip")
			var accepted := bool(calibration.get("accepted", false))
			if accepted:
				check(float(calibration.get("after_step_rms_m", INF)) < float(calibration.get("before_step_rms_m", 0.0)), "Accepted support correction reduces measured drift")
				check(float(calibration.get("max_shift_m", INF)) <= 0.065, "Support correction stays bounded")
				check(float(calibration.get("trial_ground_error_m", INF)) <= 0.035, "Accepted correction preserves mesh grounding")
			else:
				check(not String(calibration.get("reason", "")).is_empty(), "Rejected support correction has explicit reason")
			print("SWAT_LIBRARY_SUPPORT ", JSON.stringify(calibration))
			var position_tracks := 0
			for track in range(animation.get_track_count()):
				if animation.track_get_type(track) == Animation.TYPE_POSITION_3D:
					position_tracks += 1
					check(String(animation.track_get_path(track)).ends_with(":" + String(rig.get_bone_name(hips))), "Only pelvis position is animated")
					check(animation.track_get_key_count(track) == 49, "Grounding includes closed loop endpoint")
			check(position_tracks == 1, "Locomotion includes a single grounding track")
			for phase in [0.0, 0.13, 0.37, 0.63, 0.87]:
				Preview.sample(mount, mode, float(phase))
				var report := Compatibility.pose_snapshot(model, mount, false)
				var frozen := report["mount"] as Node3D
				check(bool(report["usable"]) and is_instance_valid(frozen), "Grounded preview skinned mesh")
				if is_instance_valid(frozen):
					var bottom := INF
					for node in frozen.find_children("*", "MeshInstance3D", true, false):
						var part := node as MeshInstance3D
						var mesh := part.mesh as ArrayMesh
						var to_mount := mount.global_transform.affine_inverse() * part.global_transform
						for surface in range(mesh.get_surface_count()):
							var vertices: PackedVector3Array = mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
							for vertex in vertices:
								bottom = minf(bottom, (to_mount * vertex).y)
					frozen.free()
					check(absf(bottom) <= 0.035, "Preview locomotion lowest skinned vertex near ground: " + mode + " " + str(bottom))
		Preview.play(mount, "idle")
		check(Preview.transition(mount, "walk") and player.current_animation == "walk" and player.speed_scale == 1.0, "Blend from standing to walking")
		browser._probe_select_pose(0, true)
		check(player.speed_scale == 0.0, "Explicit frozen pose stops blending")
		for i in range(Preview.MODES.size()):
			browser.probe_pose.select(i)
			browser._probe_select_pose(i)
			check(player.current_animation == Preview.MODES[i], "Correct frozen clip")
			browser._replay()
			check(player.speed_scale == 1.0, "Playback enabled")
		# Actual translated playback with a fixed reference floor, rather
		# than evaluating a walking animation on a stationary actor.
		check(browser.travel_toggle.button_pressed and browser.travel_floor.visible, "Travel reference enabled by default")
		for mode in ["walk", "walk_b", "strafe_l", "strafe_r"]:
			Preview.reset_travel(mount)
			Preview.play(mount, mode)
			var velocity := Preview.travel_velocity(mount, mode)
			check(velocity.length() >= 0.05 and velocity.length() <= 2.5, "Valid calibrated travel velocity")
			Preview.advance_travel(mount, 0.1)
			check(mount.position.distance_to(velocity * 0.1) < 0.001, "Preview uses measured direction and speed")
			check(Preview.advance_travel(mount, 100.0), "Travel stops at bounded endpoint")
			check(absf(mount.position.length() - 1.6) < 0.001 and player.current_animation == "idle" and player.speed_scale == 1.0, "Endpoint transitions to compact idle")
			var endpoint := mount.position
			# Exercise actual frame-by-frame blend updates, including initial
			# AnimationPlayer evaluation and the end of the blend interval.
			for frame in range(20):
				player.advance(0.02)
				rig.force_update_all_bone_transforms()
			check(not Preview.advance_travel(mount, 1.0) and mount.position.distance_to(endpoint) < 0.001, "Idle does not move beyond endpoint")
			var metrics: Dictionary = mount.get_meta("compact_idle_metrics", {})
			var left := Preview.bone_role(rig, "leftfoot")
			var right := Preview.bone_role(rig, "rightfoot")
			if left >= 0 and right >= 0 and not metrics.is_empty():
				var separation := Preview.world_ankle(rig, left) - Preview.world_ankle(rig, right)
				check(separation.length() <= 0.40, "Settled stance is compact")
			Preview.reset_travel(mount)
			check(mount.position.is_zero_approx(), "Explicit replay resets travel")
		for index in range(Preview.ACCAD_MODES.size()):
			var mode: String = Preview.ACCAD_MODES[index]
			check(player.has_animation(StringName(mode)), "Packaged recorded clip " + mode)
			if not player.has_animation(StringName(mode)):
				continue
			var clip := player.get_animation(StringName(mode))
			var ground: Dictionary = clip.get_meta("accad_grounding", {})
			check(clip.loop_mode == Animation.LOOP_NONE, "Unvalidated seam remains single-cycle")
			check(float(ground.get("after_max_m", INF)) <= 0.035, "Recorded clip grounding verified")
			check(clip.has_meta("accad_pilot"), "Recorded source provenance retained")
			var profile: Dictionary = clip.get_meta("accad_pilot", {})
			check(profile.get("character_id", "") == "swat_operator" and profile.get("stance_id", "") == "standing_ready", "Packaged clip identifies its character and stance")
			check(absf(float(profile.get("target_height_m", 0.0)) - 1.8) < 0.001, "Packaged profile height retained")
			var loop_trial: Dictionary = clip.get_meta("accad_loop_trial", {})
			check(loop_trial.has("accepted") and loop_trial.has("max_raw_rotation_deg"), "Loop seam experiment measured independently of original clip")
			if bool(loop_trial.get("accepted", false)):
				check(float(loop_trial.get("closed_pelvis_seam_m", INF)) <= 0.002, "Accepted experimental loop closes pelvis seam")
			browser.probe_pose.select(Preview.MODES.size() + index)
			browser._probe_select_pose(browser.probe_pose.selected, true)
			check(player.current_animation == mode and player.speed_scale == 0.0, "Recorded frozen pose selectable")
			browser._replay()
			var speed := Preview.travel_velocity(mount, mode)
			check(speed.length() > 0.05 and speed.length() <= 2.5, "Recorded travel velocity")
			Preview.advance_travel(mount, 0.1)
			check(mount.position.distance_to(speed * 0.1) < 0.001, "Recorded clip translated by measured displacement")
			check(Preview.advance_travel(mount, clip.length), "Recorded demonstration stops after one cycle")
			check(mount.position.distance_to(speed * clip.length) < 0.001 and player.current_animation == "idle", "Recorded endpoint and idle transition")
			Preview.reset_travel(mount)
		for mode_value in loop_modes:
			var mode := String(mode_value)
			var clip := player.get_animation(StringName(mode))
			var contact: Dictionary = clip.get_meta("accad_contact", {})
			check(clip.loop_mode == Animation.LOOP_LINEAR, "Continuous comparison loops")
			var support: Dictionary = clip.get_meta("accad_support_trial", {})
			check(support.has("accepted") and not String(support.get("reason", "")).is_empty(), "Support trial records acceptance or rollback")
			check(float(support.get("max_shift_m", INF)) <= 0.065, "Bounded ankle corrections")
			if bool(support.get("accepted", false)):
				var before_sum := 0.0
				var after_sum := 0.0
				for side in ["left", "right"]:
					var before := float(support.get(side + "_before_mps", 0.0))
					var after := float(support.get(side + "_trial_mps", INF))
					check(after <= before * 1.02 + 0.001, "No substantial individual foot regression")
					before_sum += before * before
					after_sum += after * after
				check(after_sum < before_sum * 0.98, "Same-mask support drift improves")
				check(float(support.get("trial_floor_error_m", INF)) <= 0.035, "Corrected loop remains grounded")
			print("SWAT_ACCAD_SUPPORT ", JSON.stringify(support))
			var orientation: Dictionary = clip.get_meta("accad_orientation_trial", {})
			check(orientation.has("accepted") and not String(orientation.get("reason", "")).is_empty(), "Foot orientation trial records acceptance or rollback")
			check(float(orientation.get("max_ankle_twist_deg", INF)) <= 12.001, "Ankle twist correction bounded")
			check(float(orientation.get("max_toe_pitch_deg", INF)) <= 10.001, "Toe pitch correction bounded")
			if bool(orientation.get("accepted", false)):
				check(float(orientation.get("orientation_trial_rms_deg", INF)) < float(orientation.get("orientation_before_rms_deg", 0.0)), "Captured orientation fit improves")
				check(float(orientation.get("trial_floor_error_m", INF)) <= 0.035, "Foot orientation preserves grounding")
				for side in ["left", "right"]:
					check(float(orientation.get(side + "_trial_mps", INF)) <= float(orientation.get(side + "_before_mps", 0.0)) * 1.02 + 0.001, "Orientation does not substantially worsen support drift")
			print("SWAT_ACCAD_ORIENTATION ", JSON.stringify(orientation))
			var body_trial: Dictionary = clip.get_meta("accad_body_trial", {})
			var heading: Dictionary = clip.get_meta("accad_heading_trial", {})
			check(body_trial.has("accepted") and not String(body_trial.get("reason", "")).is_empty(), "Body overlay trial is documented")
			check(heading.has("accepted") and not String(heading.get("reason", "")).is_empty(), "Straight heading trial is documented")
			check(float(body_trial.get("max_delta_deg", INF)) <= 12.001, "Stance overlay rotation budget")
			if bool(body_trial.get("accepted", false)):
				check(float(body_trial.get("max_foot_error_m", INF)) <= 0.012 and float(body_trial.get("trial_floor_error_m", INF)) <= 0.035, "Body motion retains foot and floor limits")
			if bool(heading.get("accepted", false)):
				check(float(heading.get("after_lateral_m", INF)) <= 0.001, "Straight travel lateral component eliminated")
			print("SWAT_ACCAD_BODY ", JSON.stringify(body_trial))
			print("SWAT_ACCAD_HEADING ", JSON.stringify(heading))
			for trial_key in ["additional_support", "residual_support"]:
				var refinement: Dictionary = heading.get(trial_key, {})
				if not refinement.is_empty():
					check(float(refinement.get("max_shift_m", INF)) <= 0.035, "Additional support correction limited")
					if bool(refinement.get("accepted", false)):
						check(float(refinement.get("trial_floor_error_m", INF)) <= 0.035, "Additional support trial floor validated")
			for side in ["left", "right"]:
				var metrics: Dictionary = contact.get(side, {})
				check(int(metrics.get("low_toe_steps", 0)) >= 2, "Contact samples recorded")
				check(is_finite(float(metrics.get("horizontal_drift_rms_mps", INF))) and is_finite(float(metrics.get("seam_velocity_jump_mps", INF))), "Finite contact and seam diagnostics")
			Preview.reset_travel(mount)
			Preview.play(mount, mode)
			var speed := Preview.travel_velocity(mount, mode)
			check(speed.length() > 0.05 and speed.length() <= 2.5, "Measured loop velocity")
			check(not Preview.advance_travel(mount, clip.length), "Does not stop after first cycle")
			player.advance(clip.length + 0.05)
			check(player.is_playing() and player.current_animation == mode, "Actual animation loops")
			check(not Preview.advance_travel(mount, clip.length), "Does not stop after second cycle")
			check(Preview.advance_travel(mount, clip.length + 0.01), "Stops at three-cycle boundary")
			check(mount.position.distance_to(speed * clip.length * 3.0) < 0.002 and player.current_animation == "idle", "Three-cycle endpoint")
			Preview.reset_travel(mount)
		var sequence_index := browser.probe_pose.item_count - 1
		browser.probe_pose.select(sequence_index)
		browser._probe_select_pose(sequence_index, true)
		browser._replay()
		check(Preview.direction_sequence_active(mount), "Four-direction playback starts from selector")
		var expected_distance := 0.0
		var expected_endpoint := Vector3.ZERO
		for mode in ["accad_loop_walk", "strafe_l", "accad_loop_walk_b", "strafe_r"]:
			var velocity := Preview.travel_velocity(mount, mode)
			var duration := player.get_animation(StringName(mode)).length + Preview.DIRECTION_BLEND
			expected_distance += velocity.length() * duration
			expected_endpoint += velocity * duration
		var visited := {}
		for frame in range(1200):
			if not Preview.direction_sequence_active(mount):
				break
			visited[int(mount.get_meta("direction_index", 0))] = true
			player.advance(0.02)
			Preview.advance_direction_sequence(mount, 0.02, true)
		check(visited.size() == 4 and not Preview.direction_sequence_active(mount), "All four directions complete")
		check(mount.position.distance_to(expected_endpoint) < 0.002, "Four-direction sequence displacement agrees with integrated ramps")
		check(absf(float(mount.get_meta("travel_distance", 0.0)) - expected_distance) < 0.002, "Four-direction sequence path length")
		check(player.current_animation == "idle", "Four-direction sequence settles to idle")
		browser.travel_toggle.button_pressed = false
		check(not browser.travel_floor.visible, "In-place mode hides reference grid")
		for frame in range(1200):
			if not Preview.direction_sequence_active(mount):
				break
			player.advance(0.02)
			Preview.advance_direction_sequence(mount, 0.02, false)
		check(not Preview.direction_sequence_active(mount) and mount.position.is_zero_approx(), "In-place sequence completes without translation")
		Preview.start_direction_sequence(mount)
		browser.probe_pose.select(0)
		browser._probe_select_pose(0, true)
		check(not Preview.direction_sequence_active(mount) and player.speed_scale == 0.0, "Selection cancels sequence cleanly")
		browser._clear_preview()
		check(not is_instance_valid(browser.current), "Preview released on selection change")
	paused = false
	browser.free()
	print("SWAT_LIBRARY_TEST failures=", failures)
	quit(0 if failures == 0 else 1)
