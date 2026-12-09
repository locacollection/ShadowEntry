extends Node2D
# Draw above the floor and path, independent of the main scene's parent draw order.
var points: Array[Vector2] = []
var markers: Array[Dictionary] = []
var preview: Dictionary = {}
var selection: Dictionary = {}
const ROUTE_COLOR := Color(0.88, 0.95, 0.88, 0.98)
const INK := Color(0.08, 0.13, 0.12, 0.94)
const LOOK := Color(0.99, 0.83, 0.46)
const FIXED := Color(0.47, 0.90, 0.80)
const POINT := Color(0.83, 0.74, 1.0)


func set_display(route: Array[Vector2], commands: Array[Dictionary], ghost: Dictionary, selected_anchor: Dictionary) -> void:
	points = route.duplicate()
	markers = commands.duplicate(true)
	preview = ghost.duplicate()
	selection = selected_anchor.duplicate()
	queue_redraw()


func _draw() -> void:
	if points.size() >= 2:
		# Small spacing marks communicate the route without showing every sampled vertex.
		var distance_to_mark := 64.0
		for i in range(1, points.size()):
			var start := points[i - 1]
			var finish := points[i]
			var length := start.distance_to(finish)
			while distance_to_mark < length:
				var pos := to_local(start.lerp(finish, distance_to_mark / length))
				draw_circle(pos, 3.0, INK, true, -1, true)
				draw_circle(pos, 1.7, ROUTE_COLOR, true, -1, true)
				distance_to_mark += 64.0
			distance_to_mark -= length
		var endpoint := to_local(points.back())
		draw_circle(endpoint, 11.0, INK, true, -1, true)
		draw_arc(endpoint, 9.0, 0.0, TAU, 32, ROUTE_COLOR, 2.0, true)
		draw_circle(endpoint, 5.0, ROUTE_COLOR, true, -1, true)
	for cmd in markers:
		_draw_marker(cmd, false)
	if not preview.is_empty():
		_draw_marker(preview, true)
	if not selection.is_empty():
		var selected_point: Vector2 = selection["point"]
		draw_arc(to_local(selected_point), 15.0, 0.0, TAU, 36, LOOK, 2.5, true)


func _draw_marker(cmd: Dictionary, ghost: bool) -> void:
	var origin_world: Vector2 = cmd["origin"]
	var target_world: Vector2 = cmd["target"]
	var origin := to_local(origin_world)
	var target := to_local(target_world)
	var mode: String = cmd["mode"]
	var color := LOOK
	var label := "LOOK %.2fs" % float(cmd.get("duration", 0.75))
	match mode:
		"fixed_direction":
			color = FIXED
			label = "FIXED"
		"look_at_point":
			color = POINT
			label = "PIE"
		"follow_movement":
			color = ROUTE_COLOR
			label = "FOLLOW"
	if ghost:
		color.a = 0.85
	var offset := target - origin
	var direction := offset.normalized()
	if mode != "follow_movement" and offset.length() > 1.0:
		draw_dashed_line(origin, target, INK, 5.0, 8.0, true)
		draw_dashed_line(origin, target, color, 2.5, 8.0, true)
		if mode == "look_at_point":
			draw_circle(target, 7.0, INK, true, -1, true)
			draw_arc(target, 6.0, 0.0, TAU, 24, color, 2.0, true)
			draw_line(target - Vector2(9, 0), target + Vector2(9, 0), color, 1.0, true)
			draw_line(target - Vector2(0, 9), target + Vector2(0, 9), color, 1.0, true)
		else:
			var arrow := PackedVector2Array([target, target - direction.rotated(0.55) * 13.0, target - direction.rotated(-0.55) * 13.0])
			draw_colored_polygon(arrow, color)
	draw_circle(origin, 10.0, INK, true, -1, true)
	draw_circle(origin, 7.5, color, true, -1, true)
	if mode == "fixed_direction":
		draw_circle(origin, 3.0, INK, true, -1, true)
	elif mode == "look_at_point":
		draw_arc(origin, 4.5, 0.0, TAU, 20, INK, 1.5, true)
	var font := ThemeDB.fallback_font
	var label_pos := origin + Vector2(12, -13)
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
	draw_rect(Rect2(label_pos + Vector2(-4, -14), Vector2(size.x + 8, 19)), INK)
	draw_string(font, label_pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
