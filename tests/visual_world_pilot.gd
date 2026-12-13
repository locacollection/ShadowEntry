extends SceneTree
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")
const Profiler = preload("res://scripts/rendering/performance_monitor.gd")
const SkinCompatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
const CPUSkin = preload("res://scripts/rendering/cpu_skin_diagnostic.gd")
const Licensed = preload("res://scripts/assets/licensed_character.gd")
const Layout = preload("res://scripts/world/interior_layout.gd")
const Scale = preload("res://scripts/world/world_scale.gd")
const Fixture = preload("res://scenes/world/visual_world_pilot.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)

func _run() -> void:
	var samples: Array[float] = [10.0, 20.0, 30.0, 40.0]
	var frame_stats := Profiler.summarize(samples)
	_check(is_equal_approx(float(frame_stats["fps"]), 40.0), "profiler FPS from actual mean interval")
	_check(is_equal_approx(float(frame_stats["mean_ms"]), 25.0), "profiler mean")
	_check(is_equal_approx(float(frame_stats["p95_ms"]), 40.0) and is_equal_approx(float(frame_stats["max_ms"]), 40.0), "profiler nearest-rank p95 and maximum")
	var empty_samples: Array[float] = []
	_check(Profiler.summarize(empty_samples).is_empty(), "no invented stats for empty window")
	_check(Profiler.memory_text(0.0) == "N/A" and Profiler.memory_text(1048576.0) == "1.0 MiB", "memory availability and units")
	var matrices: Array[Transform3D] = [Transform3D.IDENTITY, Transform3D(Basis.IDENTITY, Vector3(2, 0, 0))]
	var vertices := PackedVector3Array([Vector3(0, 1, 0)])
	var joints := PackedInt32Array([0, 1, 0, 0])
	var weights := PackedFloat32Array([0.25, 0.75, 0, 0])
	var blended := CPUSkin.deform(vertices, joints, weights, matrices)
	_check(blended.size() == 1 and blended[0].is_equal_approx(Vector3(1.5, 1, 0)), "CPU skin weighted transform")
	_check(CPUSkin.deform(vertices, PackedInt32Array([0, 9, 0, 0]), weights, matrices).is_empty(), "CPU skin rejects invalid joint index")
	_check(CPUSkin.deform(vertices, joints, PackedFloat32Array([0, 0, 0, 0]), matrices).is_empty(), "CPU skin rejects zero weight")
	var eight := CPUSkin.deform(vertices, PackedInt32Array([0, 1, 0, 0, 0, 0, 0, 0]), PackedFloat32Array([0.5, 0.5, 0, 0, 0, 0, 0, 0]), matrices)
	_check(eight.size() == 1 and eight[0].is_equal_approx(Vector3(1, 1, 0)), "CPU skin supports eight influences")
	var direction_bases: Array[Basis] = [Basis.IDENTITY, Basis(Vector3.FORWARD, PI * 0.5)]
	var rotated_normals := CPUSkin.deform_directions(PackedVector3Array([Vector3.RIGHT]), joints, PackedFloat32Array([0, 1, 0, 0]), direction_bases)
	_check(rotated_normals.size() == 1 and rotated_normals[0].is_equal_approx(Vector3.DOWN), "F2 shading direction follows bone rotation without translation")
	_check(CPUSkin.deform_directions(PackedVector3Array([Vector3.RIGHT]), joints, PackedFloat32Array([0, 0, 0, 0]), direction_bases).is_empty(), "F2 shading direction rejects zero influence")
	_check(SkinCompatibility.plausible_pose_bounds(AABB(Vector3(-0.3, 0.0, -0.25), Vector3(0.6, 1.8, 0.5))), "normal frozen pose bounds")
	_check(not SkinCompatibility.plausible_pose_bounds(AABB(Vector3.ZERO, Vector3(0.01, 0.01, 0.01))), "collapsed frozen pose rejected")
	_check(not SkinCompatibility.plausible_pose_bounds(AABB(Vector3(100, 0, 0), Vector3(0.6, 1.8, 0.5))), "displaced frozen pose rejected")
	_check(not SkinCompatibility.plausible_pose_bounds(AABB(Vector3.ZERO, Vector3(60, 180, 50))), "oversized frozen pose rejected")
	var skeleton := Skeleton3D.new()
	skeleton.add_bone("root")
	var skin := Skin.new()
	skin.add_named_bind("root", Transform3D.IDENTITY)
	_check(SkinCompatibility.validate_skin(skeleton, skin), "named skin resolves")
	skeleton.add_bone("second")
	var reordered := Skin.new()
	var inverse_pose := Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0))
	reordered.add_named_bind("second", inverse_pose)
	reordered.add_named_bind("root", Transform3D.IDENTITY)
	var explicit := SkinCompatibility.indexed_skin(skeleton, reordered)
	_check(explicit != null and explicit != reordered and explicit.get_bind_count() == 2, "F2 explicit skin is instance local")
	if explicit != null:
		_check(explicit.get_bind_bone(0) == 1 and explicit.get_bind_bone(1) == 0 and explicit.get_bind_pose(0).is_equal_approx(inverse_pose), "F2 preserves bind slot order and inverse bind pose")
		_check(explicit.get_bind_name(0).is_empty() and reordered.get_bind_name(0) == &"second", "F2 leaves imported named skin unchanged")
	var indexed := Skin.new()
	indexed.add_bind(0, Transform3D.IDENTITY)
	_check(SkinCompatibility.validate_skin(skeleton, indexed), "indexed skin resolves")
	skin.add_named_bind("missing", Transform3D.IDENTITY)
	_check(not SkinCompatibility.validate_skin(skeleton, skin), "invalid bind rejected")
	_check(SkinCompatibility.indexed_skin(skeleton, skin) == null, "F2 invalid skin cannot be normalized")
	var locomotion = preload("res://scripts/rendering/skeletal_locomotion.gd")
	_check(locomotion.select_mode("strafe_r", Vector2.RIGHT.rotated(deg_to_rad(46.0)), Vector2.RIGHT, "walk") == "walk", "F3.1 diagonal hysteresis preserves forward clip")
	_check(locomotion.select_mode("walk", Vector2.RIGHT.rotated(deg_to_rad(44.0)), Vector2.RIGHT, "strafe_r") == "strafe_r", "F3.1 diagonal hysteresis preserves side clip")
	_check(locomotion.select_mode("strafe_r", Vector2.RIGHT.rotated(deg_to_rad(60.0)), Vector2.RIGHT, "walk") == "strafe_r", "F3.1 deliberate sideways movement changes clip")
	_check(locomotion.select_mode("walk_b", Vector2.LEFT, Vector2.RIGHT, "walk") == "walk_b", "F3.1 reversal changes clip immediately")
	_check(locomotion.select_mode("idle", Vector2.RIGHT, Vector2.RIGHT, "walk") == "idle", "F3.1 stop enters idle")
	_check(locomotion.select_mode("walk", Vector2.DOWN, Vector2.DOWN, "strafe_l") == "walk", "F3.1 direction follows actor-relative heading")
	_check(locomotion.transition_seconds("walk", "idle") > locomotion.transition_seconds("idle", "walk"), "F3.1 stopping eases longer than starting")
	_check(is_equal_approx(locomotion.sample_fraction("strafe_r", TAU * 0.75, 0.0), 0.75) and is_equal_approx(locomotion.sample_fraction("walk", TAU * 1.25, 0.0), 0.25), "F3.1 locomotion uses continuous distance phase across clips")
	_check(is_equal_approx(locomotion.sample_fraction("idle", TAU * 0.75, TAU * 0.2), 0.2), "F3.1 idle uses independent phase")
	_check(is_equal_approx(locomotion.estimate_cycle(0.35, 0.45), 0.8), "F3.2 full cycle estimates actual foot excursions")
	_check(is_equal_approx(locomotion.estimate_cycle(0.01, 0.02), locomotion.DEFAULT_CYCLE_METERS), "F3.2 unusable stride sample falls back safely")
	_check(is_equal_approx(locomotion.estimate_cycle(2.0, 2.0), 1.8), "F3.2 stride calibration is bounded")
	_check(is_equal_approx(locomotion.advance_fraction(0.9, 0.2, 0.8), 0.15), "F3.2 calibrated phase wraps continuously")
	_check(is_equal_approx(locomotion.advance_fraction(0.2, 0.0, 1.2), 0.2), "F3.2 change of stride rate alone does not jump phase")
	_check(is_equal_approx(locomotion.advance_fraction(0.2, -0.5, 1.2), 0.2), "F3.2 distance reset does not reverse phase")
	var idle_posture = preload("res://scripts/rendering/skeletal_idle_posture.gd")
	var upright := Vector3.UP * 0.5
	var leaned := Vector3.UP.rotated(Vector3.FORWARD, deg_to_rad(27.0)) * 0.5
	var corrected: Vector3 = idle_posture.corrected_direction(leaned)
	_check(idle_posture.corrected_direction(upright).is_equal_approx(upright), "G2.1 preserves natural upright posture")
	_check(is_equal_approx(rad_to_deg(corrected.angle_to(Vector3.UP)), 17.0) and is_equal_approx(corrected.length(), leaned.length()), "G2.1 lean correction is bounded and preserves torso length")
	_check(idle_posture.corrected_direction(Vector3.DOWN).is_equal_approx(Vector3.DOWN), "G2.1 invalid inverted torso is not corrected")
	var torso_fixture := Skeleton3D.new()
	root.add_child(torso_fixture)
	torso_fixture.add_bone("Hips")
	torso_fixture.add_bone("mixamorig_Spine")
	torso_fixture.add_bone("mixamorig_Neck")
	torso_fixture.set_bone_parent(1, 0)
	torso_fixture.set_bone_parent(2, 1)
	torso_fixture.set_bone_rest(0, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, 0)))
	torso_fixture.set_bone_rest(1, Transform3D(Basis.IDENTITY, Vector3(0, 0.10, 0)))
	torso_fixture.set_bone_rest(2, Transform3D(Basis.IDENTITY, leaned))
	for bone in range(3):
		torso_fixture.reset_bone_pose(bone)
	torso_fixture.force_update_all_bone_transforms()
	var torso_bones: Vector2i = idle_posture.resolve(torso_fixture)
	_check(torso_bones == Vector2i(1, 2), "G2.1 resolves named spine ancestor")
	var torso_before := Licensed.capture_pose(torso_fixture)
	var raw_spine := torso_fixture.get_bone_pose_rotation(1)
	_check(idle_posture.apply(torso_fixture, torso_bones), "G2.1 rotation-only correction applies")
	var torso_after := Licensed.capture_pose(torso_fixture)
	var corrected_torso := torso_fixture.get_bone_global_pose(2).origin - torso_fixture.get_bone_global_pose(1).origin
	_check(corrected_torso.is_equal_approx(corrected), "G2.1 corrected torso reaches expected direction")
	_check(torso_before[0].is_equal_approx(torso_after[0]), "G2.1 root stays unchanged")
	for bone in range(3):
		_check(torso_before[bone].origin.is_equal_approx(torso_after[bone].origin) and torso_before[bone].basis.get_scale().is_equal_approx(torso_after[bone].basis.get_scale()), "G2.1 local translations and scales preserved")
	torso_fixture.set_bone_pose_rotation(1, raw_spine)
	torso_fixture.force_update_all_bone_transforms()
	idle_posture.apply(torso_fixture, torso_bones)
	_check(torso_fixture.get_bone_pose(1).is_equal_approx(torso_after[1]), "G2.1 restoring raw sample prevents cumulative correction")
	torso_fixture.free()
	var placement = preload("res://scripts/rendering/skeletal_foot_placement.gd")
	# G2.2: compact the idle stance without moving its centre or foot height.
	var wide_left := Vector3(-0.18, 0.1, -0.26)
	var wide_right := Vector3(0.18, 0.1, 0.26)
	var aligned: Dictionary = placement.idle_targets(wide_left, wide_right, Vector3.RIGHT, Vector3.BACK)
	var aligned_left: Vector3 = aligned["left"]
	var aligned_right: Vector3 = aligned["right"]
	_check(is_equal_approx(aligned_right.z - aligned_left.z, placement.IDLE_STANCE_WIDTH), "G2.2 reduces excessive lateral stance")
	_check(is_equal_approx(aligned_right.x - aligned_left.x, placement.IDLE_MAX_STAGGER), "G2.2 limits excessive stagger while retaining authored asymmetry")
	_check((aligned_left + aligned_right).is_equal_approx(wide_left + wide_right) and is_equal_approx(aligned_left.y, wide_left.y) and is_equal_approx(aligned_right.y, wide_right.y), "G2.2 preserves stance centre and ankle heights")
	var idle_half: Dictionary = placement.idle_targets(wide_left, wide_right, Vector3.RIGHT, Vector3.BACK, 0.5)
	_check(Vector3(idle_half["left"]).is_equal_approx(wide_left.lerp(aligned_left, 0.5)), "G2.2 idle correction blends on stop")
	var idle_extreme: Dictionary = placement.idle_targets(Vector3(-1, 0, -1), Vector3(1, 0, 1), Vector3.RIGHT, Vector3.BACK)
	_check(is_equal_approx(Vector3(idle_extreme["left"]).distance_to(Vector3(-1, 0, -1)), placement.IDLE_MAX_SHIFT), "G2.2 combined ankle displacement is bounded")
	var idle_natural: Dictionary = placement.idle_targets(Vector3(0, 0.1, -0.1), Vector3(0.1, 0.12, 0.1), Vector3.RIGHT, Vector3.BACK)
	_check(idle_natural["left"] == Vector3(0, 0.1, -0.1) and idle_natural["right"] == Vector3(0.1, 0.12, 0.1), "G2.2 natural authored stance is preserved")

	var hip_point := Vector3(0, 0.8, 0)
	var knee_point := Vector3(0.15, 0.4, 0)
	var foot_point := Vector3.ZERO
	var leg_result: Dictionary = placement.solve(hip_point, knee_point, foot_point, Vector3(0.04, 0.04, 0.04))
	_check(not leg_result.is_empty(), "F3.3 two-bone solve accepts reachable ankle")
	if not leg_result.is_empty():
		var solved_knee: Vector3 = leg_result["knee"]
		var solved_foot: Vector3 = leg_result["foot"]
		_check(is_equal_approx(hip_point.distance_to(solved_knee), hip_point.distance_to(knee_point)) and is_equal_approx(solved_knee.distance_to(solved_foot), knee_point.distance_to(foot_point)), "F3.3 maintains both segment lengths")
		_check(solved_foot.is_equal_approx(Vector3(0.04, 0.04, 0.04)), "F3.3 reachable ankle meets target")
	_check(is_zero_approx(placement.stance_shift(0.30)) and is_equal_approx(placement.stance_shift(0.42), 0.03) and is_equal_approx(placement.stance_shift(0.90), 0.06), "F3.3 lateral correction bounded")
	var contacts: Dictionary = {}
	_check(placement.contact_target(contacts, "left", Vector3.ZERO, 0.01) == Vector3.ZERO and contacts.has("left"), "F3.3 low ankle enters contact")
	_check(placement.contact_target(contacts, "left", Vector3(0.05, 0, 0), 0.01).is_zero_approx(), "F3.3 planted ankle compensates small world displacement")
	_check(placement.contact_target(contacts, "left", Vector3(0.15, 0, 0), 0.01).is_equal_approx(Vector3(0.05, 0, 0)), "F3.3 contact correction capped")
	_check(placement.contact_target(contacts, "left", Vector3(0.2, 0, 0), 0.01) == Vector3(0.2, 0, 0) and contacts.is_empty(), "F3.3 large displacement releases contact")
	placement.contact_target(contacts, "left", Vector3.ZERO, 0.01)
	_check(placement.contact_target(contacts, "left", Vector3(0.03, 0.1, 0), 0.1) == Vector3(0.03, 0.1, 0) and contacts.is_empty(), "F3.3 lifted foot releases contact")
	# F3.4: stationary angular movement uses alternating feet, without
	# moving the body root. A support foot partially holds its world anchor.
	var pivot_state: Dictionary = {}
	var pivot_left := Vector3(0, 0.1, -0.15)
	var pivot_right := Vector3(0, 0.1, 0.15)
	var turn_pose: Dictionary = placement.pivot_targets(pivot_left, pivot_right, Vector3.RIGHT, Vector3.BACK, Vector3(PI * 0.5, 1.0, 1.0), pivot_state)
	_check(is_equal_approx(turn_pose["left"].y, 0.1 + placement.PIVOT_LIFT) and turn_pose["right"].is_equal_approx(pivot_right), "F3.4 positive half-cycle lifts only left foot")
	turn_pose = placement.pivot_targets(pivot_left + Vector3(0.04, 0, 0), pivot_right + Vector3(0.04, 0, 0), Vector3.RIGHT, Vector3.BACK, Vector3(PI * 0.5, 1.0, 1.0), pivot_state)
	_check(turn_pose["right"].is_equal_approx(pivot_right), "F3.4 support resists horizontal drift")
	turn_pose = placement.pivot_targets(pivot_left, pivot_right, Vector3.RIGHT, Vector3.BACK, Vector3(PI * 1.5, 1.0, 1.0), pivot_state)
	_check(is_equal_approx(turn_pose["right"].y, 0.1 + placement.PIVOT_LIFT) and turn_pose["left"].is_equal_approx(pivot_left), "F3.4 next half-cycle lifts opposite foot")
	var reverse_state: Dictionary = {}
	var reverse_pose: Dictionary = placement.pivot_targets(pivot_left, pivot_right, Vector3.RIGHT, Vector3.BACK, Vector3(PI * 0.5, 1.0, -1.0), reverse_state)
	_check(reverse_pose["left"].x < 0.0 and is_equal_approx(reverse_pose["left"].y, 0.1 + placement.PIVOT_LIFT), "F3.4 reversing yaw reverses swing tangent")
	turn_pose = placement.pivot_targets(pivot_left, pivot_right, Vector3.RIGHT, Vector3.BACK, Vector3(PI * 0.5, 0.0, 1.0), pivot_state)
	_check(turn_pose["left"].is_equal_approx(pivot_left) and turn_pose["right"].is_equal_approx(pivot_right) and pivot_state.is_empty(), "F3.4 completed pivot releases both targets")
	var compact_solver = preload("res://scripts/rendering/skeletal_compact_pose.gd")
	_check(compact_solver.offset(Vector3.RIGHT, 0.0).is_zero_approx(), "F3.5 open-space pose is unchanged")
	_check(compact_solver.offset(Vector3.RIGHT, 0.5).is_equal_approx(Vector3.LEFT * compact_solver.MAX_SHIFT * 0.5), "F3.5 smooth clearance weight")
	_check(compact_solver.offset(Vector3.RIGHT, 2.0).is_equal_approx(Vector3.LEFT * compact_solver.MAX_SHIFT), "F3.5 bounded compact displacement")
	var arm_fixture := Skeleton3D.new()
	root.add_child(arm_fixture)
	for side in ["Left", "Right"]:
		var first := arm_fixture.get_bone_count()
		var lateral_offset := -0.2 if side == "Left" else 0.2
		arm_fixture.add_bone(side + "Arm")
		arm_fixture.add_bone(side + "ForeArm")
		arm_fixture.add_bone(side + "Hand")
		arm_fixture.set_bone_parent(first + 1, first)
		arm_fixture.set_bone_parent(first + 2, first + 1)
		arm_fixture.set_bone_rest(first, Transform3D(Basis.IDENTITY, Vector3(0, 0.8, lateral_offset)))
		arm_fixture.set_bone_rest(first + 1, Transform3D(Basis.IDENTITY, Vector3(0.18, -0.2, 0)))
		arm_fixture.set_bone_rest(first + 2, Transform3D(Basis.IDENTITY, Vector3(0.18, 0.2, 0)))
		for index in range(first, first + 3):
			arm_fixture.reset_bone_pose(index)
	arm_fixture.force_update_all_bone_transforms()
	var test_left: int = compact_solver.hand_bone(arm_fixture, "left")
	var test_right: int = compact_solver.hand_bone(arm_fixture, "right")
	var pair_before := Licensed.capture_pose(arm_fixture)
	var left_before := arm_fixture.get_bone_global_pose(test_left).origin
	var right_before := arm_fixture.get_bone_global_pose(test_right).origin
	var test_shift := Vector3.LEFT * 0.05
	_check(compact_solver.apply(arm_fixture, test_left, test_right, test_shift), "F3.5 valid two-arm pose correction")
	_check(arm_fixture.get_bone_global_pose(test_left).origin.distance_to(left_before + test_shift) <= compact_solver.MAX_ERROR and arm_fixture.get_bone_global_pose(test_right).origin.distance_to(right_before + test_shift) <= compact_solver.MAX_ERROR, "F3.5 both wrists follow common target")
	var pair_after := Licensed.capture_pose(arm_fixture)
	for index in range(pair_before.size()):
		_check(pair_before[index].origin.is_equal_approx(pair_after[index].origin) and pair_before[index].basis.get_scale().is_equal_approx(pair_after[index].basis.get_scale()), "F3.5 arm correction preserves translations and scales")
	_check(not compact_solver.apply(arm_fixture, test_left, -1, test_shift) and Licensed.capture_pose(arm_fixture) == pair_after, "F3.5 invalid chain leaves pose unchanged")
	arm_fixture.free()
	var start_pose := Licensed.capture_pose(skeleton)
	skeleton.set_bone_pose_position(0, Vector3(2, 0, 0))
	Licensed.blend_pose(skeleton, start_pose, 0.5)
	_check(skeleton.get_bone_pose_position(0).is_equal_approx(Vector3(1, 0, 0)), "bone pose transition interpolates without changing gameplay")
	skeleton.free()
	for p in [Vector2.ZERO, Vector2(80, -160), Vector2(-446, 296), Vector2(0.3, -0.7)]:
		_check(Pilot.to_game(Pilot.to_world(p, 2.0)).is_equal_approx(p), "meter round-trip")
	_check(Pilot.to_world(Vector2(80, -160)).is_equal_approx(Vector3(1, 0, -2)), "80 units = 1 meter")
	var hit: Variant = Pilot.ground_intersection(Vector3(1, 4, -2), Vector3.DOWN)
	_check(hit == Vector2(80, -160), "ray to gameplay plane")
	_check(Pilot.ground_intersection(Vector3.UP, Vector3.RIGHT) == null, "parallel ray rejected")
	_check(Pilot.ground_intersection(Vector3.UP, Vector3.UP) == null, "backward ray rejected")
	var rectangles: Array[Rect2] = [Rect2(0, 0, 80, 40), Rect2(40, 0, 80, 40)]
	var cap_area := 0.0
	var side_area := 0.0
	for quad in Pilot.wall_quads(rectangles, 2.0):
		var p: Array = quad["points"]
		var a: Vector3 = p[0]
		var b: Vector3 = p[1]
		var d: Vector3 = p[3]
		var area := (b - a).cross(d - a).length()
		if quad["normal"] == Vector3.UP:
			cap_area += area
		else:
			side_area += area
	_check(is_equal_approx(cap_area, 0.75), "union cap area, no duplicated overlap")
	_check(is_equal_approx(side_area, 8.0), "union perimeter, no hidden internal sides")
	var map_rects: Array[Rect2] = []
	for spec in Layout.wall_specs():
		map_rects.append(spec["bounds"])
	for opening in Layout.OPENINGS:
		for bounds in map_rects:
			_check(not bounds.has_point(opening["position"]), "wall opening preserved")
	var scene := Fixture.instantiate()
	root.add_child(scene)
	await process_frame
	var camera := scene.get_node_or_null("PilotCamera") as Camera3D
	_check(camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "perspective pilot camera")
	var wall := scene.get_node_or_null("JoinedWalls") as MeshInstance3D
	_check(wall != null and wall.mesh != null, "joined wall mesh present")
	var actor_count := 0
	var reserved: Array = []
	for node in scene.get_children():
		if node is MeshInstance3D and node.mesh is CapsuleMesh:
			var p := Pilot.to_game(node.position)
			_check(Layout.spawn_is_clear(p, false, Scale.OPERATOR_BODY_RADIUS, reserved), "visual spawn matches gameplay clearance")
			reserved.append(p)
			actor_count += 1
	_check(actor_count == Layout.START_POINTS.size(), "all actors represented")
	scene.queue_free()
	await process_frame
	# Exercise the optional HUD mirror against the real gameplay scene.
	var game = preload("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	_check(not is_instance_valid(game.live_3d_preview), "preview is lazy and off by default")
	game._toggle_live_3d()
	var preview = game.live_3d_preview
	_check(preview.visible and preview.target.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "preview opens and renders")
	var member = game.operator_roster[0]
	var origin: Vector2 = game.floor_registry.origin(game.viewed_floor)
	var proxy: Node3D = preview.actors.get(member.name)
	_check(proxy != null and proxy.position.is_equal_approx(Pilot.to_world(member.global_position - origin)), "actor mirror matches authoritative position")
	var initial: Vector2 = member.global_position
	var initial_facing: Vector2 = member.facing_direction
	member.global_position += Vector2(8, 4)
	member.facing_direction = Vector2.DOWN
	preview._sync()
	_check(proxy != null and proxy.position.is_equal_approx(Pilot.to_world(member.global_position - origin)), "actor mirror follows movement")
	_check(proxy != null and is_equal_approx(proxy.rotation.y, -PI * 0.5), "actor mirror follows facing")
	member.global_position = initial
	member.facing_direction = initial_facing
	_check(preview.openings.size() == Layout.OPENINGS.size(), "all map openings mirrored")
	_check(preview.pilot.has_node("SharedGround"), "textured ground built in shared world")
	_check(preview.pilot.has_node("ArtBuilder"), "existing detailed furniture builder used")
	var joined := preview.pilot.get_node("JoinedWalls") as MeshInstance3D
	_check(joined.get_surface_override_material(1) is ShaderMaterial, "cutaway cap uses architectural section material")
	# G1.1: the exposed side band and top share the same section material.
	var section = preload("res://scripts/rendering/wall_section_profile.gd")
	var section_mesh: ArrayMesh = joined.mesh as ArrayMesh
	_check(section_mesh.get_surface_count() == 3, "G1.1 joined wall has body, cap and band")
	var top_material := joined.get_surface_override_material(1) as ShaderMaterial
	_check(top_material == joined.get_surface_override_material(2), "G1.1 shared material on wall top and band")
	_check(top_material.get_shader_parameter("section_color") == section.TOP and top_material.get_shader_parameter("edge_color") == section.EDGE, "G1.1 common architectural colors")
	var band_vertices: PackedVector3Array = section_mesh.surface_get_arrays(2)[Mesh.ARRAY_VERTEX]
	var band_min := INF
	var band_max := -INF
	for vertex in band_vertices:
		band_min = minf(band_min, vertex.y)
		band_max = maxf(band_max, vertex.y)
	_check(is_equal_approx(band_max, Scale.WALL_CUTAWAY_METERS) and is_equal_approx(band_max - band_min, section.THICKNESS), "G1.1 physical cap band has specified thickness")
	var body_vertices: PackedVector3Array = section_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var body_max := -INF
	for vertex in body_vertices:
		body_max = maxf(body_max, vertex.y)
	_check(is_equal_approx(body_max, band_min), "G1.1 body and cap meet without overlap")
	# G1.2: both renderers share one perimeter strip specification.
	var primary_rim := joined.get_node_or_null("CutawayRim") as MeshInstance3D
	_check(is_instance_valid(primary_rim), "G1.2 primary wall has a perimeter rim")
	if is_instance_valid(primary_rim):
		_check(primary_rim.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and primary_rim.mesh.get_surface_count() == 1, "G1.2 rim is batched and non-casting")
		var rim_arrays: Array = (primary_rim.mesh as ArrayMesh).surface_get_arrays(0)
		var rim_vertices: PackedVector3Array = rim_arrays[Mesh.ARRAY_VERTEX]
		var rim_colors: PackedColorArray = rim_arrays[Mesh.ARRAY_COLOR]
		var exposed_edges := 0
		var wall_rectangles: Array[Rect2] = []
		for spec in Layout.wall_specs():
			wall_rectangles.append(spec["bounds"])
		for quad in Pilot.wall_quads(wall_rectangles, Scale.WALL_CUTAWAY_METERS):
			if quad["normal"] != Vector3.UP:
				exposed_edges += 1
		_check(rim_vertices.size() == exposed_edges * 6 and rim_colors.size() == rim_vertices.size(), "G1.2 only exposed edges receive rim strips")
		for index in range(0, rim_vertices.size(), 6):
			_check(is_equal_approx(rim_vertices[index].y, Scale.WALL_CUTAWAY_METERS + section.RIM_OFFSET), "G1.2 rim stays on the cap plane")
			_check(is_equal_approx(rim_vertices[index + 1].distance_to(rim_vertices[index + 2]), section.RIM_WIDTH), "G1.2 rim uses uniform physical width")
		_check(rim_colors[0].is_equal_approx(section.RIM) and rim_colors[2].is_equal_approx(section.RIM_INNER), "G1.2 rim uses common edge gradient")
	_check(is_equal_approx(Pilot.WALL_HEIGHT, TacticalFloor.WALL_RENDER_HEIGHT / Scale.UNITS_PER_METER) and is_equal_approx(joined.get_aabb().end.y, Scale.WALL_CUTAWAY_METERS), "Classic and playable 3D use identical architectural section height")
	var sun := preview.pilot.get_node("SceneSun") as DirectionalLight3D
	_check(sun.shadow_opacity < 0.7 and sun.light_energy < 0.6, "softened sunlight and shadows")
	# F5.3: both visible operator renderers use their own actual geometry
	# as native dynamic casters. Invisible helper and contact meshes do not.
	var dynamic_api = preload("res://scripts/rendering/operator_dynamic_shadow.gd")
	_check(sun.shadow_enabled and is_equal_approx(sun.shadow_opacity, dynamic_api.OPACITY) and is_equal_approx(sun.shadow_normal_bias, dynamic_api.NORMAL_BIAS), "F5.3 shared directional shadow settings")
	_check(sun.directional_shadow_blend_splits and sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, "F5.3 bounded two-split shadow budget")
	for actor_id in preview.actors:
		if preview.rigs.has(actor_id):
			var skin_mount: Node3D = preview.rigs[actor_id]
			for mesh_node in skin_mount.find_children("*", "MeshInstance3D", true, false):
				var part := mesh_node as MeshInstance3D
				if part.mesh != null:
					_check(part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "F5.3 skeletal and equipment geometry casts dynamic shadows")
		_check(preview.actor_shadows[actor_id].cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "F5.3 contact receiver cannot cast a duplicate shadow")
	_check(preview.pilot.has_node("RoomLights"), "room lights restored")
	# F5.2: room edge blends must be continuous and stay isolated to the
	# actor's own rendering layer. No simulation lights or physics changes.
	var operator_light_api = preload("res://scripts/rendering/operator_zone_lighting.gd")
	var zone_rect := Rect2(0, 0, 200, 200)
	var light_fixture: Array = [{"bounds": zone_rect, "position": zone_rect.get_center(), "color": Color("#ffead6"), "energy": 0.5, "range": 5.0, "height": 2.15}]
	var inside_profile: Dictionary = operator_light_api.sample(Vector2(100, 100), light_fixture)
	var outside_profile: Dictionary = operator_light_api.sample(Vector2(-100, 100), light_fixture)
	var doorway_profile: Dictionary = operator_light_api.sample(Vector2(0, 100), light_fixture)
	_check(is_equal_approx(float(inside_profile["indoor"]), 1.0) and is_zero_approx(float(outside_profile["indoor"])), "F5.2 interior and exterior illumination profiles")
	_check(is_equal_approx(float(doorway_profile["indoor"]), 0.5) and float(doorway_profile["energy"]) > float(outside_profile["energy"]) and float(doorway_profile["energy"]) < float(inside_profile["energy"]), "F5.2 gradual doorway blend")
	var edge_inside: float = operator_light_api.room_weight(Vector2(0.1, 100), zone_rect)
	var edge_outside: float = operator_light_api.room_weight(Vector2(-0.1, 100), zone_rect)
	_check(absf(edge_inside - edge_outside) < 0.01, "F5.2 no abrupt boundary transition")
	_check(operator_light_api.actor_layer(0) != operator_light_api.actor_layer(1) and operator_light_api.actor_layer(8) == 0, "F5.2 distinct bounded actor layers")
	_check(preview.actor_lights.size() == preview.actors.size() and not preview.actor_light_zones.is_empty(), "F5.2 room profiles and actor lights initialized")
	var used_actor_layers := 0
	for actor_id in preview.actor_lights:
		var fill_light: OmniLight3D = preview.actor_lights[actor_id]
		var layer: int = preview.actor_light_layers[actor_id]
		_check(is_instance_valid(fill_light) and layer != 0 and fill_light.light_cull_mask == layer and not fill_light.shadow_enabled, "F5.2 isolated non-shadow-casting actor light")
		_check((used_actor_layers & layer) == 0, "F5.2 no other actor shares fill layer")
		used_actor_layers |= layer
		if preview.rigs.has(actor_id):
			var skeletal_mount: Node3D = preview.rigs[actor_id]
			for mesh_node in skeletal_mount.find_children("*", "MeshInstance3D", true, false):
				var lit_mesh := mesh_node as MeshInstance3D
				_check((lit_mesh.layers & layer) != 0, "F5.2 skeletal character receives own fill")
		_check((preview.actor_shadows[actor_id].layers & layer) == 0, "F5.2 contact shadow remains unaffected")
	for ground_node in preview.pilot.get_node("SharedGround").find_children("*", "MeshInstance3D", true, false):
		var ground_mesh := ground_node as MeshInstance3D
		_check((ground_mesh.layers & used_actor_layers) == 0, "F5.2 operator lights do not illuminate floor geometry")
	_check(preview.pilot.has_node("OutdoorArt"), "outdoor art builder restored")
	for id in preview.openings:
		var opening: Node3D = preview.openings[id]
		_check(opening.has_node("LeafPivot") or opening.has_node("SlidingPane"), "detailed animated opening")
		_check(opening.find_children("JambCap*", "MeshInstance3D", true, false).size() == 2, "G1.3 consistent jamb caps")
		_check(opening.find_children("JambReveal*", "MeshInstance3D", true, false).size() == 2, "G1.3 recessed jamb finish")
		if opening.has_node("LeafPivot"):
			var leaf_pivot: Node3D = opening.get_node("LeafPivot")
			_check(leaf_pivot.has_node("DoorLeaf") and leaf_pivot.find_children("HandleGrip*", "MeshInstance3D", true, false).size() == 2, "G1.3 hardware follows door pivot on both faces")
		else:
			var window_pane: MeshInstance3D = opening.get_node("SlidingPane")
			_check(opening.has_node("SillCap") and window_pane.has_node("SashTop"), "G1.3 window sill and moving sash")
			_check(window_pane.find_children("SashStile*", "MeshInstance3D", true, false).size() == 2, "G1.3 both sash edges follow pane")

	var floor_node: TacticalFloor = game.floor_registry.floors[game.viewed_floor]
	for spec in floor_node.furniture_specs():
		var mount := preview.pilot.get_node_or_null(NodePath(String(spec["id"]))) as Node3D
		_check(mount != null and mount.position.is_equal_approx(Pilot.to_world(spec["bounds"].get_center())), "furniture mount aligned to gameplay footprint")
	if ResourceLoader.exists("res://assets/characters/licensed/soldier.glb"):
		_check(preview.rigs.size() == game.operator_roster.size(), "licensed rigs attached for visible operators")
	preview._set_skeletal(false)
	# F5.1: a shared transparent contact receiver replaces opaque green discs.
	var contact_api = preload("res://scripts/rendering/operator_contact_shadow.gd")
	var receiver_specs: Array = [{"bounds": Rect2(0, 0, 200, 200), "height": -0.08}, {"bounds": Rect2(20, 20, 40, 40), "height": 0.01}]
	_check(is_equal_approx(contact_api.receiver_height(Vector2(30, 30), receiver_specs), 0.01 + contact_api.RECEIVER_OFFSET), "F5.1 highest overlapping floor receives contact shadow")
	_check(is_equal_approx(contact_api.receiver_height(Vector2(100, 100), receiver_specs), -0.08 + contact_api.RECEIVER_OFFSET), "F5.1 outdoor surface receives contact shadow")
	_check(is_equal_approx(contact_api.receiver_height(Vector2(-100, -100), receiver_specs), contact_api.RECEIVER_OFFSET), "F5.1 missing floor uses safe height")
	_check(preview.actor_shadows.size() == preview.actors.size(), "F5.1 each actor has one contact receiver")
	var shared_shadow_mesh: Mesh = null
	var shared_shadow_material: Material = null
	for id in preview.actor_shadows:
		var shadow: MeshInstance3D = preview.actor_shadows[id]
		_check(shadow.get_parent() == preview.actors[id] and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "F5.1 shadow follows actor without casting shadows")
		_check(shadow.mesh is PlaneMesh and shadow.material_override is ShaderMaterial, "F5.1 soft analytic shadow uses a plane and shared shader")
		if shared_shadow_mesh == null:
			shared_shadow_mesh = shadow.mesh
			shared_shadow_material = shadow.material_override
		else:
			_check(shadow.mesh == shared_shadow_mesh and shadow.material_override == shared_shadow_material, "F5.1 contact shadow resources shared across actors")
	_check(preview.skeletal_enabled and preview.rig_toggle.disabled and preview.rig_toggle.button_pressed, "retired model cannot be selected by UI or old callback")
	for actor_id in preview.actors:
		var actor_proxy: Node3D = preview.actors[actor_id]
		var expected_children := 2 if preview.rigs.has(actor_id) else 1
		_check(actor_proxy.get_child_count() == expected_children, "unified actor contains only licensed rig and contact receiver, no alternate mesh")
	preview._set_skeletal(true)
	if preview.rigs.has(member.name):
		var report: Dictionary = preview.skin_reports[member.name]
		var usable: bool = report["usable"]
		_check(int(report["indexed"]) > 0 and report["indexed"] == report["valid"], "F2 imported model uses explicit indexed bindings")
		# Test the actual imported geometry, not just the existence of bindings.
		var imported: Node3D = preview.rigs[member.name]
		var detail_api = preload("res://scripts/rendering/skeletal_equipment_details.gd")
		_check(int(imported.get_meta("protective_detail_surfaces", 0)) == 2, "F4.2 both fitted protective detail surfaces attached")
		_check(detail_api.armor_uv(Vector3(0.06, 1.615, 0.15)).is_equal_approx(Vector2(0.75, 0.5)), "F4.4 front identification UV orientation")
		_check(detail_api.armor_uv(Vector3(0.06, 1.615, -0.15)).is_equal_approx(Vector2(0.25, 0.5)), "F4.4 rear identification UV orientation")
		_check(detail_api.armor_uv(Vector3(0.4, 2.0, 0.15)).is_equal_approx(Vector2(1.0, 0.0)), "F4.4 projected UV remains bounded")
		var identification_count := 0
		var detail_count := 0
		var detail_triangles := 0
		for detail_node in imported.find_children("PoliceProtectiveDetails", "MeshInstance3D", true, false):
			var detail_part := detail_node as MeshInstance3D
			var detail_mesh := detail_part.mesh as ArrayMesh
			_check(detail_part.has_meta("diagnostic_valid_skin"), "F4.2 panel mesh validated with same animated skeleton")
			for surface in range(detail_mesh.get_surface_count()):
				detail_count += 1
				var panel_arrays: Array = detail_mesh.surface_get_arrays(surface)
				var panel_vertices: PackedVector3Array = panel_arrays[Mesh.ARRAY_VERTEX]
				var panel_joints: PackedInt32Array = panel_arrays[Mesh.ARRAY_BONES]
				var panel_weights: PackedFloat32Array = panel_arrays[Mesh.ARRAY_WEIGHTS]
				detail_triangles += panel_arrays[Mesh.ARRAY_INDEX].size() / 3
				_check(not panel_vertices.is_empty() and panel_joints.size() == panel_weights.size() and panel_joints.size() in [panel_vertices.size() * 4, panel_vertices.size() * 8], "F4.2 skinned panel has complete original joint influences")
				_check(panel_arrays[Mesh.ARRAY_NORMAL].size() == panel_vertices.size(), "F4.2 protective panel contains surface normals")
				var panel_material := detail_mesh.surface_get_material(surface) as StandardMaterial3D
				if panel_material != null and panel_material.resource_name == "SE_Police_armor":
					identification_count += 1
					var patch_uv: PackedVector2Array = panel_arrays[Mesh.ARRAY_TEX_UV]
					_check(patch_uv.size() == panel_vertices.size(), "F4.4 every fitted armor vertex has identification UV")
					for uv in patch_uv:
						_check(uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0, "F4.4 valid armor identification UV")
					_check(panel_material.albedo_texture != null and panel_material.albedo_texture.get_width() == 512 and not panel_material.texture_repeat, "F4.4 original vector identification texture bound without repetition")
					_check(panel_material.albedo_color.is_equal_approx(Color.WHITE), "F4.4 identification lettering not multiplied by dark armor tint")
			_check(detail_api.make_mesh(detail_part.get_parent().mesh) == detail_mesh, "F4.2 protective mesh shared across operator instances")
		_check(detail_count == 2 and detail_triangles > 0 and detail_triangles <= detail_api.MAX_TRIANGLES, "F4.2 fitted detail surfaces respect triangle budget")
		_check(identification_count == 1, "F4.4 exactly one fitted armor identification surface")
		var police_count := 0
		_check(int(imported.get_meta("police_surfaces", 0)) == Licensed.POLICE_PALETTE.size(), "F4.1 all six named garment and equipment materials adapted")
		for mesh_node in imported.find_children("*", "MeshInstance3D", true, false):
			var mesh_part := mesh_node as MeshInstance3D
			for surface in range(mesh_part.mesh.get_surface_count()):
				var authored := mesh_part.mesh.surface_get_material(surface) as StandardMaterial3D
				var adapted := mesh_part.get_active_material(surface) as StandardMaterial3D
				if authored == null or adapted == null:
					continue
				var key := authored.resource_name.to_lower()
				if Licensed.POLICE_PALETTE.has(key):
					police_count += 1
					var expected: Color = Licensed.POLICE_PALETTE[key]
					_check(adapted.albedo_color.is_equal_approx(expected) and adapted != authored and is_zero_approx(adapted.metallic), "F4.1 police surface uses independent matte palette: " + key)
					if key in Licensed.FABRIC_SURFACES:
						var format: int = mesh_part.mesh.surface_get_format(surface)
						_check(bool(format & Mesh.ARRAY_FORMAT_TEX_UV), "F4.3 imported fabric has UVs")
						var textile: Dictionary = Licensed.textile_maps(key)
						_check(textile.size() == 3, "F4.3 verified photographic texture set available: " + key)
						if textile.size() == 3:
							_check(adapted.albedo_texture == textile["diff"] and adapted.roughness_texture == textile["rough"], "F4.3 diffuse and roughness maps applied: " + key)
							if bool(format & Mesh.ARRAY_FORMAT_TANGENT):
								_check(adapted.normal_enabled and adapted.normal_texture == textile["nor_gl"], "F4.3 compatible fabric receives scanned normals")
							else:
								_check(not adapted.normal_enabled, "F4.3 no tangent-space normal without tangents")
							_check(textile["diff"].get_width() == 1024 and textile["nor_gl"].get_width() == 1024, "F4.3 uses 1K photographic textile maps")
							_check(Licensed.textile_maps(key)["diff"] == textile["diff"], "F4.3 maps shared across character materials")
							_check(adapted.texture_repeat and adapted.uv1_scale.x > 1.0, "F4.3 textile repeats in existing garment UVs")
				else:
					_check(adapted.albedo_color.is_equal_approx(authored.albedo_color), "F4.1 non-garment color preserved: " + key)
		_check(police_count == Licensed.POLICE_PALETTE.size(), "F4.1 named material coverage")
		var matte_count := 0
		const MATERIAL_EPSILON := 0.00001
		for node in imported.find_children("*", "MeshInstance3D", true, false):
			var part := node as MeshInstance3D
			for surface in range(part.mesh.get_surface_count()):
				var matte := part.get_active_material(surface) as StandardMaterial3D
				if matte != null:
					matte_count += 1
					# Rendering material scalars are stored at single precision.
					# Allow rounding, not substantive material-policy violations.
					_check(matte.roughness >= 0.82 - MATERIAL_EPSILON and matte.metallic <= 0.12 + MATERIAL_EPSILON and matte.metallic_specular <= 0.25 + MATERIAL_EPSILON, "matte operator surface %d: roughness=%.9f metallic=%.9f specular=%.9f" % [surface, matte.roughness, matte.metallic, matte.metallic_specular])
					var source_material: Material = part.mesh.surface_get_material(surface)
					var fabric_key: String = source_material.resource_name.to_lower() if source_material != null else ""
					var expected_roughness: Texture2D = null
					if fabric_key in Licensed.FABRIC_SURFACES and matte.albedo_texture != null:
						expected_roughness = Licensed.textile_maps(fabric_key).get("rough")
					_check(part.get_surface_override_material(surface) == matte and matte.metallic_texture == null and matte.roughness_texture == expected_roughness, "matte material override and photographic roughness policy applied")
		_check(matte_count > 0, "matte character material coverage")
		print("MATTE_SURFACE_VALIDATION count=", matte_count)
		var rest_report := SkinCompatibility.pose_snapshot(imported, proxy, true)
		_check(bool(rest_report["usable"]), "normalized imported rest pose has human-sized bounds: " + str(rest_report["bounds"]))
		if is_instance_valid(rest_report["mount"]):
			rest_report["mount"].free()
		var lit_report := SkinCompatibility.pose_snapshot(imported, proxy, true, true)
		_check(bool(lit_report["usable"]), "F2 lit licensed rest pose retains valid human-scale bounds: " + str(lit_report["reason"]))
		if is_instance_valid(lit_report["mount"]):
			var lit_mount: Node3D = lit_report["mount"]
			for child in lit_mount.find_children("*", "MeshInstance3D", true, false):
				var baked_part := child as MeshInstance3D
				_check(baked_part.skin == null and baked_part.skeleton.is_empty(), "F2 lit preview does not depend on GPU skin binding")
				for surface in range(baked_part.mesh.get_surface_count()):
					var arrays: Array = baked_part.mesh.surface_get_arrays(surface)
					_check(arrays[Mesh.ARRAY_NORMAL] != null and arrays[Mesh.ARRAY_NORMAL].size() == arrays[Mesh.ARRAY_VERTEX].size(), "F2 lit baked surface has normals")
					var lit_material := baked_part.get_surface_override_material(surface) as StandardMaterial3D
					_check(lit_material != null and lit_material.shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "F2 lit preview uses actual surface lighting")
			lit_mount.free()
		# Check deterministic pose isolation on the actual pinned character,
		# including bones not necessarily tracked by every imported clip.
		var isolation_rig := Licensed.skeleton(imported)
		Licensed.sample(imported, "idle", 0.35)
		var reference_pose := Licensed.capture_pose(isolation_rig)
		Licensed.sample(imported, "strafe_r", 0.8)
		for bone in range(isolation_rig.get_bone_count()):
			var raw_rotation := isolation_rig.get_bone_pose_rotation(bone)
			isolation_rig.set_bone_pose_rotation(bone, raw_rotation * Quaternion(Vector3.RIGHT, 0.15))
		Licensed.sample(imported, "idle", 0.35)
		var repeated_pose := Licensed.capture_pose(isolation_rig)
		for bone in range(reference_pose.size()):
			_check(reference_pose[bone].is_equal_approx(repeated_pose[bone]), "G2.2 actual idle sample independent of previous clip and procedural rotations")
		var l_index := Licensed.foot_bone(isolation_rig, "left")
		var r_index := Licensed.foot_bone(isolation_rig, "right")
		if l_index >= 0 and r_index >= 0:
			for phase in [0.0, 0.25, 0.5, 0.75]:
				Licensed.sample(imported, "idle", float(phase))
				var left_world := isolation_rig.global_transform * isolation_rig.get_bone_global_pose(l_index).origin
				var right_world := isolation_rig.global_transform * isolation_rig.get_bone_global_pose(r_index).origin
				var displacement := right_world - left_world
				var width := absf(displacement.dot(imported.global_transform.basis.z.normalized()))
				var stagger := absf(displacement.dot(imported.global_transform.basis.x.normalized()))
				var base_idle := Licensed.capture_pose(isolation_rig)
				var idle_contacts: Dictionary = {}
				placement.apply(isolation_rig, imported, l_index, r_index, "idle", {}, idle_contacts, false)
				var after_left := isolation_rig.global_transform * isolation_rig.get_bone_global_pose(l_index).origin
				var after_right := isolation_rig.global_transform * isolation_rig.get_bone_global_pose(r_index).origin
				var after_delta := after_right - after_left
				print("G2_2_ACTUAL_IDLE phase=", phase, " width=", width, " stagger=", stagger, " corrected_width=", absf(after_delta.dot(imported.global_transform.basis.z.normalized())), " corrected_stagger=", absf(after_delta.dot(imported.global_transform.basis.x.normalized())))
				var corrected_idle := Licensed.capture_pose(isolation_rig)
				for bone in range(base_idle.size()):
					_check(base_idle[bone].origin.is_equal_approx(corrected_idle[bone].origin) and base_idle[bone].basis.get_scale().is_equal_approx(corrected_idle[bone].basis.get_scale()), "G2.2 actual idle correction preserves bone dimensions")
		# Validate the replacement on the actual imported skeletal asset.
		var standing_api = preload("res://scripts/rendering/calibrated_standing_pose.gd")
		Licensed.sample(imported, "idle", 0.0)
		var standing_source := Licensed.capture_pose(isolation_rig)
		var standing_root := imported.global_transform
		var calibrated_ok: bool = standing_api.apply(imported, isolation_rig, l_index, r_index, idle_posture.resolve(isolation_rig))
		_check(calibrated_ok, "calibrated standing pose must solve on actual imported rig")
		if calibrated_ok:
			var standing_result := Licensed.capture_pose(isolation_rig)
			var standing_delta: Vector3 = standing_api.ankle(isolation_rig, r_index) - standing_api.ankle(isolation_rig, l_index)
			_check(absf(absf(standing_delta.dot(imported.global_transform.basis.z.normalized())) - standing_api.WIDTH) <= standing_api.TARGET_ERROR * 2.0, "actual calibrated stance has compact lateral separation")
			_check(absf(absf(standing_delta.dot(imported.global_transform.basis.x.normalized())) - standing_api.STAGGER) <= standing_api.TARGET_ERROR * 2.0, "actual calibrated stance has compact fore-aft separation")
			for bone in range(standing_result.size()):
				_check(standing_source[bone].origin.is_equal_approx(standing_result[bone].origin) and standing_source[bone].basis.get_scale().is_equal_approx(standing_result[bone].basis.get_scale()), "calibrated pose preserves bone dimensions")
			_check(imported.global_transform.is_equal_approx(standing_root), "calibrated pose does not move or resize actor")
			var standing_mesh := SkinCompatibility.pose_snapshot(imported, proxy)
			_check(bool(standing_mesh["usable"]), "calibrated standing mesh has valid human-sized bounds")
			if is_instance_valid(standing_mesh["mount"]):
				standing_mesh["mount"].free()
			Licensed.sample(imported, "walk", 0.25)
			_check(standing_api.apply(imported, isolation_rig, l_index, r_index, idle_posture.resolve(isolation_rig)), "cached calibrated pose restores after locomotion")
			var standing_repeat := Licensed.capture_pose(isolation_rig)
			for bone in range(standing_result.size()):
				_check(standing_repeat[bone].is_equal_approx(standing_result[bone]), "calibrated pose is repeatable")
			Licensed.sample(imported, "idle", 0.0)
			var raw_again := Licensed.capture_pose(isolation_rig)
			for bone in range(standing_source.size()):
				_check(raw_again[bone].is_equal_approx(standing_source[bone]), "raw diagnostic retains original source animation")
		var stride_report := Licensed.calibrate_strides(imported)
		_check(stride_report.size() == 4, "F3.2 all four imported locomotion clips have measurable foot bones")
		for clip_mode in stride_report:
			var stride_entry: Dictionary = stride_report[clip_mode]
			var cycle: float = stride_entry["cycle"]
			_check(is_finite(cycle) and cycle >= 0.4 and cycle <= 1.8 and is_finite(float(stride_entry["max_lateral_span"])), "F3.2 measured clip calibration is finite and bounded")
		var actual_rig: Skeleton3D = Licensed.skeleton(imported)
		Licensed.sample(imported, "walk", 0.35)
		var before_correction := Licensed.capture_pose(actual_rig)
		var world_before := imported.global_transform
		var contact_state: Dictionary = {}
		placement.apply(actual_rig, imported, Licensed.foot_bone(actual_rig, "left"), Licensed.foot_bone(actual_rig, "right"), "walk", stride_report.get("walk", {}), contact_state, true)
		var after_correction := Licensed.capture_pose(actual_rig)
		for bone in range(before_correction.size()):
			_check(before_correction[bone].origin.is_equal_approx(after_correction[bone].origin) and before_correction[bone].basis.get_scale().is_equal_approx(after_correction[bone].basis.get_scale()), "F3.3 actual rig preserves local bone translation and scale")
		_check(imported.global_transform.is_equal_approx(world_before), "F3.3 correction leaves character root transform unchanged")
		Licensed.sample(imported, "idle", 0.2)
		var pivot_before := Licensed.capture_pose(actual_rig)
		var actual_pivot: Dictionary = {}
		placement.apply(actual_rig, imported, Licensed.foot_bone(actual_rig, "left"), Licensed.foot_bone(actual_rig, "right"), "idle", {}, actual_pivot, false, Vector3(PI * 0.5, 1.0, 1.0))
		var pivot_after := Licensed.capture_pose(actual_rig)
		for bone in range(pivot_before.size()):
			_check(pivot_before[bone].origin.is_equal_approx(pivot_after[bone].origin) and pivot_before[bone].basis.get_scale().is_equal_approx(pivot_after[bone].basis.get_scale()), "F3.4 actual pivot preserves local bone translation and scale")
		_check(imported.global_transform.is_equal_approx(world_before), "F3.4 actual pivot does not move root")
		Licensed.sample(imported, "idle", 0.25)
		var left_hand: int = compact_solver.hand_bone(actual_rig, "left")
		var right_hand: int = compact_solver.hand_bone(actual_rig, "right")
		_check(left_hand >= 0 and right_hand >= 0, "F3.5 imported model hand chains resolve")
		var compact_before := Licensed.capture_pose(actual_rig)
		var compact_shift: Vector3 = compact_solver.offset(imported.global_transform.basis.x, 0.65)
		var compact_applied: bool = compact_solver.apply(actual_rig, left_hand, right_hand, compact_shift)
		var compact_after := Licensed.capture_pose(actual_rig)
		for bone in range(compact_before.size()):
			_check(compact_before[bone].origin.is_equal_approx(compact_after[bone].origin) and compact_before[bone].basis.get_scale().is_equal_approx(compact_after[bone].basis.get_scale()), "F3.5 actual rig preserves bone translation and scale")
		if not compact_applied:
			_check(compact_before == compact_after, "F3.5 actual rig rollback is atomic")
		_check(imported.global_transform.is_equal_approx(world_before), "F3.5 root transform unchanged")
		var corrected_report := SkinCompatibility.pose_snapshot(imported, proxy)
		_check(bool(corrected_report["usable"]), "F3.3 corrected imported pose remains human-sized")
		if is_instance_valid(corrected_report["mount"]):
			corrected_report["mount"].free()
		var licensed = preload("res://scripts/assets/licensed_character.gd")
		for mode in ["idle", "walk", "walk_b", "strafe_l", "strafe_r"]:
			licensed.sample(imported, mode, 0.35)
			var posed_report := SkinCompatibility.pose_snapshot(imported, proxy)
			_check(bool(posed_report["usable"]), "normalized imported pose has human-sized bounds: " + mode + " " + str(posed_report["bounds"]))
			if is_instance_valid(posed_report["mount"]):
				posed_report["mount"].free()
		if usable and preview.pose_transitions.has(member.name):
			var before_pause: Dictionary = preview.pose_transitions[member.name].duplicate(true)
			var active_skeleton: Skeleton3D = preview.rig_skeletons[member.name]
			var paused_pose := Licensed.capture_pose(active_skeleton)
			var was_paused: bool = game.is_paused
			game.is_paused = true
			preview._sample_operator(member.name, imported, member.character_gait, 0.2)
			_check(preview.pose_transitions[member.name] == before_pause and Licensed.capture_pose(active_skeleton) == paused_pose, "F3.1 pause freezes exact sampled pose and transition")
			game.is_paused = was_paused
		_check(preview.rigs[member.name].visible == usable, "only valid skeletal mesh may be visible")
		var actual_skin_count := 0
		var actual_missing_count := 0
		for id in preview.actors:
			if preview.actors[id].visible:
				if preview.rigs.has(id) and preview.rigs[id].visible:
					actual_skin_count += 1
				else:
					actual_missing_count += 1
		_check(preview.render_status.text == "Model: skin %d | CPU 0 | missing %d" % [actual_skin_count, actual_missing_count], "F2 renderer label reports actual active models, not requested mode")
		preview._set_opaque_diagnostic(true)
		for child in preview.rigs[member.name].find_children("*", "MeshInstance3D", true, false):
			var mesh_part := child as MeshInstance3D
			if not mesh_part.has_meta("diagnostic_valid_skin"):
				continue
			for surface in range(mesh_part.mesh.get_surface_count()):
				var mat := mesh_part.get_surface_override_material(surface) as StandardMaterial3D
				_check(mat != null and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.cull_mode == BaseMaterial3D.CULL_DISABLED, "opaque diagnostic material")
		preview._set_opaque_diagnostic(false)
		# Explicitly verify the UI fallback for a failed binding report.
		report["usable"] = false
		preview._sync()
		_check(not preview.rigs[member.name].visible and not preview.actor_shadows[member.name].visible and preview.actors[member.name].visible, "invalid skin preserves operator but no alternate visual mesh or shadow")
		report["usable"] = usable
	preview._set_snapshot(true)
	_check(not preview.snapshot_enabled and preview.snapshots.is_empty(), "headless test does not trigger GPU readback")
	preview._set_skeletal(false)
	preview.set_full_screen(true)
	_check(preview.full_overlay.visible and not preview.inset_image.visible, "full view active without inset")
	var monitor: Profiler = game.performance_monitor
	_check(not monitor.visible and not monitor.is_processing(), "profiler disabled by default")
	monitor.set_enabled(true)
	_check(monitor.visible and monitor.is_processing(), "profiler enabled")
	_check(monitor.current_mode().begins_with("Playable 3D"), "profiler identifies active 3D renderer")
	monitor._process(0.0)
	monitor.intervals.append(123.0)
	preview._set_raw_pose(true)
	monitor._process(0.0)
	_check(monitor.current_mode().contains("Skeletal raw") and monitor.intervals.is_empty(), "mode change resets measurement window")
	preview._set_raw_pose(false)
	monitor._process(0.0)
	monitor.warm_until = 0
	monitor.next_refresh = 0
	monitor.last_us = Time.get_ticks_usec() - 20000
	monitor._process(0.0)
	_check(monitor.readout.text.contains("FPS") and monitor.readout.text.contains("P95"), "profiler reports measured frame statistics")
	var lens_api = preload("res://scripts/rendering/live_3d_preview.gd")
	for zoom_value in [0.65, 1.0, 2.0, 3.8]:
		var test_lens: Vector2 = lens_api.playable_lens(540.0, float(zoom_value))
		var projected_half_span: float = test_lens.x * tan(deg_to_rad(test_lens.y * 0.5))
		_check(is_equal_approx(projected_half_span, 540.0 / (2.0 * Scale.UNITS_PER_METER * float(zoom_value))), "camera lens preserves map-plane scale at every zoom")
		_check(test_lens.x >= lens_api.MIN_PLAYABLE_HEIGHT and test_lens.y <= lens_api.PLAYABLE_FOV + 0.001, "playable camera maintains bounded perspective")
		_check(1.8 / (test_lens.x - 1.8) <= 0.06, "standing operator edge parallax at most six percent of ground radius")
	var aligned_lens: Vector2 = lens_api.playable_lens(540.0, 3.8)
	var close_lens: Vector2 = lens_api.playable_lens(540.0, 3.8, true, 3.8)
	var mid_lens: Vector2 = lens_api.playable_lens(540.0, 2.45, true, 2.45)
	var wide_lens: Vector2 = lens_api.playable_lens(540.0, 1.1, true, 1.1)
	_check(is_equal_approx(wide_lens.x, lens_api.MIN_PLAYABLE_HEIGHT) and is_equal_approx(close_lens.x, lens_api.CLOSEUP_HEIGHT), "camera depth profile activates only with zoom")
	_check(mid_lens.x > close_lens.x and mid_lens.x < wide_lens.x, "camera depth height smoothly interpolates")
	_check(close_lens.y > aligned_lens.y and 1.8 / (close_lens.x - 1.8) > 1.8 / (aligned_lens.x - 1.8), "close-up lens increases perspective depth")
	_check(is_equal_approx(close_lens.x * tan(deg_to_rad(close_lens.y * 0.5)), aligned_lens.x * tan(deg_to_rad(aligned_lens.y * 0.5))), "both camera profiles preserve identical ground scale")
	_check(preview.camera.fov <= lens_api.PLAYABLE_FOV + 0.001 and preview.camera.position.y >= lens_api.MIN_PLAYABLE_HEIGHT, "playable distant lens active")
	_check(preview.camera.near < preview.camera.position.y - 3.0 and preview.camera.far > preview.camera.position.y, "playable camera depth includes buildings and ground")
	for floor in game.floor_registry.floors.values():
		_check(floor.legacy_render_suspended, "legacy floor presentation suspended")
	for actor in game.operator_roster:
		_check(actor.legacy_render_suspended and actor.is_physics_processing(), "operator physics remains active while legacy presentation is suspended")
	_check(member.is_visible_in_tree() and member.collision_layer != 0, "gameplay visibility and collision preserved")
	for id in game.map_objects.objects_on_floor(game.viewed_floor):
		var prop = game.map_objects.get_object(id)
		_check(prop.legacy_render_suspended and prop.is_processing(), "door state processing remains active")
	await process_frame
	await process_frame
	var panel_right: float = preview.get_global_rect().end.x
	_check(panel_right <= game.live_3d_root.get_global_rect().end.x + 1.0, "full-screen control panel remains within HUD")
	var view_size: Vector2 = game.get_viewport().get_visible_rect().size
	var pixel := view_size * Vector2(0.6, 0.4)
	var target_pixel := pixel * Vector2(preview.target.size) / view_size
	var ray_hit: Variant = Pilot.ground_intersection(preview.camera.project_ray_origin(target_pixel), preview.camera.project_ray_normal(target_pixel))
	_check(ray_hit != null and (Vector2(ray_hit) + origin).distance_to(game._screen_to_world(pixel)) < 2.0, "full view ground projection matches gameplay input")
	# Verify the perspective overlay reads the exact command snapshot and
	# projects its world coordinates using the same transform as touch input.
	var source = game.waypoint_overlay
	var original_points: Array[Vector2] = source.points.duplicate()
	var original_markers: Array[Dictionary] = source.markers.duplicate(true)
	var original_preview: Dictionary = source.preview.duplicate(true)
	var original_selection: Dictionary = source.selection.duplicate(true)
	var original_hold: Dictionary = source.hold_feedback.duplicate(true)
	var original_nodes: Array[Dictionary] = source.node_hud.duplicate(true)
	var test_route: Array[Vector2] = [member.global_position, member.global_position + Vector2(30, 20)]
	var test_markers: Array[Dictionary] = [{"origin": test_route[1], "target": test_route[1] + Vector2(40, 0), "mode": "fixed_direction", "action_count": 1}]
	var empty_nodes: Array[Dictionary] = []
	source.set_display(test_route, test_markers, {}, {"point": test_route[1]}, {"point": test_route[0], "progress": 0.5}, empty_nodes)
	preview.full_overlay._sync_waypoint_mirrors()
	var mirror = preview.full_overlay.mirrors[source.get_instance_id()]
	_check(mirror.points == test_route and mirror.markers == test_markers, "command snapshot mirrored without changing world coordinates")
	_check(mirror.selection == source.selection and mirror.hold_feedback == source.hold_feedback, "selection and hold progress mirrored")
	_check(mirror.screen_space and is_equal_approx(mirror.visual_scale, 1.0), "command glyphs remain screen-sized")
	_check(mirror._display_point(test_route[1]).distance_to(game.get_viewport().get_canvas_transform() * test_route[1]) < 0.01, "marker aligns with ground touch transform")
	# Change camera through the same callbacks used by the touch controller.
	game._zoom_camera_at(1.2, pixel, pixel)
	game._camera_pan(Vector2(15, -10))
	preview._sync()
	preview.full_overlay._sync_waypoint_mirrors()
	var shifted_pixel := view_size * Vector2(0.4, 0.6)
	var shifted_target := shifted_pixel * Vector2(preview.target.size) / view_size
	var shifted_hit: Variant = Pilot.ground_intersection(preview.camera.project_ray_origin(shifted_target), preview.camera.project_ray_normal(shifted_target))
	_check(shifted_hit != null and (Vector2(shifted_hit) + origin).distance_to(game._screen_to_world(shifted_pixel)) < 2.0, "camera pan and zoom preserve ground input projection")
	var ground_world := Pilot.to_world(game._screen_to_world(shifted_pixel) - origin)
	var ground_projected: Vector2 = preview.camera.unproject_position(ground_world)
	var elevated_projected: Vector2 = preview.camera.unproject_position(ground_world + Vector3.UP * 1.8)
	var from_center: float = ground_projected.distance_to(Vector2(preview.target.size) * 0.5)
	_check(elevated_projected.distance_to(ground_projected) <= from_center * 0.06 + 0.1, "actual camera projection bounds elevated character drift")
	_check(mirror._display_point(test_route[1]).distance_to(game.get_viewport().get_canvas_transform() * test_route[1]) < 0.01, "marker follows camera pan and zoom")
	var saved_camera_zoom: Vector2 = game.map_camera.zoom
	var saved_camera_position: Vector2 = game.map_camera.global_position
	game._zoom_camera_at(10.0, view_size * 0.5, view_size * 0.5)
	preview._set_depth_camera(true)
	preview._sync()
	_check(preview.camera.position.y >= lens_api.CLOSEUP_HEIGHT and preview.camera.position.y < lens_api.MIN_PLAYABLE_HEIGHT, "actual high-zoom depth mode uses closer camera")
	var depth_hit: Variant = Pilot.ground_intersection(preview.camera.project_ray_origin(shifted_target), preview.camera.project_ray_normal(shifted_target))
	_check(depth_hit != null and (Vector2(depth_hit) + origin).distance_to(game._screen_to_world(shifted_pixel)) < 2.0, "depth mode keeps touch projection aligned at maximum zoom")
	preview.full_overlay._sync_waypoint_mirrors()
	_check(mirror._display_point(test_route[1]).distance_to(game.get_viewport().get_canvas_transform() * test_route[1]) < 0.01, "depth mode keeps route markers aligned")
	preview._set_depth_camera(false)
	_check(preview.camera.position.y >= lens_api.MIN_PLAYABLE_HEIGHT, "aligned camera available without changing zoom")
	game.map_camera.zoom = saved_camera_zoom
	game.map_camera.global_position = saved_camera_position
	game.map_camera.force_update_scroll()
	preview._sync()
	source.set_display(original_points, original_markers, original_preview, original_selection, original_hold, original_nodes)
	preview.set_full_screen(false)
	_check(not preview.full_overlay.visible and preview.inset_image.visible, "inset restored")
	_check(monitor.current_mode().begins_with("3D inset"), "profiler identifies dual-renderer inset")
	monitor.set_enabled(false)
	_check(not monitor.visible and not monitor.is_processing() and monitor.intervals.is_empty(), "profiler disables work and clears samples")
	_check(is_equal_approx(preview.camera.fov, 48.0), "inset camera restored")
	for floor in game.floor_registry.floors.values():
		_check(not floor.legacy_render_suspended, "legacy floor restored")
	for actor in game.operator_roster:
		_check(not actor.legacy_render_suspended, "legacy operator restored")
	preview.set_full_screen(true)
	game._toggle_live_3d()
	_check(not preview.visible and not preview.is_processing() and preview.target.render_target_update_mode == SubViewport.UPDATE_DISABLED, "closed preview stops rendering and syncing")
	_check(not member.legacy_render_suspended and not floor_node.legacy_render_suspended, "closing full view restores legacy presentation")
	game._toggle_live_3d()
	_check(member.legacy_render_suspended and floor_node.legacy_render_suspended, "reopening full view suspends legacy presentation")
	game._toggle_live_3d()
	_check(not member.legacy_render_suspended and not floor_node.legacy_render_suspended, "second close restores legacy presentation")
	# Primary gameplay uses the same tested skeletal scene with diagnostics
	# hidden. Opening and closing diagnostics must not stop the renderer.
	game._apply_primary_graphics(true)
	_check(preview.primary_gameplay and preview.skeletal_enabled and preview.full_screen and not preview.visible, "primary gameplay starts with skeletal characters and hidden diagnostics")
	_check(preview.renderer_active() and preview.full_overlay.visible and preview.is_processing() and preview.target.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "primary gameplay renders without diagnostic panel")
	_check(member.legacy_render_suspended and floor_node.legacy_render_suspended and member.is_physics_processing(), "primary gameplay suspends only legacy presentation")
	_check(monitor.current_mode().begins_with("Playable 3D / Skeletal"), "primary gameplay profiler identifies hidden-panel renderer")
	# Compare both ground and elevated projections with the actual Classic
	# optical origin and height, including off-centre wall faces.
	var primary_view: Vector2 = game.get_viewport().get_visible_rect().size
	var primary_origin: Vector2 = game.floor_registry.origin(game.viewed_floor)
	var classic_optical: Vector2 = TacticalFloor.perspective_camera_origin(game.map_camera, primary_view)
	var classic_height_ratio: float = TacticalFloor.perspective_height_ratio(game.map_camera.zoom.y, primary_view.y)
	_check(preview.camera.projection == Camera3D.PROJECTION_FRUSTUM, "primary renderer restores Classic off-axis frustum")
	_check(is_equal_approx(preview.camera.position.y, Scale.WALL_CUTAWAY_METERS / classic_height_ratio), "primary camera matches Classic virtual height")
	for fraction in [Vector2(0.25, 0.25), Vector2(0.5, 0.5), Vector2(0.75, 0.75)]:
		var screen_point: Vector2 = primary_view * fraction
		var world_point: Vector2 = game._screen_to_world(screen_point)
		var expected_cap: Vector2 = game.get_viewport().get_canvas_transform() * TacticalFloor.project_wall_top(world_point, classic_optical, 1.0 / (1.0 - classic_height_ratio))
		var projected_ground: Vector2 = preview.camera.unproject_position(Pilot.to_world(world_point - primary_origin)) * primary_view / Vector2(preview.target.size)
		var projected_cap: Vector2 = preview.camera.unproject_position(Pilot.to_world(world_point - primary_origin) + Vector3.UP * Scale.WALL_CUTAWAY_METERS) * primary_view / Vector2(preview.target.size)
		_check(projected_ground.distance_to(screen_point) < 2.0, "primary Classic lens retains ground registration")
		_check(projected_cap.distance_to(expected_cap) < 2.0, "primary wall top matches Classic perspective")
	preview._set_depth_camera(true)
	_check(preview.camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "optional centred depth camera remains available")
	preview._set_depth_camera(false)
	_check(preview.camera.projection == Camera3D.PROJECTION_FRUSTUM, "return to Classic lens without restarting")
	game._toggle_live_3d()
	_check(preview.visible and preview.full_overlay.visible and preview.full_toggle.disabled, "diagnostics open without switching out of primary gameplay")
	game._toggle_live_3d()
	_check(not preview.visible and preview.full_overlay.visible and preview.renderer_active(), "diagnostics close without stopping primary gameplay")
	preview.set_full_screen(false)
	_check(preview.full_screen and preview.full_overlay.visible, "primary gameplay cannot accidentally switch to read-only inset")
	game._apply_primary_graphics(false)
	_check(not preview.primary_gameplay and not preview.renderer_active() and not preview.full_overlay.visible and not preview.is_processing(), "classic fallback shuts down primary rendering")
	_check(not member.legacy_render_suspended and not floor_node.legacy_render_suspended and member.is_physics_processing(), "classic fallback restores presentation without stopping physics")
	game._apply_primary_graphics(true)
	_check(preview.primary_gameplay and preview.skeletal_enabled and preview.full_overlay.visible, "primary gameplay can be restored from classic fallback")
	game._apply_primary_graphics(false)
	var builder = preload("res://scripts/rendering/shared_furniture_scene.gd").new()
	root.add_child(builder)
	builder.viewport = SubViewport.new()
	builder.add_child(builder.viewport)
	builder.set_legacy_render_suspended(true)
	_check(builder.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "legacy viewport explicitly disabled")
	_check(not builder.update_view(Vector2.ZERO, Rect2(0, 0, 100, 100), Vector2(100, 100), 112.0, 0.2), "suspended viewport rejects camera refresh")
	builder.set_legacy_render_suspended(false)
	_check(builder.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE, "legacy viewport requests fresh frame on resume")
	builder.queue_free()
	game.queue_free()
	await process_frame
	print("P1 visual world fixture: ", failures, " failure(s)")
	quit(0 if failures == 0 else 1)
