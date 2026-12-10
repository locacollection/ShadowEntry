extends StaticBody2D
# Abstract game prop. Physics and display derive from one state.
const CLOSED := 0
const PARTIAL := 1
const OPEN := 2
const BODY_SIZE := Vector2(16, 64)
var object_id: StringName
var floor_id: StringName
var object_label: String
var kind := "door"
var locked := false
var state := CLOSED

func configure(id: StringName, floor_key: StringName, label_text: String, prop_kind: String, is_locked: bool) -> void:
	object_id = id
	floor_id = floor_key
	object_label = label_text
	kind = prop_kind
	locked = is_locked
	collision_mask = 0
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = BODY_SIZE
	shape_node.shape = rect
	add_child(shape_node)
	_apply_state()

func blocks_at(next: int) -> bool:
	return kind == "window" or next != OPEN

func can_set_state(next: int) -> bool:
	return next >= CLOSED and next <= OPEN and next != state and not locked

func set_prop_state(next: int) -> bool:
	if not can_set_state(next):
		return false
	state = next
	_apply_state()
	return true

func state_text() -> String:
	if locked:
		return "LOCKED"
	match state:
		PARTIAL: return "PARTIAL"
		OPEN: return "OPEN"
		_: return "CLOSED"

func _apply_state() -> void:
	collision_layer = 1 if blocks_at(state) else 0
	queue_redraw()

func _draw() -> void:
	var bounds := Rect2(-BODY_SIZE * 0.5, BODY_SIZE)
	var tint := Color(0.47, 0.73, 0.85) if kind == "window" else Color(0.69, 0.54, 0.35)
	# Keep visual state tied to the existing collision/state model.
	draw_rect(bounds, Color("#253032"))
	draw_rect(bounds, tint.darkened(0.28), false, 2)
	if state == CLOSED:
		draw_rect(bounds.grow(-3), tint.darkened(0.12))
		draw_rect(bounds.grow(-5), tint.lightened(0.14), false, 1)
		if kind == "window":
			draw_line(Vector2(-5, -25), Vector2(5, -10), Color("#c9e0e8"), 1.5)
			draw_line(Vector2(-6, 0), Vector2(6, 0), Color("#34484d"), 2)
		else:
			draw_line(Vector2(-4, -23), Vector2(-4, 23), tint.lightened(0.18), 1)
			draw_circle(Vector2(3, 22), 2.2, Color("#e1d5b8"), true, -1, true)
	elif state == PARTIAL:
		draw_rect(Rect2(-5, -29, 10, 40), tint)
		draw_rect(Rect2(-5, -29, 10, 40), tint.lightened(0.16), false, 1)
	else:
		draw_line(Vector2(-8, -32), Vector2(8, -32), tint, 3)
	if locked:
		draw_circle(Vector2.ZERO, 5, Color(0.94, 0.65, 0.30))
	draw_string(ThemeDB.fallback_font, Vector2(15, -5), object_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
	draw_string(ThemeDB.fallback_font, Vector2(15, 10), state_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.91, 0.87))
