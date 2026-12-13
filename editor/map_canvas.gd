extends Control
## Blueprint canvas for authors, not production game graphics.
const Document = preload("res://game/maps/map_document.gd")
const Authoring = preload("res://editor/map_authoring.gd")
signal changed(message: String)
signal selected_item(item: Dictionary)
var model = Authoring.new()
var tool := "Select"
var snap_enabled := true
var thickness := 0.20
var wall_height := 2.60
var opening_width := 0.90
var prop_height := 0.75
var asset_id := ""
var selected_id := ""
var _pointer := -2
var _touches := {}
var _touch_cancelled := false
var _start := Vector2.ZERO
var _end := Vector2.ZERO
const ALL_CHANNELS := {"movement": true, "vision": true, "cover": true}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	resized.connect(queue_redraw)

func _scale() -> float:
	var bounds := Document.rect(model.data["bounds_m"])
	return maxf(1.0, minf((size.x - 40.0) / bounds.size.x, (size.y - 40.0) / bounds.size.y))

func _origin() -> Vector2:
	var bounds := Document.rect(model.data["bounds_m"])
	return (size - bounds.size * _scale()) * 0.5 - bounds.position * _scale()

func _screen(p: Vector2) -> Vector2:
	return _origin() + p * _scale()

func _world(p: Vector2) -> Vector2:
	var result := (p - _origin()) / _scale()
	if snap_enabled:
		result = result.snapped(Vector2(0.1, 0.1))
	return result

