extends Node2D

const OPERATIVE_SCENE: PackedScene = preload("res://scenes/actors/operative.tscn")
const ROUTE_ANCHOR_RADIUS := 38.0
const DRAG_START_THRESHOLD := 12.0
const WAYPOINT_SPACING := 18.0

@onready var operatives: Node2D = $Operatives

var operative: TacticalOperative
var planned_route: Array[Vector2] = []
var route_line: Line2D
var is_drawing_route := false
var is_paused := true
var slice_pie_mode := false
var fixed_facing_mode := false
var status_label: Label
var pause_button: Button
var slice_button: Button
var facing_button: Button

var gesture_candidate := false
var gesture_start_screen := Vector2.ZERO
var gesture_anchor_index := -2


func _ready() -> void:
	_spawn_initial_operative()
	_create_route_line()
	_build_hud()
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
	add_child(route_line)


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TacticalHUD"
	add_child(layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_PASS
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
	title.text = "SHADOW ENTRY | OTA TEST 01"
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

	slice_button = _make_button("SLICE THE PIE: OFF", _on_slice_pressed)
	row.add_child(slice_button)

	facing_button = _make_button("FIXED FACING: OFF", _on_facing_pressed)
	row.add_child(facing_button)


func _make_button(caption: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(0.0, 58.0)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(callback)
	return button


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			_begin_route_gesture(touch.position)
		else:
			_finish_route_gesture(touch.position)
	elif event is InputEventScreenDrag:
		_update_route_gesture((event as InputEventScreenDrag).position)
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.button_index == MOUSE_BUTTON_LEFT:
			if mouse.pressed:
				_begin_route_gesture(mouse.position)
			else:
				_finish_route_gesture(mouse.position)
	elif event is InputEventMouseMotion and gesture_candidate:
		_update_route_gesture((event as InputEventMouseMotion).position)


func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_position


func _begin_route_gesture(screen_position: Vector2) -> void:
	if not is_paused or operative == null:
		return

	var world_position := _screen_to_world(screen_position)
	gesture_anchor_index = _find_route_anchor(world_position)
	if gesture_anchor_index == -2:
		return

	gesture_candidate = true
	is_drawing_route = false
	gesture_start_screen = screen_position


func _find_route_anchor(world_position: Vector2) -> int:
	if operative.global_position.distance_to(world_position) <= ROUTE_ANCHOR_RADIUS:
		return -1

	for i in range(planned_route.size() - 1, 0, -1):
		if planned_route[i].distance_to(world_position) <= ROUTE_ANCHOR_RADIUS:
			return i

	return -2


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
	if gesture_anchor_index == -1:
		planned_route.clear()
		planned_route.append(operative.global_position)
	else:
		planned_route.resize(gesture_anchor_index + 1)

	route_line.clear_points()
	for point in planned_route:
		route_line.add_point(to_local(point))
	queue_redraw()


func _append_route_point(world_position: Vector2) -> void:
	if not is_drawing_route:
		return
	if planned_route.is_empty() or planned_route[planned_route.size() - 1].distance_to(world_position) >= WAYPOINT_SPACING:
		planned_route.append(world_position)
		route_line.add_point(to_local(world_position))
		queue_redraw()


func _finish_route_gesture(screen_position: Vector2) -> void:
	if not gesture_candidate:
		return

	if is_drawing_route:
		_append_route_point(_screen_to_world(screen_position))
		if planned_route.size() >= 2:
			operative.set_planned_route(planned_route)
			_update_status("ROUTE READY • PRESS EXECUTE")
		else:
			planned_route.clear()
			route_line.clear_points()

	gesture_candidate = false
	is_drawing_route = false
	gesture_anchor_index = -2


func _on_execute_pressed() -> void:
	if planned_route.size() < 2:
		_update_status("DRAG FROM OPERATIVE OR A WAYPOINT NODE")
		return

	is_paused = false
	operative.set_execution_paused(false)
	operative.assign_route(planned_route)
	pause_button.text = "PAUSE"
	_update_status("ROUTE EXECUTING • REAL-TIME")


func _on_pause_pressed() -> void:
	is_paused = not is_paused
	operative.set_execution_paused(is_paused)
	pause_button.text = "RESUME" if is_paused else "PAUSE"
	_update_status("TACTICAL PAUSE • DRAG FROM OPERATIVE OR NODE" if is_paused else "REAL-TIME EXECUTION")


func _on_slice_pressed() -> void:
	slice_pie_mode = not slice_pie_mode
	operative.set_slice_pie_enabled(slice_pie_mode)
	slice_button.text = "SLICE THE PIE: ON" if slice_pie_mode else "SLICE THE PIE: OFF"
	_update_status("SLICE THE PIE ENABLED" if slice_pie_mode else "SLICE THE PIE DISABLED")


func _on_facing_pressed() -> void:
	fixed_facing_mode = not fixed_facing_mode
	operative.set_facing_locked(fixed_facing_mode)
	facing_button.text = "FIXED FACING: ON" if fixed_facing_mode else "FIXED FACING: OFF"
	_update_status("FACING DIRECTION LOCKED" if fixed_facing_mode else "FACING FOLLOWS MOVEMENT")


func _draw() -> void:
	for i in range(1, planned_route.size()):
		var point := to_local(planned_route[i])
		draw_circle(point, 8.0, Color(0.12, 0.18, 0.17, 0.95))
		draw_arc(point, 8.0, 0.0, TAU, 24, Color(0.35, 0.95, 0.78), 2.0)


func _update_status(message: String) -> void:
	if status_label != null:
		status_label.text = message
