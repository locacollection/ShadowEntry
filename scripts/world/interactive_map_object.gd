extends StaticBody2D
# Abstract game prop. Physics and display derive from one state.
const CLOSED := 0
const PARTIAL := 1
const OPEN := 2
const WorldScale = preload("res://scripts/world/world_scale.gd")
const BODY_SIZE := WorldScale.DOOR_METERS * WorldScale.UNITS_PER_METER
const EnvironmentVisual = preload("res://scripts/rendering/environment_visual.gd")
var object_id: StringName
var floor_id: StringName
var object_label: String
var kind := "door"
var locked := false
var state := CLOSED
var integrated := false

func body_size() -> Vector2:
	return WorldScale.INTEGRATED_DOOR_SIZE if integrated else BODY_SIZE

func configure(id: StringName, floor_key: StringName, label_text: String, prop_kind: String, is_locked: bool) -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	object_id = id
	floor_id = floor_key
	object_label = label_text
	kind = prop_kind
	locked = is_locked
	collision_mask = 0
	var shape_node := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = body_size()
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
	# Scale the established artwork to match the wider integrated opening.
	draw_set_transform(Vector2.ZERO, 0.0, body_size() / BODY_SIZE)
	var bounds := Rect2(-BODY_SIZE * 0.5, BODY_SIZE)
	var tint := Color(0.47, 0.73, 0.85) if kind == "window" else Color(0.69, 0.54, 0.35)
	# G4.2: recessed jamb, bevels, glass and photographic timber.
	# All solid state artwork remains in its original collision footprint.
	if blocks_at(state):
		EnvironmentVisual.draw_contact_shadow(self, bounds, 5.0)
	var frame := Color("#73858a") if kind == "window" else Color("#8e7d64")
	draw_rect(Rect2(-8, -32, 16, 6), frame.darkened(0.35))
	draw_rect(Rect2(-8, 26, 16, 6), frame.darkened(0.35))
	draw_rect(Rect2(-7, -31, 14, 3), frame.lightened(0.30))
	draw_rect(Rect2(-7, 27, 14, 3), frame.lightened(0.30))
	if kind == "window":
		# Windows remain impassable in every state.
		draw_rect(Rect2(-8, -26, 16, 52), Color("#27383e"))
		draw_rect(Rect2(-5, -25, 10, 50), Color("#587c8d") if state != OPEN else Color("#303b40"))
		if state != OPEN:
			var glass_length := 50.0 if state == CLOSED else 26.0
			draw_rect(Rect2(-4, -25, 8, glass_length), Color("#91b9c7"))
			draw_line(Vector2(-3, -22), Vector2(3, -15), Color("#d0e3e6"), 1.2, true)
			draw_line(Vector2(-3, -13), Vector2(3, -6), Color("#c3d9dd"), 0.9, true)
		draw_rect(Rect2(-8, -26, 3, 52), frame.darkened(0.25))
		draw_rect(Rect2(5, -26, 3, 52), frame.lightened(0.25))
		draw_rect(Rect2(-5, -1, 10, 3), frame.darkened(0.16))
	elif state != OPEN:
		draw_rect(Rect2(-8, -26, 16, 52), Color("#332d26"))
		var leaf_length := 50.0 if state == CLOSED else 36.0
		var leaf := Rect2(-5, -25, 10, leaf_length)
		EnvironmentVisual.draw_surface(self, leaf, EnvironmentVisual.WOOD, Color("#d9c4a4"), 92.0)
		draw_rect(leaf, Color("#b6a17f"), false, 1.0)
		draw_line(Vector2(-4, -24), Vector2(-4, -25 + leaf_length - 1), Color("#e0c8a1"), 1.0)
		draw_line(Vector2(4, -24), Vector2(4, -25 + leaf_length - 1), Color("#504134"), 2.0)
		draw_rect(Rect2(-5, -21, 3, 5), Color("#b2b6b4"))
		draw_rect(Rect2(-5, -32 + leaf_length, 3, 5), Color("#b2b6b4"))
		draw_circle(Vector2(2, -31 + leaf_length), 2.2, Color("#e1d5b8"), true, -1, true)
	else:
		# Open doorway: only the end jambs remain; do not paint a false barrier.
		draw_line(Vector2(-5, -25), Vector2(5, -25), frame, 1.0)
	if locked:
		draw_circle(Vector2.ZERO, 5, Color(0.94, 0.65, 0.30))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not integrated:
		draw_string(ThemeDB.fallback_font, Vector2(15, -5), object_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, tint)
		draw_string(ThemeDB.fallback_font, Vector2(15, 10), state_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.85, 0.91, 0.87))
