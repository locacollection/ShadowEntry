extends CharacterBody2D
class_name Operative

## Original operative controller foundation.
## Navigation, facing commands, and tactical actions will be separate components.

@export var move_speed: float = 120.0
@export var acceleration: float = 520.0
@export var braking: float = 680.0

var movement_enabled: bool = true
var facing_locked: bool = false
var facing_direction: Vector2 = Vector2.RIGHT


func _physics_process(delta: float) -> void:
	if not movement_enabled:
		velocity = velocity.move_toward(Vector2.ZERO, braking * delta)
		move_and_slide()
		return

	var input_vector := Input.get_vector(
		"move_left",
		"move_right",
		"move_up",
		"move_down"
	)

	if input_vector.length_squared() > 0.0:
		if not facing_locked:
			facing_direction = input_vector.normalized()
		velocity = velocity.move_toward(input_vector.normalized() * move_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, braking * delta)

	move_and_slide()


func set_facing_lock(enabled: bool) -> void:
	facing_locked = enabled
