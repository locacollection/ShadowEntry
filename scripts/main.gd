extends Node2D

const MAP_BOUNDS := Rect2(-900.0, -560.0, 1800.0, 1120.0)
const OPERATOR_START := Vector2(-300.0, 20.0)
const WAYPOINT_PICK_RADIUS := 28.0
const OPERATOR_PICK_RADIUS := 58.0
const MIN_ZOOM := 0.55
const MAX_ZOOM := 2.0

@onready var camera: Camera2D = $Camera2D

var operator_position: Vector2 = OPERATOR_START
var operator_selected: bool = false
var confirmed_route: PackedVector2Array = PackedVector2Array()
var draft_route: PackedVector2Array = PackedVector2Array()
var is_drawing_route: bool = false
var editing_waypoint_index: int = -1
var is_editing_waypoint: bool = false
var is_panning_with_mouse: bool = false

var active_touches: Dictionary = {}
var previous_touch_center: Vector2 = Vector2.ZERO
var previous_pinch_distance: float = 0.0

var selected_floor: int = 0
var is_paused: bool = false
var slice_the_pie_enabled: bool = false
var fixed_facing_enabled: bool = false

var status_label: Label
var floor_selector: OptionButton
var pause_button: Button
var slice_button: Button
var facing_button: Button


func _ready() -> void:
	camera.make_current()
	camera.position = Vector2.ZERO
	_build_hud()
	queue_redraw()


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	hud.name = "HUD"
	add_child(hud)

	var panel := PanelContainer.new()
	panel.position = Vector2(18.0, 18.0)
	panel.custom_minimum_size = Vector2(270.0, 0.0)
	hud.add_child(panel)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 8)
	panel.add_child(layout)

	var heading := Label.new()
	heading.text = "SHADOW ENTRY"
	heading.add_theme_font_size_override("font_size", 20)
	layout.add_child(heading)

	status_label = Label.new()
	status_label.text = "Tap the operative to select."
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	layout.add_child(status_label)

	var floor_row := HBoxContainer.new()
	layout.add_child(floor_row)

	var floor_label := Label.new()
	floor_label.text = "Floor"
	floor_row.add_child(floor_label)

	floor_selector = OptionButton.new()
	floor_selector.add_item("Ground")
	floor_selector.add_item("First")
	floor_selector.add_item("Second")
	floor_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	floor_selector.item_selected.connect(_on_floor_selected)
	floor_row.add_child(floor_selector)

	pause_button = Button.new()
	pause_button.text = "Pause"
	pause_button.pressed.connect(_on_pause_pressed)
	layout.add_child(pause_button)

	slice_button = Button.new()
	slice_button.text = "Slice the Pie: OFF"
	slice_button.toggle_mode = true
	slice_button.toggled.connect(_on_slice_toggled)
	layout.add_child(slice_button)

	facing_button = Button.new()
	facing_button.text = "Fixed Facing Direction: OFF"
	facing_button.toggle_mode = true
	facing_button.toggled.connect(_on_facing_toggled)
	layout.add_child(facing_button)

	var help := Label.new()
	help.text = "Select operative, then drag on the map to draw a route. Drag a waypoint to edit it. Two fingers pan and zoom."
	help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	help.add_theme_font_size_override("font_size", 12)
	layout.add_child(help)


