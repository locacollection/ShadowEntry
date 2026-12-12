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
const DOOR_ANIMATION_SECONDS := 0.24
var visual_open_fraction := 0.0
var legacy_render_suspended := false
var shared_opening_registered := false
var shared_opening_visible := false
var shared_opening_fraction := -1.0
var leaf_body: StaticBody2D
var leaf_collision: CollisionShape2D
const DOOR_LEAF_HALF_THICKNESS := 2.1
const DOOR_JAMB_WIDTH := 2.5
const DOOR_SEAT_OVERLAP := 0.85
const DOOR_LEAF_HEIGHT := 0.99
# Leave a visible 12-degree wedge between the open leaf and adjacent wall.
const DOOR_OPEN_DEGREES := 168.0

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
	if integrated and kind == "door":
		leaf_body = StaticBody2D.new()
		leaf_body.name = "DoorLeafBody"
		leaf_body.collision_mask = 0
		leaf_collision = CollisionShape2D.new()
		leaf_collision.name = "LeafFootprint"
		leaf_collision.shape = RectangleShape2D.new()
		leaf_body.add_child(leaf_collision)
		add_child(leaf_body)
	visual_open_fraction = _visual_target()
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
	if door_in_transition():
		return "OPENING" if _visual_target() > visual_open_fraction else "CLOSING"
	match state:
		PARTIAL: return "PARTIAL"
		OPEN: return "OPEN"
		_: return "CLOSED"

func _apply_state() -> void:
	collision_layer = 1 if blocks_at(state) or (integrated and kind == "door" and door_in_transition()) else 0
	_sync_leaf_collision()
	queue_redraw()

# The aperture stays conservatively solid until fully open. In the open
# state the actual rotated leaf footprint is still a physical obstacle.
# Both physics and artwork use the same simulation-driven fraction.
func _sync_leaf_collision() -> void:
	if not is_instance_valid(leaf_body):
		return
	var geometry := integrated_door_geometry(visual_open_fraction)
	var leaf: Rect2 = geometry["leaf"]
	var hinge: Vector2 = geometry["hinge"]
	var angle: float = geometry["angle"]
	var footprint := leaf_collision.shape as RectangleShape2D
	footprint.size = leaf.size
	leaf_collision.position = hinge + (leaf.get_center() - hinge).rotated(angle)
	leaf_collision.rotation = angle
	leaf_body.collision_layer = 1


# Occupancy of the swept visual leaf, using conservative sample padding.
# Coordinates are local game units. No changes to actor dimensions.
func swing_intersects_circle(world_center: Vector2, radius: float, next: int) -> bool:
	if not integrated or kind != "door":
		return false
	var local := to_local(world_center)
	var first := integrated_door_geometry(visual_open_fraction)
	var last := integrated_door_geometry(float(next) * 0.5)
	var leaf: Rect2 = first["leaf"]
	var hinge: Vector2 = first["hinge"]
	var start_angle: float = first["angle"]
	var end_angle: float = last["angle"]
	var steps := maxi(1, ceili(absf(end_angle - start_angle) / deg_to_rad(5.0)))
	var padding := body_size().y * absf(end_angle - start_angle) / float(steps) * 0.5
	for i in range(steps + 1):
		var angle := lerpf(start_angle, end_angle, float(i) / float(steps))
		var point := hinge + (local - hinge).rotated(-angle)
		var closest := point.clamp(leaf.position, leaf.end)
		if point.distance_to(closest) <= radius + padding:
			return true
	return false


func door_in_transition() -> bool:
	return integrated and kind == "door" and not is_equal_approx(visual_open_fraction, _visual_target())


# Called by the mission physics clock, on every floor. Pause and occupied
# swing are handled before advancing. No collider jumps to the final pose.
func advance_door(delta: float, swing_occupied: bool = false) -> void:
	if not door_in_transition() or swing_occupied or delta <= 0.0:
		return
	visual_open_fraction = move_toward(visual_open_fraction, _visual_target(), delta / DOOR_ANIMATION_SECONDS)
	_apply_state()
	if is_visible_in_tree():
		_sync_shared_opening()


func _visual_target() -> float:
	return float(state) * 0.5

func _ready() -> void:
	_sync_shared_opening()

func _sync_shared_opening() -> void:
	if not integrated:
		return
	var floor_node := get_parent() as TacticalFloor
	if floor_node == null or not is_instance_valid(floor_node.furniture_scene):
		return
	shared_opening_registered = floor_node.furniture_scene.sync_opening(String(object_id), position, rotation, kind, integrated_door_geometry(visual_open_fraction), TacticalFloor.WALL_RENDER_HEIGHT)
	if shared_opening_registered:
		shared_opening_fraction = visual_open_fraction

