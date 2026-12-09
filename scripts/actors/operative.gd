extends CharacterBody2D
class_name TacticalOperative

@export var move_speed: float = 145.0
@export var acceleration: float = 620.0
@export var deceleration: float = 760.0

var facing_direction: Vector2 = Vector2.RIGHT
var facing_locked: bool = false
var selected: bool = true


func _physics_process(delta: float) -> void:
	var input_direction := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if input_direction.length_squared() > 0.001:
		if not facing_locked:
			facing_direction = input_direction.normalized()
		velocity = velocity.move_toward(input_direction.normalized() * move_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, deceleration * delta)

	move_and_slide()
	queue_redraw()


func set_facing_locked(enabled: bool) -> void:
	facing_locked = enabled
	queue_redraw()


func _draw() -> void:
	draw_circle(Vector2(2, 4), 15.0, Color(0.0, 0.0, 0.0, 0.28))
	draw_circle(Vector2.ZERO, 12.0, Color(0.20, 0.36, 0.31))
	draw_circle(Vector2.ZERO, 7.0, Color(0.66, 0.72, 0.59))
	draw_line(Vector2.ZERO, facing_direction.normalized() * 25.0, Color(0.95, 0.82, 0.45), 4.0)
	if selected:
		draw_arc(Vector2.ZERO, 19.0, 0.0, TAU, 40, Color(0.35, 0.82, 0.72), 2.0)
