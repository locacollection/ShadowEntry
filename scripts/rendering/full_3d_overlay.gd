extends Control
## Full-screen visual layer. The underlying map and existing HUD own input.
var host
var texture_source: Texture2D

func setup(game, texture_value: Texture2D) -> void:
	host = game
	texture_source = texture_value
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _draw_route(line: Line2D, color: Color, width: float) -> void:
	if not is_instance_valid(line) or not line.visible:
		return
	var points := PackedVector2Array()
	var canvas: Transform2D = host.get_viewport().get_canvas_transform()
	for point in line.points:
		points.append(canvas * line.to_global(point))
	if points.size() > 1:
		draw_polyline(points, color, width, true)

func _draw() -> void:
	if texture_source == null or not is_instance_valid(host):
		return
	draw_texture_rect(texture_source, Rect2(Vector2.ZERO, size), false)
	var canvas: Transform2D = host.get_viewport().get_canvas_transform()
	for member in host.operator_roster:
		if member.floor_id != host.viewed_floor:
			continue
		if member != host.operative and host.operator_plans.has(member.name):
			var state = host.operator_plans[member.name]
			_draw_route(state.inactive_line, Color(0.62, 0.72, 0.72, 0.7), 2.0)
		var center: Vector2 = canvas * member.global_position
		var radius: float = maxf(12.0, 22.0 * host.map_camera.zoom.x)
		var color := Color("#69d9ba") if member == host.operative else Color("#a8bdc0")
		draw_arc(center, radius, 0.0, TAU, 40, color, 2.0, true)
		draw_line(center, center + member.facing_direction * (radius + 9.0), color, 2.0, true)
	_draw_route(host.discarded_route_line, Color("#d9574d"), 2.0)
	_draw_route(host.route_line, Color("#69d9ba"), 3.0)
	if host.operative.floor_id != host.viewed_floor:
		return
	var markers: Dictionary = {}
	for marker in host.get_waypoint_markers():
		markers[int(marker["display_index"])] = str(marker["mode"])
	var route: Array[Vector2] = host._displayed_route()
	for index in range(1, route.size()):
		var point: Vector2 = canvas * route[index]
		var marked := markers.has(index)
		draw_circle(point, 6.0 if marked else 4.0, Color("#233b36"), true, -1.0, true)
		draw_arc(point, 6.0 if marked else 4.0, 0.0, TAU, 20, Color("#89e8c9"), 1.5, true)
	if host.gesture_look:
		var start: Vector2 = canvas * host.gesture_anchor_world
		draw_line(start, host.gesture_last_screen, Color("#e6cc83"), 2.0, true)
