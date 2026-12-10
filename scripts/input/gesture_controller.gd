extends RefCounted
# One owner per contact sequence. The scene supplies route/camera callbacks;
# this controller never stores a scene reference or mutates saved plans.
const NO_POINTER := -2
const MOUSE_POINTER := -1
var pointer_owner: int = NO_POINTER
var ignored_touches: Dictionary = {}
var map_touches: Dictionary = {}
# Quick shortcuts are recognized only on empty-map touch sequences.
const QUICK_TAP_MS := 300
const QUICK_TAP_SLOP := 14.0
const QUICK_ZOOM := 2.0
var shortcut_starts: Dictionary = {}
var shortcut_started_ms := 0
var shortcut_max_fingers := 0
var shortcut_eligible := false
var triple_tap_pending := false
var previous_map_tap_ms := -10000
var previous_map_tap_position := Vector2.ZERO
var camera_gesture := false
# A second finger during a route edit cancels it and owns the entire touch sequence.
var route_cancel_lock := false
var target_tap_pending := false
var target_tap_start := Vector2.ZERO
var mouse_camera_pan := false
var mouse_pan_previous := Vector2.ZERO
var mouse_pan_start := Vector2.ZERO
var mouse_pan_travel := 0.0


func _map_touch_pressed(host, index: int, position_on_screen: Vector2) -> void:
	if map_touches.has(index) or ignored_touches.has(index) or pointer_owner == MOUSE_POINTER or mouse_camera_pan:
		return
	if not ignored_touches.is_empty() or map_touches.size() >= 2:
		if ignored_touches.is_empty() and map_touches.size() == 2 and shortcut_eligible and camera_gesture and not route_cancel_lock and Time.get_ticks_msec() - shortcut_started_ms <= QUICK_TAP_MS:
			map_touches[index] = position_on_screen
			shortcut_starts[index] = position_on_screen
			shortcut_max_fingers = 3
			triple_tap_pending = true
		else:
			# Extra contacts belong to this sequence, never the HUD or next edit.
			ignored_touches[index] = true
			shortcut_eligible = false
			previous_map_tap_ms = -10000
		return
	if map_touches.is_empty():
		shortcut_starts.clear()
		shortcut_started_ms = Time.get_ticks_msec()
		shortcut_max_fingers = 0
		shortcut_eligible = false
		triple_tap_pending = false
	map_touches[index] = position_on_screen
	shortcut_starts[index] = position_on_screen
	shortcut_max_fingers = maxi(shortcut_max_fingers, map_touches.size())
	if route_cancel_lock:
		return
	if map_touches.size() == 2:
		if host.gesture_candidate and host.gesture_look and not host.is_drawing_route and pointer_owner >= 0:
			# The primary finger retains its aim gesture. The secondary touch is
			# a mode modifier, not a new target or a camera gesture.
			host._cycle_gesture_aim()
			return
		var cancel_edit: bool = host.gesture_candidate and pointer_owner >= 0
		host._cancel_route_gesture()
		target_tap_pending = false
		if cancel_edit:
			route_cancel_lock = true
			camera_gesture = false
			host._update_status("ROUTE EDIT CANCELLED")
		else:
			camera_gesture = true
		return
	if not host.command_mode.is_empty():
		previous_map_tap_ms = -10000
		target_tap_pending = true
		target_tap_start = position_on_screen
		return
	host._begin_route_gesture(position_on_screen)
	if host.gesture_candidate:
		previous_map_tap_ms = -10000
		pointer_owner = index
	else:
		camera_gesture = true
		shortcut_eligible = true


