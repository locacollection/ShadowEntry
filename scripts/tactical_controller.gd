extends Node2D

@export var operator_path: NodePath = NodePath("../World/GroundFloor/Pointman")
@export_range(5.0, 30.0, 1.0) var point_spacing: float = 12.0
@export_range(12.0, 48.0, 1.0) var selection_radius: float = 28.0
@export_range(16.0, 64.0, 1.0) var drag_threshold: float = 32.0
@export var wall_collision_mask: int = 1

@onready var confirmed_route: Line2D = $ConfirmedRoute
@onready var preview_route: Line2D = $PreviewRoute

var pointman: CharacterBody2D
var is_operator_selected: bool = false
var is_drawing_route: bool = false
var active_pointer: int = -1
var route_points: PackedVector2Array = PackedVector2Array()
var preview_is_clear: bool = false
var pointer_start_screen: Vector2 = Vector2.ZERO
var route_drag_started: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pointman = get_node_or_null(operator_path) as CharacterBody2D
	confirmed_route.clear_points()
	preview_route.clear_points()


func _unhandled_input(event: InputEvent) -> void:
	# Android can emit both screen-touch and emulated mouse events for one finger.
	# Use only the native touch stream on mobile to prevent duplicate pointers.
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		if event is InputEventScreenTouch:
			_handle_screen_touch(event as InputEventScreenTouch)
		elif event is InputEventScreenDrag:
			_handle_screen_drag(event as InputEventScreenDrag)
		return

	if event is InputEventMouseButton:
		_handle_mouse_button(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event as InputEventMouseMotion)


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var world_position: Vector2 = _screen_to_world(event.position)
	if event.pressed:
		_begin_pointer(world_position, -2, event.position)
	else:
		_finish_pointer(world_position, -2)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if is_drawing_route and active_pointer == -2:
		_update_drag(_screen_to_world(event.position), event.position)


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		if active_pointer != -1:
			return
		_begin_pointer(_screen_to_world(event.position), event.index, event.position)
	elif active_pointer == event.index:
		_finish_pointer(_screen_to_world(event.position), event.index)


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	if is_drawing_route and active_pointer == event.index:
		_update_drag(_screen_to_world(event.position), event.position)


func _begin_pointer(world_position: Vector2, pointer_id: int, screen_position: Vector2) -> void:
	if pointman == null:
		return
	if not is_operator_selected:
		if world_position.distance_to(pointman.global_position) <= selection_radius:
			is_operator_selected = true
			if pointman.has_method("set_selected"):
				pointman.call("set_selected", true)
			get_viewport().set_input_as_handled()
		return

	is_drawing_route = true
	active_pointer = pointer_id
	pointer_start_screen = screen_position
	route_drag_started = false
	route_points.clear()
	route_points.append(pointman.global_position)
	preview_route.clear_points()
	get_viewport().set_input_as_handled()


func _update_drag(world_position: Vector2, screen_position: Vector2) -> void:
	if not route_drag_started:
		if screen_position.distance_to(pointer_start_screen) < drag_threshold:
			return
		route_drag_started = true
		_append_route_point(world_position)
		_update_preview()
		return
	_append_route_point(world_position)


func _append_route_point(world_position: Vector2) -> void:
	if route_points.is_empty():
		return
	var previous_point: Vector2 = route_points[route_points.size() - 1]
	if previous_point.distance_to(world_position) < point_spacing:
		return
	route_points.append(world_position)
	_update_preview()


func _finish_pointer(world_position: Vector2, pointer_id: int) -> void:
	if not is_drawing_route or active_pointer != pointer_id:
		return
	if route_drag_started:
		_append_route_point(world_position)
		if route_points.size() >= 2:
			preview_is_clear = _route_is_clear(route_points)
			if preview_is_clear:
				confirmed_route.points = _to_local_points(route_points)
			preview_route.clear_points()
	else:
		preview_route.clear_points()

	is_drawing_route = false
	route_drag_started = false
	active_pointer = -1
	get_viewport().set_input_as_handled()


func _update_preview() -> void:
	preview_is_clear = _route_is_clear(route_points)
	preview_route.points = _to_local_points(route_points)
	preview_route.default_color = Color(0.78, 0.66, 0.37, 0.92) if preview_is_clear else Color(0.82, 0.25, 0.20, 0.95)


func _route_is_clear(points: PackedVector2Array) -> bool:
	if points.size() < 2:
		return true
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	for index in range(points.size() - 1):
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(points[index], points[index + 1], wall_collision_mask)
		if not space_state.intersect_ray(query).is_empty():
			return false
	return true


func _to_local_points(points: PackedVector2Array) -> PackedVector2Array:
	var local_points: PackedVector2Array = PackedVector2Array()
	for point in points:
		local_points.append(to_local(point))
	return local_points


func _screen_to_world(screen_position: Vector2) -> Vector2:
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	return canvas_transform.affine_inverse() * screen_position
