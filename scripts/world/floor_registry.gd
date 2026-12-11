extends RefCounted
# Each floor is a separate, non-overlapping simulation region. View selection
# does not disable physics. All coordinates remain in the same World2D.
const SEPARATION := 4096.0
const STAIRS_LOCAL := Vector2(310, -180)
const LANDING_LOCAL := Vector2(310, -125)
const STAIRS_RADIUS := 18.0
const FLOOR_SCENE = preload("res://scenes/world/floor.tscn")
var floors: Dictionary = {}

func build(world: Node2D) -> void:
	var ground := world.get_node("GroundFloor") as TacticalFloor
	floors[&"ground"] = ground
	var upper := FLOOR_SCENE.instantiate() as TacticalFloor
	upper.name = "UpperFloor"
	upper.floor_id = &"upper"
	upper.floor_label = "First Floor"
	upper.floor_elevation = 3.0
	upper.legacy_test_layout = ground.legacy_test_layout
	upper.environment_variant = ground.environment_variant
	# Each floor owns its camera-relative furniture render targets.
	# The hidden floor does not request perspective updates.
	upper.position = Vector2(SEPARATION, 0)
	var partition := upper.get_node("Geometry/Partition") as CollisionShape2D
	partition.position = Vector2(-90, -145)
	world.add_child(upper)
	floors[&"upper"] = upper

func origin(id: StringName) -> Vector2:
	var floor_node: TacticalFloor = floors[id]
	return floor_node.global_position

func other_floor(id: StringName) -> StringName:
	return &"upper" if id == &"ground" else &"ground"

func contains(id: StringName, point: Vector2) -> bool:
	return Rect2(origin(id) - Vector2(640, 480), Vector2(1280, 960)).has_point(point)

func is_stair_endpoint(id: StringName, point: Vector2) -> bool:
	return point.distance_to(origin(id) + STAIRS_LOCAL) <= STAIRS_RADIUS

func show_floor(id: StringName) -> void:
	for key in floors:
		var floor_node: TacticalFloor = floors[key]
		floor_node.visible = key == id
