extends PanelContainer
## Optional perspective renderer. The existing 2D scene owns input, collision and time.
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")
const Scale = preload("res://scripts/world/world_scale.gd")
const LightingProfile = preload("res://scripts/rendering/map_lighting_profile.gd")
const Prop = preload("res://scripts/world/interactive_map_object.gd")
const PREVIEW_SIZE := Vector2i(640, 400)
const LicensedCharacter = preload("res://scripts/assets/licensed_character.gd")
const SkinCompatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")
var skin_reports: Dictionary = {}
var rig_skeletons: Dictionary = {}
var pose_transitions: Dictionary = {}
const Locomotion = preload("res://scripts/rendering/skeletal_locomotion.gd")
const IdlePosture = preload("res://scripts/rendering/skeletal_idle_posture.gd")
const FootPlacement = preload("res://scripts/rendering/skeletal_foot_placement.gd")
const SkeletalCompact = preload("res://scripts/rendering/skeletal_compact_pose.gd")
const EquipmentDetails = preload("res://scripts/rendering/skeletal_equipment_details.gd")
const ContactShadow = preload("res://scripts/rendering/operator_contact_shadow.gd")
const DynamicShadow = preload("res://scripts/rendering/operator_dynamic_shadow.gd")
const OperatorLighting = preload("res://scripts/rendering/operator_zone_lighting.gd")
var actor_lights: Dictionary = {}
var actor_light_layers: Dictionary = {}
var actor_light_zones: Array = []
var actor_shadows: Dictionary = {}
const PLAYABLE_FOV := 28.0
# Limit elevated-body parallax at high zoom while preserving perspective.
const MIN_PLAYABLE_HEIGHT := 32.0
const CLOSEUP_HEIGHT := 12.0
const DEPTH_START_ZOOM := 1.1
const DEPTH_FULL_ZOOM := 3.8
var depth_camera := false
const PLAYABLE_DEPTH_MARGIN := 16.0
const INSET_FOV := 48.0
var opaque_diagnostic := false
var raw_pose_diagnostic := false
var raw_pose_toggle: CheckButton
var skin_status: Label
var render_status: Label
var snapshot_enabled := false
var lit_snapshot := false
var snapshot_toggle: CheckButton
var snapshots: Dictionary = {}
const CharacterRig = preload("res://scripts/rendering/character_rig.gd")
const FullOverlay = preload("res://scripts/rendering/full_3d_overlay.gd")
var skeletal_enabled := false
var primary_gameplay := false
var rig_toggle: CheckButton
var full_screen := false
var full_toggle: CheckButton
var inset_image: TextureRect
var full_overlay: FullOverlay
var articulated: Dictionary = {}
var articulated_mounts: Dictionary = {}
var rigs: Dictionary = {}
var bodies: Dictionary = {}
var host
var target: SubViewport
var pilot: Pilot
var camera: Camera3D
var caption: Label
var mirrored_floor: StringName = &""
var actors: Dictionary = {}
var openings: Dictionary = {}

