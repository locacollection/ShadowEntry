extends Node2D

@export var operator_path: NodePath = NodePath("../World/GroundFloor/Pointman")
@export_range(5.0, 30.0, 1.0) var point_spacing: float = 12.0
@export_range(12.0, 48.0, 1.0) var selection_radius: float = 28.0
@export_range(16.0, 64.0, 1.0) var drag_threshold: float = 16.0
@export_range(12.0, 40.0, 1.0) var route_anchor_radius: float = 24.0
@export var wall_collision_mask: int = 1

@onready var confirmed_route: Line2D = $ConfirmedRoute
@onready var preview_route: Line2D = $PreviewRoute

var pointman: CharacterBody2D
var is_operator_selected: bool = false
var is_drawing_route: bool = false
var active_pointer: int = -1
var route_points: PackedVector2Array = PackedVector2Array()
var route_lines: Array[Line2D] = []
var preview_is_clear: bool = false
var pointer_start_screen: Vector2 = Vector2.ZERO
var route_drag_started: bool = false
var route_start_world: Vector2 = Vector2.ZERO
var route_started_from_waypoint: bool = false
var route_anchor_line: Line2D = null
var route_anchor_index: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	pointman = get_node_or_null(operator_path) as CharacterBody2D
	confirmed_route.clear_points()
	preview_route.clear_points()
	route_lines.append(confirmed_route)
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	# Android may send both native touch and emulated mouse events.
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
	if event.pressed:
		_begin_pointer(_screen_to_world(event.position), -2, event.position)
	else:
		_finish_pointer(_screen_to_world(event.position), -2)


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

	# First interaction selects the operator. It does not issue a movement order.
	if not is_operator_selected:
		if world_position.distance_to(pointman.global_position) <= selection_radius:
			is_operator_selected = true
			if pointman.has_method("set_selected"):
				pointman.call("set_selected", true)
			get_viewport().set_input_as_handled()
		return

	# A route can only begin on the selected operator or an existing route point.
	var anchor: Dictionary = _find_route_anchor(world_position)
	if anchor.is_empty():
		return

	route_start_world = anchor["position"]
	route_started_from_waypoint = bool(anchor["is_waypoint"])
	route_anchor_line = anchor.get("line") as Line2D
	route_anchor_index = int(anchor.get("index", -1))
	is_drawing_route = true
	active_pointer = pointer_id
	pointer_start_screen = screen_position
	route_drag_started = false
	route_points.clear()
	route_points.append(route_start_world)
	preview_route.clear_points()
	get_viewport().set_input_as_handled()


func _find_route_anchor(world_position: Vector2) -> Dictionary:
	if world_position.distance_to(pointman.global_position) <= selection_radius:
		return {"position": pointman.global_position, "is_waypoint": false, "line": null, "index": -1}

	var nearest_anchor: Dictionary = {}
	var nearest_distance: float = route_anchor_radius

	for route_line in route_lines:
		if not is_instance_valid(route_line):
			continue
		for index in range(route_line.points.size()):
			var waypoint_world: Vector2 = route_line.to_global(route_line.points[index])
			var distance: float = world_position.distance_to(waypoint_world)
			if distance <= nearest_distance:
				nearest_distance = distance
				nearest_anchor = {
					"position": waypoint_world,
					"is_waypoint": true,
					"line": route_line,
					"index": index
				}

	return nearest_anchor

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
				_commit_route(route_points)

	preview_route.clear_points()
	is_drawing_route = false
	route_drag_started = false
	active_pointer = -1
	route_points.clear()
	queue_redraw()
	get_viewport().set_input_as_handled()


func _commit_route(points: PackedVector2Array) -> void:
	var route_line: Line2D = confirmed_route
	var replacement_points: PackedVector2Array = PackedVector2Array()

	if route_started_from_waypoint and is_instance_valid(route_anchor_line):
		# Keep the original route from the operator up to the selected node.
		route_line = route_anchor_line
		for index in range(mini(route_anchor_index + 1, route_line.points.size())):
			replacement_points.append(route_line.points[index])
	else:
		# A route drawn from the operator replaces the previous route plan.
		for existing_line in route_lines:
			if is_instance_valid(existing_line) and existing_line != confirmed_route:
				existing_line.queue_free()
		route_lines.clear()
		route_lines.append(confirmed_route)

	# A fresh route starts at the operative; a waypoint edit preserves its prefix.
	if not route_started_from_waypoint:
		replacement_points.append(to_local(points[0]))

	# Replace everything after the selected anchor with the newly drawn route.
	for index in range(1, points.size()):
		replacement_points.append(to_local(points[index]))

	route_line.points = replacement_points
	if not route_lines.has(route_line):
		route_lines.append(route_line)

	# Convert the committed Line2D points back to world coordinates for execution.
	var executable_route: PackedVector2Array = PackedVector2Array()
	for route_point in route_line.points:
		executable_route.append(route_line.to_global(route_point))
	if pointman != null and pointman.has_method("set_move_route"):
		pointman.call("set_move_route", executable_route)

	route_anchor_line = null
	route_anchor_index = -1
	queue_redraw()

func _update_preview() -> void:
	preview_is_clear = _route_is_clear(route_points)
	preview_route.points = _to_local_points(route_points)
	preview_route.default_color = Color(0.78, 0.66, 0.37, 0.92) if preview_is_clear else Color(0.82, 0.25, 0.20, 0.95)
	queue_redraw()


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


func _draw() -> void:
	# Show editable route nodes. The line itself remains smooth between nodes.
	for route_line in route_lines:
		if not is_instance_valid(route_line):
			continue
		var points: PackedVector2Array = route_line.points
		for index in range(points.size()):
			if index % 4 != 0 and index != points.size() - 1:
				continue
			draw_circle(points[index], 4.0, Color(0.12, 0.14, 0.13, 0.95))
			draw_arc(points[index], 5.5, 0.0, TAU, 20, Color(0.82, 0.68, 0.34, 0.95), 1.2, true)


func _screen_to_world(screen_position: Vector2) -> Vector2:
	var canvas_transform: Transform2D = get_viewport().get_canvas_transform()
	return canvas_transform.affine_inverse() * screen_position
