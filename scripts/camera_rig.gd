extends Node2D

@export_range(0.25, 1.0, 0.05) var minimum_zoom: float = 0.5
@export_range(1.0, 4.0, 0.1) var maximum_zoom: float = 2.5
@export_range(0.01, 0.5, 0.01) var mouse_wheel_step: float = 0.1

@onready var camera: Camera2D = $Camera2D

var is_mouse_panning: bool = false
var active_touches: Dictionary = {}
var previous_touch_center: Vector2 = Vector2.ZERO
var previous_pinch_distance: float = 0.0


func _ready() -> void:
	camera.make_current()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)
	elif event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_MIDDLE:
		is_mouse_panning = event.pressed
		get_viewport().set_input_as_handled()
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_zoom_at_screen_position(1.0 + mouse_wheel_step, event.position)
		get_viewport().set_input_as_handled()
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_zoom_at_screen_position(1.0 - mouse_wheel_step, event.position)
		get_viewport().set_input_as_handled()


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if is_mouse_panning:
		position -= event.relative / camera.zoom.x
		get_viewport().set_input_as_handled()


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		active_touches[event.index] = event.position
		if active_touches.size() == 2:
			previous_touch_center = _get_touch_center()
			previous_pinch_distance = _get_pinch_distance()
	else:
		var was_multi_touch: bool = active_touches.size() >= 2
		active_touches.erase(event.index)
		if active_touches.size() == 2:
			previous_touch_center = _get_touch_center()
			previous_pinch_distance = _get_pinch_distance()
		else:
			previous_pinch_distance = 0.0

		# A single-finger release belongs to the tactical controller.
		# Only consume releases that end a two-finger camera gesture.
		if was_multi_touch:
			get_viewport().set_input_as_handled()


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if not active_touches.has(event.index):
		return

	active_touches[event.index] = event.position
	if active_touches.size() < 2:
		return

	var current_center: Vector2 = _get_touch_center()
	var current_distance: float = _get_pinch_distance()

	if previous_pinch_distance > 0.0 and current_distance > 0.0:
		var center_delta: Vector2 = current_center - previous_touch_center
		position -= center_delta / camera.zoom.x

		var zoom_factor: float = previous_pinch_distance / current_distance
		_zoom_at_screen_position(zoom_factor, current_center)

	previous_touch_center = current_center
	previous_pinch_distance = current_distance
	get_viewport().set_input_as_handled()


func _get_touch_center() -> Vector2:
	var touch_ids: Array = active_touches.keys()
	if touch_ids.size() < 2:
		return Vector2.ZERO

	var first_position: Vector2 = active_touches[touch_ids[0]]
	var second_position: Vector2 = active_touches[touch_ids[1]]
	return (first_position + second_position) * 0.5


func _get_pinch_distance() -> float:
	var touch_ids: Array = active_touches.keys()
	if touch_ids.size() < 2:
		return 0.0

	var first_position: Vector2 = active_touches[touch_ids[0]]
	var second_position: Vector2 = active_touches[touch_ids[1]]
	return first_position.distance_to(second_position)


func _zoom_at_screen_position(zoom_factor: float, screen_position: Vector2) -> void:
	var world_position_before: Vector2 = _screen_to_world(screen_position)
	var target_zoom: float = camera.zoom.x * zoom_factor
	var zoom_value: float = clampf(target_zoom, minimum_zoom, maximum_zoom)
	camera.zoom = Vector2(zoom_value, zoom_value)

	var world_position_after: Vector2 = _screen_to_world(screen_position)
	global_position += world_position_before - world_position_after


func _screen_to_world(screen_position: Vector2) -> Vector2:
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	return canvas_transform.affine_inverse() * screen_position
