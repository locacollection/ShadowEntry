extends Node2D
class_name TacticalFloor

@export var floor_id: StringName = &"ground"
@export var floor_label: String = "Ground Floor"
@export var floor_elevation: float = 0.0

const ROOM_SIZE := Vector2(920.0, 620.0)
const WALL_THICKNESS := 28.0


func _ready() -> void:
	queue_redraw()


func _draw() -> void:
	var room := Rect2(-ROOM_SIZE * 0.5, ROOM_SIZE)
	draw_rect(room, Color(0.16, 0.18, 0.19), true)
	draw_rect(room, Color(0.62, 0.66, 0.65), false, 3.0)

	for x in range(-440, 461, 40):
		draw_line(Vector2(x, -295), Vector2(x, 295), Color(0.24, 0.27, 0.28, 0.65), 1.0)
	for y in range(-280, 281, 40):
		draw_line(Vector2(-445, y), Vector2(445, y), Color(0.24, 0.27, 0.28, 0.65), 1.0)

	draw_rect(Rect2(Vector2(-460, -324), Vector2(920, WALL_THICKNESS)), Color(0.55, 0.58, 0.57))
	draw_rect(Rect2(Vector2(-460, 296), Vector2(920, WALL_THICKNESS)), Color(0.55, 0.58, 0.57))
	draw_rect(Rect2(Vector2(-474, -310), Vector2(WALL_THICKNESS, 620)), Color(0.55, 0.58, 0.57))
	draw_rect(Rect2(Vector2(446, -310), Vector2(WALL_THICKNESS, 620)), Color(0.55, 0.58, 0.57))
	var partition := get_node("Geometry/Partition") as CollisionShape2D
	draw_rect(Rect2(partition.position - Vector2(14, 105), Vector2(WALL_THICKNESS, 210)), Color(0.55, 0.58, 0.57))
	# Fictional game-floor transition marker, not a physical stair collider.
	var stairs := Vector2(310, -180)
	draw_rect(Rect2(stairs - Vector2(27, 25), Vector2(54, 50)), Color(0.22, 0.31, 0.37))
	for i in range(6):
		draw_line(stairs + Vector2(-22, -20 + 8 * i), stairs + Vector2(22, -20 + 8 * i), Color(0.55, 0.70, 0.79), 1.5)
	draw_arc(stairs, 18, 0, TAU, 32, Color(0.66, 0.84, 1.0), 2.0, true)
	draw_string(ThemeDB.fallback_font, stairs + Vector2(-38, -32), "STAIRS UP" if floor_id == &"ground" else "STAIRS DOWN", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.72, 0.86, 1.0))