func _map_touch_dragged(host, index: int, position_on_screen: Vector2) -> void:
	if not map_touches.has(index):
		return
	var old_position: Vector2 = map_touches[index]
	var touch_start: Vector2 = shortcut_starts.get(index, old_position)
	if position_on_screen.distance_to(touch_start) > QUICK_TAP_SLOP:
		shortcut_eligible = false
		previous_map_tap_ms = -10000
	if triple_tap_pending:
		map_touches[index] = position_on_screen
		return
	if route_cancel_lock:
		map_touches[index] = position_on_screen
		return
	if map_touches.size() == 2 and camera_gesture:
		var other_index: int = -1
		for key in map_touches:
			if int(key) != index:
				other_index = int(key)
				break
		var other: Vector2 = map_touches[other_index]
		var old_center := (old_position + other) * 0.5
		var new_center := (position_on_screen + other) * 0.5
		var old_distance := old_position.distance_to(other)
		var new_distance := position_on_screen.distance_to(other)
		map_touches[index] = position_on_screen
		host._zoom_camera_at(new_distance / maxf(old_distance, 1.0), old_center, new_center)
		return
	map_touches[index] = position_on_screen
	if target_tap_pending and target_tap_start.distance_to(position_on_screen) > host.DRAG_START_THRESHOLD:
		target_tap_pending = false
		camera_gesture = true
	if camera_gesture:
		host._camera_pan(position_on_screen - old_position)
	elif index == pointer_owner:
		host._update_route_gesture(position_on_screen)


func _map_touch_released(host, index: int, position_on_screen: Vector2, canceled: bool) -> void:
	if ignored_touches.has(index):
		ignored_touches.erase(index)
		_finish_sequence_if_idle()
		return
	if not map_touches.has(index):
		return
	var touch_start: Vector2 = shortcut_starts.get(index, position_on_screen)
	if canceled or position_on_screen.distance_to(touch_start) > QUICK_TAP_SLOP:
		shortcut_eligible = false
		previous_map_tap_ms = -10000
	map_touches.erase(index)
	if triple_tap_pending:
		if map_touches.is_empty():
			var should_toggle := shortcut_eligible and Time.get_ticks_msec() - shortcut_started_ms <= QUICK_TAP_MS
			triple_tap_pending = false
			shortcut_eligible = false
			camera_gesture = false
			previous_map_tap_ms = -10000
			if should_toggle:
				host._on_pause_pressed()
		return
	if route_cancel_lock:
		_finish_sequence_if_idle()
		return
	if canceled:
		# OS cancellation invalidates the whole sequence, even if it is not
		# the primary contact. No partially completed gesture can commit.
		host._cancel_route_gesture()
		target_tap_pending = false
		camera_gesture = false
		route_cancel_lock = true
		_finish_sequence_if_idle()
		return
	if index == pointer_owner:
		var aim_release: bool = host.gesture_look
		host._handle_pointer_release(position_on_screen, canceled)
		if aim_release and (not map_touches.is_empty() or not ignored_touches.is_empty()):
			# A modifier finger still held after committing must not pan or
			# begin another gesture until every owned finger is released.
			route_cancel_lock = true
			camera_gesture = false
	elif target_tap_pending and not camera_gesture and not canceled and not host.command_mode.is_empty():
		host._handle_facing_tap(host._screen_to_world(position_on_screen))
	target_tap_pending = false
	if map_touches.is_empty():
		if shortcut_eligible and shortcut_max_fingers == 1 and Time.get_ticks_msec() - shortcut_started_ms <= QUICK_TAP_MS:
			if host._try_map_object_tap(position_on_screen):
				previous_map_tap_ms = -10000
			else:
				_register_map_tap(host, position_on_screen)
		else:
			previous_map_tap_ms = -10000
		shortcut_eligible = false
		camera_gesture = false
	_finish_sequence_if_idle()


func _register_map_tap(host, position_on_screen: Vector2) -> void:
	var now := Time.get_ticks_msec()
	if now - previous_map_tap_ms <= QUICK_TAP_MS and previous_map_tap_position.distance_to(position_on_screen) <= 40.0:
		var target_zoom: float = host.INITIAL_CAMERA_ZOOM if host.map_camera.zoom.x > (host.INITIAL_CAMERA_ZOOM + host.control_preferences.quick_zoom) * 0.5 else host.control_preferences.quick_zoom
		host._zoom_camera_at(target_zoom / host.map_camera.zoom.x, position_on_screen, position_on_screen)
		previous_map_tap_ms = -10000
	else:
		previous_map_tap_ms = now
		previous_map_tap_position = position_on_screen