func setup(game) -> void:
	host = game
	name = "Live3DPreview"
	mouse_filter = Control.MOUSE_FILTER_STOP
	anchor_left = 1.0
	anchor_right = 1.0
	offset_left = -442
	offset_right = -12
	offset_top = 100
	offset_bottom = 390
	var column := VBoxContainer.new()
	add_child(column)
	caption = Label.new()
	caption.text = "3D DEPTH PREVIEW • READ ONLY"
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.clip_text = true
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(caption)
	rig_toggle = CheckButton.new()
	rig_toggle.text = "Skeletal model (test)"
	rig_toggle.button_pressed = false
	rig_toggle.toggled.connect(_set_skeletal)
	column.add_child(rig_toggle)
	raw_pose_toggle = CheckButton.new()
	raw_pose_toggle.text = "Raw animation (no IK)"
	raw_pose_toggle.toggled.connect(_set_raw_pose)
	column.add_child(raw_pose_toggle)
	var opaque_toggle := CheckButton.new()
	opaque_toggle.text = "Opaque skin test"
	opaque_toggle.toggled.connect(_set_opaque_diagnostic)
	column.add_child(opaque_toggle)
	snapshot_toggle = CheckButton.new()
	snapshot_toggle.text = "CPU pose test"
	snapshot_toggle.toggled.connect(_set_snapshot)
	column.add_child(snapshot_toggle)
	var lit_toggle := CheckButton.new()
	lit_toggle.text = "CPU pose: original materials"
	lit_toggle.toggled.connect(_set_lit_snapshot)
	column.add_child(lit_toggle)
	skin_status = Label.new()
	skin_status.add_theme_font_size_override("font_size", 12)
	skin_status.clip_text = true
	skin_status.text = "Skin: not tested"
	column.add_child(skin_status)
	render_status = Label.new()
	render_status.add_theme_font_size_override("font_size", 12)
	render_status.clip_text = true
	render_status.text = "Model: articulated"
	column.add_child(render_status)
	full_toggle = CheckButton.new()
	full_toggle.text = "Playable 3D view"
	full_toggle.toggled.connect(set_full_screen)
	column.add_child(full_toggle)
	var depth_toggle := CheckButton.new()
	depth_toggle.text = "Close-up depth camera"
	depth_toggle.toggled.connect(_set_depth_camera)
	column.add_child(depth_toggle)
	target = SubViewport.new()
	target.name = "PreviewViewport"
	target.size = PREVIEW_SIZE
	target.own_world_3d = true
	target.render_target_update_mode = SubViewport.UPDATE_DISABLED
	target.gui_disable_input = true
	add_child(target)
	var image := TextureRect.new()
	inset_image = image
	image.texture = target.get_texture()
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.custom_minimum_size = Vector2(420, 260)
	image.mouse_filter = Control.MOUSE_FILTER_STOP
	column.add_child(image)
	full_overlay = FullOverlay.new()
	get_parent().add_child(full_overlay)
	get_parent().move_child(full_overlay, 0)
	full_overlay.setup(host, target.get_texture())
	get_parent().resized.connect(_fit_panel)
	minimum_size_changed.connect(_schedule_fit)
	_schedule_fit()
	hide()
	set_process(false)

func set_open(enabled: bool) -> void:
	if primary_gameplay:
		visible = enabled
		if enabled:
			_schedule_fit()
		return
	if enabled:
		show()
		_schedule_fit()
		full_overlay.visible = full_screen
		_sync()
		_set_legacy_suspended(full_screen)
		target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		set_process(true)
	else:
		hide()
		full_overlay.hide()
		_set_legacy_suspended(false)
		target.render_target_update_mode = SubViewport.UPDATE_DISABLED
		set_process(false)

func set_full_screen(enabled: bool) -> void:
	if primary_gameplay:
		enabled = true
	full_screen = enabled
	full_toggle.set_pressed_no_signal(enabled)
	inset_image.visible = not enabled
	full_overlay.visible = enabled and renderer_active()
	_set_legacy_suspended(enabled and renderer_active())
	if not enabled:
		target.size = PREVIEW_SIZE
	_schedule_fit()
	_sync()

func set_primary_gameplay(enabled: bool) -> void:
	if primary_gameplay == enabled:
		return
	primary_gameplay = enabled
	full_toggle.disabled = enabled
	if enabled:
		# Keep the diagnostic panel independent from the gameplay viewport.
		_set_snapshot(false)
		raw_pose_diagnostic = false
		raw_pose_toggle.set_pressed_no_signal(false)
		pose_transitions.clear()
		_set_opaque_diagnostic(false)
		skeletal_enabled = true
		rig_toggle.set_pressed_no_signal(true)
		full_screen = true
		full_toggle.set_pressed_no_signal(true)
		inset_image.hide()
		hide()
		_sync()
		_set_legacy_suspended(true)
		full_overlay.show()
		target.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		set_process(true)
	else:
		set_open(false)


func renderer_active() -> bool:
	return primary_gameplay or visible


func _set_depth_camera(enabled: bool) -> void:
	depth_camera = enabled
	if full_screen and renderer_active():
		_sync()


func _schedule_fit() -> void:
	call_deferred("_fit_panel")

