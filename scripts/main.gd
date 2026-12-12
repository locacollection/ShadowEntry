extends Node2D

const OPERATIVE_SCENE: PackedScene = preload("res://scenes/actors/operative.tscn")
const WorldScale = preload("res://scripts/world/world_scale.gd")
const InteriorLayout = preload("res://scripts/world/interior_layout.gd")
const CampaignCatalog = preload("res://scripts/campaign/campaign_catalog.gd")
const BuildingPlanData = preload("res://scripts/world/building_plan.gd")
var mission_context: Dictionary = {}
const EnvironmentMode = preload("res://scripts/world/environment_mode.gd")
var environment_choice: OptionButton
var environment_confirm: ConfirmationDialog
var pending_environment := 0
const Live3DPreview = preload("res://scripts/rendering/live_3d_preview.gd")
const PerformanceMonitor = preload("res://scripts/rendering/performance_monitor.gd")
var performance_monitor: PerformanceMonitor
var live_3d_preview: Live3DPreview
var live_3d_button: Button
var live_3d_root: Control
const ROUTE_ANCHOR_RADIUS := 38.0
const DRAG_START_THRESHOLD := 12.0
const WAYPOINT_SPACING := 12.0
const RouteValidator = preload("res://scripts/tactical/route_validator.gd")
const NO_POINTER := -2
const MOUSE_POINTER := -1

@onready var operatives: Node2D = $Operatives

const FloorRegistry = preload("res://scripts/world/floor_registry.gd")
var floor_registry: FloorRegistry = FloorRegistry.new()
var viewed_floor: StringName = &"ground"
var floor_buttons: Dictionary = {}
const MapObjectRegistry = preload("res://scripts/world/map_object_registry.gd")
const MapProp = preload("res://scripts/world/interactive_map_object.gd")
var map_objects: MapObjectRegistry = MapObjectRegistry.new()
var object_panel: PanelContainer
var object_choice: OptionButton
var object_status: Label
var object_action_buttons: Array[Button] = []
var object_ids: Array[StringName] = []
var operative: TacticalOperative
var map_camera: Camera2D
const ControlPreferences = preload("res://scripts/tactical/control_preferences.gd")
var control_preferences: ControlPreferences = ControlPreferences.new()
var controls_panel: PanelContainer
var roster_panel: PanelContainer
var camera_panel: PanelContainer
var planning_row: HBoxContainer
var mission_timer: Label
const ActionSchema = preload("res://scripts/tactical/action_schema.gd")
const ActionStack = preload("res://scripts/tactical/action_stack.gd")
var gate_buttons: Array[Button] = []
var gate_panel: PanelContainer
var gate_choice: OptionButton
var mission_elapsed := 0.0
var displayed_mission_second := -1
const MIN_CAMERA_ZOOM := 0.65
const MAX_CAMERA_ZOOM := 3.8
const INITIAL_CAMERA_ZOOM := 1.1
const GestureController = preload("res://scripts/input/gesture_controller.gd")
var gesture_controller: GestureController = GestureController.new()
# Compatibility accessors for route editor and regression probes.
const QUICK_ZOOM := GestureController.QUICK_ZOOM
var map_touches: Dictionary:
	get:
		return gesture_controller.map_touches
var route_cancel_lock: bool:
	get:
		return gesture_controller.route_cancel_lock
var camera_gesture: bool:
	get:
		return gesture_controller.camera_gesture
var triple_tap_pending: bool:
	get:
		return gesture_controller.triple_tap_pending
var operator_roster: Array[TacticalOperative] = []
const SquadGroups = preload("res://scripts/tactical/squad_groups.gd")
var squad_groups: SquadGroups = SquadGroups.new()
var group_edit_mode := false
var group_route_mode := false
var group_route_gesture := false
var gesture_selected_other := false
var gesture_multi_member: StringName = &""
var group_join: Dictionary = {}
var next_group_sync_id := 8
const GroupRouteLinks = preload("res://scripts/tactical/group_route_links.gd")
const GroupSpacing = preload("res://scripts/tactical/group_spacing.gd")
# Provisional game UI recovery threshold, not a recovered reference parameter.
const SPACING_STALL_SECONDS := 1.5
var pending_group_links: Dictionary = {}
const SharedRouteGraph = preload("res://scripts/tactical/shared_route_graph.gd")
var shared_route_graph: SharedRouteGraph = SharedRouteGraph.new()
var group_route_button: Button
var group_panel: PanelContainer
var group_details: VBoxContainer
var group_more_button: Button
var group_mode_button: Button
var group_slot_choice: OptionButton
var group_save_button: Button
var group_recall_button: Button
var group_link_button: Button
var group_label: Label
var operator_plans: Dictionary = {}
var operator_buttons: Dictionary = {}
const OperatorPlan = preload("res://scripts/tactical/operator_plan.gd")
var planned_route: Array[Vector2] = []
var route_line: Line2D
var discarded_route_line: Line2D
var discarded_overlay: Node2D
var discarded_route: Array[Vector2] = []
var discarded_markers: Array[Dictionary] = []
const RouteEditor = preload("res://scripts/tactical/route_editor.gd")
const REJOIN_RADIUS := 14.0
var edit_keep := 0
var edit_departed := false
var edit_join: Dictionary = {}
var edit_preview: Dictionary = {}
const HISTORY_LIMIT := 24
var plan_history: Array[Dictionary] = []
var undo_button: Button
var reset_plans_button: Button
var waypoint_overlay: Node2D
const WaypointOverlay = preload("res://scripts/tactical/waypoint_overlay.gd")
var route_dirty := true
var is_drawing_route := false
var is_paused := false
var slice_pie_mode := false
var fixed_facing_mode := false
var waypoint_facing: Dictionary = {}
var command_mode := ""
var command_anchor := -1
var status_label: Label
var pause_button: Button
var slice_button: Button
var facing_button: Button

var route_validator = RouteValidator.new()
var draft_route: Array[Vector2] = []
var pointer_owner: int:
	get:
		return gesture_controller.pointer_owner
	set(value):
		gesture_controller.pointer_owner = value
var gesture_candidate := false
var gesture_start_screen := Vector2.ZERO
var gesture_anchor_index := -2
var gesture_anchor_world := Vector2.ZERO
var gesture_actor_anchor := false
var gesture_prefix_size := 0
var gesture_hold_time := 0.0
var gesture_look := false
const AIM_GESTURE_MODES: Array[String] = ["look_direction", "look_at_point", "fixed_direction"]
var gesture_aim_mode := "look_direction"
var gesture_last_screen := Vector2.ZERO
var last_route_pointer_world := Vector2.ZERO
var context_menu: Control
var context_title: Label
var context_detail: Label
var remove_action_button: Button
var queue_action_button: Button
var pending_append_action := false
const RADIAL_SIZE := Vector2(330, 300)
var context_anchor_world := Vector2.ZERO
var context_actor_anchor := false
const HOLD_SECONDS := 0.35
var default_look_duration := 0.0
var duration_choice: OptionButton
var duration_values: Array[float] = [0.0, 0.25, 0.5, 0.75, 1.0, 1.5, 2.0, 3.0, 5.0]
var pending_look_duration := 0.0


@export var legacy_test_map := false


func _enter_tree() -> void:
	var ground := get_node("World/GroundFloor") as TacticalFloor
	ground.legacy_test_layout = legacy_test_map
	ground.environment_variant = EnvironmentMode.CLASSIC if legacy_test_map else EnvironmentMode.selected


func _ready() -> void:
	if DisplayServer.get_name() != "headless":
		control_preferences.load_saved()
	if not legacy_test_map:
		mission_context = CampaignCatalog.initial_context()
		route_validator = RouteValidator.new(WorldScale.OPERATOR_BODY_RADIUS)
	floor_registry.build($World)
	map_objects.build(floor_registry.floors)
	floor_registry.show_floor(viewed_floor)
	_spawn_initial_operative()
	_create_route_line()
	_refresh_route_visual_scale()
	_build_hud()
	for member in operator_roster:
		member.route_progress.connect(_on_route_progress.bind(member))
		member.set_execution_paused(is_paused)
	_update_roster_hud()
	_update_status("LIVE • DRAG TO MOVE")
	if not legacy_test_map and EnvironmentMode.selected != EnvironmentMode.CLASSIC:
		map_camera.global_position = Vector2(-190,-175)
		map_camera.zoom = Vector2.ONE * 1.7
		map_camera.force_update_scroll()
		_refresh_route_visual_scale()
	if not legacy_test_map and DisplayServer.get_name() != "headless" and control_preferences.primary_3d:
		_apply_primary_graphics(true)


func _spawn_initial_operative() -> void:
	var first := Vector2(-250.0, 120.0)
	var second := Vector2(-250.0, 215.0)
	if not legacy_test_map:
		var clearance := WorldScale.OPERATOR_BODY_RADIUS + 2.0
		var points := BuildingPlanData.deployment_points(mission_context["building"], "ground")
		first = InteriorLayout.find_clear_spawn(points[0], false, clearance)
		second = InteriorLayout.find_clear_spawn(points[1], false, clearance, [first])
		if EnvironmentMode.selected != EnvironmentMode.CLASSIC:
			var preview_points := EnvironmentMode.preview_spawns(clearance, EnvironmentMode.selected)
			assert(preview_points.size() == 2, "Blender room requires two clear deployment points")
			first = preview_points[0]
			second = preview_points[1]
		# A broken layout must not silently place an operator inside a solid.
		assert(first.is_finite() and second.is_finite(), "Interior requires two clear operator spawns")
	operative = _spawn_member("Alpha01", first, true)
	_spawn_member("Alpha02", second, false)
	# Keep a single camera independent of operator selection and movement.
	map_camera = operative.get_node("Camera2D") as Camera2D
	map_camera.reparent(self, true)
	map_camera.position_smoothing_enabled = false
	map_camera.make_current()


func _spawn_member(member_id: String, spawn_position: Vector2, initially_selected: bool) -> TacticalOperative:
	var member := OPERATIVE_SCENE.instantiate() as TacticalOperative
	member.name = member_id
	member.position = spawn_position
	member.selected = initially_selected
	member.configure_world_clearance(not legacy_test_map)
	if not legacy_test_map:
		member.visual_floors = floor_registry.floors
	var camera := member.get_node("Camera2D") as Camera2D
	camera.enabled = initially_selected
	operatives.add_child(member)
	member.set_detailed_characters(control_preferences.detailed_characters)
	member.z_index = 4
	operator_roster.append(member)
	var state = OperatorPlan.new()
	state.operator_id = StringName(member_id)
	state.floor_id = member.floor_id
	state.inactive_line = Line2D.new()
	state.inactive_line.name = member_id + "_InactiveRoute"
	state.inactive_line.width = 2.0
	state.inactive_line.default_color = Color(0.66, 0.76, 0.71, 0.35)
	state.inactive_line.antialiased = true
	state.inactive_line.joint_mode = Line2D.LINE_JOINT_ROUND
	state.inactive_line.z_index = 1
	add_child(state.inactive_line)
	state.inactive_overlay = WaypointOverlay.new()
	state.inactive_overlay.name = member_id + "_InactiveActions"
	state.inactive_overlay.z_index = 2
	state.inactive_overlay.set_inactive_style(true)
	state.inactive_overlay.visible = not initially_selected
	add_child(state.inactive_overlay)
	operator_plans[member.name] = state
	return member


func _store_selected_plan() -> void:
	if not is_instance_valid(operative) or not operator_plans.has(operative.name):
		return
	var state = operator_plans[operative.name]
	state.floor_id = operative.floor_id
	state.capture(planned_route, waypoint_facing, route_dirty)


func get_operator_plan(member_id: StringName) -> Dictionary:
	if not operator_plans.has(member_id):
		return {}
	if operative.name == member_id:
		_store_selected_plan()
	var state = operator_plans[member_id]
	return {"points": state.points.duplicate(), "commands": state.commands.duplicate(true), "dirty": state.dirty, "floor_id": state.floor_id}


