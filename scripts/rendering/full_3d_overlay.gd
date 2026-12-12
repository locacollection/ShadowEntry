extends Control
## Full-screen visual layer. The underlying map and existing HUD own input.
var host
var texture_source: Texture2D
var view_camera: Camera3D
var render_viewport: SubViewport
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")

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
		if member == host.operative:
			var half_angle := deg_to_rad(member.facing_fov_degrees * 0.5)
			var reach: float = 95.0 * host.map_camera.zoom.x
			var fan := PackedVector2Array([center])
			for i in range(25):
				var angle := lerpf(-half_angle, half_angle, float(i) / 24.0)
				fan.append(center + member.facing_direction.rotated(angle) * reach)
			draw_colored_polygon(fan, Color(0.90, 0.79, 0.46, 0.12))
			draw_polyline(fan, Color(0.90, 0.79, 0.46, 0.50), 1.0, true)
			draw_line(fan[-1], center, Color(0.90, 0.79, 0.46, 0.50), 1.0, true)
		draw_line(center, center + member.facing_direction * (radius + 9.0), color, 2.0, true)
		# Ground ring stays at the authoritative touch position. The elevated
		# silhouette can legitimately shift under perspective, so connect it
		# with a small projected torso indicator instead of moving the hit point.
		if is_instance_valid(view_camera) and is_instance_valid(render_viewport):
			var origin: Vector2 = host.floor_registry.origin(host.viewed_floor)
			var torso := Pilot.to_world(member.global_position - origin, 1.2)
			if not view_camera.is_position_behind(torso):
				var projected := view_camera.unproject_position(torso) * size / Vector2(render_viewport.size)
				if projected.distance_to(center) > radius * 0.5:
					draw_line(center, projected, Color(color, 0.65), 1.5, true)
					draw_circle(projected, 3.0, color, true, -1.0, true)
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
