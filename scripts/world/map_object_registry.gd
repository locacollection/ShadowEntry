extends RefCounted
const Prop = preload("res://scripts/world/interactive_map_object.gd")
const InteriorLayout = preload("res://scripts/world/interior_layout.gd")
var objects: Dictionary = {}

func build(floors: Dictionary) -> void:
	for floor_key in floors:
		var floor_node: TacticalFloor = floors[floor_key]
		if not floor_node.legacy_test_layout:
			for spec in InteriorLayout.OPENINGS:
				_add(floor_node, floor_key, spec["id"], spec["label"], spec["position"], spec["locked"], spec["horizontal"], spec["open"], true)
			continue
		_add(floor_node, floor_key, "door", "Demo door", Vector2(250, -250), false)
		_add(floor_node, floor_key, "locked_door", "Locked door", Vector2(350, -250), true)
		_add(floor_node, floor_key, "window", "Demo window", Vector2(150, -250), false)

func _add(floor_node: Node2D, floor_key: StringName, key: String, label_text: String, local_position: Vector2, locked: bool, horizontal: bool = false, initially_open: bool = false, integrated: bool = false) -> void:
	var prop: Prop = Prop.new()
	var id := StringName(str(floor_key) + ":" + key)
	prop.position = local_position
	prop.z_index = 1
	prop.rotation = PI * 0.5 if horizontal else 0.0
	prop.integrated = integrated
	prop.state = Prop.OPEN if initially_open else Prop.CLOSED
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

func object_at(floor_key: StringName, point: Vector2, padding: float = 0.0) -> Prop:
	var best: Prop = null
	var best_distance := INF
	for id in objects_on_floor(floor_key):
		var prop: Prop = objects[id]
		var size := prop.body_size()
		var bounds := Rect2(-size * 0.5, size).grow(padding)
		var local := prop.to_local(point)
		if bounds.has_point(local) and local.length_squared() < best_distance:
			best = prop
			best_distance = local.length_squared()
	return best


func occupied(prop: Prop, actors: Array[TacticalOperative]) -> bool:
	var half_size := prop.body_size() * 0.5
	for actor in actors:
		if actor.floor_id != prop.floor_id:
			continue
		var local := prop.to_local(actor.global_position)
		var closest := local.clamp(-half_size, half_size)
		if local.distance_to(closest) <= actor.body_clearance_radius + 2.0:
			return true
	return false