func _fit_panel() -> void:
	if not is_instance_valid(get_parent()) or not is_instance_valid(inset_image):
		return
	var root_size: Vector2 = get_parent().size
	if root_size.x < 32.0:
		return
	var available := maxf(100.0, root_size.x - 24.0)
	var width := minf(330.0 if full_screen else 442.0, available)
	inset_image.custom_minimum_size = Vector2(maxf(80.0, width - 22.0), minf(260.0, root_size.y * 0.38))
	var minimum := get_combined_minimum_size()
	width = minf(maxf(width, minimum.x), available)
	# Apply both offsets after the Container minimum-size change. Keep the
	# right edge fixed instead of letting a width assignment move it offscreen.
	offset_left = -width - 12.0
	offset_right = -12.0
	offset_top = 100.0
	offset_bottom = offset_top + minimum.y

func _set_legacy_suspended(suspended: bool) -> void:
	if not is_instance_valid(host):
		return
	# Do not hide gameplay nodes: visibility is also used for viewed-region
	# membership and compact pose. Only presentation work is suspended.
	for floor_node in host.floor_registry.floors.values():
		floor_node.set_legacy_render_suspended(suspended)
	for member in host.operator_roster:
		member.set_legacy_render_suspended(suspended)


func _set_opaque_diagnostic(enabled: bool) -> void:
	opaque_diagnostic = enabled
	for rig in rigs.values():
		SkinCompatibility.set_opaque(rig, enabled)

func _set_lit_snapshot(enabled: bool) -> void:
	lit_snapshot = enabled
	if snapshot_enabled:
		_set_snapshot(true)


func _set_snapshot(enabled: bool) -> void:
	# Never deform every frame. This is a manual diagnostic only.
	snapshot_enabled = enabled and DisplayServer.get_name() != "headless"
	snapshot_toggle.set_pressed_no_signal(snapshot_enabled)
	for entry in snapshots.values():
		var old_mount: Node3D = entry.get("mount")
		if is_instance_valid(old_mount):
			old_mount.hide()
			old_mount.queue_free()
	snapshots.clear()
	if snapshot_enabled:
		for id in rigs:
			if not bool(skin_reports.get(id, {}).get("usable", false)):
				continue
			var rig: Node3D = rigs[id]
			# Capture the currently sampled pose, or idle if it was not enabled.
			var result := SkinCompatibility.pose_snapshot(rig, actors[id], false, lit_snapshot)
			if not bool(result["usable"]):
				var posed_reason: String = result["reason"]
				result = SkinCompatibility.pose_snapshot(rig, actors[id], true, lit_snapshot)
				result["rest"] = true
				result["posed_reason"] = posed_reason
			var frozen: Node3D = result.get("mount")
			if is_instance_valid(frozen):
				OperatorLighting.tag_meshes(frozen, int(actor_light_layers.get(id, 0)))
				DynamicShadow.enable_model(frozen)
			snapshots[id] = result
	_sync()

func _set_raw_pose(enabled: bool) -> void:
	raw_pose_diagnostic = enabled
	raw_pose_toggle.set_pressed_no_signal(enabled)
	pose_transitions.clear()
	if snapshot_enabled:
		_set_snapshot(false)
	else:
		_sync()

func _set_skeletal(enabled: bool) -> void:
	skeletal_enabled = enabled
	if snapshot_enabled:
		_set_snapshot(false)
	else:
		_sync()

func _process(delta: float) -> void:
	_sync(delta)

func _rebuild(floor_key: StringName) -> void:
	if is_instance_valid(pilot):
		target.remove_child(pilot)
		pilot.queue_free()
	actors.clear()
	actor_shadows.clear()
	actor_lights.clear()
	actor_light_layers.clear()
	actor_light_zones = []
	rigs.clear()
	skin_reports.clear()
	rig_skeletons.clear()
	pose_transitions.clear()
	snapshots.clear()
	snapshot_enabled = false
	snapshot_toggle.set_pressed_no_signal(false)
	bodies.clear()
	articulated.clear()
	articulated_mounts.clear()
	openings.clear()
	mirrored_floor = floor_key
	var floor_node: TacticalFloor = host.floor_registry.floors[floor_key]
	pilot = Pilot.new()
	pilot.live_mode = true
	pilot.furniture_override = floor_node.furniture_specs()
	pilot.ground_override = floor_node.ground_surface_specs()
	pilot.outdoor_override = floor_node.outdoor_art_specs()
	pilot.detailed_art = true
	pilot.preview_palette = floor_node.environment_variant != 0
	target.add_child(pilot)
	camera = pilot.get_node("PilotCamera") as Camera3D
	var builder: Node = pilot.get_node_or_null("ArtBuilder")
	if builder != null:
		actor_light_zones = builder.get("lighting_zones")

