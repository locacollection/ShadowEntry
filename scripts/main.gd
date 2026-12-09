extends Node2D

## Main scene coordinator. Gameplay systems are owned by dedicated child nodes.

@export var floor_paths: Array[NodePath] = [
	NodePath("World/FloorStack/GroundFloor")
]

var active_floor_index: int = 0
var is_tactical_pause: bool = false


func _ready() -> void:
	_set_active_floor(active_floor_index)


func set_tactical_pause(paused: bool) -> void:
	is_tactical_pause = paused
	get_tree().paused = paused


func set_active_floor(index: int) -> void:
	if floor_paths.is_empty():
		return
	active_floor_index = clampi(index, 0, floor_paths.size() - 1)
	_set_active_floor(active_floor_index)


func _set_active_floor(index: int) -> void:
	for i in range(floor_paths.size()):
		var floor_node := get_node_or_null(floor_paths[i])
		if floor_node:
			floor_node.visible = i == index
