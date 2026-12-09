extends Node2D

const OPERATIVE_SCENE: PackedScene = preload("res://scenes/actors/operative.tscn")
const ROUTE_ANCHOR_RADIUS := 38.0
const DRAG_START_THRESHOLD := 12.0
const WAYPOINT_SPACING := 12.0
const RouteValidator = preload("res://scripts/tactical/route_validator.gd")
const NO_POINTER := -2
const MOUSE_POINTER := -1

@onready var operatives: Node2D = $Operatives

var operative: TacticalOperative
var planned_route: Array[Vector2] = []
var route_line: Line2D
var route_dirty := true
var is_drawing_route := false
var is_paused := true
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
var pointer_owner: int = NO_POINTER
var gesture_candidate := false
var gesture_start_screen := Vector2.ZERO
var gesture_anchor_index := -2


func _ready() -> void:
	_spawn_initial_operative()
	_create_route_line()
	_build_hud()
	operative.route_progress.connect(_on_route_progress)
	operative.set_execution_paused(true)
	_update_status("PLANNING • DRAG FROM OPERATIVE OR WAYPOINT NODE")


func _spawn_initial_operative() -> void:
	operative = OPERATIVE_SCENE.instantiate() as TacticalOperative
	operative.name = "Alpha01"
	operative.position = Vector2(-250.0, 120.0)
	operatives.add_child(operative)


func _create_route_line() -> void:
	route_line = Line2D.new()
	route_line.name = "PlannedRoute"
	route_line.width = 5.0
	route_line.default_color = Color(0.25, 0.88, 0.72, 0.95)
	route_line.antialiased = true
	route_line.joint_mode = Line2D.LINE_JOINT_ROUND
	route_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	route_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	add_child(route_line)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TacticalHUD"
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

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
	title.text = "SHADOW ENTRY | MOVEMENT 2.0 B2"
	title.add_theme_font_size_override("font_size", 18)
	header_row.add_child(title)

	status_label = Label.new()
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_label.text = "TACTICAL PLANNING"
	header_row.add_child(status_label)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 1.0
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 12.0
	panel.offset_right = -12.0
	panel.offset_top = -94.0
	panel.offset_bottom = -12.0
	root.add_child(panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)

	pause_button = _make_button("PLANNING PAUSED", _on_pause_pressed)
	row.add_child(pause_button)

	var execute_button := _make_button("EXECUTE ROUTE", _on_execute_pressed)
	execute_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(execute_button)

	row.add_child(_make_button("LOOK DIR", _start_facing_mode.bind("look_direction")))
	row.add_child(_make_button("FIXED", _start_facing_mode.bind("fixed_direction")))
	row.add_child(_make_button("LOOK AT POINT", _start_facing_mode.bind("look_at_point")))
	row.add_child(_make_button("FOLLOW", _start_facing_mode.bind("follow_movement")))


