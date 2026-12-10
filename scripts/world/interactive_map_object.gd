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
var render_camera_center := Vector2.ZERO
var render_height_ratio := 0.0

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

func _process(_delta: float) -> void:
	if not integrated or not is_visible_in_tree():
		return
	var camera := get_viewport().get_camera_2d()
	if not is_instance_valid(camera):
		return
	var center := to_local(TacticalFloor.perspective_camera_origin(camera, get_viewport_rect().size))
	var ratio := TacticalFloor.perspective_height_ratio(camera.zoom.y, get_viewport_rect().size.y)
	if center.distance_squared_to(render_camera_center) > 0.0025 or not is_equal_approx(ratio, render_height_ratio):
		render_camera_center = center
		render_height_ratio = ratio
		queue_redraw()


func _prop_top(point: Vector2, height: float) -> Vector2:
	return TacticalFloor.project_wall_top(point, render_camera_center, 1.0 / (1.0 - render_height_ratio * height))


func _draw_extruded_prop(bounds: Rect2, height: float, top_color: Color, face_color: Color, material: Texture2D = null) -> void:
	var p := bounds.position
	var q := bounds.end
	var corners := PackedVector2Array([p, Vector2(q.x, p.y), q, Vector2(p.x, q.y)])
	var normals := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	var top := PackedVector2Array()
	for point in corners:
		top.append(_prop_top(point, height))
	if render_height_ratio > 0.0001:
		for i in range(4):
			var j := (i + 1) % 4
			if (render_camera_center - (corners[i] + corners[j]) * 0.5).dot(normals[i]) <= 0.01:
				continue
			var points := PackedVector2Array([corners[i], corners[j], top[j], top[i]])
			var span := corners[i].distance_to(corners[j]) / 100.0
			var uv := PackedVector2Array([Vector2.ZERO, Vector2(span, 0), Vector2(span, height * TacticalFloor.WALL_RENDER_HEIGHT / 180.0), Vector2(0, height * TacticalFloor.WALL_RENDER_HEIGHT / 180.0)])
			draw_colored_polygon(points, face_color, uv, material)
	draw_colored_polygon(top, top_color)
	var outline := top.duplicate()
	outline.append(top[0])
	draw_polyline(outline, top_color.lightened(0.22), 1.0, true)


func _draw_integrated_prop() -> void:
	var half_span := body_size().y * 0.5
	var half_wall := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER * 0.5 - TacticalFloor.WALL_VISUAL_INSET
	var jamb := 2.0
	var frame_color := Color("#d6c9b1")
	# Small trim at the actual opening edge, aligned with the inset wall cap.
	# Full-height solid jamb boxes used to draw on top of the wall cross section.
	var inset := TacticalFloor.WALL_VISUAL_INSET
	var jamb_a := Rect2(-half_wall - 0.5, -half_span - inset, half_wall * 2.0 + 1.0, inset + jamb)
	var jamb_b := Rect2(-half_wall - 0.5, half_span - jamb, half_wall * 2.0 + 1.0, inset + jamb)
	var start := -half_span + jamb
	var span := half_span * 2.0 - jamb * 2.0
	if kind == "window":
		var sill := Rect2(-half_wall, start, half_wall * 2.0, span)
		_draw_extruded_prop(sill, 0.25, Color("#8d8b7c"), Color("#777b78"), EnvironmentVisual.WALL)
		var glass := Rect2(-1.8, start, 3.6, span)
		_draw_extruded_prop(glass, 0.92, Color("#9bc4d5"), Color(0.46, 0.66, 0.76, 0.46))
	elif state != OPEN:
		var length := span if state == CLOSED else span * 0.72
		var leaf := Rect2(-2.4, start, 4.8, length)
		_draw_extruded_prop(leaf, 0.92, Color("#b6a28a"), Color("#786c5d"), EnvironmentVisual.WOOD)
		var handle := Vector2(3.2, start + length - 4.0)
		draw_circle(_prop_top(handle, 0.5), 1.7, Color("#d8d4c7"))
	# Project only the narrow top trim, not an opaque floor-to-ceiling box.
	for bounds in [jamb_a, jamb_b]:
		var p: Vector2 = bounds.position
		var q: Vector2 = bounds.end
		var trim := PackedVector2Array([_prop_top(p, 1.0), _prop_top(Vector2(q.x, p.y), 1.0), _prop_top(q, 1.0), _prop_top(Vector2(p.x, q.y), 1.0)])
		draw_colored_polygon(trim, frame_color)
	if locked:
		draw_circle(_prop_top(Vector2.ZERO, 0.93), 2.6, Color("#e9b76c"))


func _draw() -> void:
	if integrated:
		_draw_integrated_prop()
		return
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