func _mesh_box(parent: Node3D, size: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	instance.material_override = material
	parent.add_child(instance)
	return instance

func _actor_proxy(id: StringName) -> Node3D:
	var proxy := Node3D.new()
	pilot.add_child(proxy)
	var body := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = Scale.OPERATOR_BODY_METERS
	capsule.height = Scale.OPERATOR_ORTHO_METERS
	body.mesh = capsule
	var material := StandardMaterial3D.new()
	material.albedo_color = Color("#435c59")
	body.material_override = material
	body.position.y = capsule.height * 0.5
	proxy.add_child(body)
	var heading := _mesh_box(proxy, Vector3(0.32, 0.15, 0.13), Color("#b7d4c5"))
	heading.position = Vector3(0.23, 1.25, 0)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	heading.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bodies[id] = [body, heading]
	var mount := Node3D.new()
	proxy.add_child(mount)
	var original := CharacterRig.new()
	proxy.add_child(original)
	original.build_world_body(mount)
	DynamicShadow.enable_model(mount)
	articulated[id] = original
	articulated_mounts[id] = mount
	var rig := LicensedCharacter.attach(proxy)
	if rig != null:
		rigs[id] = rig
		LicensedCharacter.apply_matte_materials(rig)
		var police_surfaces := LicensedCharacter.apply_police_materials(rig)
		rig.set_meta("police_surfaces", police_surfaces)
		rig.set_meta("protective_detail_surfaces", EquipmentDetails.attach(rig))
		DynamicShadow.enable_model(rig)
		rig_skeletons[id] = LicensedCharacter.skeleton(rig)
		var skeleton: Skeleton3D = rig_skeletons[id]
		if is_instance_valid(skeleton):
			rig.set_meta("idle_posture_bones", IdlePosture.resolve(skeleton))
			rig.set_meta("left_foot", LicensedCharacter.foot_bone(skeleton, "left"))
			rig.set_meta("right_foot", LicensedCharacter.foot_bone(skeleton, "right"))
			rig.set_meta("left_hand", SkeletalCompact.hand_bone(skeleton, "left"))
			rig.set_meta("right_hand", SkeletalCompact.hand_bone(skeleton, "right"))
		var report := SkinCompatibility.prepare(rig)
		skin_reports[id] = report
		SkinCompatibility.set_opaque(rig, opaque_diagnostic)
		print("SKELETAL_DIAGNOSTIC ", id, " ", report)
	var actor_layer := OperatorLighting.actor_layer(actors.size())
	actor_light_layers[id] = actor_layer
	OperatorLighting.tag_meshes(proxy, actor_layer)
	actor_lights[id] = OperatorLighting.attach(pilot, actor_layer)
	actor_shadows[id] = ContactShadow.attach(proxy)
	return proxy

func _sample_operator(id: StringName, rig: Node3D, gait, delta: float, compact: float = 0.0) -> void:
	var skeleton: Skeleton3D = rig_skeletons.get(id)
	var state: Dictionary = pose_transitions.get(id, {})
	# Freeze the exact displayed pose, including an in-progress crossfade.
	if host.is_paused and not state.is_empty():
		return
	var previous_mode := str(state.get("mode", ""))
	var mode: String = Locomotion.select_mode(gait.mode, gait.travel_heading, gait.last_facing, previous_mode)
	var fraction: float = Locomotion.sample_fraction(mode, gait.phase, gait.idle_phase)
	if not is_instance_valid(skeleton):
		LicensedCharacter.sample(rig, mode, fraction)
		return
	var calibration := LicensedCharacter.calibrate_strides(rig)
	var distance: float = gait.travel_distance_m
	var previous_distance: float = state.get("distance_m", distance)
	var stride_fraction: float = state.get("stride_fraction", Locomotion.sample_fraction("walk", gait.phase, gait.idle_phase))
	if mode != "idle":
		var clip_data: Dictionary = calibration.get(mode, {})
		stride_fraction = Locomotion.advance_fraction(stride_fraction, distance - previous_distance, float(clip_data.get("cycle", Locomotion.DEFAULT_CYCLE_METERS)))
		fraction = stride_fraction
	if state.is_empty():
		state = {"mode": mode, "time": 0.0, "duration": 0.0}
	elif previous_mode != mode:
		state = {"mode": mode, "time": 0.0, "duration": Locomotion.transition_seconds(previous_mode, mode), "from": LicensedCharacter.capture_pose(skeleton)}
	# The stationary pivot follows angular simulation progress, not a
	# synthetic translation or elapsed animation clock.
	var pivot := Vector3.ZERO
	if mode == "idle":
		pivot = Vector3(gait.pivot_phase, gait.pivot_blend * (1.0 - gait.blend), gait.pivot_sign)
	var previous_pivot: Vector3 = state.get("pivot", Vector3.ZERO)
	state["pivot"] = pivot
	var previous_compact: float = state.get("compact", -1.0)
	var compact_amount := clampf(compact, 0.0, 1.0)
	state["compact"] = compact_amount
	var duration: float = state["duration"]
	var elapsed: float = minf(duration, float(state["time"]) + maxf(0.0, delta))
	state["distance_m"] = distance
	state["stride_fraction"] = stride_fraction
	# Do not evaluate the imported animation again for identical completed
	# samples. This also avoids redundant work on UI-only synchronization.
	if not state.has("from") and state.has("fraction") and is_equal_approx(float(state["fraction"]), fraction) and previous_pivot.is_equal_approx(pivot) and is_equal_approx(previous_compact, compact_amount):
		pose_transitions[id] = state
		return
	LicensedCharacter.sample(rig, mode, fraction)
	if raw_pose_diagnostic:
		state["time"] = duration
		state["fraction"] = fraction
		state.erase("from")
		state.erase("contacts")
		pose_transitions[id] = state
		return
	var posture_bones: Vector2i = rig.get_meta("idle_posture_bones", Vector2i(-1, -1))
	if mode == "idle" and posture_bones.x >= 0:
		# Correct the destination, then blend from the displayed pose.
		IdlePosture.apply(skeleton, posture_bones)
	state["time"] = elapsed
	state["fraction"] = fraction
	if elapsed < duration and state.has("from"):
		var previous: Array[Transform3D] = state["from"]
		LicensedCharacter.blend_pose(skeleton, previous, smoothstep(0.0, duration, elapsed))
	else:
		state.erase("from")
	var contacts: Dictionary = state.get("contacts", {})
	var contact_clip: Dictionary = calibration.get(mode, {})
	# The destination idle correction fades in with the existing stop blend.
	var idle_weight := 1.0
	if mode == "idle" and state.has("from") and duration > 0.0:
		idle_weight = smoothstep(0.0, duration, elapsed)
	FootPlacement.apply(skeleton, rig, int(rig.get_meta("left_foot", -1)), int(rig.get_meta("right_foot", -1)), mode, contact_clip, contacts, mode != "idle" and not state.has("from"), pivot, idle_weight)
	state["contacts"] = contacts
	# Crossfade source may already include the compact pose. Fade the new
	# additive correction in with the destination to avoid doubling it.
	var compact_weight := compact_amount
	if state.has("from") and duration > 0.0:
		compact_weight *= smoothstep(0.0, duration, elapsed)
	if compact_weight > 0.00001:
		var shift := SkeletalCompact.offset(rig.global_transform.basis.x, compact_weight)
		SkeletalCompact.apply(skeleton, int(rig.get_meta("left_hand", -1)), int(rig.get_meta("right_hand", -1)), shift)
	pose_transitions[id] = state


# Ground scale must remain identical to the existing Camera2D transform.
# Change the lens as height rises instead of moving the touch coordinates.
static func playable_lens(view_height: float, ground_scale: float, depth_enabled: bool = false, zoom: float = 1.0) -> Vector2:
	var half_span := maxf(view_height, 1.0) / (2.0 * Scale.UNITS_PER_METER * maxf(ground_scale, 0.01))
	var original_height := half_span / tan(deg_to_rad(PLAYABLE_FOV * 0.5))
	var minimum := MIN_PLAYABLE_HEIGHT
	if depth_enabled:
		minimum = lerpf(MIN_PLAYABLE_HEIGHT, CLOSEUP_HEIGHT, smoothstep(DEPTH_START_ZOOM, DEPTH_FULL_ZOOM, zoom))
	var height := maxf(minimum, original_height)
	var fov := rad_to_deg(2.0 * atan(half_span / height))
	return Vector2(height, fov)


func _sync(delta: float = 0.0) -> void:
	if not is_instance_valid(host):
		return
	var floor_key: StringName = host.viewed_floor
	if not is_instance_valid(pilot) or mirrored_floor != floor_key:
		_rebuild(floor_key)
	var origin: Vector2 = host.floor_registry.origin(floor_key)
	var active: Dictionary = {}
	var displayed_articulated := 0
	var displayed_skeletal := 0
	var displayed_snapshot := 0
	for member in host.operator_roster:
		if not is_instance_valid(member) or member.floor_id != floor_key:
			continue
		var id: StringName = member.name
		active[id] = true
		if not actors.has(id):
			actors[id] = _actor_proxy(id)
		var proxy: Node3D = actors[id]
		proxy.position = Pilot.to_world(member.global_position - origin)
		var shadow: MeshInstance3D = actor_shadows[id]
		shadow.position.y = ContactShadow.receiver_height(member.global_position - origin, pilot.ground_override)
		var actor_light: OmniLight3D = actor_lights.get(id)
		if is_instance_valid(actor_light):
			actor_light.visible = true
			OperatorLighting.update(actor_light, member.global_position - origin, actor_light_zones)
		var body_heading: Vector2 = member.facing_direction
		proxy.rotation.y = -body_heading.angle()
		var use_snapshot: bool = snapshot_enabled and bool(snapshots.get(id, {}).get("usable", false))
		var use_rig: bool = not snapshot_enabled and skeletal_enabled and rigs.has(id) and bool(skin_reports.get(id, {}).get("usable", false))
		if use_snapshot:
			displayed_snapshot += 1
		elif use_rig:
			displayed_skeletal += 1
		else:
			displayed_articulated += 1
		var mount: Node3D = articulated_mounts[id]
		mount.visible = not use_rig and not use_snapshot
		mount.rotation.y = body_heading.angle()
		var original: CharacterRig = articulated[id]
		if not use_rig and not use_snapshot:
			original.pose_world_body(body_heading, member.character_gait, member.compact_pose.amount)
		for part in bodies[id]:
			part.visible = false
		if rigs.has(id):
			var rig: Node3D = rigs[id]
			rig.visible = use_rig
			if use_rig:
				_sample_operator(id, rig, member.character_gait, 0.0 if host.is_paused else delta, member.compact_pose.amount)
			else:
				pose_transitions.erase(id)
	for id in actors:
		var proxy: Node3D = actors[id]
		proxy.visible = active.has(id)
		if not proxy.visible:
			pose_transitions.erase(id)
			var inactive_light: OmniLight3D = actor_lights.get(id)
			if is_instance_valid(inactive_light):
				inactive_light.hide()
	for id in host.map_objects.objects_on_floor(floor_key):
		var prop: Prop = host.map_objects.get_object(id)
		if not is_instance_valid(prop):
			continue
		var geometry: Dictionary = prop.integrated_door_geometry(prop.visual_open_fraction)
		var builder = pilot.get_node("ArtBuilder")
		if not openings.has(id):
			openings[id] = builder.build_opening_model(pilot, String(id), prop.global_position - origin, prop.global_rotation, prop.kind, geometry, Pilot.WALL_HEIGHT * Scale.UNITS_PER_METER)
		var opening: Node3D = openings[id]
		builder.update_opening_model(opening, prop.kind, geometry)

	var mode_text := "Model: art %d | skin %d | CPU %d" % [displayed_articulated, displayed_skeletal, displayed_snapshot]
	if render_status.text != mode_text:
		render_status.text = mode_text
	var valid_count := 0
	var active_count := active.size()
	for id in active:
		if bool(skin_reports.get(id, {}).get("usable", false)):
			valid_count += 1
	if snapshot_enabled:
		var usable_count := 0
		var height := 0.0
		var detail := ""
		for id in active:
			if not snapshots.has(id):
				continue
			var entry: Dictionary = snapshots[id]
			var box: AABB = entry["bounds"]
			height = maxf(height, box.size.y)
			if bool(entry["usable"]):
				usable_count += 1
				if bool(entry.get("rest", false)):
					detail = "rest"
			else:
				detail = str(entry.get("reason", "failed"))
		skin_status.text = "CPU %s: %d/%d %.2fm %s" % ["lit" if lit_snapshot else "flat", usable_count, active_count, height, detail]
	else:
		skin_status.text = "Skin: %d/%d bound%s" % [valid_count, active_count, " • opaque" if opaque_diagnostic else ""]
	var zoom: float = clampf(host.map_camera.zoom.x, 0.65, 3.8)
	if full_screen:
		# A vertical perspective camera projects the ground plane exactly like
		# the existing Camera2D. A distant lens limits elevated-object drift.
		var view_size: Vector2 = host.get_viewport().get_visible_rect().size
		var canvas: Transform2D = host.get_viewport().get_canvas_transform()
		var center: Vector2 = canvas.affine_inverse() * (view_size * 0.5) - origin
		var focus := Pilot.to_world(center)
		var ground_scale := maxf(canvas.get_scale().y, 0.01)
		var lens := playable_lens(view_size.y, ground_scale, depth_camera, zoom)
		var height := lens.x
		var ratio := minf(1.0, 960.0 / maxf(view_size.x, 1.0))
		var render_size := Vector2i(maxi(64, roundi(view_size.x * ratio)), maxi(64, roundi(view_size.y * ratio)))
		if target.size != render_size:
			target.size = render_size
		camera.keep_aspect = Camera3D.KEEP_HEIGHT
		if primary_gameplay and not depth_camera:
			# Match the Classic wall, furniture and character projection exactly.
			# Off-axis frustum keeps the ground plane registered to Camera2D.
			var optical_map: Vector2 = TacticalFloor.perspective_camera_origin(host.map_camera, view_size) - origin
			var optical: Vector3 = Pilot.to_world(optical_map)
			var classic_ratio: float = TacticalFloor.perspective_height_ratio(zoom, view_size.y)
			height = Scale.WALL_CUTAWAY_METERS / maxf(classic_ratio, 0.001)
			var clip: Vector2 = LightingProfile.camera_depth(height, 2.5)
			camera.position = optical + Vector3.UP * height
			camera.look_at(camera.position + Vector3.DOWN, Vector3.FORWARD)
			var offset := Vector2(focus.x - optical.x, optical.z - focus.z) * clip.x / height
			camera.set_frustum(view_size.y / (ground_scale * Scale.UNITS_PER_METER) * clip.x / height, offset, clip.x, clip.y)
		else:
			camera.position = focus + Vector3.UP * height
			camera.look_at(focus, Vector3.FORWARD)
			camera.set_perspective(lens.y, maxf(0.1, height - PLAYABLE_DEPTH_MARGIN), maxf(60.0, height + 25.0))
		var sun := pilot.get_node_or_null("SceneSun") as DirectionalLight3D
		if sun != null:
			sun.directional_shadow_max_distance = height + 5.0
		full_overlay.view_camera = camera
		full_overlay.render_viewport = target
		caption.text = "PLAYABLE 3D • %s • %s" % [String(floor_key).to_upper(), "DEPTH" if depth_camera else ("CLASSIC LENS" if primary_gameplay else "ALIGNED")]
	else:
		camera.set_perspective(INSET_FOV, 0.1, 60.0)
		var sun := pilot.get_node_or_null("SceneSun") as DirectionalLight3D
		if sun != null:
			sun.directional_shadow_max_distance = 35.0
		var center: Vector2 = host.map_camera.global_position - origin
		var focus := Pilot.to_world(center)
		camera.position = focus + Vector3(0, 13.5, 9.5) * (1.1 / zoom)
		camera.look_at(focus)
		caption.text = "3D DEPTH PREVIEW • %s • READ ONLY" % String(floor_key).to_upper()
