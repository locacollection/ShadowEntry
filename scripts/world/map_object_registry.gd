extends RefCounted
const Prop = preload("res://scripts/world/interactive_map_object.gd")
var objects: Dictionary = {}

func build(floors: Dictionary) -> void:
	for floor_key in floors:
		var floor_node: Node2D = floors[floor_key]
		_add(floor_node, floor_key, "door", "Demo door", Vector2(-380, -200), false)
		_add(floor_node, floor_key, "locked_door", "Locked door", Vector2(-380, -105), true)
		_add(floor_node, floor_key, "window", "Demo window", Vector2(-380, -10), false)

func _add(floor_node: Node2D, floor_key: StringName, key: String, label_text: String, local_position: Vector2, locked: bool) -> void:
	var prop: Prop = Prop.new()
	var id := StringName(str(floor_key) + ":" + key)
	prop.position = local_position
	prop.z_index = 1
	prop.configure(id, floor_key, label_text, "window" if key == "window" else "door", locked)
	floor_node.add_child(prop)
	objects[id] = prop

func get_object(id: StringName) -> Prop:
	return objects.get(id) as Prop

func objects_on_floor(floor_key: StringName) -> Array[StringName]:
	var ids: Array[StringName] = []
	for key in objects:
		var prop: Prop = objects[key]
		if prop.floor_id == floor_key:
			ids.append(key)
	return ids

func occupied(prop: Prop, actors: Array[TacticalOperative]) -> bool:
	var bounds := Rect2(prop.global_position - Prop.BODY_SIZE * 0.5, Prop.BODY_SIZE).grow(14)
	for actor in actors:
		if actor.floor_id == prop.floor_id and bounds.has_point(actor.global_position):
			return true
	return false