func _uses_shared_opening() -> bool:
	var floor_node := get_parent() as TacticalFloor
	return shared_opening_registered and floor_node != null and is_instance_valid(floor_node.furniture_scene) and floor_node.furniture_scene.ready_image

func set_legacy_render_suspended(suspended: bool) -> void:
	legacy_render_suspended = suspended
	queue_redraw()

func _process(delta: float) -> void:
	if not integrated or not is_visible_in_tree():
		return
	var target := _visual_target()
	if kind != "door" and not is_equal_approx(visual_open_fraction, target):
		visual_open_fraction = move_toward(visual_open_fraction, target, delta / DOOR_ANIMATION_SECONDS)
		_sync_shared_opening()
		if not legacy_render_suspended:
			queue_redraw()
	if legacy_render_suspended:
		return
	if not shared_opening_registered or not is_equal_approx(shared_opening_fraction, visual_open_fraction):
		_sync_shared_opening()
	var uses_shared := _uses_shared_opening()
	if uses_shared != shared_opening_visible:
		shared_opening_visible = uses_shared
		queue_redraw()
	if uses_shared:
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


func _draw_extruded_prop(bounds: Rect2, height: float, top_color: Color, face_color: Color, material: Texture2D = null, pivot: Vector2 = Vector2.ZERO, angle: float = 0.0, base_height: float = 0.0) -> void:
	var p := bounds.position
	var q := bounds.end
	var corners := PackedVector2Array([p, Vector2(q.x, p.y), q, Vector2(p.x, q.y)])
	var normals := [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]
	var top := PackedVector2Array()
	var base := PackedVector2Array()
	for i in range(corners.size()):
		corners[i] = pivot + (corners[i] - pivot).rotated(angle)
		base.append(_prop_top(corners[i], base_height))
		top.append(_prop_top(corners[i], height))
	if render_height_ratio > 0.0001:
		for i in range(4):
			var j := (i + 1) % 4
			if (render_camera_center - (corners[i] + corners[j]) * 0.5).dot(normals[i].rotated(angle)) <= 0.01:
				continue
			var points := PackedVector2Array([base[i], base[j], top[j], top[i]])
			var span := corners[i].distance_to(corners[j]) / 100.0
			var uv := PackedVector2Array([Vector2.ZERO, Vector2(span, 0), Vector2(span, (height - base_height) * TacticalFloor.WALL_RENDER_HEIGHT / 180.0), Vector2(0, (height - base_height) * TacticalFloor.WALL_RENDER_HEIGHT / 180.0)])
			draw_colored_polygon(points, face_color, uv, material)
	draw_colored_polygon(top, top_color)
	var outline := top.duplicate()
	outline.append(top[0])
	draw_polyline(outline, top_color.lightened(0.22), 1.0, true)


# Local frame coordinates: X is wall thickness, Y is aperture width.
# The wall is visually inset, so the jambs bridge the inset all the way
# to the real wall face. The leaf overlaps the jamb slightly at rest.
func integrated_door_geometry(fraction: float) -> Dictionary:
	var half_span := body_size().y * 0.5
	var half_wall := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER * 0.5 - TacticalFloor.WALL_VISUAL_INSET
	var start := -half_span + DOOR_JAMB_WIDTH
	var end := half_span - DOOR_JAMB_WIDTH
	var leaf := Rect2(-DOOR_LEAF_HALF_THICKNESS, start - DOOR_SEAT_OVERLAP, DOOR_LEAF_HALF_THICKNESS * 2.0, end - start + DOOR_SEAT_OVERLAP * 2.0)
	# The hinge stays fixed beside the jamb. The open limit stops short of
	# 180 degrees, leaving a widening gap towards the free end.
	var hinge := Vector2((half_wall + DOOR_LEAF_HALF_THICKNESS + 0.35) * 0.5, start)
	var t := clampf(fraction, 0.0, 1.0)
	var angle := -lerpf(0.0, PI * 0.25, t * 2.0) if t <= 0.5 else -lerpf(PI * 0.25, deg_to_rad(DOOR_OPEN_DEGREES), (t - 0.5) * 2.0)
	return {"leaf":leaf, "hinge":hinge, "angle":angle, "half_wall":half_wall, "half_span":half_span, "jamb":DOOR_JAMB_WIDTH, "inset":TacticalFloor.WALL_VISUAL_INSET, "leaf_height":DOOR_LEAF_HEIGHT, "fraction":t, "locked":locked, "start":start, "end":end}

