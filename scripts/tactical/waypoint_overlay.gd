extends Node2D
# Draw above the floor and path, independent of the main scene's parent draw order.
var points: Array[Vector2] = []
var markers: Array[Dictionary] = []
var preview: Dictionary = {}
var selection: Dictionary = {}
var hold_feedback: Dictionary = {}
var node_hud: Array[Dictionary] = []
var label_boxes: Array[Rect2] = []
const ROUTE_COLOR := Color(0.36, 0.86, 0.68, 1.0)
const INK := Color(0.08, 0.13, 0.12, 0.94)
const LOOK := Color(0.99, 0.83, 0.46)
const FIXED := Color(0.47, 0.90, 0.80)
const POINT := Color(0.83, 0.74, 1.0)
const DISCARDED := Color(0.96, 0.30, 0.25, 0.88)
var inactive_style := false
var discarded_style := false


func set_inactive_style(enabled: bool) -> void:
	inactive_style = enabled
	queue_redraw()


func set_discarded_style(enabled: bool) -> void:
	discarded_style = enabled
	queue_redraw()


func _route_color() -> Color:
	if discarded_style:
		return DISCARDED
	if inactive_style:
		return Color(0.70, 0.79, 0.73, 0.74)
	return ROUTE_COLOR


func set_display(route: Array[Vector2], commands: Array[Dictionary], ghost: Dictionary, selected_anchor: Dictionary, hold: Dictionary, nodes: Array[Dictionary]) -> void:
	points = route.duplicate()
	markers = commands.duplicate(true)
	preview = ghost.duplicate()
	selection = selected_anchor.duplicate()
	hold_feedback = hold.duplicate()
	node_hud = nodes.duplicate(true)
	queue_redraw()


func _draw() -> void:
	label_boxes.clear()
	# Sampling points remain hit-testable, but do not clutter the route.
	if points.size() >= 2:
		var endpoint := to_local(points.back())
		var radius := 7.0 if inactive_style else 9.0
		draw_circle(endpoint, radius + 2.0, INK, true, -1, true)
		draw_arc(endpoint, radius, 0.0, TAU, 32, _route_color(), 2.0, true)
		draw_circle(endpoint, radius * 0.55, _route_color(), true, -1, true)
	for cmd in markers:
		_draw_marker(cmd, false)
	if not preview.is_empty():
		_draw_marker(preview, true)
	if not selection.is_empty():
		var selected_point: Vector2 = selection["point"]
		draw_arc(to_local(selected_point), 15.0, 0.0, TAU, 36, LOOK, 2.5, true)
	if not hold_feedback.is_empty():
		var point: Vector2 = hold_feedback["point"]
		var center := to_local(point)
		var amount := float(hold_feedback["progress"])
		draw_arc(center, 18.0, 0.0, TAU, 40, INK, 5.0, true)
		draw_arc(center, 18.0, 0.0, TAU, 40, Color(0.82, 0.85, 0.80, 0.5), 1.5, true)
		if amount > 0.0:
			draw_arc(center, 18.0, -PI * 0.5, -PI * 0.5 + TAU * amount, 40, LOOK, 3.0, true)


func _draw_marker(cmd: Dictionary, ghost: bool) -> void:
	var origin_world: Vector2 = cmd["origin"]
	var target_world: Vector2 = cmd["target"]
	var origin := to_local(origin_world)
	var target := to_local(target_world)
	var mode: String = cmd["mode"]
	var color := LOOK
	var seconds := float(cmd.get("duration", 0.0))
	var label := "LOOK • MOVE" if seconds <= 0.0 else "HOLD %.2fs" % seconds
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
		"group_sync":
			color = Color(0.65, 0.83, 1.0)
			label = "GROUP JOIN"
		"wait_code", "wait_sync":
			color = Color(0.65, 0.83, 1.0)
			label = ("SYNC " if mode == "wait_sync" else "WAIT ") + "ABCDEFGH".substr(clampi(int(cmd.get("code", 0)), 0, 7), 1)
	if mode == "group_sync" and not ghost:
		# A small linked-circle symbol, not a permanent text banner.
		if discarded_style:
			color = DISCARDED
		elif inactive_style:
			color.a = 0.5
		draw_circle(origin, 9.0, INK, true, -1, true)
		draw_arc(origin + Vector2(-3, 0), 4.0, 0.0, TAU, 20, color, 2.0, true)
		draw_arc(origin + Vector2(3, 0), 4.0, 0.0, TAU, 20, color, 2.0, true)
		var extra := int(cmd.get("action_count", 1)) - 1
		if extra > 0:
			draw_circle(origin + Vector2(8, -8), 3.0, color, true, -1, true)
		return
	if ghost:
		color.a = 0.85
		var name := "PIE" if mode == "look_at_point" else ("FIXED" if mode == "fixed_direction" else "LOOK")
		label = "%s • %.1fm" % [name, float(cmd.get("distance_m", 0.0))]
	else:
		var owner := str(cmd.get("owner", ""))
		label = ("%s  " % owner if not owner.is_empty() else "") + "%02d  %s" % [int(cmd.get("sequence", 1)), label]
		var action_count := int(cmd.get("action_count", 1))
		if action_count > 1:
			label += "  +%d" % (action_count - 1)
	if discarded_style:
		color = DISCARDED
	elif inactive_style:
		color = color.lerp(Color(0.70, 0.79, 0.73), 0.32)
		color.a = 0.86
	var offset := target - origin
	var direction := offset.normalized()
	if mode != "follow_movement" and offset.length() > 1.0:
		draw_dashed_line(origin, target, INK, 5.0, 8.0, true)
		draw_dashed_line(origin, target, color, 1.6 if inactive_style else 2.5, 8.0, true)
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
	_draw_badge_label(origin, label, color)


func _draw_badge_label(origin: Vector2, label: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
	var dimensions := Vector2(size.x + 12, 23)
	var offsets: Array[Vector2] = [Vector2(13, -28), Vector2(13, 11), Vector2(-dimensions.x - 13, -28), Vector2(-dimensions.x - 13, 11), Vector2(-dimensions.x * 0.5, -52), Vector2(-dimensions.x * 0.5, 35)]
	var chosen := Rect2(origin + offsets[0], dimensions)
	for offset in offsets:
		var candidate := Rect2(origin + offset, dimensions)
		var overlaps := false
		for occupied in label_boxes:
			if occupied.grow(3).intersects(candidate):
				overlaps = true
				break
		if not overlaps:
			chosen = candidate
			break
	label_boxes.append(chosen)
	draw_rect(chosen, INK)
	draw_rect(chosen, Color(color.r, color.g, color.b, 0.75), false, 1.0)
	draw_string(font, chosen.position + Vector2(6, 16), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, color)
