extends CharacterBody2D

@export_category("Movement")
@export var forward_speed: float = 118.0
@export var reverse_speed: float = 68.0
@export var lateral_speed: float = 86.0
@export var acceleration: float = 390.0
@export var deceleration: float = 520.0
@export var turn_rate: float = 8.5

@export_category("Presentation")
@export var weapon_sway_amount: float = 1.4
@export var breathing_amount: float = 0.7

@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var aim_direction: Vector2 = Vector2.RIGHT
var movement_input: Vector2 = Vector2.ZERO
var animation_clock: float = 0.0
var is_selected: bool = false
var move_route: PackedVector2Array = PackedVector2Array()
var move_route_index: int = 0
var route_active: bool = false
var fixed_facing_enabled: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	queue_redraw()


func _physics_process(delta: float) -> void:
	animation_clock += delta

	var desired_velocity: Vector2 = Vector2.ZERO
	if route_active:
		desired_velocity = _get_route_velocity()
	else:
		movement_input = Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		_update_aim_direction()
		desired_velocity = _get_manual_velocity()

	_update_facing(delta)
	var rate: float = acceleration if desired_velocity.length_squared() > velocity.length_squared() else deceleration
	velocity = velocity.move_toward(desired_velocity, rate * delta)
	move_and_slide()
	queue_redraw()


func set_move_route(points: PackedVector2Array) -> void:
	move_route = points.duplicate()
	move_route_index = 1 if move_route.size() > 1 else 0
	route_active = move_route.size() > 1


func clear_move_route() -> void:
	route_active = false
	move_route.clear()
	move_route_index = 0
	velocity = Vector2.ZERO


func _get_route_velocity() -> Vector2:
	while move_route_index < move_route.size():
		var target: Vector2 = move_route[move_route_index]
		var offset: Vector2 = target - global_position
		if offset.length() > 9.0:
			var direction: Vector2 = offset.normalized()
			aim_direction = direction
			var facing_error: float = absf(wrapf(direction.angle() - rotation, -PI, PI))
			# Turn toward the next waypoint before committing to forward movement.
			# This prevents the operative from sliding sideways while making a sharp turn.
			var alignment_factor: float = maxf(cos(facing_error), 0.0)
			var braking_factor: float = clampf(offset.length() / 42.0, 0.0, 1.0)
			if fixed_facing_enabled:
				return direction * forward_speed * braking_factor
			var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
			return forward * forward_speed * minf(alignment_factor, braking_factor)
		move_route_index += 1

	clear_move_route()
	return Vector2.ZERO


func _get_manual_velocity() -> Vector2:
	if movement_input.length_squared() <= 0.001:
		return Vector2.ZERO

	var forward: Vector2 = Vector2.RIGHT.rotated(rotation)
	var right: Vector2 = forward.rotated(PI * 0.5)
	var forward_amount: float = movement_input.dot(forward)
	var lateral_amount: float = movement_input.dot(right)
	var forward_component: float = forward_speed if forward_amount >= 0.0 else reverse_speed
	var target_velocity: Vector2 = (
		forward * forward_amount * forward_component
		+ right * lateral_amount * lateral_speed
	)
	return target_velocity.limit_length(forward_speed)


func _update_aim_direction() -> void:
	if not OS.has_feature("mobile"):
		var mouse_world_position: Vector2 = get_global_mouse_position()
		var to_mouse: Vector2 = mouse_world_position - global_position
		if to_mouse.length_squared() > 100.0:
			aim_direction = to_mouse.normalized()


func _update_facing(delta: float) -> void:
	if fixed_facing_enabled:
		return
	var target_angle: float = aim_direction.angle()
	var blend: float = 1.0 - exp(-turn_rate * delta)
	rotation = lerp_angle(rotation, target_angle, blend)


func set_fixed_facing(enabled: bool) -> void:
	fixed_facing_enabled = enabled
	if enabled:
		aim_direction = Vector2.RIGHT.rotated(rotation)
	queue_redraw()


func set_selected(selected: bool) -> void:
	is_selected = selected
	queue_redraw()


func _draw() -> void:
	var breath: float = sin(animation_clock * 2.1) * breathing_amount
	var sway: float = sin(animation_clock * 5.2) * weapon_sway_amount

	# Soft ground shadow and selection ring.
	_draw_ground_ellipse(Vector2(1.5, 4.0), Vector2(13.0, 8.0), Color(0.02, 0.03, 0.025, 0.42))
	if is_selected:
		draw_arc(Vector2.ZERO, 18.0, 0.0, TAU, 48, Color(0.82, 0.68, 0.34, 0.9), 1.5, true)

	# Legs and boots, kept slightly offset for a readable top-down silhouette.
	draw_colored_polygon(PackedVector2Array([
		Vector2(-7, -5), Vector2(-2, -4), Vector2(-4, 7), Vector2(-9, 8)
	]), Color(0.16, 0.19, 0.16, 1))
	draw_colored_polygon(PackedVector2Array([
		Vector2(2, -4), Vector2(7, -5), Vector2(9, 8), Vector2(4, 7)
	]), Color(0.16, 0.19, 0.16, 1))

	# Plate carrier and shoulders.
	draw_circle(Vector2(0, breath), 8.5, Color(0.28, 0.32, 0.27, 1))
	draw_circle(Vector2(-1.0, breath - 1.0), 6.0, Color(0.37, 0.40, 0.32, 1))
	draw_rect(Rect2(-4.5, breath - 5.0, 8.0, 9.0), Color(0.20, 0.24, 0.21, 1), true)
	draw_rect(Rect2(-2.0, breath - 4.0, 3.0, 7.0), Color(0.48, 0.43, 0.30, 1), true)

	# Helmet and rear-mounted pack.
	draw_circle(Vector2(-6.5, breath), 4.0, Color(0.22, 0.26, 0.22, 1))
	draw_circle(Vector2(0, -1.0 + breath), 5.2, Color(0.34, 0.37, 0.30, 1))
	draw_arc(Vector2(0, -1.0 + breath), 5.2, PI, TAU, 20, Color(0.55, 0.53, 0.42, 1), 1.0)

	# Rifle, oriented along local +X. The slight sway gives it weight.
	var rifle_offset: Vector2 = Vector2(8.0, -2.0 + sway * 0.12)
	draw_line(rifle_offset, rifle_offset + Vector2(13.0, 0.0), Color(0.08, 0.09, 0.08, 1), 3.0, true)
	draw_line(rifle_offset + Vector2(2.0, 0.0), rifle_offset + Vector2(10.0, 0.0), Color(0.32, 0.34, 0.29, 1), 1.0, true)
	draw_rect(Rect2(rifle_offset + Vector2(-2.0, -1.5), Vector2(5.0, 3.0)), Color(0.12, 0.14, 0.12, 1), true)

	# Small amber team marker.
	draw_circle(Vector2(-1.0, -8.0 + breath), 1.8, Color(0.86, 0.67, 0.30, 1))


func _draw_ground_ellipse(center: Vector2, radii: Vector2, color: Color) -> void:
	var points: PackedVector2Array = PackedVector2Array()
	for index in range(24):
		var angle: float = TAU * float(index) / 24.0
		points.append(center + Vector2(cos(angle) * radii.x, sin(angle) * radii.y))
	draw_colored_polygon(points, color)
