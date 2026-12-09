extends CharacterBody2D
class_name TacticalOperative

signal route_progress(remaining: Array[Vector2], blocked: bool)
const ARRIVAL_EPSILON := 0.01
@export var turn_speed: float = 8.0
var travel_speed := 0.0

@export var move_speed: float = 145.0
@export var acceleration: float = 620.0
@export var deceleration: float = 760.0

var facing_direction: Vector2 = Vector2.RIGHT
var facing_locked := false
var selected := true
var execution_paused := false
var slice_pie_enabled := false
var planned_route: Array[Vector2] = []
var active_route: Array[Vector2] = []
var route_index := 0
var route_executing := false
var slice_sweep_remaining := 0.0
var facing_mode := "follow_movement"
var facing_value := Vector2.RIGHT
var active_facing_commands: Dictionary = {}


func _physics_process(delta: float) -> void:
	if execution_paused:
		velocity = Vector2.ZERO
		return
	if facing_mode == "look_direction":
		_turn_to(facing_value, delta)
		if facing_direction.dot(facing_value) >= 0.9999:
			facing_mode = "follow_movement"
		queue_redraw()
		return
	if route_executing:
		_follow_route(delta)
	elif facing_mode == "look_at_point" or facing_mode == "fixed_direction":
		_update_facing(Vector2.ZERO, delta)
	elif slice_sweep_remaining > 0.0 and not facing_locked:
		var step := minf(slice_sweep_remaining, (PI * 0.5 / 0.65) * delta)
		facing_direction = facing_direction.rotated(step).normalized()
		slice_sweep_remaining -= step
	queue_redraw()


func _remaining_distance() -> float:
	if route_index >= active_route.size():
		return 0.0
	var distance := global_position.distance_to(active_route[route_index])
	for i in range(route_index + 1, active_route.size()):
		distance += active_route[i - 1].distance_to(active_route[i])
	return distance


func _follow_route(delta: float) -> void:
	if route_index >= active_route.size():
		_complete_route()
		return
	var remaining := _remaining_distance()
	var desired_speed := minf(move_speed, sqrt(2.0 * deceleration * remaining))
	travel_speed = move_toward(travel_speed, desired_speed, (acceleration if desired_speed > travel_speed else deceleration) * delta)
	var budget := travel_speed * delta
	var direction := Vector2.ZERO
	# Spend distance along each validated segment, not along an interpolated
	# velocity vector that could cut through a corner. Carry unused distance
	# through intermediate points in the same physics tick.
	while route_index < active_route.size():
		var offset := active_route[route_index] - global_position
		var distance := offset.length()
		if distance <= ARRIVAL_EPSILON:
			_activate_waypoint(route_index)
			route_index += 1
			if facing_mode == "look_direction":
				break
			continue
		if budget <= 0.00001:
			break
		direction = offset / distance
		var step := minf(budget, distance)
		var collision := move_and_collide(direction * step)
		if collision != null:
			route_executing = false
			travel_speed = 0.0
			velocity = Vector2.ZERO
			route_progress.emit(_remaining_points(), true)
			return
		budget -= step
		if step >= distance - ARRIVAL_EPSILON:
			_activate_waypoint(route_index)
			route_index += 1
			if facing_mode == "look_direction":
				break
		else:
			break
	_update_facing(direction, delta)
	if facing_mode == "look_direction":
		travel_speed = 0.0
		velocity = Vector2.ZERO
		route_progress.emit(_remaining_points(), false)
		return
	if route_index >= active_route.size():
		_complete_route()
	else:
		velocity = direction * travel_speed
		route_progress.emit(_remaining_points(), false)


func _turn_to(direction: Vector2, delta: float) -> void:
	if direction.length_squared() > 0.000001:
		facing_direction = Vector2.from_angle(rotate_toward(facing_direction.angle(), direction.angle(), turn_speed * delta))


func _update_facing(direction: Vector2, delta: float) -> void:
	match facing_mode:
		"fixed_direction", "look_direction":
			_turn_to(facing_value, delta)
		"look_at_point":
			_turn_to(facing_value - global_position, delta)
		_:
			if not facing_locked:
				_turn_to(direction, delta)


func _activate_waypoint(index: int) -> void:
	if not active_facing_commands.has(index):
		return
	var command: Dictionary = active_facing_commands[index]
	active_facing_commands.erase(index)
	facing_mode = str(command["mode"])
	facing_value = command["value"]
	facing_locked = false
	slice_pie_enabled = false
	slice_sweep_remaining = 0.0
	if facing_mode == "look_direction":
		travel_speed = 0.0


func remaining_facing_commands() -> Dictionary:
	var result := {}
	for key in active_facing_commands:
		var index: int = int(key)
		if index >= route_index:
			result[index - route_index + 1] = active_facing_commands[key].duplicate()
	return result


func _remaining_points() -> Array[Vector2]:
	var points: Array[Vector2] = [global_position]
	for i in range(route_index, active_route.size()):
		points.append(active_route[i])
	return points


func _complete_route() -> void:
	route_executing = false
	travel_speed = 0.0
	velocity = Vector2.ZERO
	active_route.clear()
	active_facing_commands.clear()
	planned_route.clear()
	route_index = 0
	if slice_pie_enabled and not facing_locked:
		slice_sweep_remaining = PI * 0.5
	var empty: Array[Vector2] = []
	route_progress.emit(empty, false)


func set_planned_route(points: Array[Vector2]) -> void:
	planned_route = points.duplicate()
	queue_redraw()


func assign_route(points: Array[Vector2], commands: Dictionary = {}, preserve_speed: bool = false) -> void:
	active_route = points.duplicate()
	active_facing_commands = commands.duplicate(true)
	if not preserve_speed:
		travel_speed = 0.0
		velocity = Vector2.ZERO
	slice_sweep_remaining = 0.0
	route_index = 1
	route_executing = active_route.size() > 1
	_activate_waypoint(0)
	queue_redraw()


func set_execution_paused(paused: bool) -> void:
	execution_paused = paused
	if paused:
		velocity = Vector2.ZERO
		travel_speed = 0.0


func set_facing_locked(enabled: bool) -> void:
	facing_locked = enabled
	queue_redraw()


func set_slice_pie_enabled(enabled: bool) -> void:
	slice_pie_enabled = enabled
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2(2, 4), 15.0, Color(0.0, 0.0, 0.0, 0.28))
	draw_circle(Vector2.ZERO, 12.0, Color(0.20, 0.36, 0.31))
	draw_circle(Vector2.ZERO, 7.0, Color(0.66, 0.72, 0.59))
	draw_line(Vector2.ZERO, facing_direction.normalized() * 25.0, Color(0.95, 0.82, 0.45), 4.0)
	if slice_pie_enabled or facing_mode == "look_at_point":
		draw_arc(Vector2.ZERO, 31.0, facing_direction.angle() - PI * 0.25, facing_direction.angle() + PI * 0.25, 24, Color(1.0, 0.72, 0.30, 0.9), 2.0)
	if selected:
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 40, Color(0.35, 0.82, 0.72), 2.0)