func _draw() -> void:
	draw_rect(MAP_BOUNDS, Color("#18232b"), true)
	_draw_grid()
	_draw_building()
	_draw_floor_details()
	_draw_route()
	_draw_operator()
	draw_string(ThemeDB.fallback_font, Vector2(-840.0, -490.0), "TACTICAL TRAINING AREA", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color("#d8e1e8"))
	draw_string(ThemeDB.fallback_font, Vector2(600.0, 500.0), "FLOOR: " + _floor_name(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#aebbc5"))


func _draw_grid() -> void:
	for x in range(-900, 901, 50):
		draw_line(Vector2(float(x), -560.0), Vector2(float(x), 560.0), Color("#26343d"), 1.0)
	for y in range(-550, 551, 50):
		draw_line(Vector2(-900.0, float(y)), Vector2(900.0, float(y)), Color("#26343d"), 1.0)


func _draw_building() -> void:
	var wall_color := Color("#aeb8bd")
	var interior_color := Color("#26343b")
	draw_rect(Rect2(-610.0, -350.0, 420.0, 700.0), interior_color, true)
	draw_rect(Rect2(-610.0, -350.0, 420.0, 700.0), wall_color, false, 9.0)
	draw_rect(Rect2(100.0, -350.0, 420.0, 700.0), interior_color, true)
	draw_rect(Rect2(100.0, -350.0, 420.0, 700.0), wall_color, false, 9.0)

	# Interior partitions leave clear door openings.
	draw_line(Vector2(-610.0, -90.0), Vector2(-360.0, -90.0), wall_color, 7.0)
	draw_line(Vector2(-270.0, -90.0), Vector2(-190.0, -90.0), wall_color, 7.0)
	draw_line(Vector2(-610.0, 150.0), Vector2(-420.0, 150.0), wall_color, 7.0)
	draw_line(Vector2(-330.0, 150.0), Vector2(-190.0, 150.0), wall_color, 7.0)

	draw_line(Vector2(100.0, -110.0), Vector2(330.0, -110.0), wall_color, 7.0)
	draw_line(Vector2(420.0, -110.0), Vector2(520.0, -110.0), wall_color, 7.0)
	draw_line(Vector2(310.0, -350.0), Vector2(310.0, -190.0), wall_color, 7.0)
	draw_line(Vector2(310.0, -30.0), Vector2(310.0, 350.0), wall_color, 7.0)

	draw_rect(Rect2(-40.0, -65.0, 110.0, 130.0), Color("#34434a"), true)
	draw_rect(Rect2(-40.0, -65.0, 110.0, 130.0), Color("#84939a"), false, 5.0)


func _draw_floor_details() -> void:
	var floor_tint := Color("#ffffff")
	if selected_floor == 1:
		floor_tint = Color("#c4d8e8")
	elif selected_floor == 2:
		floor_tint = Color("#e3d2b4")

	draw_rect(Rect2(-590.0, -330.0, 380.0, 660.0), Color(floor_tint, 0.035), true)
	draw_rect(Rect2(120.0, -330.0, 380.0, 660.0), Color(floor_tint, 0.035), true)

	if selected_floor > 0:
		draw_string(ThemeDB.fallback_font, Vector2(-570.0, -290.0), "UPPER FLOOR PLAN", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 15, Color("#d6c9a8"))


func _draw_route() -> void:
	if confirmed_route.size() >= 2:
		draw_polyline(confirmed_route, Color("#63d6a5"), 5.0, true)
		for point in confirmed_route:
			draw_circle(point, 7.0, Color("#63d6a5"))
			draw_circle(point, 3.0, Color("#10251d"))

	if is_drawing_route and draft_route.size() >= 2:
		draw_polyline(draft_route, Color("#f0c66a"), 4.0, true)
		for point in draft_route:
			draw_circle(point, 6.0, Color("#f0c66a"))

	if operator_selected:
		for index in range(confirmed_route.size()):
			draw_circle(confirmed_route[index], 13.0, Color("#f0c66a"))
			draw_circle(confirmed_route[index], 6.0, Color("#26313a"))
			draw_string(ThemeDB.fallback_font, confirmed_route[index] + Vector2(12.0, -12.0), str(index + 1), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color.WHITE)


func _draw_operator() -> void:
	draw_circle(operator_position, 28.0, Color("#0d1419"))
	draw_circle(operator_position, 22.0, Color("#4c8fba"))
	draw_circle(operator_position, 10.0, Color("#d8e7ef"))
	draw_line(operator_position, operator_position + Vector2(0.0, -39.0), Color("#e9f2f6"), 5.0)
	if operator_selected:
		draw_arc(operator_position, 42.0, 0.0, TAU, 48, Color("#63d6a5"), 3.0)
	draw_string(ThemeDB.fallback_font, operator_position + Vector2(-34.0, 55.0), "ALPHA 01", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, Color("#e4edf2"))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if mouse_event.button_index == MOUSE_BUTTON_LEFT:
			if mouse_event.pressed:
				_handle_pointer_press(get_global_mouse_position())
			else:
				_finish_pointer_action()
		elif mouse_event.button_index == MOUSE_BUTTON_MIDDLE or mouse_event.button_index == MOUSE_BUTTON_RIGHT:
			is_panning_with_mouse = mouse_event.pressed
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(camera.zoom.x * 0.9)
		elif mouse_event.pressed and mouse_event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(camera.zoom.x * 1.1)

	elif event is InputEventMouseMotion:
		var motion_event := event as InputEventMouseMotion
		if is_panning_with_mouse:
			camera.position -= motion_event.relative / camera.zoom.x
		elif is_drawing_route:
			_update_pointer(get_global_mouse_position())

	elif event is InputEventScreenTouch:
		var touch_event := event as InputEventScreenTouch
		if touch_event.pressed:
			active_touches[touch_event.index] = touch_event.position
			if active_touches.size() == 1:
				_handle_pointer_press(_screen_to_world(touch_event.position))
			elif active_touches.size() == 2:
				is_drawing_route = false
				is_editing_waypoint = false
				previous_touch_center = _touch_center()
				previous_pinch_distance = _touch_distance()
		else:
			if active_touches.size() == 1:
				_finish_pointer_action()
			active_touches.erase(touch_event.index)
			if active_touches.size() < 2:
				previous_pinch_distance = 0.0

	elif event is InputEventScreenDrag:
		var drag_event := event as InputEventScreenDrag
		if active_touches.has(drag_event.index):
			active_touches[drag_event.index] = drag_event.position
			if active_touches.size() >= 2:
				_update_two_finger_camera()
			elif is_drawing_route or is_editing_waypoint:
				_update_pointer(_screen_to_world(drag_event.position))


func _handle_pointer_press(world_position: Vector2) -> void:
	if is_paused:
		return

	if not operator_selected and world_position.distance_to(operator_position) <= OPERATOR_PICK_RADIUS:
		operator_selected = true
		status_label.text = "Alpha 01 selected. Drag on the map to draw a route."
		queue_redraw()
		return

	if not operator_selected:
		status_label.text = "Tap Alpha 01 first to select the operative."
		return

	for index in range(confirmed_route.size()):
		if world_position.distance_to(confirmed_route[index]) <= WAYPOINT_PICK_RADIUS:
			editing_waypoint_index = index
			is_editing_waypoint = true
			return

	draft_route = PackedVector2Array()
	draft_route.append(operator_position)
	if world_position.distance_to(operator_position) > 10.0:
		draft_route.append(world_position)
	is_drawing_route = true
	queue_redraw()


func _update_pointer(world_position: Vector2) -> void:
	if is_editing_waypoint and editing_waypoint_index >= 0 and editing_waypoint_index < confirmed_route.size():
		confirmed_route[editing_waypoint_index] = world_position
	elif is_drawing_route:
		if draft_route.is_empty() or draft_route[draft_route.size() - 1].distance_to(world_position) >= 14.0:
			draft_route.append(world_position)
	queue_redraw()


func _finish_pointer_action() -> void:
	if is_drawing_route:
		if draft_route.size() >= 2:
			confirmed_route = draft_route.duplicate()
			status_label.text = "Route confirmed. Drag a numbered waypoint to edit it."
		else:
			status_label.text = "Route cancelled. Drag farther to create a route."
		draft_route = PackedVector2Array()
	is_drawing_route = false
	is_editing_waypoint = false
	editing_waypoint_index = -1
	queue_redraw()


func _screen_to_world(screen_position: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_position


func _touch_center() -> Vector2:
	var total := Vector2.ZERO
	for touch_value in active_touches.values():
		var touch_position: Vector2 = touch_value
		total += touch_position
	return total / float(maxi(active_touches.size(), 1))


func _touch_distance() -> float:
	if active_touches.size() < 2:
		return 0.0
	var points: Array[Vector2] = []
	for touch_value in active_touches.values():
		var touch_position: Vector2 = touch_value
		points.append(touch_position)
	return points[0].distance_to(points[1])


func _update_two_finger_camera() -> void:
	var center := _touch_center()
	var distance := _touch_distance()
	if previous_pinch_distance > 0.0 and distance > 0.0:
		var pan_delta := center - previous_touch_center
		camera.position -= pan_delta / camera.zoom.x
		_set_zoom(camera.zoom.x * previous_pinch_distance / distance)
	previous_touch_center = center
	previous_pinch_distance = distance


func _set_zoom(new_zoom: float) -> void:
	var zoom_value: float = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	camera.zoom = Vector2(zoom_value, zoom_value)


func _floor_name() -> String:
	match selected_floor:
		1:
			return "FIRST"
		2:
			return "SECOND"
		_:
			return "GROUND"


func _on_floor_selected(index: int) -> void:
	selected_floor = index
	status_label.text = "Showing " + _floor_name().to_lower() + " floor."
	queue_redraw()


func _on_pause_pressed() -> void:
	is_paused = not is_paused
	pause_button.text = "Resume" if is_paused else "Pause"
	status_label.text = "Tactical planning paused." if is_paused else "Real-time mode resumed."


func _on_slice_toggled(enabled: bool) -> void:
	slice_the_pie_enabled = enabled
	slice_button.text = "Slice the Pie: ON" if enabled else "Slice the Pie: OFF"
	status_label.text = "Slice the Pie command enabled." if enabled else "Slice the Pie command disabled."


func _on_facing_toggled(enabled: bool) -> void:
	fixed_facing_enabled = enabled
	facing_button.text = "Fixed Facing Direction: ON" if enabled else "Fixed Facing Direction: OFF"
	status_label.text = "Fixed facing direction enabled." if enabled else "Fixed facing direction disabled."