func select_operative(member_id: StringName) -> bool:
	if not operator_plans.has(member_id):
		return false
	if operative.name == member_id:
		switch_floor(operative.floor_id)
		return true
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	_store_selected_plan()
	for member in operator_roster:
		member.selected = member.name == member_id
		member.queue_redraw()
		if member.selected:
			operative = member
	var state = operator_plans[member_id]
	planned_route = state.points.duplicate()
	waypoint_facing = state.commands.duplicate(true)
	route_dirty = state.dirty
	switch_floor(operative.floor_id)
	_refresh_route()
	_refresh_inactive_routes()
	_update_roster_hud()
	_update_status("SELECTED " + str(operative.name))
	return true


func _refresh_inactive_routes() -> void:
	for member in operator_roster:
		var state = operator_plans[member.name]
		member.visible = member.floor_id == viewed_floor
		state.inactive_line.visible = member != operative and member.floor_id == viewed_floor
		state.inactive_overlay.visible = member != operative and member.floor_id == viewed_floor
		if member != operative:
			_refresh_inactive_plan(member)


func _refresh_inactive_plan(member: TacticalOperative) -> void:
	var state = operator_plans[member.name]
	state.inactive_line.clear_points()
	for point in state.points:
		state.inactive_line.add_point(to_local(point))
	var commands := _markers_for_plan(state.points, state.commands, str(member.name))
	state.inactive_overlay.set_display(state.points, commands, {}, {}, {}, _nodes_for_plan(state.points, commands))


func _update_roster_hud() -> void:
	for member in operator_roster:
		member.group_selected = squad_groups.members.has(member.name)
		member.queue_redraw()
		if operator_buttons.has(member.name):
			var button: Button = operator_buttons[member.name]
			button.set_pressed_no_signal(member.group_selected if group_edit_mode else member == operative)
			button.text = str(member.name) + (" [1]" if member.floor_id == &"upper" else "") + (" +" if member.group_selected else "")
	if is_instance_valid(group_label):
		group_label.text = "GROUP %d/4" % squad_groups.members.size()
		group_mode_button.text = "MULTI %d" % squad_groups.members.size()
		group_mode_button.set_pressed_no_signal(group_edit_mode)
		group_save_button.disabled = squad_groups.members.size() < 2
		group_recall_button.disabled = not squad_groups.slots.has(group_slot_choice.selected)
		group_link_button.disabled = squad_groups.members.size() < 2
		group_link_button.set_pressed_no_signal(squad_groups.linked_speed)
		if is_instance_valid(group_route_button):
			group_route_button.disabled = operator_roster.size() < 2
			group_route_button.set_pressed_no_signal(group_route_mode)
	_refresh_history_controls()


func _roster_pressed(member_id: StringName) -> void:
	if group_edit_mode:
		toggle_group_member(member_id)
	else:
		select_operative(member_id)


func toggle_group_member(member_id: StringName) -> bool:
	if not operator_plans.has(member_id):
		return false
	if not squad_groups.toggle(member_id):
		_update_status("GROUP LIMIT • FOUR MEMBERS")
		_update_roster_hud()
		return false
	_update_group_speed_limits()
	_update_roster_hud()
	return true


func _toggle_group_edit() -> void:
	_cancel_facing_selection()
	_cancel_route_gesture()
	group_edit_mode = not group_edit_mode
	if group_edit_mode:
		group_route_mode = false
		if squad_groups.members.is_empty():
			squad_groups.toggle(operative.name)
	_update_roster_hud()
	_update_status("MULTI-SELECT • TAP OPERATORS OR ROSTER" if group_edit_mode else "INDIVIDUAL ROUTE EDITING")


func save_group(slot: int) -> bool:
	var saved := squad_groups.save_slot(slot)
	_update_roster_hud()
	if saved:
		_update_status("GROUP %d SAVED" % (slot + 1))
	return saved


func recall_group(slot: int) -> bool:
	var available: Array[StringName] = []
	for member in operator_roster:
		available.append(member.name)
	if not squad_groups.recall_slot(slot, available):
		return false
	group_edit_mode = false
	select_operative(squad_groups.members[0])
	_update_group_speed_limits()
	_update_roster_hud()
	_update_status("GROUP %d SELECTED" % (slot + 1))
	return true


func clear_group_selection() -> void:
	squad_groups.clear_selection()
	group_edit_mode = false
	_update_group_speed_limits()
	_update_roster_hud()


func cycle_operative() -> void:
	var candidates: Array[StringName] = squad_groups.members.duplicate()
	if candidates.is_empty():
		for member in operator_roster:
			candidates.append(member.name)
	if candidates.is_empty():
		return
	var index := candidates.find(operative.name)
	select_operative(candidates[(index + 1) % candidates.size()])


func set_group_speed_link(enabled: bool) -> bool:
	if enabled and squad_groups.members.size() < 2:
		return false
	squad_groups.linked_speed = enabled
	_update_group_speed_limits()
	_update_roster_hud()
	return true


func _update_group_speed_limits() -> void:
	# Game animation/movement rate cap only. It never creates or changes routes.
	var slowest := INF
	if squad_groups.linked_speed:
		for member in operator_roster:
			if squad_groups.members.has(member.name):
				slowest = minf(slowest, member.move_speed)
	for member in operator_roster:
		member.group_speed_limit = slowest if squad_groups.linked_speed and squad_groups.members.has(member.name) and is_finite(slowest) else -1.0


func _toggle_group_route() -> void:
	set_group_route_mode(group_route_button.button_pressed)


func set_group_route_mode(enabled: bool) -> bool:
	if enabled and operator_roster.size() < 2:
		_update_roster_hud()
		return false
	_cancel_facing_selection()
	_cancel_route_gesture()
	group_route_mode = enabled
	if enabled:
		group_edit_mode = false
	_update_roster_hud()
	_update_status("GROUP ROUTE • DRAW, THEN JOIN AN EXISTING ROUTE" if enabled else "INDIVIDUAL ROUTE EDITING")
	return true


func _find_group_join(path: Array[Vector2], pointer_world: Vector2, radius: float) -> Dictionary:
	if path.size() < 2:
		return {}
	var best := radius
	var result: Dictionary = {}
	var space := get_world_2d().direct_space_state
	for member in operator_roster:
		if member == operative or member.floor_id != viewed_floor:
			continue
		var other: Array[Vector2] = operator_plans[member.name].points
		if other.size() < 2:
			continue
		var hit := RouteEditor.nearest_join(other, other[0], 1, pointer_world, best, 0.0)
		if hit.is_empty():
			continue
		var target: Vector2 = hit["point"]
		var distance := pointer_world.distance_to(target)
		if path.back().distance_to(target) > radius * 2.0:
			continue
		var suffix: Array[Vector2] = [target]
		var suffix_start := int(hit["index"]) + (1 if hit["exact"] else 0)
		suffix.append_array(other.slice(suffix_start))
		var candidate: Array[Vector2] = path.duplicate()
		var valid := true
		for point in suffix:
			if candidate.back().distance_to(point) <= 0.1:
				continue
			var reached: Vector2 = route_validator.reachable_endpoint(space, candidate.back(), point)
			if reached.distance_to(point) > 0.1:
				valid = false
				break
			candidate.append(point)
		if valid:
			best = distance
			result = {"member": member.name, "point": target, "points": candidate,
				"leader_index": int(hit["index"]), "exact": bool(hit["exact"]),
				"follower_index": path.size() - 1 + (1 if path.back().distance_to(target) > 0.1 else 0)}
	return result


func _group_sync_command(code: int, existing: Dictionary) -> Dictionary:
	return ActionStack.group_join(code, existing)


func _commit_group_join() -> void:
	# The two plans and their matching automatic wait are one undoable edit.
	_record_plan_history()
	var state = operator_plans[group_join["member"]]
	var leader_points: Array[Vector2] = state.points.duplicate()
	var leader_actions: Dictionary = state.commands.duplicate(true)
	var index: int = group_join["leader_index"]
	var target: Vector2 = group_join["point"]
	if not group_join["exact"]:
		if target.distance_to(leader_points[index - 1]) <= 0.1:
			index -= 1
		else:
			leader_points.insert(index, target)
			var shifted: Dictionary = {}
			for key in leader_actions:
				var old_index := int(key)
				shifted[old_index + (1 if old_index >= index else 0)] = leader_actions[key]
			leader_actions = shifted
	var existing: Dictionary = leader_actions.get(index, {})
	var code := next_group_sync_id
	if str(existing.get("mode", "")) == "group_sync":
		code = int(existing["value"].x)
	else:
		next_group_sync_id += 1
		leader_actions[index] = _group_sync_command(code, existing)
	state.capture(leader_points, leader_actions, true)
	for member in operator_roster:
		if member.name == group_join["member"]:
			member.set_planned_route(leader_points)
			break
	planned_route = edit_preview["points"]
	waypoint_facing = edit_preview["commands"]
	var follower_index: int = group_join["follower_index"]
	waypoint_facing[follower_index] = _group_sync_command(code, waypoint_facing.get(follower_index, {}))
	route_dirty = true
	operative.set_planned_route(planned_route)
	_store_selected_plan()
	_reconcile_pending_group_links()
	_refresh_route()
	_refresh_inactive_routes()


func _save_current_group() -> void:
	save_group(group_slot_choice.selected)


func _recall_current_group() -> void:
	recall_group(group_slot_choice.selected)


func _toggle_group_speed() -> void:
	set_group_speed_link(group_link_button.button_pressed)


