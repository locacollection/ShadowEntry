extends Node2D

const OPERATIVE_SCENE: PackedScene = preload("res://scenes/actors/operative.tscn")

@onready var operatives: Node2D = $Operatives


func _ready() -> void:
	_register_default_inputs()
	_spawn_initial_operative()


func _spawn_initial_operative() -> void:
	var operative := OPERATIVE_SCENE.instantiate()
	operative.name = "Alpha01"
	operative.position = Vector2(-250.0, 120.0)
	operatives.add_child(operative)


func _register_default_inputs() -> void:
	_add_key_action("move_up", KEY_W)
	_add_key_action("move_down", KEY_S)
	_add_key_action("move_left", KEY_A)
	_add_key_action("move_right", KEY_D)


func _add_key_action(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var event := InputEventKey.new()
	event.physical_keycode = keycode
	InputMap.action_add_event(action_name, event)
