extends Node2D
class_name TacticalFloor

@export var floor_id: StringName = &"ground"
@export var floor_label: String = "Ground Floor"
@export var floor_elevation: float = 0.0

const WorldScale = preload("res://scripts/world/world_scale.gd")
const ROOM_SIZE := WorldScale.BUILDING_METERS * WorldScale.UNITS_PER_METER
const WALL_THICKNESS := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER
const EnvironmentVisual = preload("res://scripts/rendering/environment_visual.gd")
# Small furnishing zone in the previously unused lower-right corner.
# Each visible solid shares its exact rectangle with collision.
const FURNITURE := [
	{"id": "Cabinet", "kind": "cabinet", "bounds": Rect2(Vector2(300, 224), WorldScale.CABINET_METERS * WorldScale.UNITS_PER_METER)},
	{"id": "Sofa", "kind": "sofa", "bounds": Rect2(Vector2(370, 80), WorldScale.SOFA_METERS * WorldScale.UNITS_PER_METER)}
]


func furniture_specs() -> Array:
	return FURNITURE.duplicate(true)


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var body := StaticBody2D.new()
	body.name = "Furniture"
	body.collision_layer = 1
	body.collision_mask = 0
	for spec in FURNITURE:
		var bounds: Rect2 = spec["bounds"]
		var collision := CollisionShape2D.new()
		collision.name = spec["id"]
		var shape := RectangleShape2D.new()
		shape.size = bounds.size
		collision.shape = shape
		collision.position = bounds.get_center()
		body.add_child(collision)
	add_child(body)
	queue_redraw()


func _draw() -> void:
	var room := Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE)
	draw_rect(room.grow(44), Color("#343e3d"))
	draw_rect(room.grow(12), Color("#252d2e"))
	EnvironmentVisual.draw_surface(self, room, EnvironmentVisual.CONCRETE, Color("#b9c2c0"), 256.0)
	# Material zones are decorative, not walls or new navigation regions.
	var partition := get_node("Geometry/Partition") as CollisionShape2D
	var edge := partition.position.x + WALL_THICKNESS * 0.5
	EnvironmentVisual.draw_surface(self, Rect2(Vector2(-446, -296), Vector2(partition.position.x - 14.0 + 446.0, 256)), EnvironmentVisual.WOOD)
	EnvironmentVisual.draw_surface(self, Rect2(Vector2(edge, -296), Vector2(446.0 - edge, 256)), EnvironmentVisual.TILE)
	EnvironmentVisual.draw_surface(self, Rect2(256, 70, 190, 226), EnvironmentVisual.WOOD, Color("#d1c6b5"))
	EnvironmentVisual.draw_rug(self, Rect2(274, 117, 100, 94), Color("#586b68") if floor_id == &"ground" else Color("#77635b"))
	# Soft room lighting is static and does not modify the physics geometry.
	EnvironmentVisual.draw_room_light(self, Rect2(-446, -296, partition.position.x + 432.0, 256.0), Color(1.0, 0.89, 0.72, 0.10))
	EnvironmentVisual.draw_room_light(self, Rect2(edge, -296, 446.0 - edge, 256.0), Color(0.83, 0.91, 1.0, 0.09))
	EnvironmentVisual.draw_room_light(self, Rect2(-446, -40, 892, 336), Color(1.0, 0.93, 0.81, 0.055))
	# Separate contact shading pass avoids painting shadows over wall caps
	# or furniture. Drawn only with the static floor canvas.
	var walls: Array[CollisionShape2D] = []
	for child in get_node("Geometry").get_children():
		if child is CollisionShape2D and child.shape is RectangleShape2D:
			walls.append(child)
	for wall in walls:
		EnvironmentVisual.draw_contact_shadow(self, EnvironmentVisual.bounds_for_shape(wall), 15.0)
	for spec in FURNITURE:
		EnvironmentVisual.draw_contact_shadow(self, spec["bounds"], 9.0)
	for wall in walls:
		var inward := -wall.position.sign()
		if wall.name == &"Partition":
			inward = Vector2(1, 1)
		EnvironmentVisual.draw_wall(self, EnvironmentVisual.bounds_for_shape(wall), inward)
	for spec in FURNITURE:
		EnvironmentVisual.draw_furniture(self, spec["bounds"], spec["kind"])
	EnvironmentVisual.draw_stairs(self, Vector2(310, -180), floor_id == &"ground")