func _create_route_line() -> void:
	route_line = Line2D.new()
	route_line.name = "PlannedRoute"
	route_line.width = 5.0
	route_line.z_index = 2
	route_line.default_color = Color(0.36, 0.86, 0.68, 1.0)
	route_line.antialiased = true
	route_line.joint_mode = Line2D.LINE_JOINT_ROUND
	route_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	route_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(route_line)
	discarded_route_line = Line2D.new()
	discarded_route_line.name = "DiscardedRoutePreview"
	discarded_route_line.width = 3.0
	discarded_route_line.z_index = 1
	discarded_route_line.default_color = Color(0.92, 0.22, 0.18, 0.88)
	discarded_route_line.antialiased = true
	discarded_route_line.joint_mode = Line2D.LINE_JOINT_ROUND
	add_child(discarded_route_line)
	# Old branch below the draft; command markers above both paths.
	route_line.z_index = 2
	discarded_overlay = WaypointOverlay.new()
	discarded_overlay.name = "DiscardedActionPreview"
	discarded_overlay.z_index = 1
	discarded_overlay.set_discarded_style(true)
	add_child(discarded_overlay)
	waypoint_overlay = WaypointOverlay.new()
	waypoint_overlay.name = "WaypointOverlay"
	waypoint_overlay.z_index = 3
	add_child(waypoint_overlay)
	operative.z_index = 4


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TacticalHUD"
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	var theme := Theme.new()
	var normal := _panel_style(Color(0.09, 0.13, 0.12, 0.96), Color(0.30, 0.44, 0.37), 6)
	var button_style := _panel_style(Color(0.16, 0.23, 0.20), Color(0.36, 0.53, 0.44), 5)
	var hover_style := _panel_style(Color(0.24, 0.35, 0.29), Color(0.48, 0.71, 0.57), 5)
	theme.set_stylebox("panel", "PanelContainer", normal)
	theme.set_stylebox("normal", "Button", button_style)
	theme.set_stylebox("hover", "Button", hover_style)
	theme.set_stylebox("pressed", "Button", hover_style)
	theme.set_stylebox("normal", "OptionButton", button_style)
	theme.set_color("font_color", "Label", Color(0.89, 0.94, 0.89))
	theme.set_color("font_color", "Button", Color(0.92, 0.96, 0.92))
	theme.default_font_size = 16
	root.theme = theme

	var header := PanelContainer.new()
	header.anchor_left = 0.0
	header.anchor_right = 1.0
	header.offset_left = 12.0
	header.offset_right = -12.0
	header.offset_top = 12.0
	header.offset_bottom = 62.0
	root.add_child(header)

	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 12)
	header.add_child(header_row)

	var title := Label.new()
	title.text = "SHADOW ENTRY"
	title.add_theme_font_size_override("font_size", 18)
	header_row.add_child(title)

	status_label = Label.new()
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.clip_text = true
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_label.text = "TACTICAL PLANNING"
	header_row.add_child(status_label)

	for id in [&"ground", &"upper"]:
		var floor_button := _make_button("G" if id == &"ground" else "1F", switch_floor.bind(id))
		floor_button.toggle_mode = true
		floor_button.custom_minimum_size.x = 48
		floor_button.set_pressed_no_signal(id == viewed_floor)
		header_row.add_child(floor_button)
		floor_buttons[id] = floor_button
	header_row.add_child(_make_button("OBJECTS", _toggle_object_panel))
	header_row.add_child(_make_button("CONTROLS", _toggle_controls_panel))
	header_row.add_child(_make_button("ASSETS", _open_asset_browser))
	if not legacy_test_map:
		_build_environment_selector(header_row, root)
		live_3d_root = root
		live_3d_button = _make_button("3D", _toggle_live_3d)
		live_3d_button.toggle_mode = true
		header_row.add_child(live_3d_button)
	gate_panel = PanelContainer.new()
	gate_panel.name = "ActiveGoCodes"
	gate_panel.anchor_left = 0.5
	gate_panel.anchor_right = 0.5
	gate_panel.offset_left = -248
	gate_panel.offset_right = 248
	gate_panel.offset_top = 70
	gate_panel.offset_bottom = 112
	root.add_child(gate_panel)
	var gate_row := HBoxContainer.new()
	gate_panel.add_child(gate_row)
	for code in range(8):
		var gate_button := _make_button(ActionSchema.CODES.substr(code, 1), release_go_code.bind(code))
		gate_button.custom_minimum_size = Vector2(64, 44)
		gate_button.disabled = true
		gate_row.add_child(gate_button)
		gate_buttons.append(gate_button)
		gate_button.hide()
	gate_panel.hide()
	var planning_panel := PanelContainer.new()
	planning_panel.anchor_left = 0.5
	planning_panel.anchor_right = 0.5
	planning_panel.anchor_top = 1.0
	planning_panel.anchor_bottom = 1.0
	planning_panel.offset_left = -196
	planning_panel.offset_right = 196
	planning_panel.offset_top = -66
	planning_panel.offset_bottom = -12
	root.add_child(planning_panel)
	planning_row = HBoxContainer.new()
	planning_row.alignment = BoxContainer.ALIGNMENT_CENTER
	planning_panel.add_child(planning_row)
	mission_timer = Label.new()
	mission_timer.custom_minimum_size.x = 62.0
	mission_timer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mission_timer.text = "00:00"
	planning_row.add_child(mission_timer)
	undo_button = _make_button("UNDO", _undo_plan)
	planning_row.add_child(undo_button)
	reset_plans_button = _make_button("RESET PLANS", _reset_plans)
	planning_row.add_child(reset_plans_button)
	pause_button = _make_button("PAUSE", _on_pause_pressed)
	pause_button.custom_minimum_size.x = 90
	planning_row.add_child(pause_button)
	_refresh_pause_presentation()
	_refresh_history_controls()
	roster_panel = PanelContainer.new()
	roster_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	roster_panel.offset_left = 12
	roster_panel.offset_right = 232
	roster_panel.offset_top = -66
	roster_panel.offset_bottom = -12
	root.add_child(roster_panel)
	var roster_row := HBoxContainer.new()
	roster_panel.add_child(roster_row)
	for member in operator_roster:
		var button := _make_button(str(member.name), _roster_pressed.bind(member.name))
		button.toggle_mode = true
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		roster_row.add_child(button)
		operator_buttons[member.name] = button
	camera_panel = PanelContainer.new()
	camera_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	camera_panel.offset_left = -212
	camera_panel.offset_right = -12
	camera_panel.offset_top = -66
	camera_panel.offset_bottom = -12
	root.add_child(camera_panel)
	var camera_row := HBoxContainer.new()
	camera_panel.add_child(camera_row)
	for entry in [["−", 0.8], ["+", 1.25]]:
		var zoom_button := _make_button(str(entry[0]), _zoom_camera_center.bind(float(entry[1])))
		zoom_button.custom_minimum_size = Vector2(46, 46)
		camera_row.add_child(zoom_button)
	var reset_button := _make_button("RESET", _reset_camera)
	camera_row.add_child(reset_button)
	performance_monitor = PerformanceMonitor.new()
	root.add_child(performance_monitor)
	performance_monitor.setup(self)
	_build_controls_panel(root)
	_build_object_panel(root)
	_build_group_panel(root)
	_apply_hud_handedness()
	context_menu = Control.new()
	context_menu.name = "WaypointRadialMenu"
	context_menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(context_menu)
	context_menu.size = RADIAL_SIZE
	var backing := Panel.new()
	backing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backing.position = Vector2(19, 4)
	backing.size = Vector2(292, 292)
	backing.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.075, 0.068, 0.95), Color(0.43, 0.63, 0.53), 146))
	context_menu.add_child(backing)
	_radial_button("ADD WAIT", _choose_gate, Vector2(2, 9), Vector2(96, 48))
	gate_choice = OptionButton.new()
	gate_choice.position = Vector2(230, 9)
	gate_choice.size = Vector2(98, 48)
	for code in range(8):
		gate_choice.add_item("WAIT " + ActionSchema.CODES.substr(code, 1))
	for code in range(8):
		gate_choice.add_item("SYNC " + ActionSchema.CODES.substr(code, 1))
	context_menu.add_child(gate_choice)
	_radial_button(ActionSchema.label_for("look_direction"), _choose_context_command.bind("look_direction"), Vector2(103, 9), Vector2(124, 48))
	_radial_button(ActionSchema.label_for("fixed_direction"), _choose_context_command.bind("fixed_direction"), Vector2(215, 75), Vector2(113, 48))
	_radial_button(ActionSchema.label_for("look_at_point"), _choose_context_command.bind("look_at_point"), Vector2(210, 184), Vector2(118, 48))
	_radial_button(ActionSchema.label_for("follow_movement"), _choose_context_command.bind("follow_movement"), Vector2(104, 243), Vector2(122, 48))
	remove_action_button = _radial_button("REMOVE ACTION", _remove_context_command, Vector2(2, 184), Vector2(120, 48))
	_radial_button("CLOSE", _cancel_facing_selection, Vector2(2, 75), Vector2(100, 48))
	context_title = _radial_label("WAYPOINT", Vector2(101, 77), Vector2(128, 25), 16)
	context_detail = _radial_label("NO ACTION", Vector2(91, 104), Vector2(148, 23), 12)
	_radial_label("LOOK HOLD", Vector2(105, 134), Vector2(120, 23), 12)
	duration_choice = OptionButton.new()
	duration_choice.position = Vector2(108, 160)
	duration_choice.size = Vector2(114, 40)
	for seconds in duration_values:
		duration_choice.add_item("NO HOLD" if seconds == 0.0 else "%.2f s" % seconds)
	duration_choice.select(0)
	duration_choice.item_selected.connect(_on_duration_selected)
	context_menu.add_child(duration_choice)
	queue_action_button = _radial_button("QUEUE +", _on_queue_toggled, Vector2(124, 204), Vector2(82, 34))
	queue_action_button.custom_minimum_size = Vector2(0, 32)
	queue_action_button.size = Vector2(82, 34)
	queue_action_button.toggle_mode = true
	context_menu.hide()