func _input(host, event: InputEvent) -> void:
	# Reserve the second finger during an active edit, including over HUD.
	# After cancellation, consume further touches until all owned fingers lift.
	if event is InputEventScreenTouch and event.pressed and (route_cancel_lock or triple_tap_pending or not ignored_touches.is_empty() or not map_touches.is_empty()):
		_map_touch_pressed(host, event.index, event.position)
		host.get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch and not event.pressed and (map_touches.has(event.index) or ignored_touches.has(event.index)):
		_map_touch_released(host, event.index, event.position, event.canceled)
		host.get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and (map_touches.has(event.index) or ignored_touches.has(event.index)):
		_map_touch_dragged(host, event.index, event.position)
		host.get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		if pointer_owner == MOUSE_POINTER:
			host._handle_pointer_release(event.position, false)
			host.get_viewport().set_input_as_handled()
		elif mouse_camera_pan:
			if mouse_pan_travel <= QUICK_TAP_SLOP and mouse_pan_start.distance_to(event.position) <= QUICK_TAP_SLOP:
				host._try_map_object_tap(event.position)
			mouse_camera_pan = false
			host.get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if pointer_owner == MOUSE_POINTER:
			host._update_route_gesture(event.position)
			host.get_viewport().set_input_as_handled()
		elif mouse_camera_pan:
			mouse_pan_travel += event.position.distance_to(mouse_pan_previous)
			host._camera_pan(event.position - mouse_pan_previous)
			mouse_pan_previous = event.position
			host.get_viewport().set_input_as_handled()


func _unhandled_input(host, event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_map_touch_pressed(host, event.index, event.position)
		else:
			_map_touch_released(host, event.index, event.position, event.canceled)
	elif event is InputEventScreenDrag:
		_map_touch_dragged(host, event.index, event.position)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and map_touches.is_empty() and ignored_touches.is_empty():
		if event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and pointer_owner == NO_POINTER:
			host._zoom_camera_at(1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.15, event.position, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed and pointer_owner == NO_POINTER:
				if not host.command_mode.is_empty():
					host._handle_facing_tap(host._screen_to_world(event.position))
					return
				host._begin_route_gesture(event.position)
				if host.gesture_candidate:
					pointer_owner = MOUSE_POINTER
				else:
					mouse_camera_pan = true
					mouse_pan_previous = event.position
					mouse_pan_start = event.position
					mouse_pan_travel = 0.0
			elif not event.pressed:
				if pointer_owner == MOUSE_POINTER:
					host._handle_pointer_release(event.position, false)
				elif mouse_camera_pan and mouse_pan_travel <= QUICK_TAP_SLOP and mouse_pan_start.distance_to(event.position) <= QUICK_TAP_SLOP:
					host._try_map_object_tap(event.position)
				mouse_camera_pan = false
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if pointer_owner == MOUSE_POINTER:
			host._update_route_gesture(event.position)
		elif mouse_camera_pan:
			mouse_pan_travel += event.position.distance_to(mouse_pan_previous)
			host._camera_pan(event.position - mouse_pan_previous)
			mouse_pan_previous = event.position

func _finish_sequence_if_idle() -> void:
	if map_touches.is_empty():
		camera_gesture = false
		route_cancel_lock = not ignored_touches.is_empty()


func interrupt(host) -> void:
	# Focus loss / app suspend may never deliver releases for held contacts.
	# Drop only transient input, not the committed plan or simulation pause.
	map_touches.clear()
	ignored_touches.clear()
	shortcut_starts.clear()
	shortcut_started_ms = 0
	shortcut_max_fingers = 0
	shortcut_eligible = false
	triple_tap_pending = false
	previous_map_tap_ms = -10000
	camera_gesture = false
	route_cancel_lock = false
	target_tap_pending = false
	mouse_camera_pan = false
	pointer_owner = NO_POINTER
	host._cancel_route_gesture()
