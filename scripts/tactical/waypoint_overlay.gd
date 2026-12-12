extends Node2D
const ActionSchema = preload("res://scripts/tactical/action_schema.gd")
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
var visual_scale := 1.0
var screen_space := false
var screen_transform := Transform2D.IDENTITY


# The same renderer serves the world-space overlay and the full-screen
# perspective HUD. Commands remain expressed in authoritative world units.
func _display_point(point: Vector2) -> Vector2:
	return screen_transform * point if screen_space else to_local(point)

func mirror_screen(source: Node2D, transform: Transform2D) -> void:
	screen_space = true
	screen_transform = transform
	visual_scale = 1.0
	visible = source.visible
	inactive_style = source.inactive_style
	discarded_style = source.discarded_style
	# Read-only references to snapshots produced by set_display. No mutation.
	points = source.points
	markers = source.markers
	preview = source.preview
	selection = source.selection
	hold_feedback = source.hold_feedback
	node_hud = source.node_hud
	queue_redraw()

func set_visual_zoom(zoom: float) -> void:
	visual_scale = 1.0 / maxf(zoom, 0.01)
	queue_redraw()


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
		var endpoint := _display_point(points.back())
		var radius := (7.0 if inactive_style else 9.0) * visual_scale
		draw_circle(endpoint, radius + 2.0 * visual_scale, INK, true, -1, true)
		draw_arc(endpoint, radius, 0.0, TAU, 32, _route_color(), 2.0 * visual_scale, true)
		draw_circle(endpoint, radius * 0.55, _route_color(), true, -1, true)
	for cmd in markers:
		_draw_marker(cmd, false)
	if not preview.is_empty():
		_draw_marker(preview, true)
	if not selection.is_empty():
		var selected_point: Vector2 = selection["point"]
		draw_arc(_display_point(selected_point), 15.0 * visual_scale, 0.0, TAU, 36, LOOK, 2.5 * visual_scale, true)
	if not hold_feedback.is_empty():
		var point: Vector2 = hold_feedback["point"]
		var center := _display_point(point)
		var amount := float(hold_feedback["progress"])
		draw_arc(center, 18.0 * visual_scale, 0.0, TAU, 40, INK, 5.0 * visual_scale, true)
		draw_arc(center, 18.0 * visual_scale, 0.0, TAU, 40, Color(0.82, 0.85, 0.80, 0.5), 1.5 * visual_scale, true)
		if amount > 0.0:
			draw_arc(center, 18.0 * visual_scale, -PI * 0.5, -PI * 0.5 + TAU * amount, 40, LOOK, 3.0 * visual_scale, true)


func compact_glyph(cmd: Dictionary) -> String:
	var mode := str(cmd.get("mode", ""))
	match mode:
		"look_direction":
			return "H" if float(cmd.get("duration", 0.0)) > 0.0 else "L"
		"fixed_direction":
			return "F"
		"look_at_point":
			return "P"
		"follow_movement":
			return "M"
		"wait_code", "wait_sync":
			var letter := ActionSchema.CODES.substr(clampi(int(cmd.get("code", 0)), 0, 7), 1)
			return ("S" if mode == "wait_sync" else "") + letter
		"group_sync":
			return ""
	return "?"


func _draw_marker(cmd: Dictionary, ghost: bool) -> void:
	var origin := _display_point(cmd["origin"])
	var target := _display_point(cmd["target"])
	var mode: String = cmd["mode"]
	var color := ActionSchema.marker_color(mode)
	if discarded_style:
		color = DISCARDED
	elif inactive_style:
		color = color.lerp(Color(0.70, 0.79, 0.73), 0.32)
		color.a = 0.72
	if ghost:
		color.a = 0.9
	var offset := target - origin
	var direction := offset.normalized()
	if offset.length() > 1.0:
		draw_dashed_line(origin, target, INK, 4.0 * visual_scale, 8.0 * visual_scale, true)
		draw_dashed_line(origin, target, color, (1.4 if inactive_style else 2.2) * visual_scale, 8.0 * visual_scale, true)
		if mode == "look_at_point":
			draw_circle(target, 7.0 * visual_scale, INK, true, -1, true)
			draw_arc(target, 6.0 * visual_scale, 0.0, TAU, 24, color, 2.0 * visual_scale, true)
			draw_line(target - Vector2(9, 0) * visual_scale, target + Vector2(9, 0) * visual_scale, color, visual_scale, true)
			draw_line(target - Vector2(0, 9) * visual_scale, target + Vector2(0, 9) * visual_scale, color, visual_scale, true)
		else:
			var arrow := PackedVector2Array([target, target - direction.rotated(0.55) * 11.0 * visual_scale, target - direction.rotated(-0.55) * 11.0 * visual_scale])
			draw_colored_polygon(arrow, color)
	# Screen-space glyph size is stable under map zoom, independent of route data.
	var marker_scale := visual_scale * (0.85 if inactive_style else 1.0)
	draw_set_transform(origin, 0.0, Vector2.ONE * marker_scale)
	draw_circle(Vector2.ZERO, 10.0, INK, true, -1, true)
	if mode == "group_sync":
		draw_arc(Vector2(-3, 0), 4.0, 0.0, TAU, 20, color, 2.0, true)
		draw_arc(Vector2(3, 0), 4.0, 0.0, TAU, 20, color, 2.0, true)
	else:
		draw_arc(Vector2.ZERO, 8.5, 0.0, TAU, 24, color, 1.7, true)
		var glyph := compact_glyph(cmd)
		var font := ThemeDB.fallback_font
		var size := font.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
		draw_string(font, Vector2(-size.x * 0.5, 4), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, color)
	var extra := int(cmd.get("action_count", 1)) - 1
	if extra > 0:
		var font := ThemeDB.fallback_font
		draw_circle(Vector2(9, -9), 6.0, INK, true, -1, true)
		draw_circle(Vector2(9, -9), 5.0, color, true, -1, true)
		draw_string(font, Vector2(6, -6), str(extra), HORIZONTAL_ALIGNMENT_LEFT, -1, 9, INK)
	draw_set_transform(Vector2.ZERO)
	# Only the active preview needs a floating label. Committed descriptions
	# remain available from the selected operator's waypoint menu.
	if ghost:
		var name := "PIE" if mode == "look_at_point" else ("FIXED" if mode == "fixed_direction" else "LOOK")
		_draw_badge_label(origin, "%s • %.1fm" % [name, float(cmd.get("distance_m", 0.0))], color)


func _draw_badge_label(origin: Vector2, label: String, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var font_size := maxi(7, roundi(14.0 * visual_scale))
	var size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var dimensions := Vector2(size.x + 12.0 * visual_scale, 23.0 * visual_scale)
	var offsets: Array[Vector2] = [Vector2(13, -28), Vector2(13, 11), Vector2(-dimensions.x - 13, -28), Vector2(-dimensions.x - 13, 11), Vector2(-dimensions.x * 0.5, -52), Vector2(-dimensions.x * 0.5, 35)]
	var chosen := Rect2(origin + offsets[0] * visual_scale, dimensions)
	for offset in offsets:
		var candidate := Rect2(origin + offset * visual_scale, dimensions)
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
	draw_string(font, chosen.position + Vector2(6, 16) * visual_scale, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