func _draw_integrated_prop() -> void:
	var half_span := body_size().y * 0.5
	var half_wall := WorldScale.WALL_METERS * WorldScale.UNITS_PER_METER * 0.5 - TacticalFloor.WALL_VISUAL_INSET
	var jamb := DOOR_JAMB_WIDTH
	var frame_color := Color("#a69a87")
	var inset := TacticalFloor.WALL_VISUAL_INSET
	var jamb_a := Rect2(-half_wall - 0.5, -half_span - inset, half_wall * 2.0 + 1.0, inset + jamb)
	var jamb_b := Rect2(-half_wall - 0.5, half_span - jamb, half_wall * 2.0 + 1.0, inset + jamb)
	var start := -half_span + jamb
	var span := half_span * 2.0 - jamb * 2.0
	if kind == "window":
		var sill := Rect2(-half_wall, start, half_wall * 2.0, span)
		_draw_extruded_prop(sill, 0.30, Color("#a7a397"), Color("#777b78"), EnvironmentVisual.WALL)
		# Frame rails remain; a sliding pane changes position without changing
		# the existing window collision rule.
		var rail := Color("#9faaa8")
		for x in [-3.8, 2.2]:
			_draw_extruded_prop(Rect2(x,start,1.6,span), 0.32, rail, rail.darkened(0.22), null, Vector2.ZERO, 0.0, 0.30)
		var glass_length := span * (1.0 - visual_open_fraction * 0.5)
		var glass := Rect2(-1.5, start + span - glass_length, 3.0, glass_length)
		_draw_extruded_prop(glass, 0.91, Color("#90afba"), Color(0.48,0.68,0.76,0.55), null, Vector2.ZERO, 0.0, 0.32)
		var mullion := Rect2(-3.5, start + span * 0.5 - 1.1, 7.0, 2.2)
		_draw_extruded_prop(mullion, 0.93, rail, rail.darkened(0.3), null, Vector2.ZERO, 0.0, 0.30)
	else:
		# Jamb sides bridge the visual wall inset at all camera angles.
		# The narrow end caps are painted last to mask the tiny seating overlap.
		for frame in [jamb_a, jamb_b]:
			_draw_extruded_prop(frame, 1.0, frame_color, frame_color.darkened(0.25), EnvironmentVisual.WOOD)
		var geometry := integrated_door_geometry(visual_open_fraction)
		var hinge: Vector2 = geometry["hinge"]
		var angle: float = geometry["angle"]
		var leaf: Rect2 = geometry["leaf"]
		_draw_extruded_prop(leaf, DOOR_LEAF_HEIGHT, Color("#947453"), Color("#a18a70"), EnvironmentVisual.WOOD, hinge, angle)
		var handle := hinge + (Vector2(3.4, start + span - 7.0) - hinge).rotated(angle)
		var handle_end := handle + Vector2(0.0, -5.0).rotated(angle)
		draw_line(_prop_top(handle,0.50), _prop_top(handle_end,0.50), Color("#c5c7c4"), 2.0, true)
		draw_circle(_prop_top(handle,0.50), 1.5, Color("#555b5d"))
		for y in [0.22,0.73]:
			var hinge_mark := Rect2(hinge.x-1.1,hinge.y-1.5,2.2,3.0)
			_draw_extruded_prop(hinge_mark,float(y)+0.035,Color("#969b99"),Color("#606462"),null,Vector2.ZERO,0.0,float(y))
	# Recessed jambs and narrow caps, not opaque boxes over the wall.
	for bounds in [jamb_a, jamb_b]:
		var p: Vector2 = bounds.position
		var q: Vector2 = bounds.end
		var trim := PackedVector2Array([_prop_top(p, 1.0), _prop_top(Vector2(q.x, p.y), 1.0), _prop_top(q, 1.0), _prop_top(Vector2(p.x, q.y), 1.0)])
		draw_colored_polygon(trim, frame_color)
		var outline := trim.duplicate()
		outline.append(trim[0])
		draw_polyline(outline,frame_color.darkened(0.30),0.8,true)
	if locked:
		draw_circle(_prop_top(Vector2.ZERO, 0.93), 2.6, Color("#e9b76c"))


func _draw() -> void:
	if legacy_render_suspended:
		return
	if integrated:
		if not _uses_shared_opening():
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