func _box(area: Rect2) -> Rect2:
	return Rect2(_screen(area.position), area.size * _scale())

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#16212b"))
	var bounds := Document.rect(model.data["bounds_m"])
	draw_rect(_box(bounds), Color("#21323d"))
	for i in range(ceili(bounds.position.x), floori(bounds.end.x) + 1):
		draw_line(_screen(Vector2(i, bounds.position.y)), _screen(Vector2(i, bounds.end.y)), Color("#344753"))
	for i in range(ceili(bounds.position.y), floori(bounds.end.y) + 1):
		draw_line(_screen(Vector2(bounds.position.x, i)), _screen(Vector2(bounds.end.x, i)), Color("#344753"))
	draw_rect(_box(bounds), Color("#899ca8"), false, 1.0)
	var font := ThemeDB.fallback_font
	for room in model.data["rooms"]:
		var area := _box(Document.rect(room["rect_m"]))
		draw_rect(area, Color("#304c59"))
		draw_rect(area, Color("#f5c77a") if room["id"] == selected_id else Color("#7696a4"), false, 2.0)
		draw_string(font, area.position + Vector2(6, 18), String(room["id"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d3e2e6"))
	for prop in model.data["props"]:
		var area := _box(Document.rect(prop["footprint_m"]))
		draw_rect(area, Color("#785d43"))
		draw_rect(area, Color("#f5c77a") if prop["id"] == selected_id else Color("#b5a189"), false, 2.0)
	for wall in model.data["walls"]:
		var a := Document.point(wall["a"])
		var direction := (Document.point(wall["b"]) - a).normalized()
		for span in Document.wall_spans(wall):
			draw_line(_screen(a + direction * span.x), _screen(a + direction * span.y), Color("#f5c77a") if wall["id"] == selected_id else Color("#d9e4eb"), maxf(2.0, float(wall["thickness_m"]) * _scale()))
		for opening in wall["openings"]:
			var start := float(opening["start_m"])
			var finish := start + float(opening["width_m"])
			draw_line(_screen(a + direction * start), _screen(a + direction * finish), Color("#f5c77a") if opening["id"] == selected_id else Color("#69c6ce"), 3.0 if opening["kind"] == "window" else 2.0)
	for spawn in model.data["spawns"]:
		var p := _screen(Document.point(spawn["position_m"]))
		var radius := float(spawn["radius_m"]) * _scale()
		var angle := deg_to_rad(float(spawn["facing_deg"]))
		draw_circle(p, radius, Color("#f5c77a") if spawn["id"] == selected_id else Color("#81d4a4"))
		draw_line(p, p + Vector2(sin(angle), -cos(angle)) * (radius + 8.0), Color.WHITE, 2.0)
	if _pointer != -2 and tool in ["Room", "Wall", "Prop"]:
		if tool == "Wall":
			draw_line(_screen(_start), _screen(_end), Color("#f5c77a"), maxf(2.0, thickness * _scale()))
		else:
			draw_rect(Rect2(_screen(_start), (_end - _start) * _scale()).abs(), Color("#f5c77a"), false, 2.0)
	draw_string(font, Vector2(10, 20), "1 grid square = 1 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("#d3e2e6"))

func _pick(p: Vector2) -> Dictionary:
	var tolerance := maxf(0.12, 12.0 / _scale())
	for spawn in model.data["spawns"]:
		if p.distance_to(Document.point(spawn["position_m"])) <= maxf(tolerance, float(spawn["radius_m"])):
			return spawn
	for wall in model.data["walls"]:
		var a := Document.point(wall["a"])
		var b := Document.point(wall["b"])
		var nearest := Geometry2D.get_closest_point_to_segment(p, a, b)
		if p.distance_to(nearest) > maxf(tolerance, float(wall["thickness_m"]) * 0.5):
			continue
		var d := a.distance_to(nearest)
		for opening in wall["openings"]:
			if d >= float(opening["start_m"]) and d <= float(opening["start_m"]) + float(opening["width_m"]):
				return opening
		return wall
	for prop in model.data["props"]:
		if Document.rect(prop["footprint_m"]).has_point(p):
			return prop
	for room in model.data["rooms"]:
		if Document.rect(room["rect_m"]).has_point(p):
			return room
	return {}

func select_at(p: Vector2) -> void:
	var item := _pick(p)
	selected_id = String(item.get("id", ""))
	selected_item.emit(item.duplicate(true))
	queue_redraw()

func clear_selection() -> void:
	selected_id = ""
	selected_item.emit({})
	queue_redraw()

func cancel_gesture() -> void:
	_pointer = -2
	queue_redraw()

func _place_opening(p: Vector2) -> bool:
	var nearest_id := ""
	var center := 0.0
	var distance := maxf(0.25, 14.0 / _scale())
	for wall in model.data["walls"]:
		var a := Document.point(wall["a"])
		var b := Document.point(wall["b"])
		var nearest := Geometry2D.get_closest_point_to_segment(p, a, b)
		var current := nearest.distance_to(p)
		if current <= distance:
			distance = current
			nearest_id = String(wall["id"])
			center = a.distance_to(nearest)
	return model.add_opening(nearest_id, center, opening_width, 1.0 if tool == "Window" else 2.1, 0.9 if tool == "Window" else 0.0, "window" if tool == "Window" else "doorway")

func _finish(p: Vector2) -> void:
	var ok := false
	match tool:
		"Select":
			select_at(p)
			return
		"Room":
			ok = model.add_room(_start, p)
		"Wall":
			ok = model.add_wall(_start, p, thickness, wall_height, ALL_CHANNELS)
		"Doorway", "Window":
			ok = _place_opening(p)
		"Prop":
			ok = model.add_prop(_start, p, asset_id, prop_height, ALL_CHANNELS)
		"Spawn":
			ok = model.add_spawn(p, 0.30, 0.0)
	clear_selection()
	changed.emit("Edit accepted." if ok else model.error)

func _gui_input(event: InputEvent) -> void:
	# Native touch and real mouse are exclusive; ignore synthesized duplicates.
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventScreenTouch:
		if event.canceled or not event.pressed:
			_touches.erase(event.index)
			if _pointer == event.index:
				_pointer = -2
				if not event.canceled and not _touch_cancelled:
					_finish(_world(event.position))
			if _touches.is_empty():
				_touch_cancelled = false
		else:
			_touches[event.index] = true
			if _touches.size() == 1 and _pointer == -2 and not _touch_cancelled:
				_pointer = event.index
				_start = _world(event.position)
				_end = _start
			else:
				_touch_cancelled = true
				cancel_gesture()
		accept_event()
	elif event is InputEventScreenDrag and _pointer == event.index:
		_end = _world(event.position)
		accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed and _pointer == -2 and _touches.is_empty():
			_pointer = -1
			_start = _world(event.position)
			_end = _start
		elif not event.pressed and _pointer == -1:
			_pointer = -2
			_finish(_world(event.position))
		accept_event()
	elif event is InputEventMouseMotion and _pointer == -1:
		_end = _world(event.position)
	queue_redraw()