func _make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 58.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _input(event: InputEvent) -> void:
	# Capture the active pointer even when it ends over a HUD control.
	if pointer_owner == NO_POINTER:
		return
	if event is InputEventScreenTouch and event.index == pointer_owner and not event.pressed:
		_handle_pointer_release(event.position, event.canceled)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and event.index == pointer_owner:
		_update_route_gesture(event.position)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and pointer_owner == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_handle_pointer_release(event.position, false)
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and pointer_owner == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		_update_route_gesture(event.position)
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not command_mode.is_empty():
		if event is InputEventScreenTouch and event.pressed:
			_handle_facing_tap(_screen_to_world(event.position))
		elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_handle_facing_tap(_screen_to_world(event.position))
		return
	if event is InputEventScreenTouch:
		if event.pressed and pointer_owner == NO_POINTER:
			_begin_route_gesture(event.position)
			if gesture_candidate:
				pointer_owner = event.index
		elif not event.pressed and event.index == pointer_owner:
			_handle_pointer_release(event.position, event.canceled)
	elif event is InputEventScreenDrag:
		if event.index == pointer_owner:
			_update_route_gesture(event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and pointer_owner == NO_POINTER:
				_begin_route_gesture(event.position)
				if gesture_candidate:
					pointer_owner = MOUSE_POINTER
			elif not event.pressed and pointer_owner == MOUSE_POINTER:
				_handle_pointer_release(event.position, false)
	elif event is InputEventMouseMotion and pointer_owner == MOUSE_POINTER and event.device != InputEvent.DEVICE_ID_EMULATION:
		_update_route_gesture(event.position)


func _handle_pointer_release(pos: Vector2, canceled: bool) -> void:
	if canceled:
		_cancel_route_gesture()
	else:
		_finish_route_gesture(pos)
	pointer_owner = NO_POINTER


func _cancel_route_gesture() -> void:
	gesture_candidate = false
	is_drawing_route = false
	gesture_anchor_index = -2
	pointer_owner = NO_POINTER
	draft_route.clear()
	_refresh_route()

func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position


func _begin_route_gesture(screen_position: Vector2) -> void:
	if not is_paused or operative == null or gesture_candidate:
		return

	var world_position := _screen_to_world(screen_position)
	gesture_anchor_index = _find_route_anchor(world_position)
	if gesture_anchor_index == -2:
		return

	gesture_candidate = true
	is_drawing_route = false
	gesture_start_screen = screen_position


func _find_route_anchor(world_position: Vector2) -> int:
	var zoom_scale := get_viewport().get_canvas_transform().get_scale().x
	var radius := ROUTE_ANCHOR_RADIUS / maxf(zoom_scale, 0.01)
	var best := radius
	var index := -2
	var distance := operative.global_position.distance_to(world_position)
	if distance <= best:
		best = distance
		index = -1
	for i in range(1, planned_route.size()):
		distance = planned_route[i].distance_to(world_position)
		if distance < best:
			best = distance
			index = i
	return index

func _update_route_gesture(screen_position: Vector2) -> void:
	if not gesture_candidate:
		return

	if not is_drawing_route:
		if gesture_start_screen.distance_to(screen_position) < DRAG_START_THRESHOLD:
			return
		_start_route_from_anchor()

	_append_route_point(_screen_to_world(screen_position))


func _start_route_from_anchor() -> void:
	is_drawing_route = true
	draft_route.clear()
	if gesture_anchor_index == -1:
		draft_route.append(operative.global_position)
	else:
		draft_route = planned_route.slice(0, gesture_anchor_index + 1)
	_refresh_route()


func _append_route_point(world_position: Vector2, force_point: bool = false) -> void:
	if not is_drawing_route or draft_route.is_empty():
		return
	var start: Vector2 = draft_route.back()
	var endpoint: Vector2 = route_validator.reachable_endpoint(get_world_2d().direct_space_state, start, world_position)
	var distance := start.distance_to(endpoint)
	var blocked := endpoint.distance_to(world_position) > 0.1
	if distance >= WAYPOINT_SPACING or ((force_point or blocked) and distance >= 1.0):
		draft_route.append(endpoint)
		route_line.add_point(to_local(endpoint))
		queue_redraw()
	_update_status("WALL BLOCKED • DRAG AROUND" if blocked else "DRAWING ROUTE")


func _finish_route_gesture(screen_position: Vector2) -> void:
	if not gesture_candidate:
		return
	if is_drawing_route:
		_append_route_point(_screen_to_world(screen_position), true)
		var prefix_size := 1 if gesture_anchor_index == -1 else gesture_anchor_index + 1
		if draft_route.size() > prefix_size:
			for key in waypoint_facing.keys():
				if int(key) >= prefix_size:
					waypoint_facing.erase(key)
			planned_route = draft_route.duplicate()
			route_dirty = true
			operative.set_planned_route(planned_route)
			_update_status("ROUTE READY • PRESS EXECUTE")
		else:
			_update_status("NO VALID NEW SEGMENT • ROUTE UNCHANGED")
	_cancel_route_gesture()


func _refresh_route() -> void:
	if not is_instance_valid(route_line):
		return
	route_line.clear_points()
	var points := draft_route if is_drawing_route else planned_route
	for point in points:
		route_line.add_point(to_local(point))
	queue_redraw()

func _on_execute_pressed() -> void:
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	if planned_route.size() < 2:
		_update_status("DRAG FROM OPERATIVE OR A WAYPOINT NODE")
		return

	is_paused = false
	operative.set_execution_paused(false)
	if route_dirty or not operative.route_executing:
		operative.assign_route(planned_route, waypoint_facing)
		route_dirty = false
	pause_button.text = "PAUSE"
	_update_status("ROUTE EXECUTING • REAL-TIME")


func _on_pause_pressed() -> void:
	_cancel_facing_selection()
	if gesture_candidate:
		_cancel_route_gesture()
	is_paused = not is_paused
	if not is_paused and route_dirty and planned_route.size() >= 2:
		operative.assign_route(planned_route, waypoint_facing)
		route_dirty = false
	operative.set_execution_paused(is_paused)
	pause_button.text = "RESUME" if is_paused else "PAUSE"
	_update_status("TACTICAL PAUSE • DRAG FROM OPERATIVE OR NODE" if is_paused else "REAL-TIME EXECUTION")


func _on_route_progress(remaining: Array[Vector2], blocked: bool) -> void:
	planned_route = remaining.duplicate()
	waypoint_facing = operative.remaining_facing_commands()
	_refresh_route()
	if blocked:
		is_paused = true
		route_dirty = true
		operative.set_execution_paused(true)
		pause_button.text = "RESUME"
		_update_status("MOVEMENT BLOCKED • EDIT ROUTE")
	elif remaining.is_empty():
		route_dirty = true
		_update_status("ROUTE COMPLETE")


func set_waypoint_facing(index: int, mode: String, value: Vector2) -> bool:
	if not is_paused or index < 0 or index >= planned_route.size():
		return false
	if mode not in ["look_direction", "fixed_direction", "look_at_point", "follow_movement"]:
		return false
	if not value.is_finite():
		return false
	if mode in ["look_direction", "fixed_direction"]:
		if value.length_squared() < 0.000001:
			return false
		value = value.normalized()
	waypoint_facing[index] = {"mode": mode, "value": value}
	route_dirty = true
	queue_redraw()
	return true


func _start_facing_mode(mode: String) -> void:
	if not is_paused or planned_route.size() < 2:
		_update_status("PAUSE AND DRAW A ROUTE FIRST")
		return
	if gesture_candidate:
		_cancel_route_gesture()
	if command_mode == mode:
		_cancel_facing_selection()
		_update_status("FACING SELECTION CANCELED")
		return
	command_mode = mode
	command_anchor = -1
	_update_status("TAP OPERATIVE OR WAYPOINT")


func _cancel_facing_selection() -> void:
	command_mode = ""
	command_anchor = -1
	queue_redraw()


func _handle_facing_tap(world_position: Vector2) -> void:
	if command_anchor < 0:
		var index := _find_route_anchor(world_position)
		if index == -2:
			_update_status("TAP A ROUTE WAYPOINT")
			return
		command_anchor = 0 if index == -1 else index
		if command_mode == "follow_movement":
			set_waypoint_facing(command_anchor, command_mode, Vector2.ZERO)
			_cancel_facing_selection()
			_update_status("FOLLOW MOVEMENT COMMAND ADDED")
		else:
			_update_status("TAP TARGET POINT OR DIRECTION")
			queue_redraw()
		return
	var value := world_position if command_mode == "look_at_point" else world_position - planned_route[command_anchor]
	if set_waypoint_facing(command_anchor, command_mode, value):
		_cancel_facing_selection()
		_update_status("WAYPOINT FACING COMMAND ADDED")
	else:
		_update_status("CHOOSE A DIFFERENT TARGET")


func _draw() -> void:
	var points := draft_route if is_drawing_route else planned_route
	for i in range(1, points.size()):
		var point := to_local(points[i])
		draw_circle(point, 8.0, Color(0.12, 0.18, 0.17, 0.95))
		draw_arc(point, 8.0, 0.0, TAU, 24, Color(0.35, 0.95, 0.78), 2.0)


	# Highlight commands separately from movement points.
	for key in waypoint_facing:
		var index := int(key)
		if index < 0 or index >= points.size() or (is_drawing_route and index > maxi(0, gesture_anchor_index)):
			continue
		var cmd: Dictionary = waypoint_facing[key]
		var origin := to_local(points[index])
		var value: Vector2 = cmd["value"]
		var mode := str(cmd["mode"])
		var color := Color(0.95, 0.76, 0.3)
		draw_circle(origin, 5.0, color)
		if mode != "follow_movement":
			var target := to_local(value) if mode == "look_at_point" else origin + value * 35.0
			draw_line(origin, target, color, 2.0, true)
	if command_anchor >= 0 and command_anchor < points.size():
		draw_arc(to_local(points[command_anchor]), 15.0, 0.0, TAU, 32, Color(1.0, 0.83, 0.35), 2.0)


func _update_status(message: String) -> void:
	if status_label != null:
		status_label.text = message
