extends Control
## Full-screen visual layer. The underlying map and existing HUD own input.
var host
var texture_source: Texture2D
var view_camera: Camera3D
var render_viewport: SubViewport
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")
const WaypointOverlay = preload("res://scripts/tactical/waypoint_overlay.gd")
var mirrors: Dictionary = {}

func setup(game, texture_value: Texture2D) -> void:
	host = game
	texture_source = texture_value
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()

func _process(_delta: float) -> void:
	if visible:
		_sync_waypoint_mirrors()
		queue_redraw()

func _mirror(source: Node2D, transform: Transform2D) -> void:
	if not is_instance_valid(source):
		return
	var key := source.get_instance_id()
	if not mirrors.has(key):
		var overlay := WaypointOverlay.new()
		add_child(overlay)
		mirrors[key] = overlay
	var mirror: WaypointOverlay = mirrors[key]
	mirror.mirror_screen(source, transform)


func _sync_waypoint_mirrors() -> void:
	if not is_instance_valid(host):
		return
	var canvas: Transform2D = host.get_viewport().get_canvas_transform()
	for mirror in mirrors.values():
		mirror.hide()
	for member in host.operator_roster:
		if host.operator_plans.has(member.name):
			var state = host.operator_plans[member.name]
			_mirror(state.inactive_overlay, canvas)
	_mirror(host.discarded_overlay, canvas)
	_mirror(host.waypoint_overlay, canvas)


func _draw_route(line: Line2D, color: Color, width: float) -> void:
	if not is_instance_valid(line) or not line.visible:
		return
	var points := PackedVector2Array()
	var canvas: Transform2D = host.get_viewport().get_canvas_transform()
	for point in line.points:
		points.append(canvas * line.to_global(point))
	if points.size() > 1:
		draw_polyline(points, color, width, true)

func _draw_focus(member: TacticalOperative, canvas: Transform2D, center: Vector2) -> void:
	var focus := member.get_active_focus_indicator()
	if not focus.is_empty():
		var target: Vector2 = canvas * focus["target"]
		var mode: String = focus["mode"]
		var color := Color("#d4bdfc") if mode == "look_at_point" else (Color("#78e6cc") if mode == "fixed_direction" else Color("#fcd473"))
		draw_dashed_line(center, target, color, 2.0, 8.0, true)
		if mode == "look_at_point":
			draw_arc(target, 7.0, 0.0, TAU, 24, color, 2.0, true)
			draw_line(target - Vector2(10, 0), target + Vector2(10, 0), color, 1.0, true)
			draw_line(target - Vector2(0, 10), target + Vector2(0, 10), color, 1.0, true)
		if member.selected:
			var label_text := "PIE" if mode == "look_at_point" else ("FIXED" if mode == "fixed_direction" else "LOOK")
			if float(focus["hold_remaining"]) > 0.0:
				label_text += " %.1fs" % float(focus["hold_remaining"])
			draw_string(ThemeDB.fallback_font, center + Vector2(-20, -24), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, color)
	if member.waiting_code >= 0:
		draw_string(ThemeDB.fallback_font, center + Vector2(-18, 36), "WAIT", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#a6d4ff"))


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
		if member.group_selected:
			draw_arc(center, radius + 5.0, 0.0, TAU, 40, Color(0.59, 0.76, 1.0, 0.85), 1.8, true)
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
		_draw_focus(member, canvas, center)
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