func _build_controls_panel(root: Control) -> void:
	controls_panel = PanelContainer.new()
	controls_panel.name = "ControlSettings"
	controls_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	controls_panel.offset_left = -324
	controls_panel.offset_right = -12
	controls_panel.offset_top = 70
	controls_panel.offset_bottom = 376
	root.add_child(controls_panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	controls_panel.add_child(column)
	var heading := Label.new()
	heading.text = "CONTROLS & GRAPHICS"
	column.add_child(heading)
	var hand_toggle := CheckButton.new()
	hand_toggle.text = "Left-handed HUD"
	hand_toggle.button_pressed = control_preferences.left_handed
	hand_toggle.toggled.connect(_set_left_handed)
	column.add_child(hand_toggle)
	var touch_label := Label.new()
	touch_label.text = "Touch tolerance"
	column.add_child(touch_label)
	var tolerance := OptionButton.new()
	for option in ["Precise", "Standard", "Wide"]:
		tolerance.add_item(option)
	tolerance.select(0 if control_preferences.touch_tolerance < 0.9 else (2 if control_preferences.touch_tolerance > 1.1 else 1))
	tolerance.item_selected.connect(_set_touch_tolerance)
	column.add_child(tolerance)
	var zoom_label := Label.new()
	zoom_label.text = "Double-tap zoom"
	column.add_child(zoom_label)
	var zoom_choice := OptionButton.new()
	for option in ["1.6x", "2.0x", "2.5x"]:
		zoom_choice.add_item(option)
	zoom_choice.select(0 if control_preferences.quick_zoom < 1.8 else (2 if control_preferences.quick_zoom > 2.2 else 1))
	zoom_choice.item_selected.connect(_set_quick_zoom)
	column.add_child(zoom_choice)
	var detail_toggle := CheckButton.new()
	detail_toggle.text = "Detailed 3D characters"
	detail_toggle.button_pressed = control_preferences.detailed_characters
	detail_toggle.toggled.connect(_set_detailed_characters)
	column.add_child(detail_toggle)
	if not legacy_test_map:
		var primary_toggle := CheckButton.new()
		primary_toggle.text = "Unified 3D gameplay"
		primary_toggle.button_pressed = control_preferences.primary_3d
		primary_toggle.toggled.connect(_set_primary_graphics)
		column.add_child(primary_toggle)
	var performance_toggle := CheckButton.new()
	performance_toggle.text = "Performance monitor"
	performance_toggle.toggled.connect(performance_monitor.set_enabled)
	column.add_child(performance_toggle)
	column.add_child(_make_button("DONE", _toggle_controls_panel))
	controls_panel.hide()


func _build_object_panel(root: Control) -> void:
	object_panel = PanelContainer.new()
	object_panel.name = "MapObjectControls"
	object_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	object_panel.offset_left = -324
	object_panel.offset_right = -12
	object_panel.offset_top = 116
	object_panel.offset_bottom = 320
	root.add_child(object_panel)
	var column := VBoxContainer.new()
	object_panel.add_child(column)
	var heading := Label.new()
	heading.text = "MAP OBJECTS"
	column.add_child(heading)
	object_choice = OptionButton.new()
	object_choice.item_selected.connect(func(_index: int): _refresh_object_panel())
	column.add_child(object_choice)
	object_status = Label.new()
	object_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	object_status.custom_minimum_size.x = 280
	column.add_child(object_status)
	var buttons := HBoxContainer.new()
	column.add_child(buttons)
	for next in range(3):
		var label_text := ["CLOSE", "PARTIAL", "OPEN"][next] as String
		var button := _make_button(label_text, _request_selected_object_state.bind(next))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		buttons.add_child(button)
		object_action_buttons.append(button)
	column.add_child(_make_button("DONE", _toggle_object_panel))
	object_panel.hide()
	_rebuild_object_choices()


func _try_map_object_tap(screen_position: Vector2) -> bool:
	if legacy_test_map or group_edit_mode or not command_mode.is_empty() or gesture_candidate:
		return false
	var world_position := _screen_to_world(screen_position)
	var padding := 10.0 / maxf(map_camera.zoom.x, 0.01)
	var prop: MapProp = map_objects.object_at(viewed_floor, world_position, padding)
	if not is_instance_valid(prop):
		return false
	var index := object_ids.find(prop.object_id)
	if index < 0:
		return false
	controls_panel.hide()
	object_choice.select(index)
	object_panel.show()
	_refresh_object_panel()
	return true


func _toggle_object_panel() -> void:
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	controls_panel.hide()
	object_panel.visible = not object_panel.visible
	_refresh_object_panel()


func _rebuild_object_choices() -> void:
	if not is_instance_valid(object_choice):
		return
	object_ids = map_objects.objects_on_floor(viewed_floor)
	object_choice.clear()
	for id in object_ids:
		var prop: MapProp = map_objects.get_object(id)
		object_choice.add_item(prop.object_label)
	if not object_ids.is_empty():
		object_choice.select(0)
	_refresh_object_panel()


func _selected_map_object() -> MapProp:
	if not is_instance_valid(object_choice):
		return null
	var index := object_choice.selected
	if index < 0 or index >= object_ids.size():
		return null
	return map_objects.get_object(object_ids[index])


func _object_action_reason(prop: MapProp, next: int) -> String:
	if not is_instance_valid(prop):
		return "NO OBJECT"
	if prop.floor_id != viewed_floor or operative.floor_id != prop.floor_id:
		return "SELECT OPERATOR ON THIS FLOOR"
	if is_paused:
		return "RESUME GAME TO INTERACT"
	if operative.global_position.distance_to(prop.global_position) > 84.0:
		return "OBJECT OUT OF GAME INTERACTION RANGE"
	if prop.locked:
		return "OBJECT LOCKED"
	if not prop.can_set_state(next):
		return "STATE UNAVAILABLE"
	if prop.blocks_at(next) and not prop.blocks_at(prop.state) and map_objects.occupied(prop, operator_roster):
		return "OBJECT AREA OCCUPIED"
	if prop.integrated and prop.kind == "door":
		for member in operator_roster:
			if member.floor_id == prop.floor_id and prop.swing_intersects_circle(member.global_position, member.body_clearance_radius + 2.0, next):
				return "DOOR SWING OCCUPIED"
	return ""


func request_object_state(id: StringName, next: int) -> bool:
	var prop: MapProp = map_objects.get_object(id)
	var reason := _object_action_reason(prop, next)
	if not reason.is_empty():
		_update_status(reason)
		return false
	if not prop.set_prop_state(next):
		return false
	_update_status(prop.object_label + " • " + prop.state_text())
	_refresh_object_panel()
	return true


func _request_selected_object_state(next: int) -> void:
	var prop := _selected_map_object()
	if is_instance_valid(prop):
		request_object_state(prop.object_id, next)


func _refresh_object_panel() -> void:
	if not is_instance_valid(object_status):
		return
	var prop := _selected_map_object()
	if not is_instance_valid(prop):
		object_status.text = "NO OBJECT ON THIS FLOOR"
		for button in object_action_buttons:
			button.disabled = true
		return
	var info := prop.object_label + " • " + prop.state_text()
	if prop.kind == "window":
		info += "\nWindow remains non-traversable"
	if operative.floor_id != prop.floor_id:
		info += "\nSelect an operator on this floor"
	elif is_paused:
		info += "\nResume to interact"
	elif operative.global_position.distance_to(prop.global_position) > 84.0:
		info += "\nOut of range"
	if object_status.text != info:
		object_status.text = info
	for i in range(object_action_buttons.size()):
		object_action_buttons[i].disabled = not _object_action_reason(prop, i).is_empty()


func _toggle_controls_panel() -> void:
	if is_instance_valid(object_panel):
		object_panel.hide()
	if gesture_candidate:
		_cancel_route_gesture()
	_cancel_facing_selection()
	controls_panel.visible = not controls_panel.visible


func _save_control_preferences() -> void:
	if DisplayServer.get_name() != "headless" and control_preferences.save() != OK:
		_update_status("COULD NOT SAVE CONTROLS")


func _set_left_handed(enabled: bool) -> void:
	control_preferences.left_handed = enabled
	_apply_hud_handedness()
	_save_control_preferences()


func _set_touch_tolerance(index: int) -> void:
	var values: Array[float] = [0.8, 1.0, 1.25]
	control_preferences.touch_tolerance = values[clampi(index, 0, 2)]
	_save_control_preferences()


func _set_detailed_characters(enabled: bool) -> void:
	control_preferences.detailed_characters = enabled
	for member in operator_roster:
		member.set_detailed_characters(enabled)
	_save_control_preferences()
	_update_status("DETAILED 3D CHARACTERS" if enabled else "LIGHTWEIGHT CHARACTER SPRITES")


func _set_quick_zoom(index: int) -> void:
	var values: Array[float] = [1.6, 2.0, 2.5]
	control_preferences.quick_zoom = values[clampi(index, 0, 2)]
	_save_control_preferences()


func _place_bottom_panel(panel: PanelContainer, on_left: bool, panel_width: float) -> void:
	var edge := 0.0 if on_left else 1.0
	panel.anchor_left = edge
	panel.anchor_right = edge
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0 if on_left else -panel_width - 12.0
	panel.offset_right = panel_width + 12.0 if on_left else -12.0
	panel.offset_top = -66.0
	panel.offset_bottom = -12.0


func _build_group_panel(root: Control) -> void:
	group_panel = PanelContainer.new()
	group_panel.name = "SquadGroups"
	root.add_child(group_panel)
	var column := VBoxContainer.new()
	group_panel.add_child(column)
	# Secondary controls expand upward; frequent planning tools stay visible.
	group_details = VBoxContainer.new()
	column.add_child(group_details)
	var row := HBoxContainer.new()
	group_details.add_child(row)
	group_label = Label.new()
	group_label.text = "GROUP 0/4"
	group_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(group_label)
	row.add_child(_make_button("NEXT", cycle_operative))
	row.add_child(_make_button("CLEAR", clear_group_selection))
	var slots_row := HBoxContainer.new()
	group_details.add_child(slots_row)
	group_slot_choice = OptionButton.new()
	for slot in range(SquadGroups.SLOT_COUNT):
		group_slot_choice.add_item("G%d" % (slot + 1))
	group_slot_choice.select(0)
	group_slot_choice.item_selected.connect(func(_index: int): _update_roster_hud())
	slots_row.add_child(group_slot_choice)
	group_save_button = _make_button("SAVE", _save_current_group)
	slots_row.add_child(group_save_button)
	group_recall_button = _make_button("LOAD", _recall_current_group)
	slots_row.add_child(group_recall_button)
	group_link_button = _make_button("LINK SPEED", _toggle_group_speed)
	group_link_button.toggle_mode = true
	slots_row.add_child(group_link_button)
	var primary := HBoxContainer.new()
	column.add_child(primary)
	group_mode_button = _make_button("MULTI 0", _toggle_group_edit)
	group_mode_button.toggle_mode = true
	group_mode_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.add_child(group_mode_button)
	group_route_button = _make_button("GROUP ROUTE", _toggle_group_route)
	group_route_button.toggle_mode = true
	group_route_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	primary.add_child(group_route_button)
	group_more_button = _make_button("MORE", _toggle_group_details)
	group_more_button.toggle_mode = true
	primary.add_child(group_more_button)
	group_details.hide()
	_update_roster_hud()


func _toggle_group_details() -> void:
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	group_details.visible = not group_details.visible
	group_more_button.set_pressed_no_signal(group_details.visible)
	group_more_button.text = "LESS" if group_details.visible else "MORE"
	_layout_group_panel()


func _layout_group_panel() -> void:
	_place_bottom_panel(group_panel, not control_preferences.left_handed, 356.0)
	group_panel.offset_top = -244.0 if group_details.visible else -132.0
	group_panel.offset_bottom = -74.0


func _apply_hud_handedness() -> void:
	_layout_group_panel()
	_place_bottom_panel(roster_panel, not control_preferences.left_handed, 220.0)
	_place_bottom_panel(camera_panel, control_preferences.left_handed, 200.0)
	planning_row.move_child(pause_button, 0 if control_preferences.left_handed else -1)


func _check_spacing_deadlock() -> void:
	# Historical group-spacing tests only; normal missions allow overlap.
	if is_paused or not legacy_test_map:
		return
	var blockers: Dictionary = {}
	for member in operator_roster:
		if member.route_executing and not member.execution_paused and member.waiting_code < 0 and not member._is_stationary_look() and member.spacing_stall_seconds >= SPACING_STALL_SECONDS and member.spacing_blocker != &"":
			blockers[member.name] = member.spacing_blocker
	var cycle := GroupSpacing.find_cycle(blockers)
	if cycle.is_empty():
		return
	# Preserve the exact authored paths. The player can edit/undo/resume
	# instead of the simulation silently crossing walls or other characters.
	is_paused = true
	for member in operator_roster:
		member.set_execution_paused(true)
	_refresh_pause_presentation()
	_refresh_history_controls()
	var names := PackedStringArray()
	for id in cycle:
		names.append(str(id))
	_update_status("GROUP BLOCKED • " + ", ".join(names) + " • EDIT ROUTE")


func _physics_process(delta: float) -> void:
	_update_group_speed_limits()
	_update_auto_gates()
	_check_spacing_deadlock()
	_refresh_gate_hud()
	if is_instance_valid(object_panel) and object_panel.visible:
		_refresh_object_panel()
	if is_paused:
		return
	_advance_map_doors(delta)
	mission_elapsed += delta
	var seconds := int(mission_elapsed)
	if seconds != displayed_mission_second and is_instance_valid(mission_timer):
		displayed_mission_second = seconds
		mission_timer.text = "%02d:%02d" % [int(seconds / 60.0), seconds % 60]


# Every floor continues simulation, even while its artwork is hidden.
# Recheck the swept arc against actual actor positions before each step.
func _advance_map_doors(delta: float) -> void:
	if is_paused:
		return
	for value in map_objects.objects.values():
		var prop: MapProp = value
		if not prop.door_in_transition():
			continue
		var occupied := false
		for member in operator_roster:
			if member.floor_id == prop.floor_id and prop.swing_intersects_circle(member.global_position, member.body_clearance_radius + 2.0, prop.state):
				occupied = true
				break
		prop.advance_door(delta, occupied)


func _radial_button(caption: String, callback: Callable, pos: Vector2, dimensions: Vector2) -> Button:
	var button := _make_button(caption, callback)
	button.add_theme_font_size_override("font_size", 12)
	button.add_theme_stylebox_override("normal", _panel_style(Color(0.12, 0.21, 0.18), Color(0.53, 0.73, 0.62), 22))
	button.add_theme_stylebox_override("hover", _panel_style(Color(0.22, 0.35, 0.29), Color(0.69, 0.87, 0.72), 22))
	button.add_theme_stylebox_override("pressed", _panel_style(Color(0.29, 0.43, 0.35), Color(0.82, 0.95, 0.83), 22))
	button.position = pos
	button.size = dimensions
	context_menu.add_child(button)
	return button


func _radial_label(caption: String, pos: Vector2, dimensions: Vector2, font_size: int) -> Label:
	var label := Label.new()
	label.text = caption
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.position = pos
	label.size = dimensions
	context_menu.add_child(label)
	return label


func _panel_style(fill_color: Color, border_color: Color, corner: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill_color
	style.border_color = border_color
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	return style


func _ensure_live_3d() -> bool:
	if not is_instance_valid(live_3d_root):
		return false
	if not is_instance_valid(live_3d_preview):
		live_3d_preview = Live3DPreview.new()
		live_3d_root.add_child(live_3d_preview)
		live_3d_preview.setup(self)
	return true


func _apply_primary_graphics(enabled: bool) -> void:
	if not enabled and not is_instance_valid(live_3d_preview):
		return
	if not _ensure_live_3d():
		return
	live_3d_preview.set_primary_gameplay(enabled)
	live_3d_button.set_pressed_no_signal(live_3d_preview.visible)


func _set_primary_graphics(enabled: bool) -> void:
	_cancel_route_gesture()
	control_preferences.primary_3d = enabled
	_apply_primary_graphics(enabled)
	_save_control_preferences()
	_update_status("UNIFIED 3D GAMEPLAY" if enabled else "CLASSIC FALLBACK")


func _toggle_live_3d() -> void:
	if not _ensure_live_3d():
		return
	var enabled := not live_3d_preview.visible
	live_3d_preview.set_open(enabled)
	live_3d_button.set_pressed_no_signal(enabled)


func _build_environment_selector(header: HBoxContainer, root: Control) -> void:
	environment_choice = OptionButton.new()
	environment_choice.name = "EnvironmentSelector"
	environment_choice.custom_minimum_size = Vector2(132,46)
	environment_choice.focus_mode = Control.FOCUS_NONE
	for caption in EnvironmentMode.LABELS:
		environment_choice.add_item(caption)
	environment_choice.select(EnvironmentMode.selected)
	environment_choice.item_selected.connect(_request_environment)
	header.add_child(environment_choice)
	environment_confirm = ConfirmationDialog.new()
	environment_confirm.title = "Switch environment?"
	environment_confirm.dialog_text = "Start a fresh mission in the selected environment? Current routes and mission progress will be reset."
	environment_confirm.confirmed.connect(_confirm_environment)
	environment_confirm.canceled.connect(func(): environment_choice.select(EnvironmentMode.selected))
	root.add_child(environment_confirm)

func _request_environment(index: int) -> void:
	if index < 0 or index >= EnvironmentMode.LABELS.size() or index == EnvironmentMode.selected:
		return
	pending_environment = index
	environment_choice.select(EnvironmentMode.selected)
	_cancel_route_gesture()
	_cancel_facing_selection()
	environment_confirm.popup_centered()

func _confirm_environment() -> void:
	EnvironmentMode.selected = pending_environment
	get_tree().call_deferred("reload_current_scene")

func _make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 46.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _camera_pan(screen_delta: Vector2) -> void:
	map_camera.global_position -= screen_delta / map_camera.zoom.x
	_limit_camera_position()
	map_camera.force_update_scroll()


func _limit_camera_position() -> void:
	var center := floor_registry.origin(viewed_floor)
	map_camera.global_position = map_camera.global_position.clamp(center - Vector2(640, 480), center + Vector2(640, 480))


func switch_floor(id: StringName) -> bool:
	if not floor_registry.floors.has(id):
		return false
	if id == viewed_floor:
		return true
	_cancel_facing_selection()
	_cancel_route_gesture()
	var shift := floor_registry.origin(id) - floor_registry.origin(viewed_floor)
	viewed_floor = id
	floor_registry.show_floor(id)
	map_camera.global_position += shift
	_limit_camera_position()
	map_camera.force_update_scroll()
	_refresh_route()
	_refresh_inactive_routes()
	for key in floor_buttons:
		var button: Button = floor_buttons[key]
		button.set_pressed_no_signal(key == viewed_floor)
	_rebuild_object_choices()
	_update_status("FLOOR 1" if id == &"upper" else "GROUND FLOOR")
	return true


func _try_floor_transfer(member: TacticalOperative) -> bool:
	# Only a completed route at the marked game stairs changes floor.
	# Passing over the marker during a longer route never transfers.
	if is_paused or not floor_registry.is_stair_endpoint(member.floor_id, member.global_position):
		return false
	var previous := member.floor_id
	var destination := floor_registry.other_floor(previous)
	var landing := floor_registry.origin(destination) + FloorRegistry.LANDING_LOCAL
	# Reject an obstructed landing instead of spawning inside geometry.
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = route_validator.shape
	query.collision_mask = route_validator.mask
	query.transform = Transform2D(0.0, landing)
	if not get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty():
		_update_status("STAIRS • LANDING BLOCKED")
		return false
	member.floor_id = destination
	member.global_position = landing
	member.reset_physics_interpolation()
	if member.facing_mode == "look_at_point":
		member.facing_mode = "follow_movement"
	member.queue_redraw()
	if member == operative and viewed_floor == previous:
		switch_floor(destination)
	_refresh_inactive_routes()
	_update_roster_hud()
	_update_status(str(member.name) + " • FLOOR " + ("1" if destination == &"upper" else "G"))
	return true


func _zoom_camera_at(factor: float, previous_center: Vector2, new_center: Vector2) -> void:
	if not is_finite(factor) or factor <= 0.0:
		return
	var anchor_world := _screen_to_world(previous_center)
	var zoom_value := clampf(map_camera.zoom.x * factor, MIN_CAMERA_ZOOM, MAX_CAMERA_ZOOM)
	map_camera.zoom = Vector2.ONE * zoom_value
	map_camera.force_update_scroll()
	map_camera.global_position += anchor_world - _screen_to_world(new_center)
	_limit_camera_position()
	map_camera.force_update_scroll()
	_refresh_route_visual_scale()


func _zoom_camera_center(factor: float) -> void:
	_cancel_route_gesture()
	var center := get_viewport_rect().size * 0.5
	_zoom_camera_at(factor, center, center)


func _reset_camera() -> void:
	_cancel_route_gesture()
	map_camera.zoom = Vector2.ONE * INITIAL_CAMERA_ZOOM
	map_camera.global_position = operative.global_position if operative.floor_id == viewed_floor else floor_registry.origin(viewed_floor)
	map_camera.force_update_scroll()
	_refresh_route_visual_scale()


func _map_touch_pressed(index: int, position_on_screen: Vector2) -> void:
	gesture_controller._map_touch_pressed(self, index, position_on_screen)


func _cycle_gesture_aim() -> void:
	var next_index := (AIM_GESTURE_MODES.find(gesture_aim_mode) + 1) % AIM_GESTURE_MODES.size()
	gesture_aim_mode = AIM_GESTURE_MODES[next_index]
	match gesture_aim_mode:
		"look_at_point":
			_update_status("SLICE THE PIE • DRAG TARGET")
		"fixed_direction":
			_update_status("FIXED FACING • DRAG DIRECTION")
		_:
			_update_status("LOOK DIRECTION • DRAG DIRECTION")
	_refresh_waypoint_overlay()


func _map_touch_dragged(index: int, position_on_screen: Vector2) -> void:
	gesture_controller._map_touch_dragged(self, index, position_on_screen)


func _map_touch_released(index: int, position_on_screen: Vector2, canceled: bool) -> void:
	gesture_controller._map_touch_released(self, index, position_on_screen, canceled)


func _register_map_tap(position_on_screen: Vector2) -> void:
	gesture_controller._register_map_tap(self, position_on_screen)


func _input(event: InputEvent) -> void:
	gesture_controller._input(self, event)


func _unhandled_input(event: InputEvent) -> void:
	# A new pointer over the read-only inset must not start a map edit.
	# Owned pointer releases and drags have already been handled in _input.
	if is_instance_valid(live_3d_preview) and live_3d_preview.visible:
		if event is InputEventScreenTouch or event is InputEventScreenDrag or event is InputEventMouse:
			if live_3d_preview.get_global_rect().has_point(event.position):
				get_viewport().set_input_as_handled()
				return
	gesture_controller._unhandled_input(self, event)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		if gesture_controller != null and is_instance_valid(route_line):
			gesture_controller.interrupt(self)


func _handle_pointer_release(pos: Vector2, canceled: bool) -> void:
	if canceled:
		_cancel_route_gesture()
	else:
		_finish_route_gesture(pos)
	pointer_owner = NO_POINTER


func _cancel_route_gesture() -> void:
	group_route_gesture = false
	gesture_selected_other = false
	gesture_multi_member = &""
	group_join.clear()
	gesture_candidate = false
	is_drawing_route = false
	gesture_anchor_index = -2
	gesture_hold_time = 0.0
	gesture_look = false
	gesture_aim_mode = "look_direction"
	pointer_owner = NO_POINTER
	draft_route.clear()
	discarded_route.clear()
	discarded_markers.clear()
	edit_preview.clear()
	edit_join.clear()
	edit_departed = false
	edit_keep = 0
	_refresh_route()

func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position


func _process(delta: float) -> void:
	if gesture_candidate and gesture_multi_member == &"" and not is_drawing_route and not gesture_look and pointer_owner != NO_POINTER:
		gesture_hold_time += delta
		if gesture_hold_time >= HOLD_SECONDS:
			gesture_look = true
			_update_status("DRAG TO AIM • SECOND TAP CYCLES MODE")
		_refresh_waypoint_overlay()


func _anchor_at(world_position: Vector2, radius: float, allow_actor: bool = true, screen_hit: bool = false) -> Dictionary:
	var actor_position := operative.global_position
	var scale_factor: float = control_preferences.touch_tolerance / maxf(map_camera.zoom.x, 0.01) if screen_hit else 1.0
	# An exact vertex tap should not be stolen by a nearby action badge.
	# Internal world-coordinate re-resolution retains the old exact tolerance.
	if screen_hit:
		var exact_best: float = 3.0 * scale_factor
		var exact: Dictionary = {}
		for i in range(1, planned_route.size()):
			var d := planned_route[i].distance_to(world_position)
			if d < exact_best:
				exact_best = d
				exact = {"index": i, "point": planned_route[i], "insert": false, "actor": false}
		if not exact.is_empty():
			return exact
	var command_best := minf(radius, 16.0 * scale_factor)
	var command_hit: Dictionary = {}
	for key in waypoint_facing:
		var idx := int(key)
		if idx < 1 or idx >= planned_route.size():
			continue
		var d := planned_route[idx].distance_to(world_position)
		if d < command_best:
			command_best = d
			command_hit = {"index": idx, "point": planned_route[idx], "insert": false, "actor": false}
	if not command_hit.is_empty():
		return command_hit
	var node_best := minf(radius, 7.5 * scale_factor)
	var node_hit: Dictionary = {}
	if allow_actor and actor_position.distance_to(world_position) <= node_best:
		node_best = actor_position.distance_to(world_position)
		node_hit = {"index": 0, "point": actor_position, "insert": false, "actor": true}
	for i in range(1, planned_route.size()):
		var d := planned_route[i].distance_to(world_position)
		if d < node_best:
			node_best = d
			node_hit = {"index": i, "point": planned_route[i], "insert": false, "actor": false}
	if not node_hit.is_empty():
		return node_hit
	var best := radius
	var found: Dictionary = {}
	if allow_actor and actor_position.distance_to(world_position) <= radius:
		best = actor_position.distance_to(world_position)
		found = {"index": 0, "point": actor_position, "insert": false, "actor": true}
	for i in range(1, planned_route.size()):
		var segment_start: Vector2 = planned_route[i - 1]
		var segment_end: Vector2 = planned_route[i]
		var point := Geometry2D.get_closest_point_to_segment(world_position, segment_start, segment_end)
		var distance := point.distance_to(world_position)
		if distance >= best:
			continue
		var index := i
		var insert := true
		if point.distance_to(segment_end) <= 0.1:
			point = segment_end
			insert = false
		elif point.distance_to(segment_start) <= 0.1:
			index = i - 1
			point = segment_start
			insert = false
		if index == 0:
			if allow_actor:
				found = {"index": 0, "point": actor_position, "insert": false, "actor": true}
				best = distance
			continue
		found = {"index": index, "point": point, "insert": insert, "actor": false}
		best = distance
	return found


func _resolve_anchor(world_position: Vector2, actor_anchor: bool) -> Dictionary:
	if actor_anchor:
		return {"index": 0, "point": operative.global_position, "insert": false, "actor": true}
	return _anchor_at(world_position, 0.75, false)


func _begin_route_gesture(screen_position: Vector2) -> void:
	if operative == null or gesture_candidate:
		return
	if has_open_waypoint_menu():
		_cancel_facing_selection()
	var world_position := _screen_to_world(screen_position)
	var zoom_scale := get_viewport().get_canvas_transform().get_scale().x
	# Select the closest visible actor, keeping the current owner on a tie.
	gesture_selected_other = false
	var nearest_actor: TacticalOperative = operative
	var actor_hit_radius := maxf(WorldScale.ACTOR_HIT_METERS * WorldScale.UNITS_PER_METER, 21.0 / maxf(zoom_scale, 0.01))
	var actor_distance := actor_hit_radius
	if operative.floor_id == viewed_floor:
		actor_distance = minf(actor_distance, operative.global_position.distance_to(world_position))
	for member in operator_roster:
		if member == operative or member.floor_id != viewed_floor:
			continue
		var distance: float = member.global_position.distance_to(world_position)
		if distance < actor_distance:
			actor_distance = distance
			nearest_actor = member
	if group_edit_mode:
		if nearest_actor.floor_id == viewed_floor and nearest_actor.global_position.distance_to(world_position) <= actor_hit_radius:
			gesture_multi_member = nearest_actor.name
			gesture_candidate = true
			gesture_start_screen = screen_position
		return
	if nearest_actor != operative:
		select_operative(nearest_actor.name)
		gesture_selected_other = true
	if operative.floor_id != viewed_floor:
		return
	group_route_gesture = false
	var anchor := _anchor_at(world_position, ROUTE_ANCHOR_RADIUS * control_preferences.touch_tolerance / maxf(zoom_scale, 0.01), true, true)
	# Group mode affects new actor-origin draws only. Existing selected route
	# segments remain available for individual waypoint taps, holds and edits.
	if group_route_mode and operative.global_position.distance_to(world_position) <= 24.0 / maxf(zoom_scale, 0.01):
		group_route_gesture = true
	if group_route_gesture or gesture_selected_other:
		anchor = {"index": 0, "point": operative.global_position, "insert": false, "actor": true}
	# While moving, a touch on the visible operator must start at its actual
	# current location, not at a nearby sampled future route vertex.
	if not is_paused and operative.route_executing and operative.global_position.distance_to(world_position) <= maxf(20.0, 21.0 / maxf(zoom_scale, 0.01)):
		anchor = {"index": 0, "point": operative.global_position, "insert": false, "actor": true}
	if anchor.is_empty() and operative.global_position.distance_to(world_position) <= actor_hit_radius:
		anchor = {"index": 0, "point": operative.global_position, "insert": false, "actor": true}
	if anchor.is_empty():
		return
	# Pause before establishing the gesture. The existing pause path freezes
	# all operators without discarding their executor state or queued actions.
	# Keep the game paused after commit/cancel; only an explicit Play resumes.
	if not is_paused and operative.route_executing:
		_on_pause_pressed()
		anchor = _resolve_anchor(anchor["point"], anchor["actor"])
		if anchor.is_empty():
			return
		_update_status("PAUSED • EDIT ROUTE")
	gesture_anchor_world = anchor["point"]
	gesture_actor_anchor = anchor["actor"]
	gesture_anchor_index = int(anchor["index"]) if not gesture_actor_anchor else -1
	gesture_candidate = true
	is_drawing_route = false
	gesture_start_screen = screen_position
	gesture_last_screen = screen_position
	last_route_pointer_world = world_position
	gesture_hold_time = 0.0
	gesture_look = false
	gesture_aim_mode = "look_direction"
	_refresh_waypoint_overlay()


func _prefix_at(anchor: Dictionary) -> Array[Vector2]:
	var result: Array[Vector2] = []
	if anchor["actor"]:
		result.append(operative.global_position)
	else:
		var index: int = anchor["index"]
		result = planned_route.slice(0, index if anchor["insert"] else index + 1)
		if anchor["insert"]:
			result.append(anchor["point"])
	return result


func _update_route_gesture(screen_position: Vector2) -> void:
	if gesture_multi_member != &"":
		if gesture_start_screen.distance_to(screen_position) >= DRAG_START_THRESHOLD:
			_cancel_route_gesture()
		return
	if not gesture_candidate:
		return
	gesture_last_screen = screen_position
	if gesture_look:
		_refresh_waypoint_overlay()
		return
	if not is_drawing_route:
		if gesture_start_screen.distance_to(screen_position) < DRAG_START_THRESHOLD:
			return
		_start_route_from_anchor()
	if is_drawing_route:
		_append_route_point(_screen_to_world(screen_position))


func _start_route_from_anchor() -> void:
	if group_route_gesture and not is_paused:
		# Pause without clearing the in-progress gesture.
		var was_candidate := gesture_candidate
		gesture_candidate = false
		_on_pause_pressed()
		gesture_candidate = was_candidate
	var anchor := _resolve_anchor(gesture_anchor_world, gesture_actor_anchor)
	if anchor.is_empty():
		_update_status("WAYPOINT PASSED • SELECT REMAINING ROUTE")
		_cancel_route_gesture()
		return
	is_drawing_route = true
	draft_route = _prefix_at(anchor)
	gesture_prefix_size = draft_route.size()
	edit_keep = int(anchor["index"]) if anchor["insert"] else int(anchor["index"]) + 1
	edit_departed = false
	edit_join.clear()
	_refresh_edit_preview(draft_route.back())
	_refresh_route()


func _refresh_edit_preview(pointer_world: Vector2) -> void:
	if draft_route.is_empty():
		return
	var fork: Vector2 = draft_route[gesture_prefix_size - 1]
	var zoom_scale := maxf(get_viewport().get_canvas_transform().get_scale().x, 0.01)
	var radius: float = REJOIN_RADIUS * control_preferences.touch_tolerance / zoom_scale
	var near_old := RouteEditor.nearest_join(planned_route, fork, edit_keep, pointer_world, radius, 0.0)
	if near_old.is_empty() and pointer_world.distance_to(fork) > radius * 2.0:
		edit_departed = true
	edit_join.clear()
	if not group_route_gesture and edit_departed and draft_route.size() > gesture_prefix_size:
		var candidate := RouteEditor.nearest_join(planned_route, fork, edit_keep, pointer_world, radius)
		if not candidate.is_empty():
			var target: Vector2 = candidate["point"]
			var tip: Vector2 = draft_route.back()
			if tip.distance_to(target) <= radius * 2.0:
				var reached: Vector2 = route_validator.reachable_endpoint(get_world_2d().direct_space_state, tip, target)
				if reached.distance_to(target) <= 0.1:
					edit_join = candidate
	edit_preview = RouteEditor.compose(planned_route, waypoint_facing, draft_route, edit_keep, gesture_prefix_size, edit_join)
	group_join.clear()
	if group_route_gesture and draft_route.size() > gesture_prefix_size:
		group_join = _find_group_join(draft_route, pointer_world, radius)
		if not group_join.is_empty():
			edit_preview["points"] = group_join["points"]
	discarded_route = edit_preview["red"]
	discarded_markers = _markers_for_plan(planned_route, edit_preview["removed"])


func _displayed_route() -> Array[Vector2]:
	if is_drawing_route and not edit_preview.is_empty():
		return edit_preview["points"]
	return draft_route if is_drawing_route else planned_route


func _append_route_point(world_position: Vector2, force_point: bool = false) -> void:
	if not is_drawing_route or draft_route.is_empty():
		return
	var start: Vector2 = draft_route.back()
	var pointer_delta := world_position - last_route_pointer_world
	last_route_pointer_world = world_position
	var space := get_world_2d().direct_space_state
	var trace: Array[Vector2] = route_validator.trace_drag(space, start, world_position, pointer_delta)
	var endpoint: Vector2 = trace.back() if not trace.is_empty() else start
	var blocked := endpoint.distance_to(world_position) > 0.1
	# Preserve the intermediate contact point: joining directly to the sliding
	# endpoint could otherwise cut a corner. Every returned segment was swept.
	var changed := false
	for point in trace:
		var previous: Vector2 = draft_route.back()
		var distance := previous.distance_to(point)
		if distance >= WAYPOINT_SPACING or ((force_point or blocked or trace.size() > 1) and distance >= 0.1):
			draft_route.append(point)
			changed = true
	_refresh_edit_preview(world_position)
	_refresh_route()
	if not group_join.is_empty():
		_update_status("JOIN " + str(group_join["member"]) + " ROUTE • RELEASE TO SAVE")
	else:
		_update_status("REJOIN ROUTE • RELEASE TO SAVE" if not edit_join.is_empty() else ("EDGE FOLLOW • KEEP DRAGGING" if blocked and changed else ("OBSTACLE • MOVE ALONG EDGE" if blocked else "DRAWING ROUTE")))


# Revalidate the changed geometry and retained suffix. Existing prefix
# segments are deliberately retained; they were not edited by this gesture.
func _route_commit_clear(points: Array[Vector2], prefix_size: int) -> bool:
	if prefix_size < 1 or prefix_size > points.size():
		return false
	var space := get_world_2d().direct_space_state
	for i in range(prefix_size, points.size()):
		if points[i - 1].distance_to(points[i]) <= 0.1:
			continue
		if route_validator.reachable_endpoint(space, points[i - 1], points[i]).distance_to(points[i]) > 0.1:
			return false
	return true


func _finish_route_gesture(screen_position: Vector2) -> void:
	if not gesture_candidate:
		return
	if gesture_multi_member != &"":
		var member_id := gesture_multi_member
		var tapped := gesture_start_screen.distance_to(screen_position) < DRAG_START_THRESHOLD
		_cancel_route_gesture()
		if tapped:
			toggle_group_member(member_id)
		return
	if gesture_look:
		var target := _screen_to_world(screen_position)
		var value := target if gesture_aim_mode == "look_at_point" else target - gesture_anchor_world
		var seconds := default_look_duration if gesture_aim_mode == "look_direction" else 0.0
		if gesture_start_screen.distance_to(screen_position) >= DRAG_START_THRESHOLD:
			if _apply_at_anchor(gesture_anchor_world, gesture_actor_anchor, gesture_aim_mode, value, seconds):
				_update_status("WAYPOINT AIM ADDED")
		else:
			context_anchor_world = gesture_anchor_world
			context_actor_anchor = gesture_actor_anchor
			command_mode = gesture_aim_mode
			pending_look_duration = seconds
			_update_status("TAP AIM TARGET")
	elif is_drawing_route:
		_append_route_point(_screen_to_world(screen_position), true)
		if group_route_gesture:
			if draft_route.size() > gesture_prefix_size and is_paused:
				var group_candidate: Array[Vector2] = edit_preview["points"]
				if not _route_commit_clear(group_candidate, gesture_prefix_size):
					_update_status("EDIT BLOCKED • ORIGINAL ROUTE KEPT")
					_cancel_route_gesture()
					return
				var joined := not group_join.is_empty()
				if joined:
					_commit_group_join()
				else:
					planned_route = edit_preview["points"]
					waypoint_facing = edit_preview["commands"]
					_commit_current_route()
				_update_status("GROUP SYNC PLANNED • PRESS PLAY" if joined else "INDIVIDUAL ROUTE PLANNED • DRAW ANOTHER MEMBER TO JOIN")
			else:
				_update_status("NO VALID NEW SEGMENT • ROUTE UNCHANGED")
			_cancel_route_gesture()
			return
		var anchor := _resolve_anchor(gesture_anchor_world, gesture_actor_anchor)
		if not anchor.is_empty() and draft_route.size() > gesture_prefix_size:
			var prefix := _prefix_at(anchor)
			var suffix: Array[Vector2] = draft_route.slice(gesture_prefix_size)
			# The live actor and remaining route can advance while the finger
			# is down. Rebase the captured draft onto the current anchor.
			var rebased: Array[Vector2] = prefix.duplicate()
			rebased.append_array(suffix)
			var current_keep := int(anchor["index"]) if anchor["insert"] else int(anchor["index"]) + 1
			var current_join: Dictionary = {}
			if not edit_join.is_empty():
				var join_point: Vector2 = edit_join["point"]
				current_join = RouteEditor.nearest_join(planned_route, prefix.back(), current_keep, join_point, 0.1, 0.0)
				if current_join.is_empty():
					_update_status("REJOIN CHANGED • ORIGINAL ROUTE KEPT")
					_cancel_route_gesture()
					return
			var composed := RouteEditor.compose(planned_route, waypoint_facing, rebased, current_keep, prefix.size(), current_join)
			var candidate: Array[Vector2] = composed["points"]
			if _route_commit_clear(candidate, prefix.size()):
				planned_route = candidate
				waypoint_facing = composed["commands"]
				_commit_current_route()
				_update_status("ROUTE PLANNED" if is_paused else "LIVE • ROUTE UPDATED")
			else:
				_update_status("EDIT BLOCKED • ORIGINAL ROUTE KEPT")
		else:
			_update_status("NO VALID NEW SEGMENT • ROUTE UNCHANGED")
	else:
		if gesture_selected_other:
			_update_status("SELECTED " + str(operative.name))
		else:
			_open_waypoint_menu(gesture_anchor_world, gesture_actor_anchor, screen_position)
	_cancel_route_gesture()


func _reconcile_pending_group_links() -> void:
	# Do not infer membership from matching destinations or path crossings.
	var plans: Dictionary = {}
	var protected_ids: Array[int] = []
	var waiting_entries: Dictionary = {}
	for member in operator_roster:
		var state = operator_plans[member.name]
		plans[member.name] = {"points": state.points, "commands": state.commands, "floor_id": state.floor_id}
		if member.waiting_code >= 8 and member.can_preserve_group_wait(state.points, state.commands, state.cancel_active_on_resume):
			var code := member.waiting_code
			var record := shared_route_graph.get_segment(code)
			if not record.is_empty() and record["floor_id"] == state.floor_id and record["members"].has(member.name):
				if not waiting_entries.has(code):
					waiting_entries[code] = []
				waiting_entries[code].append({"member": member.name, "index": -1, "floor_id": state.floor_id, "suffix": record["geometry"]})
	# Retain a released segment while at least two original members still
	# occupy it. Pending joins are validated separately, including waiters.
	for key in shared_route_graph.segments:
		var code := int(key)
		if waiting_entries.has(code):
			continue
		var record: Dictionary = shared_route_graph.segments[key]
		var retained := 0
		for member in operator_roster:
			var state = operator_plans[member.name]
			if not record["members"].has(member.name) or member.floor_id != record["floor_id"] or not member.group_route_ids.has(code) or member.has_pending_gate(code):
				continue
			if not state.dirty or (member.route_executing and GroupRouteLinks.same_polyline(member._remaining_points(), state.points)) or (not member.route_executing and state.points.is_empty()):
				retained += 1
		if retained >= 2:
			protected_ids.append(code)
	var result := GroupRouteLinks.reconcile(plans, protected_ids, waiting_entries)
	pending_group_links = result["links"]
	shared_route_graph.synchronize(pending_group_links, protected_ids)
	for id in result["updates"]:
		var state = operator_plans[id]
		state.capture(state.points, result["updates"][id], true)
	var selected_state = operator_plans[operative.name]
	waypoint_facing = selected_state.commands.duplicate(true)
	route_dirty = selected_state.dirty


func _commit_current_route() -> void:
	if is_paused:
		_record_plan_history()
	route_dirty = true
	operative.set_planned_route(planned_route)
	_store_selected_plan()
	if is_paused:
		_reconcile_pending_group_links()
	if not is_paused:
		operative.assign_route(planned_route, waypoint_facing, operative.route_executing)
		route_dirty = false
	_store_selected_plan()
	_refresh_route()
	if is_paused:
		_refresh_inactive_routes()


func _refresh_route_visual_scale() -> void:
	if not is_instance_valid(route_line) or not is_instance_valid(map_camera):
		return
	var zoom := maxf(map_camera.zoom.x, 0.01)
	route_line.width = 5.0 / zoom
	discarded_route_line.width = 3.0 / zoom
	waypoint_overlay.set_visual_zoom(zoom)
	discarded_overlay.set_visual_zoom(zoom)
	for member in operator_roster:
		var state = operator_plans[member.name]
		state.inactive_line.width = 2.5 / zoom
		state.inactive_overlay.set_visual_zoom(zoom)


func _refresh_route() -> void:
	if not is_instance_valid(route_line):
		return
	route_line.clear_points()
	var points := _displayed_route()
	route_line.visible = operative.floor_id == viewed_floor
	waypoint_overlay.visible = operative.floor_id == viewed_floor
	for point in points:
		route_line.add_point(to_local(point))
	discarded_route_line.clear_points()
	if is_drawing_route:
		for point in discarded_route:
			discarded_route_line.add_point(to_local(point))
	discarded_route_line.visible = operative.floor_id == viewed_floor
	discarded_overlay.visible = operative.floor_id == viewed_floor and is_drawing_route and discarded_route.size() > 1
	var empty_nodes: Array[Dictionary] = []
	discarded_overlay.set_display(discarded_route, discarded_markers, {}, {}, {}, empty_nodes)
	_refresh_waypoint_overlay()

func get_shared_segment(code: int) -> Dictionary:
	return shared_route_graph.get_segment(code)


func _compiled_member_route(member: TacticalOperative) -> Array[Vector2]:
	var state = operator_plans[member.name]
	return shared_route_graph.compile_route(member.name, state.points, state.commands, state.floor_id)


func _refresh_pause_presentation() -> void:
	pause_button.text = "RESUME" if is_paused else "PAUSE"
	var tint := Color(0.98, 0.84, 0.48) if is_paused else Color(0.55, 0.92, 0.73)
	pause_button.add_theme_color_override("font_color", tint)
	pause_button.add_theme_color_override("font_hover_color", tint)


func _on_pause_pressed() -> void:
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	_store_selected_plan()
	is_paused = not is_paused
	if not is_paused:
		plan_history.clear()
	_refresh_history_controls()
	for member in operator_roster:
		var state = operator_plans[member.name]
		if not is_paused and state.dirty and not state.points.is_empty():
			member.assign_route(_compiled_member_route(member), state.commands, false, state.cancel_active_on_resume)
			state.dirty = false
			state.cancel_active_on_resume = false
		member.set_execution_paused(is_paused)
	if not is_paused:
		_prune_live_group_segments()
	var selected_state = operator_plans[operative.name]
	route_dirty = selected_state.dirty
	_refresh_pause_presentation()
	_update_status("PAUSED • PLAN ROUTES" if is_paused else "LIVE • DRAG TO MOVE")


func _on_route_progress(remaining: Array[Vector2], blocked: bool, member: TacticalOperative) -> void:
	if not operator_plans.has(member.name):
		return
	var state = operator_plans[member.name]
	# The executor emits an empty route only after completing the final action.
	var transferred := false
	if remaining.is_empty() and not blocked:
		transferred = _try_floor_transfer(member)
	state.floor_id = member.floor_id
	state.capture(remaining, member.remaining_facing_commands(), blocked or remaining.is_empty())
	if member == operative:
		planned_route = state.points.duplicate()
		waypoint_facing = state.commands.duplicate(true)
		route_dirty = state.dirty
		_refresh_route()
	else:
		_refresh_inactive_plan(member)
	if blocked:
		is_paused = true
		for squad_member in operator_roster:
			squad_member.set_execution_paused(true)
		_refresh_pause_presentation()
		_refresh_history_controls()
		_update_status(str(member.name) + " BLOCKED • EDIT ROUTE")
	elif remaining.is_empty() and member == operative and not transferred:
		_update_status("ROUTE COMPLETE")


func _refresh_history_controls() -> void:
	if is_instance_valid(undo_button):
		undo_button.disabled = not is_paused or plan_history.is_empty()
	if is_instance_valid(reset_plans_button):
		reset_plans_button.text = "RESET MULTI" if group_edit_mode else "RESET PLANS"
		reset_plans_button.disabled = not is_paused or (group_edit_mode and squad_groups.members.is_empty())


func _record_plan_history() -> void:
	# Stored plans are the last committed versions, not the edited UI arrays.
	var snapshot: Dictionary = {}
	for member in operator_roster:
		var state = operator_plans[member.name]
		snapshot[member.name] = {"points": state.points.duplicate(), "commands": state.commands.duplicate(true), "dirty": state.dirty, "cancel_active": state.cancel_active_on_resume}
	snapshot[&"__shared_segments"] = shared_route_graph.snapshot()
	plan_history.append(snapshot)
	if plan_history.size() > HISTORY_LIMIT:
		plan_history.pop_front()
	_refresh_history_controls()


func _undo_plan() -> void:
	if not is_paused or plan_history.is_empty():
		return
	_cancel_facing_selection()
	_cancel_route_gesture()
	var snapshot: Dictionary = plan_history.pop_back()
	shared_route_graph.restore(snapshot.get(&"__shared_segments", {}))
	for member in operator_roster:
		var state = operator_plans[member.name]
		var old: Dictionary = snapshot[member.name]
		if state.points == old["points"] and state.commands == old["commands"] and state.cancel_active_on_resume == old.get("cancel_active", false):
			continue
		var restored: Array[Vector2] = old["points"].duplicate()
		# A cleared plan must stop the old executor on the next Play.
		if restored.is_empty():
			restored.append(member.global_position)
		state.capture(restored, old["commands"], true)
		state.cancel_active_on_resume = old.get("cancel_active", false)
		member.set_planned_route(restored)
	_reload_selected_plan()
	_reconcile_pending_group_links()
	_reload_selected_plan()
	_refresh_history_controls()
	_update_status("PLAN EDIT UNDONE")


func _reset_plans() -> void:
	if not is_paused or (group_edit_mode and squad_groups.members.is_empty()):
		return
	_cancel_facing_selection()
	_cancel_route_gesture()
	_record_plan_history()
	for member in operator_roster:
		if group_edit_mode and not squad_groups.members.has(member.name):
			continue
		var state = operator_plans[member.name]
		var stopped: Array[Vector2] = [member.global_position]
		state.capture(stopped, {}, true)
		state.cancel_active_on_resume = true
		member.set_planned_route(stopped)
	_reload_selected_plan()
	_reconcile_pending_group_links()
	_reload_selected_plan()
	_refresh_history_controls()
	_update_status("SELECTED PLANS CLEARED • UNDO AVAILABLE" if group_edit_mode else "ALL PENDING PLANS CLEARED • UNDO AVAILABLE")


func _reload_selected_plan() -> void:
	var state = operator_plans[operative.name]
	planned_route = state.points.duplicate()
	waypoint_facing = state.commands.duplicate(true)
	route_dirty = state.dirty
	_refresh_route()
	_refresh_inactive_routes()


func _make_waypoint_action(mode: String, value: Vector2, duration: float) -> Dictionary:
	return ActionSchema.make_action(mode, value, default_look_duration if duration < 0.0 else duration)


func _can_append_action(existing: Dictionary) -> bool:
	return ActionSchema.can_append(existing)


func _choose_gate() -> void:
	var choice := gate_choice.selected
	if choice < 0:
		return
	var mode := "wait_sync" if choice >= 8 else "wait_code"
	var code := choice % 8
	if _apply_at_anchor(context_anchor_world, context_actor_anchor, mode, Vector2(code, 0), 0.0, pending_append_action):
		_cancel_facing_selection()
		_update_status("WAYPOINT WAIT " + ActionSchema.CODES.substr(code, 1))


func gate_state(code: int) -> Dictionary:
	var assigned := 0
	var waiting := 0
	var all_auto := true
	for member in operator_roster:
		if member.has_pending_gate(code):
			assigned += 1
			if member.waiting_code == code:
				waiting += 1
				all_auto = all_auto and member.waiting_auto
			else:
				all_auto = false
	return {"assigned": assigned, "waiting": waiting, "auto_ready": assigned >= 2 and waiting == assigned and all_auto}


func release_go_code(code: int) -> bool:
	if is_paused or code < 0 or code >= 8:
		return false
	# Snapshot the current waiting set before advancing any action queues.
	var ready: Array[TacticalOperative] = []
	for member in operator_roster:
		if member.waiting_code == code:
			ready.append(member)
	for member in ready:
		member.release_gate(code)
	if not ready.is_empty():
		_update_status("GO " + ActionSchema.CODES.substr(code, 1))
	return not ready.is_empty()


func _gate_hud_state(code: int) -> Dictionary:
	var assigned := 0
	var waiting := 0
	for member in operator_roster:
		var state = operator_plans[member.name]
		if is_paused and state.dirty:
			# Display the pending edit instead of an executor that will be replaced.
			var preserved := member.can_preserve_active_action(state.points, state.commands, state.cancel_active_on_resume)
			var planned_gate := false
			for action in state.commands.values():
				if ActionSchema.contains_gate(action, code):
					planned_gate = true
					break
			if planned_gate or (preserved and member.has_active_queue_gate(code)):
				assigned += 1
				if preserved and member.waiting_code == code:
					waiting += 1
		elif member.has_pending_gate(code):
			assigned += 1
			if member.waiting_code == code:
				waiting += 1
	return {"assigned": assigned, "waiting": waiting}


func _refresh_gate_hud() -> void:
	var visible_count := 0
	for code in range(gate_buttons.size()):
		var state := _gate_hud_state(code)
		var button := gate_buttons[code]
		var label := "%s %d/%d" % [ActionSchema.CODES.substr(code, 1), state["waiting"], state["assigned"]]
		if button.text != label:
			button.text = label
		button.visible = int(state["assigned"]) > 0
		button.disabled = is_paused or int(state["waiting"]) == 0
		if button.visible:
			visible_count += 1
	gate_panel.visible = visible_count > 0
	var half_width := float(visible_count * 68 + 20) * 0.5
	gate_panel.offset_left = -half_width
	gate_panel.offset_right = half_width


func _prune_live_group_segments() -> void:
	# Called only outside planning; do not mutate executor IDs during undoable edits.
	for key in shared_route_graph.segments.keys():
		var code := int(key)
		var record: Dictionary = shared_route_graph.segments[key]
		var members: Array[TacticalOperative] = []
		var moving := false
		for member in operator_roster:
			if not record["members"].has(member.name) or member.floor_id != record["floor_id"] or not member.group_route_ids.has(code):
				continue
			members.append(member)
			moving = moving or member.route_executing or member.has_pending_gate(code)
		if members.size() >= 2 and moving:
			continue
		# Preserve a live orphan wait until the automatic gate pass releases
		# its personal queue. A completed pair no longer needs a spacing ID.
		var pending := false
		for member in members:
			pending = pending or member.has_pending_gate(code)
		if pending:
			continue
		for member in operator_roster:
			member.group_route_ids.erase(code)
		shared_route_graph.segments.erase(code)
		pending_group_links.erase(code)


func _update_auto_gates() -> void:
	if is_paused:
		return
	for code in range(8):
		if gate_state(code)["auto_ready"]:
			release_go_code(code)
	# Private IDs never share A-H codes or require manual release.
	var waiting_groups: Dictionary = {}
	for member in operator_roster:
		if member.waiting_code >= 8:
			waiting_groups[member.waiting_code] = true
	for key in waiting_groups:
		var code := int(key)
		var state := gate_state(code)
		# An edited/deleted partner plan cancels an orphaned rendezvous.
		if state["waiting"] == state["assigned"]:
			var ready: Array[TacticalOperative] = []
			for member in operator_roster:
				if member.waiting_code == code:
					ready.append(member)
			if ready.size() < 2:
				for member in operator_roster:
					member.group_route_ids.erase(code)
				shared_route_graph.segments.erase(code)
				pending_group_links.erase(code)
			for member in ready:
				member.release_gate(code)
			_update_status("GROUP JOIN • RESUMING TOGETHER" if ready.size() >= 2 else "GROUP JOIN CANCELLED • PARTNER ROUTE CHANGED")
	_prune_live_group_segments()


func set_waypoint_facing(index: int, mode: String, value: Vector2, duration: float = -1.0) -> bool:
	if index < 0 or index >= planned_route.size():
		return false
	var action := _make_waypoint_action(mode, value, duration)
	if action.is_empty():
		return false
	var existing: Dictionary = waypoint_facing.get(index, {})
	waypoint_facing[index] = ActionStack.replace_personal(existing, action)
	_commit_current_route()
	_refresh_waypoint_overlay()
	return true


func append_waypoint_action(index: int, mode: String, value: Vector2, duration: float = -1.0) -> bool:
	if index < 0 or index >= planned_route.size():
		return false
	var existing: Dictionary = waypoint_facing.get(index, {})
	if not _can_append_action(existing):
		return false
	var action := _make_waypoint_action(mode, value, duration)
	if action.is_empty():
		return false
	waypoint_facing[index] = ActionStack.append_action(existing, action)
	_commit_current_route()
	_refresh_waypoint_overlay()
	return true


func has_open_waypoint_menu() -> bool:
	return is_instance_valid(context_menu) and context_menu.visible


func _open_waypoint_menu(point: Vector2, actor_anchor: bool, screen_position: Vector2) -> void:
	var anchor := _resolve_anchor(point, actor_anchor)
	if anchor.is_empty():
		return
	context_anchor_world = point
	context_actor_anchor = actor_anchor
	pending_append_action = false
	queue_action_button.set_pressed_no_signal(false)
	_update_context_details(anchor)
	var limit := get_viewport_rect().size - RADIAL_SIZE - Vector2(8, 8)
	context_menu.position = Vector2(clampf(screen_position.x - RADIAL_SIZE.x * 0.5, 8, maxf(8, limit.x)), clampf(screen_position.y - RADIAL_SIZE.y * 0.5, 68, maxf(68, limit.y)))
	context_menu.show()
	_refresh_waypoint_overlay()
	_update_status(str(operative.name) + " • WAYPOINT ACTIONS")


func _update_context_details(anchor: Dictionary) -> void:
	var index: int = anchor["index"]
	context_title.text = str(operative.name)
	context_title.tooltip_text = "OPERATOR" if anchor["actor"] else ("NEW POINT" if anchor["insert"] else "POINT %02d" % index)
	var existing: Dictionary = waypoint_facing.get(index, {}) if not anchor["insert"] else {}
	remove_action_button.disabled = not ActionStack.can_remove_personal(existing)
	queue_action_button.disabled = not _can_append_action(existing)
	var queued: Array = existing.get("queued", [])
	var chosen_duration := default_look_duration
	context_detail.text = ActionSchema.describe(existing, false, default_look_duration)
	if existing.get("mode", "") == "look_direction":
		chosen_duration = float(existing.get("duration", default_look_duration))
	if not queued.is_empty():
		context_detail.text = "%d ACTIONS" % (queued.size() + 1)
	var nearest := 0
	for i in range(duration_values.size()):
		if absf(duration_values[i] - chosen_duration) < absf(duration_values[nearest] - chosen_duration):
			nearest = i
	duration_choice.select(nearest)


func _on_queue_toggled() -> void:
	pending_append_action = queue_action_button.button_pressed
	if pending_append_action:
		context_detail.text = "ADD NEXT ACTION"
		duration_choice.select(0)
		pending_look_duration = 0.0
	else:
		var anchor := _resolve_anchor(context_anchor_world, context_actor_anchor)
		if not anchor.is_empty():
			_update_context_details(anchor)


func _on_duration_selected(index: int) -> void:
	if index < 0 or index >= duration_values.size():
		return
	pending_look_duration = duration_values[index]
	if not has_open_waypoint_menu():
		return
	var anchor := _resolve_anchor(context_anchor_world, context_actor_anchor)
	if anchor.is_empty() or anchor["insert"]:
		return
	var waypoint_index: int = anchor["index"]
	var existing: Dictionary = waypoint_facing.get(waypoint_index, {})
	if not pending_append_action and existing.get("mode", "") == "look_direction" and existing.get("queued", []).is_empty():
		set_waypoint_facing(waypoint_index, "look_direction", existing["value"], pending_look_duration)
		_update_context_details(anchor)


func remove_waypoint_command(index: int) -> bool:
	if index < 0 or index >= planned_route.size() or not waypoint_facing.has(index):
		return false
	var existing: Dictionary = waypoint_facing[index]
	if not ActionStack.can_remove_personal(existing):
		return false
	var remaining := ActionStack.remove_personal(existing)
	if remaining.is_empty():
		waypoint_facing.erase(index)
	else:
		waypoint_facing[index] = remaining
	_commit_current_route()
	_refresh_waypoint_overlay()
	return true


func _remove_context_command() -> void:
	var anchor := _resolve_anchor(context_anchor_world, context_actor_anchor)
	if not anchor.is_empty() and not anchor["insert"] and remove_waypoint_command(int(anchor["index"])):
		_cancel_facing_selection()
		_update_status("ACTION REMOVED • ROUTE KEPT")


func _choose_context_command(mode: String) -> void:
	context_menu.hide()
	if mode == "follow_movement":
		_apply_at_anchor(context_anchor_world, context_actor_anchor, mode, Vector2.ZERO, 0.0, pending_append_action)
		_cancel_facing_selection()
	else:
		command_mode = mode
		var chosen := duration_choice.selected
		pending_look_duration = duration_values[chosen] if chosen >= 0 and chosen < duration_values.size() else default_look_duration
		_update_status(str(operative.name) + " • TAP TARGET POINT OR DIRECTION")
	_refresh_waypoint_overlay()


func _cancel_facing_selection() -> void:
	command_mode = ""
	command_anchor = -1
	pending_append_action = false
	if is_instance_valid(context_menu):
		context_menu.hide()
	_refresh_waypoint_overlay()


func _apply_at_anchor(point: Vector2, actor_anchor: bool, mode: String, value: Vector2, duration: float = -1.0, append_action: bool = false) -> bool:
	var anchor := _resolve_anchor(point, actor_anchor)
	if anchor.is_empty():
		_update_status("WAYPOINT ALREADY PASSED")
		return false
	var index: int = anchor["index"]
	if append_action:
		return not anchor["insert"] and append_waypoint_action(index, mode, value, duration)
	# Validate before inserting geometry or shifting action indices.
	if _make_waypoint_action(mode, value, duration).is_empty():
		return false
	if planned_route.is_empty():
		planned_route.append(operative.global_position)
	if anchor["insert"]:
		planned_route.insert(index, anchor["point"])
		var shifted := {}
		for key in waypoint_facing:
			shifted[int(key) + 1 if int(key) >= index else int(key)] = waypoint_facing[key]
		waypoint_facing = shifted
	return set_waypoint_facing(index, mode, value, duration)


func _handle_facing_tap(world_position: Vector2) -> void:
	var anchor := _resolve_anchor(context_anchor_world, context_actor_anchor)
	if anchor.is_empty():
		_cancel_facing_selection()
		_update_status("WAYPOINT ALREADY PASSED")
		return
	var origin: Vector2 = anchor["point"]
	var value := world_position if command_mode == "look_at_point" else world_position - origin
	if _apply_at_anchor(context_anchor_world, context_actor_anchor, command_mode, value, pending_look_duration, pending_append_action):
		_cancel_facing_selection()
		_update_status(str(operative.name) + " • WAYPOINT COMMAND ADDED")
	else:
		_update_status("CHOOSE A DIFFERENT TARGET")


func _markers_for_plan(route: Array[Vector2], actions: Dictionary, owner: String = "") -> Array[Dictionary]:
	var markers: Array[Dictionary] = []
	var keys := actions.keys()
	keys.sort()
	for key in keys:
		var index := int(key)
		if index < 0 or index >= route.size():
			continue
		var origin: Vector2 = route[index]
		var cmd: Dictionary = actions[key]
		var value: Vector2 = cmd["value"]
		var mode := str(cmd["mode"])
		var target := ActionSchema.marker_target(mode, origin, value)
		markers.append({"index": index, "display_index": index, "sequence": markers.size() + 1, "origin": origin, "target": target, "mode": mode, "duration": float(cmd.get("duration", default_look_duration)), "code": int(value.x) if ActionSchema.is_gate(mode) else -1, "action_count": 1 + cmd.get("queued", []).size(), "owner": owner})
	return markers


func get_waypoint_markers() -> Array[Dictionary]:
	if is_drawing_route and not edit_preview.is_empty():
		return _markers_for_plan(edit_preview["points"], edit_preview["commands"], str(operative.name))
	return _markers_for_plan(planned_route, waypoint_facing, str(operative.name))


func _nodes_for_plan(route: Array[Vector2], markers: Array[Dictionary]) -> Array[Dictionary]:
	var modes: Dictionary = {}
	for marker in markers:
		modes[int(marker["display_index"])] = marker["mode"]
	var nodes: Array[Dictionary] = []
	for i in range(1, route.size()):
		nodes.append({"index": i, "origin": route[i], "mode": str(modes.get(i, "")), "endpoint": i == route.size() - 1})
	return nodes


func get_node_hud() -> Array[Dictionary]:
	var points := _displayed_route()
	return _nodes_for_plan(points, get_waypoint_markers())


func _refresh_waypoint_overlay() -> void:
	if not is_instance_valid(waypoint_overlay):
		return
	var points := _displayed_route()
	var preview: Dictionary = {}
	if gesture_look:
		var target := _screen_to_world(gesture_last_screen)
		preview = {"origin": gesture_anchor_world, "target": target, "mode": gesture_aim_mode, "duration": default_look_duration if gesture_aim_mode == "look_direction" else 0.0, "distance_m": gesture_anchor_world.distance_to(target) / TacticalOperative.WORLD_PIXELS_PER_METER}
	var selected_anchor: Dictionary = {}
	if has_open_waypoint_menu() or not command_mode.is_empty():
		selected_anchor = _resolve_anchor(context_anchor_world, context_actor_anchor)
	var hold_feedback: Dictionary = {}
	if gesture_candidate and not is_drawing_route:
		hold_feedback = {"point": gesture_anchor_world, "progress": clampf(gesture_hold_time / HOLD_SECONDS, 0.0, 1.0), "ready": gesture_look}
	waypoint_overlay.set_display(points, get_waypoint_markers(), preview, selected_anchor, hold_feedback, get_node_hud())


func _update_status(message: String) -> void:
	if status_label != null:
		status_label.text = message


func _open_asset_browser() -> void:
	if has_node("AssetBrowser"):
		return
	var browser_script = load("res://scripts/assets/asset_browser.gd")
	var browser: CanvasLayer = browser_script.new()
	browser.name = "AssetBrowser"
	add_child(browser)
