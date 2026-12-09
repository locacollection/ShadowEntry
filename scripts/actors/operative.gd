extends CharacterBody2D
class_name TacticalOperative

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


func _physics_process(delta: float) -> void:
	if execution_paused:
		velocity = Vector2.ZERO
		move_and_slide()
		return

	if route_executing and route_index < active_route.size():
		var target := active_route[route_index]
		var offset := target - global_position
		if offset.length() <= 7.0:
			route_index += 1
			if route_index >= active_route.size():
				route_executing = false
				velocity = Vector2.ZERO
				if slice_pie_enabled and not facing_locked:
					slice_sweep_remaining = PI * 0.5
				return
		else:
			var direction := offset.normalized()
			if not facing_locked:
				facing_direction = direction
			velocity = velocity.move_toward(direction * move_speed, acceleration * delta)
			move_and_slide()
			if get_slide_collision_count() > 0:
				route_executing = false
				velocity = Vector2.ZERO
				return
	elif slice_sweep_remaining > 0.0 and not facing_locked:
		var step := minf(slice_sweep_remaining, (PI * 0.5 / 0.65) * delta)
		facing_direction = facing_direction.rotated(step).normalized()
		slice_sweep_remaining -= step
		velocity = Vector2.ZERO
	else:
		velocity = velocity.move_toward(Vector2.ZERO, deceleration * delta)
		move_and_slide()

	queue_redraw()


func set_planned_route(points: Array[Vector2]) -> void:
	planned_route = points.duplicate()
	queue_redraw()


func assign_route(points: Array[Vector2]) -> void:
	active_route = points.duplicate()
	route_index = 1
	route_executing = active_route.size() > 1
	queue_redraw()


func set_execution_paused(paused: bool) -> void:
	execution_paused = paused
	if paused:
		velocity = Vector2.ZERO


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
	if slice_pie_enabled:
		draw_arc(Vector2.ZERO, 31.0, facing_direction.angle() - PI * 0.25, facing_direction.angle() + PI * 0.25, 24, Color(1.0, 0.72, 0.30, 0.9), 2.0)
	if selected:
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 40, Color(0.35, 0.82, 0.72), 2.0)
