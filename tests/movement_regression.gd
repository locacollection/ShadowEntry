extends SceneTree

var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		print("FAIL: " + description)
	else:
		print("PASS: " + description)

func _touch(index: int, pos: Vector2, pressed: bool) -> InputEventScreenTouch:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = pos
	e.pressed = pressed
	return e

func _drag(index: int, pos: Vector2) -> InputEventScreenDrag:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = pos
	return e

func _legacy_game():
	var game = load("res://scenes/main.tscn").instantiate()
	game.legacy_test_map = true
	return game

func _batch_probe(shape: Shape2D, center: Vector2) -> PhysicsShapeQueryParameters2D:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.collision_mask = 1
	query.transform = Transform2D(0.0, center)
	return query


func _run() -> void:
	var game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	if not game.is_paused:
		game._on_pause_pressed()
	var start: Vector2 = game.operative.global_position
	game._begin_route_gesture(root.get_canvas_transform() * start)
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	game._finish_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	var route: Array[Vector2] = game.planned_route.duplicate()
	_check(route.size() < 2 or route.back().x < 66.0, "Blocked segment cannot cross partition")
	# Validate clearance and recovery without committing an invalid segment.
	game.planned_route.clear()
	game._begin_route_gesture(root.get_canvas_transform() * start)
	game._update_route_gesture(root.get_canvas_transform() * Vector2(10, -145))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	var blocked_end: Vector2 = game.draft_route.back()
	_check(blocked_end.x <= 52.1, "Swept actor radius keeps clearance from wall")
	game._update_route_gesture(root.get_canvas_transform() * Vector2(10, 70))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, 70))
	game._finish_route_gesture(root.get_canvas_transform() * Vector2(150, 70))
	_check(game.planned_route.size() >= 2 and game.planned_route.back().distance_to(Vector2(150, 70)) < 1.0, "Drag can recover and go around wall")
	# Continuous touch stays beyond the wall while moving parallel to it.
	game.planned_route.clear()
	game._begin_route_gesture(root.get_canvas_transform() * start)
	game._update_route_gesture(root.get_canvas_transform() * Vector2(0, -145))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	var wall_contact: Vector2 = game.draft_route.back()
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -95))
	var down: Vector2 = game.draft_route.back()
	_check(down.y > wall_contact.y + 35.0 and down.x <= 52.1, "Drag parallel down while finger stays behind partition")
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -195))
	var up: Vector2 = game.draft_route.back()
	_check(up.y < down.y - 80.0 and up.x <= 52.1, "Drag parallel up while finger stays behind partition")
	game._update_route_gesture(root.get_canvas_transform() * Vector2(220, -195))
	var pressed: Vector2 = game.draft_route.back()
	_check(absf(pressed.y - up.y) < 1.5 and pressed.x <= 52.1, "Pushing straight into wall does not invent a detour")
	game._update_route_gesture(root.get_canvas_transform() * Vector2(35, -195))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(35, -10))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -10))
	game._finish_route_gesture(root.get_canvas_transform() * Vector2(150, -10))
	_check(game.planned_route.back().distance_to(Vector2(150, -10)) < 1.0, "Same gesture can continue around open wall end")
	var clear_segments := true
	for i in range(1, game.planned_route.size()):
		var from: Vector2 = game.planned_route[i - 1]
		var to: Vector2 = game.planned_route[i]
		var checked: Vector2 = game.route_validator.reachable_endpoint(game.get_world_2d().direct_space_state, from, to)
		if checked.distance_to(to) > 0.1:
			clear_segments = false
	_check(clear_segments, "Every committed sliding segment preserves collision clearance")
	# Two intersecting outer walls must still stop drawing at the closed corner.
	game.planned_route.clear()
	game._begin_route_gesture(root.get_canvas_transform() * start)
	game._update_route_gesture(root.get_canvas_transform() * Vector2(-400, -250))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(-500, -250))
	game._update_route_gesture(root.get_canvas_transform() * Vector2(-500, -400))
	var corner: Vector2 = game.draft_route.back()
	_check(corner.x >= -432.1 and corner.y >= -282.1 and corner.y < -274.0, "Sliding stops at a closed corner")
	game._update_route_gesture(root.get_canvas_transform() * Vector2(-550, -450))
	_check(game.draft_route.back().distance_to(corner) < 2.0, "Continuing into closed corner cannot escape through wall")
	game._cancel_route_gesture()
	# Reset using a fresh scene to isolate gesture cases.
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	if not game.is_paused:
		game._on_pause_pressed()
	start = game.operative.global_position
	var a: Vector2 = root.get_canvas_transform() * start
	var b: Vector2 = root.get_canvas_transform() * (start + Vector2(90, 0))
	game._unhandled_input(_touch(0, a, true))
	game._unhandled_input(_drag(1, b))
	_check(game.planned_route.is_empty(), "Unowned finger cannot draw route")
	game._unhandled_input(_touch(1, b, false))
	game._unhandled_input(_drag(0, b))
	game._unhandled_input(_touch(0, b, false))
	_check(game.planned_route.size() >= 2, "Owner can draw and release valid route")
	if game.planned_route.size() >= 2:
		var old: Array[Vector2] = game.planned_route.duplicate()
		var end: Vector2 = root.get_canvas_transform() * old.back()
		game._unhandled_input(_touch(2, end, true))
		game._unhandled_input(_drag(2, root.get_canvas_transform() * (old.back() + Vector2(0, 80))))
		game._unhandled_input(_touch(2, root.get_canvas_transform() * (old.back() + Vector2(0, 80)), false))
		_check(game.planned_route.size() > old.size() and game.planned_route.slice(0, old.size()) == old, "Waypoint extension preserves existing route prefix")
		var committed: Array[Vector2] = game.planned_route.duplicate()
		game._unhandled_input(_touch(3, a, true))
		game._unhandled_input(_drag(3, b + Vector2(0, 80)))
		var cancel := _touch(3, b, false)
		cancel.canceled = true
		game._unhandled_input(cancel)
		_check(game.planned_route == committed, "Canceled gesture restores previous route")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	if not game.is_paused:
		game._on_pause_pressed()
	var actor: TacticalOperative = game.operative
	start = actor.global_position
	# Short segments exercise dense free-angle routes; their corners must not be skipped.
	var path: Array[Vector2] = [start, start + Vector2(0, -48), start + Vector2(36, -48), start + Vector2(36, -18)]
	game.planned_route = path.duplicate()
	actor.set_planned_route(path)
	game._refresh_route()
	game._on_pause_pressed()
	await physics_frame
	await physics_frame
	_check(not game.is_paused, "Route resumes before rotation test")
	_check(actor.facing_direction.angle_to(Vector2.RIGHT) < PI * 0.49 and actor.facing_direction.angle_to(Vector2.RIGHT) > 0.001, "Facing turns gradually rather than snapping")
	for i in range(35):
		await physics_frame
	_check(game.route_line.get_point_count() > 0 and game.to_global(game.route_line.get_point_position(0)).distance_to(actor.global_position) < 5.0, "Visible remaining route starts at current actor position")
	game._on_pause_pressed()
	var stopped := actor.global_position
	for i in range(6):
		await physics_frame
	_check(actor.global_position.distance_to(stopped) < 0.1, "Pause preserves actor location")
	game._on_pause_pressed()
	for i in range(240):
		if not actor.route_executing:
			break
		await physics_frame
	await process_frame
	_check(not actor.route_executing and actor.global_position.distance_to(path.back()) < 1.0, "Route finishes at precise destination")
	_check(game.route_line.get_point_count() == 0, "Completed route disappears")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	if not game.is_paused:
		game._on_pause_pressed()
	actor = game.operative
	start = actor.global_position
	path = [start, start + Vector2(120, 0), start + Vector2(220, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	# The command API must exist before testing runtime behavior.
	var supported: bool = game.has_method("set_waypoint_facing")
	_check(supported, "Waypoint-facing command API available")
	if supported:
		var accepted: bool = game.call("set_waypoint_facing", 0, "fixed_direction", Vector2.UP)
		_check(accepted, "Fixed facing command accepted on route origin")
		accepted = game.call("set_waypoint_facing", 1, "look_at_point", start + Vector2(120, 130))
		_check(accepted, "World-point command accepted on future waypoint")
		_check(not game.call("set_waypoint_facing", 99, "fixed_direction", Vector2.UP), "Invalid waypoint rejected")
		game._on_pause_pressed()
		for i in range(30):
			await physics_frame
		_check(actor.global_position.x > start.x + 10.0 and actor.facing_direction.dot(Vector2.UP) > 0.98, "Fixed facing independent of walking direction")
		for i in range(65):
			await physics_frame
		var target_dir := (start + Vector2(120, 130) - actor.global_position).normalized()
		_check(actor.global_position.x > start.x + 120.0 and actor.facing_direction.dot(target_dir) > 0.96, "Future waypoint switches to world-point tracking")
		for i in range(180):
			if not actor.route_executing:
				break
			await physics_frame
		_check(actor.global_position.distance_to(path.back()) < 1.0, "Facing commands preserve route destination")
	else:
		_check(false, "Fixed facing independent of walking direction")
		_check(false, "Future waypoint switches to world-point tracking")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	_check(not game.is_paused, "Game starts in live mode")
	var labels: Array[String] = []
	for node in game.find_children("*", "Button", true, false):
		labels.append(node.text)
	_check(not labels.has("EXECUTE ROUTE") and not labels.has("LOOK DIR") and not labels.has("FIXED") and not labels.has("LOOK AT POINT"), "No global execute or facing buttons")
	if not game.is_paused:
		a = root.get_canvas_transform() * start
		b = root.get_canvas_transform() * (start + Vector2(160, 0))
		game._unhandled_input(_touch(0, a, true))
		game._unhandled_input(_drag(0, b))
		game._unhandled_input(_touch(0, b, false))
		_check(actor.route_executing, "Released live route starts automatically")
		for i in range(18):
			await physics_frame
		_check(actor.global_position.x > start.x + 5.0, "Actor moves without execute button")
		if game.planned_route.size() >= 2:
			var future: Vector2 = game.planned_route.back()
			var edited := future + Vector2(0, -75)
			a = root.get_canvas_transform() * future
			b = root.get_canvas_transform() * edited
			game._unhandled_input(_touch(0, a, true))
			game._unhandled_input(_drag(0, b))
			game._unhandled_input(_touch(0, b, false))
			_check(game.is_paused and actor.execution_paused and game.planned_route.back().distance_to(edited) < 1.0, "Moving route extension auto-pauses and saves plan")
			a = root.get_canvas_transform() * edited
			game._unhandled_input(_touch(0, a, true))
			game._unhandled_input(_touch(0, a, false))
			_check(game.has_method("has_open_waypoint_menu") and game.call("has_open_waypoint_menu"), "Waypoint tap opens contextual command menu")
		else:
			_check(false, "Moving route extension auto-pauses and saves plan")
		if not game.is_paused:
			game._on_pause_pressed()
		var frozen := actor.global_position
		for i in range(10):
			await physics_frame
		_check(actor.global_position.distance_to(frozen) < 0.1, "Pause stops live movement")
		game._on_pause_pressed()
		for i in range(200):
			if not actor.route_executing:
				break
			await physics_frame
		_check(not actor.route_executing, "Resume completes remaining live route")
	else:
		_check(false, "Released live route starts automatically")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(60, 0), start + Vector2(150, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	var duration_supported: bool = actor.has_method("get_look_hold_remaining")
	_check(duration_supported, "Look command exposes remaining hold time")
	if duration_supported:
		_check(game.call("set_waypoint_facing", 1, "look_direction", Vector2.UP, 1.0), "Custom look duration accepted")
		game._on_pause_pressed()
		for i in range(150):
			if actor.call("get_look_hold_remaining") > 0.0 and actor.facing_direction.dot(Vector2.UP) > 0.9999:
				break
			await physics_frame
		var held := actor.global_position
		_check(held.distance_to(path[1]) < 0.2 and actor.call("get_look_hold_remaining") > 0.8, "Look hold starts at waypoint after turn")
		for i in range(18):
			await physics_frame
		_check(actor.global_position.distance_to(held) < 0.1 and actor.facing_mode == "look_direction", "Actor holds selected heading for configured duration")
		game._on_pause_pressed()
		var time_left: float = actor.call("get_look_hold_remaining")
		for i in range(12):
			await physics_frame
		_check(absf(float(actor.call("get_look_hold_remaining")) - time_left) < 0.001, "Pause freezes look duration")
		game._on_pause_pressed()
		for i in range(240):
			if not actor.route_executing:
				break
			await physics_frame
		_check(not actor.route_executing and actor.global_position.distance_to(path.back()) < 1.0, "Movement resumes after look duration")
	else:
		_check(false, "Actor holds selected heading for configured duration")
	_check(absf(actor.move_speed - 145.92) < 0.01, "Reference walking speed converted to map units")
	_check(absf(float(actor.get("facing_fov_degrees")) - 90.0) < 0.01, "Facing overlay uses reference angular width")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(60, 0), start + Vector2(120, 0), start + Vector2(180, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	var has_overlay: bool = game.has_method("get_waypoint_markers")
	_check(has_overlay, "Waypoint marker data is available")
	if has_overlay:
		game.set_waypoint_facing(1, "look_direction", Vector2.UP, 1.0)
		game.set_waypoint_facing(2, "fixed_direction", Vector2.DOWN)
		var world_target := start + Vector2(150, -65)
		game.set_waypoint_facing(3, "look_at_point", world_target)
		var markers: Array = game.get_waypoint_markers()
		_check(markers.size() == 3, "Each assigned command has a separate waypoint marker")
		if markers.size() == 3:
			_check(markers[0]["origin"] == path[1] and markers[0]["target"] == path[1] + Vector2.UP * 70.0, "Look arrow starts at exact command waypoint")
			_check(markers[1]["mode"] == "fixed_direction" and markers[1]["target"] == path[2] + Vector2.DOWN * 70.0, "Fixed arrow shows planned direction")
			_check(markers[2]["mode"] == "look_at_point" and markers[2]["target"] == world_target, "Point command displays exact world target")
		_check(game.waypoint_overlay.z_index > game.route_line.z_index and game.waypoint_overlay.markers.size() == 3, "Markers render above route and floor")
		var hit: Dictionary = game._anchor_at(path[2] + Vector2(3, 2), 38.0)
		_check(hit.get("index", -1) == 2 and not hit.get("insert", true), "Tap near command selects existing waypoint")
	# C5: visible path vertices, ordered command badges, contextual editing, hold feedback.
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(45, 0), start + Vector2(90, 0), start + Vector2(135, 0), start + Vector2(180, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	game.set_waypoint_facing(1, "look_direction", Vector2.UP, 1.0)
	game.set_waypoint_facing(3, "fixed_direction", Vector2.DOWN)
	var c5_supported: bool = game.has_method("get_node_hud") and game.has_method("remove_waypoint_command")
	_check(c5_supported, "Node HUD and contextual command editing APIs exist")
	if c5_supported:
		var nodes: Array = game.call("get_node_hud")
		_check(nodes.size() == 4 and nodes[0]["mode"] == "look_direction" and nodes[1]["mode"] == "" and nodes[3]["endpoint"], "All route nodes have distinct HUD records")
		var ordered: Array = game.get_waypoint_markers()
		_check(ordered.size() == 2 and ordered[0]["sequence"] == 1 and ordered[1]["sequence"] == 2, "Assigned action badges are numbered in execution order")
		a = root.get_canvas_transform() * path[1]
		game._unhandled_input(_touch(0, a, true))
		game._process(0.12)
		_check(game.waypoint_overlay.hold_feedback.get("progress", 0.0) > 0.0 and game.waypoint_overlay.hold_feedback.get("progress", 1.0) < 1.0, "Hold ring reports partial progress")
		game._process(0.4)
		b = root.get_canvas_transform() * (path[1] + Vector2(0, -96))
		game._unhandled_input(_drag(0, b))
		_check(game.waypoint_overlay.preview.get("origin") == path[1] and game.waypoint_overlay.preview.get("target", Vector2.ZERO).distance_to(path[1] + Vector2(0, -96)) < 0.1, "Long press previews the intended waypoint direction")
		var cancel := _touch(0, b, false)
		cancel.canceled = true
		game._unhandled_input(cancel)
		_check(game.waypoint_overlay.hold_feedback.is_empty() and game.waypoint_overlay.preview.is_empty() and game.waypoint_facing.size() == 2, "Canceled hold clears preview without changing commands")
		a = root.get_canvas_transform() * path[1]
		game._unhandled_input(_touch(0, a, true))
		game._unhandled_input(_touch(0, a, false))
		_check(game.has_open_waypoint_menu() and game.context_menu.name == "WaypointRadialMenu", "Waypoint tap opens radial action HUD")
		_check(game.call("remove_waypoint_command", 1) and game.planned_route == path and game.waypoint_facing.size() == 1, "Removing action preserves route geometry")
		_check(game.get_waypoint_markers()[0]["sequence"] == 1, "Remaining commands renumber after removal")
	else:
		_check(false, "All route nodes have distinct HUD records")
		_check(false, "Assigned action badges are numbered in execution order")
		_check(false, "Hold ring reports partial progress")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(60, 0), start + Vector2(220, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	_check(game.default_look_duration == 0.0, "Default look command does not hold")
	game.set_waypoint_facing(1, "look_direction", Vector2.UP)
	_check(float(game.waypoint_facing[1]["duration"]) == 0.0, "Default command stores zero stationary duration")
	game._on_pause_pressed()
	for i in range(120):
		if actor.facing_mode == "look_direction":
			break
		await physics_frame
	var moving_start := actor.global_position
	var speed_at_look := actor.travel_speed
	var stopped_during_look := false
	for i in range(18):
		var previous := actor.global_position
		await physics_frame
		if actor.global_position.distance_to(previous) < 0.01:
			stopped_during_look = true
	_check(speed_at_look > 100.0 and not stopped_during_look and actor.global_position.x > moving_start.x + 30.0, "Normal look does not stop or reset walking speed")
	_check(actor.facing_direction.dot(Vector2.UP) > 0.98 and actor.get_look_hold_remaining() == 0.0, "Operator looks in command direction while walking")
	for i in range(240):
		if not actor.route_executing:
			break
		await physics_frame
	_check(not actor.route_executing and actor.global_position.distance_to(path.back()) < 1.0, "Moving look reaches original destination")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(60, 0), start + Vector2(180, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	# Invalid commands must not insert hidden samples or create undo entries.
	var invalid_anchor: Vector2 = path[0].lerp(path[1], 0.5)
	var before_invalid_history: int = game.plan_history.size()
	_check(not game._apply_at_anchor(invalid_anchor, false, "unknown_action", Vector2.UP) and game.planned_route == path, "Invalid action never inserts geometry")
	_check(not game._apply_at_anchor(invalid_anchor, false, "wait_code", Vector2(99, 0)) and game.waypoint_facing.is_empty() and game.plan_history.size() == before_invalid_history, "Invalid gate leaves actions and history unchanged")
	var supports_queue: bool = game.has_method("append_waypoint_action")
	_check(supports_queue, "Waypoint action queue API exists")
	if supports_queue:
		game.set_waypoint_facing(1, "look_direction", Vector2.UP, 0.3)
		_check(game.call("append_waypoint_action", 1, "look_direction", Vector2.DOWN, 0.4), "Second hold queues at same exact waypoint")
		_check(game.call("append_waypoint_action", 1, "fixed_direction", Vector2.LEFT, 0.0), "Final moving facing command queues after holds")
		_check(not game.call("append_waypoint_action", 1, "look_direction", Vector2.UP, 0.2), "Reject stacking after a continuous action")
		var stack_markers: Array = game.get_waypoint_markers()
		_check(stack_markers.size() == 1 and int(stack_markers[0].get("action_count", 0)) == 3, "HUD shows three actions on one point")
		_check(game.planned_route == path, "Stacking does not change route geometry")
		var registry = load("res://scripts/tactical/action_schema.gd")
		var stack_api = load("res://scripts/tactical/action_stack.gd")
		var original_stack: Dictionary = game.waypoint_facing[1].duplicate(true)
		var structural: Dictionary = stack_api.group_join(42, original_stack)
		_check(stack_api.detach_group(structural) == original_stack and stack_api.remove_personal(structural)["mode"] == "group_sync", "Structural detach preserves ordered personal queue")
		_check(stack_api.group_join(43, structural)["queued"].size() == 3 and game.waypoint_facing[1] == original_stack, "Replacing structural gate never nests waits or mutates original")
		_check(registry.describe(registry.make_action("wait_sync", Vector2(2, 0), 0.0)) == "SYNC C" and registry.is_automatic("wait_sync") and not registry.is_automatic("wait_code"), "Registry provides consistent wait labels and behavior")
		var max_stack: Dictionary = registry.make_action("wait_code", Vector2.ZERO, 0.0)
		for n in range(7):
			max_stack = stack_api.append_action(max_stack, registry.make_action("wait_code", Vector2(n, 0), 0.0))
		_check(max_stack["queued"].size() == 7 and stack_api.append_action(max_stack, registry.make_action("wait_code", Vector2.ZERO, 0.0)).is_empty(), "Action queue limit enforced without mutating original")
		game._on_pause_pressed()
		var saw_first := false
		var saw_second := false
		var stayed_at_point := true
		for i in range(220):
			await physics_frame
			if actor.facing_mode == "look_direction" and actor.get_look_hold_remaining() > 0.0:
				if actor.facing_value.dot(Vector2.UP) > 0.99:
					saw_first = true
				if actor.facing_value.dot(Vector2.DOWN) > 0.99:
					saw_second = saw_first
				if actor.global_position.distance_to(path[1]) > 0.2:
					stayed_at_point = false
			if actor.facing_mode == "fixed_direction":
				break
		_check(saw_first and saw_second and stayed_at_point, "Two holds execute sequentially at the same location")
		for i in range(30):
			await physics_frame
		_check(actor.global_position.x > path[1].x + 10.0 and actor.facing_direction.dot(Vector2.LEFT) > 0.98, "Final facing action resumes walking")
		for i in range(240):
			if not actor.route_executing:
				break
			await physics_frame
		_check(actor.global_position.distance_to(path.back()) < 1.0, "Action stack preserves final destination")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	_check(game.operator_roster.size() == 2, "Two independently registered operators")
	var first: TacticalOperative = game.operative
	var second: TacticalOperative = game.operator_roster[1]
	var first_start := first.global_position
	var second_start := second.global_position
	game._on_pause_pressed()
	var first_path: Array[Vector2] = [first_start, first_start + Vector2(65, 0), first_start + Vector2(155, 0)]
	game.planned_route = first_path.duplicate()
	game._refresh_route()
	game.set_waypoint_facing(1, "fixed_direction", Vector2.UP)
	_check(game.select_operative(second.name) and game.planned_route.is_empty(), "Selecting another operator opens independent route")
	var second_path: Array[Vector2] = [second_start, second_start + Vector2(150, 0)]
	game.planned_route = second_path.duplicate()
	game._refresh_route()
	game.set_waypoint_facing(0, "fixed_direction", Vector2.DOWN)
	_check(game.select_operative(first.name) and game.planned_route == first_path and game.waypoint_facing[1]["value"] == Vector2.UP, "Selection restores original path and action")
	var other_plan: Dictionary = game.get_operator_plan(second.name)
	_check(other_plan["points"] == second_path and other_plan["commands"][0]["value"] == Vector2.DOWN, "Other operator retains its own commands")
	_check(game.operator_plans[second.name].inactive_line.visible and game.operator_plans[second.name].inactive_line.get_point_count() == 2, "Inactive operator retains dim route")
	game._on_pause_pressed()
	for i in range(30):
		await physics_frame
	_check(first.global_position.x > first_start.x + 20.0 and second.global_position.x > second_start.x + 20.0, "Both operators execute independently after resume")
	_check(game.select_operative(second.name) and first.route_executing and second.route_executing, "Live selection does not interrupt either route")
	game._on_pause_pressed()
	var paused_first := first.global_position
	var paused_second := second.global_position
	for i in range(10):
		await physics_frame
	_check(first.global_position.distance_to(paused_first) < 0.1 and second.global_position.distance_to(paused_second) < 0.1, "Global pause freezes both operators")
	game._on_pause_pressed()
	for i in range(240):
		if not first.route_executing and not second.route_executing:
			break
		await physics_frame
	_check(first.global_position.distance_to(first_path.back()) < 1.0 and second.global_position.distance_to(second_path.back()) < 1.0, "Both operators reach independent destinations")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	path = [start, start + Vector2(55, 0), start + Vector2(190, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	var focus_target := start + Vector2(90, -105)
	game.set_waypoint_facing(1, "look_at_point", focus_target)
	_check(actor.get_active_focus_indicator().is_empty() and game.get_waypoint_markers().size() == 1, "Future point command is planned, not active")
	game._on_pause_pressed()
	for i in range(120):
		if actor.facing_mode == "look_at_point":
			break
		await physics_frame
	var focus: Dictionary = actor.get_active_focus_indicator()
	_check(game.get_waypoint_markers().is_empty() and focus.get("mode") == "look_at_point", "Consumed waypoint retains active focus indicator")
	_check(focus.get("origin") == actor.global_position and focus.get("target") == focus_target, "Runtime focus connects operator to original world target")
	var previous_focus_origin: Vector2 = actor.global_position
	for i in range(18):
		await physics_frame
	focus = actor.get_active_focus_indicator()
	_check(actor.global_position.distance_to(previous_focus_origin) > 20.0 and focus.get("origin") == actor.global_position and focus.get("target") == focus_target, "Active target line follows moving operator")
	var actual_tip: Vector2 = focus.get("actual_tip", Vector2.ZERO)
	_check((actual_tip - actor.global_position).normalized().dot(actor.facing_direction) > 0.9999, "Solid focus arrow reflects actual interpolated facing")
	game.select_operative(game.operator_roster[1].name)
	focus = actor.get_active_focus_indicator()
	_check(not focus.is_empty() and not focus.get("selected", true) and focus.get("target") == focus_target, "Inactive operator keeps dim runtime focus")
	game._on_pause_pressed()
	var frozen_focus: Dictionary = actor.get_active_focus_indicator()
	for i in range(12):
		await physics_frame
	_check(actor.get_active_focus_indicator() == frozen_focus, "Pause preserves active focus and heading")
	game._on_pause_pressed()
	for i in range(240):
		if not actor.route_executing:
			break
		await physics_frame
	_check(not actor.route_executing and actor.get_active_focus_indicator().get("target") == focus_target, "Persistent point focus survives route completion")
	var actor_only: Array[Vector2] = [actor.global_position]
	actor.assign_route(actor_only, {0: {"mode": "fixed_direction", "value": Vector2.DOWN, "duration": 0.0}})
	_check(actor.get_active_focus_indicator().get("mode") == "fixed_direction", "New command replaces runtime focus")
	actor.assign_route(actor_only, {0: {"mode": "follow_movement", "value": Vector2.ZERO, "duration": 0.0}})
	_check(actor.get_active_focus_indicator().is_empty(), "Follow movement clears previous focus indicator")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	game._on_pause_pressed()
	actor = game.operative
	start = actor.global_position
	path = [start, start + Vector2(100, 0)]
	game.planned_route = path.duplicate()
	game._refresh_route()
	var cam: Camera2D = game.map_camera
	var camera_before := cam.global_position
	var empty_screen := Vector2(850, 220)
	game._unhandled_input(_touch(0, empty_screen, true))
	game._unhandled_input(_drag(0, empty_screen + Vector2(100, 50)))
	game._unhandled_input(_touch(0, empty_screen + Vector2(100, 50), false))
	_check(cam.global_position.distance_to(camera_before) > 70.0 and game.planned_route == path, "Empty-map drag pans without modifying planned route")
	var zoom_before := cam.zoom.x
	var pinch_a := Vector2(500, 300)
	var pinch_b := Vector2(700, 300)
	var anchor_world: Vector2 = game._screen_to_world((pinch_a + pinch_b) * 0.5)
	game._unhandled_input(_touch(1, pinch_a, true))
	game._unhandled_input(_touch(2, pinch_b, true))
	game._unhandled_input(_drag(1, Vector2(450, 300)))
	game._unhandled_input(_drag(2, Vector2(750, 300)))
	_check(cam.zoom.x > zoom_before * 1.4, "Pinch apart zooms in")
	_check(game._screen_to_world(Vector2(600, 300)).distance_to(anchor_world) < 1.0, "Pinch preserves midpoint world anchor")
	game._unhandled_input(_drag(1, pinch_a))
	game._unhandled_input(_drag(2, pinch_b))
	_check(absf(cam.zoom.x - zoom_before) < 0.02, "Pinch together zooms out")
	game._unhandled_input(_touch(1, pinch_a, false))
	game._unhandled_input(_touch(2, pinch_b, false))
	_check(game.planned_route == path and game.pointer_owner == game.NO_POINTER, "Camera gesture never commits a route")
	game._reset_camera()
	_check(absf(cam.zoom.x - game.INITIAL_CAMERA_ZOOM) < 0.001 and cam.global_position.distance_to(actor.global_position) < 0.1, "Reset restores initial zoom and centers selected operator")
	var route_touch: Vector2 = root.get_canvas_transform() * start
	game._unhandled_input(_touch(3, route_touch, true))
	game._unhandled_input(_drag(3, route_touch + Vector2(40, -40)))
	_check(game.is_drawing_route, "Route drawing still starts on selected operator")
	game._unhandled_input(_touch(4, Vector2(800, 260), true))
	_check(not game.is_drawing_route and game.route_cancel_lock and not game.camera_gesture and game.planned_route == path, "Second finger cancels draft without losing committed route")
	var cancel_camera_position := cam.global_position
	var cancel_camera_zoom := cam.zoom
	game._unhandled_input(_touch(4, Vector2(800, 260), false))
	game._unhandled_input(_drag(3, route_touch + Vector2(80, -40)))
	game._unhandled_input(_touch(3, route_touch + Vector2(80, -40), false))
	_check(game.planned_route == path, "Remaining cancel finger cannot accidentally draw")
	_check(cam.global_position == cancel_camera_position and cam.zoom == cancel_camera_zoom and not game.route_cancel_lock, "Cancelled touch sequence cannot pan or zoom")
	game._zoom_camera_center(100.0)
	_check(absf(cam.zoom.x - game.MAX_CAMERA_ZOOM) < 0.001, "Zoom upper limit")
	game._zoom_camera_center(0.0001)
	_check(absf(cam.zoom.x - game.MIN_CAMERA_ZOOM) < 0.001, "Zoom lower limit")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	game._on_pause_pressed()
	actor = game.operative
	start = actor.global_position
	var branch_path: Array[Vector2] = [start, start + Vector2(60, 0), start + Vector2(120, 0), start + Vector2(180, 0)]
	game.planned_route = branch_path.duplicate()
	game.set_waypoint_facing(1, "fixed_direction", Vector2.UP)
	game.set_waypoint_facing(2, "look_at_point", start + Vector2(120, -100))
	var original_commands: Dictionary = game.waypoint_facing.duplicate(true)
	var fork_screen: Vector2 = root.get_canvas_transform() * branch_path[1]
	var branch_end := branch_path[1] + Vector2(0, -75)
	var branch_screen: Vector2 = root.get_canvas_transform() * branch_end
	game._begin_route_gesture(fork_screen)
	game._update_route_gesture(branch_screen)
	_check(game.is_drawing_route and game.discarded_route == branch_path.slice(1), "Old suffix shown as discarded preview from fork")
	_check(game.discarded_route_line.get_point_count() == 3 and game.discarded_route_line.default_color.r > 0.8 and game.discarded_overlay.visible, "Old branch rendered red with endpoint")
	_check(game.discarded_markers.size() == 1 and game.discarded_markers[0]["index"] == 2, "Discarded suffix action marked for deletion")
	_check(game.planned_route == branch_path and game.waypoint_facing == original_commands, "Draft preview does not mutate old plan")
	game._cancel_route_gesture()
	_check(game.planned_route == branch_path and game.waypoint_facing == original_commands and game.discarded_route_line.get_point_count() == 0, "Cancel restores complete old plan and clears red preview")
	# User video: hold drawing finger, tap a second finger, then lift it.
	var cancel_cam: Camera2D = game.map_camera
	var original_camera_pos := cancel_cam.global_position
	var original_camera_zoom := cancel_cam.zoom
	game._unhandled_input(_touch(8, fork_screen, true))
	game._unhandled_input(_drag(8, branch_screen))
	_check(game.discarded_overlay.visible and game.discarded_overlay.markers.size() == 1 and game.discarded_overlay.points == game.discarded_route, "Discarded overlay receives typed marker and route data")
	game._input(_touch(9, Vector2(800, 220), true))
	_check(game.route_cancel_lock and game.discarded_route.is_empty() and not game.discarded_overlay.visible and game.planned_route == branch_path and game.waypoint_facing == original_commands, "Second tap immediately cancels branch and restores original actions")
	game._input(_touch(9, Vector2(800, 220), false))
	game._input(_drag(8, branch_screen + Vector2(30, -30)))
	game._input(_touch(8, branch_screen + Vector2(30, -30), false))
	_check(game.planned_route == branch_path and game.waypoint_facing == original_commands and not game.route_cancel_lock, "Lifting original finger after cancellation never commits draft")
	_check(cancel_cam.global_position == original_camera_pos and cancel_cam.zoom == original_camera_zoom, "Second-finger cancel leaves camera unchanged")
	game._begin_route_gesture(fork_screen)
	game._update_route_gesture(branch_screen)
	game._finish_route_gesture(branch_screen)
	_check(game.planned_route.back().distance_to(branch_end) < 0.2 and not game.planned_route.has(branch_path.back()), "Release replaces old suffix with new route")
	_check(game.waypoint_facing.size() == 1 and game.waypoint_facing[1]["mode"] == "fixed_direction" and game.discarded_route_line.get_point_count() == 0, "Commit preserves prefix action and deletes discarded action")
	var first_id: StringName = actor.name
	var other_actor: TacticalOperative = game.operator_roster[1]
	game.select_operative(other_actor.name)
	var first_overlay = game.operator_plans[first_id].inactive_overlay
	_check(first_overlay.visible and first_overlay.inactive_style and first_overlay.markers.size() == 1, "Unselected operator retains dim future action markers")
	_check(first_overlay.points.back().distance_to(branch_end) < 0.2 and first_overlay.node_hud.back()["endpoint"], "Unselected operator retains endpoint")
	_check(first_overlay.markers[0]["mode"] == "fixed_direction" and first_overlay.markers[0]["target"] == branch_path[1] + Vector2.UP * 70.0, "Unselected action retains exact type and facing target")
	game.select_operative(first_id)
	_check(not first_overlay.visible and game.get_waypoint_markers().size() == 1, "Reselection highlights actions without duplicate inactive overlay")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	game._on_pause_pressed()
	actor = game.operative
	start = actor.global_position
	var aim_path: Array[Vector2] = [start, start + Vector2(60, 0), start + Vector2(150, 0)]
	game.planned_route = aim_path.duplicate()
	game._refresh_route()
	var aim_anchor: Vector2 = root.get_canvas_transform() * aim_path[1]
	var aim_world := aim_path[1] + Vector2(15, -100)
	var aim_screen: Vector2 = root.get_canvas_transform() * aim_world
	var modifier_screen := Vector2(800, 250)
	var aim_camera: Camera2D = game.map_camera
	var aim_camera_pos := aim_camera.global_position
	var aim_camera_zoom := aim_camera.zoom
	game._unhandled_input(_touch(10, aim_anchor, true))
	game._process(0.4)
	game._input(_drag(10, aim_screen))
	_check(game.gesture_look and game.waypoint_overlay.preview["mode"] == "look_direction", "Aim hold begins with Look Direction")
	game._input(_touch(11, modifier_screen, true))
	_check(game.gesture_look and game.pointer_owner == 10 and not game.route_cancel_lock and game.waypoint_overlay.preview["mode"] == "look_at_point", "Second finger converts Look to Pie without canceling")
	game._input(_drag(11, modifier_screen + Vector2(25, 30)))
	_check(game.waypoint_overlay.preview["target"].distance_to(aim_world) < 0.1 and aim_camera.global_position == aim_camera_pos and aim_camera.zoom == aim_camera_zoom, "Modifier touch cannot move aim target or camera")
	game._input(_touch(11, modifier_screen, false))
	_check(game.gesture_look and game.waypoint_overlay.preview["mode"] == "look_at_point" and game.waypoint_facing.is_empty(), "Releasing second finger retains Pie preview without saving")
	aim_world += Vector2(35, 10)
	aim_screen = root.get_canvas_transform() * aim_world
	game._input(_drag(10, aim_screen))
	_check(game.waypoint_overlay.preview["target"].distance_to(aim_world) < 0.1, "Primary finger continues precise Pie targeting")
	game._input(_touch(10, aim_screen, false))
	_check(game.waypoint_facing.get(1, {}).get("mode") == "look_at_point" and game.waypoint_facing.get(1, {}).get("value", Vector2.ZERO).distance_to(aim_world) < 0.1 and game.planned_route == aim_path, "Release saves Pie world target at original waypoint")
	game._unhandled_input(_touch(12, aim_anchor, true))
	game._process(0.4)
	game._input(_drag(12, aim_screen))
	game._input(_touch(13, modifier_screen, true))
	game._input(_touch(13, modifier_screen, false))
	game._input(_touch(13, modifier_screen, true))
	_check(game.waypoint_overlay.preview["mode"] == "fixed_direction", "Another tap cycles Pie to Fixed Facing")
	game._input(_touch(13, modifier_screen, false))
	game._input(_touch(13, modifier_screen, true))
	_check(game.waypoint_overlay.preview["mode"] == "look_direction", "Third tap cycles Fixed Facing back to Look")
	game._input(_touch(13, modifier_screen, false))
	game._input(_touch(13, modifier_screen, true))
	game._input(_touch(13, modifier_screen, false))
	game._input(_touch(13, modifier_screen, true))
	game._input(_touch(12, aim_screen, false))
	var fixed_action: Dictionary = game.waypoint_facing.get(1, {})
	_check(fixed_action.get("mode") == "fixed_direction" and fixed_action.get("value", Vector2.ZERO).distance_to((aim_world - aim_path[1]).normalized()) < 0.001, "Fixed Facing stores normalized angle not world point")
	game._input(_drag(13, modifier_screen + Vector2(60, 0)))
	game._input(_touch(13, modifier_screen, false))
	_check(not game.route_cancel_lock and game.map_touches.is_empty() and aim_camera.global_position == aim_camera_pos and aim_camera.zoom == aim_camera_zoom, "Primary release first cannot turn modifier into camera pan")
	game._unhandled_input(_touch(14, aim_anchor, true))
	game._process(0.4)
	game._input(_drag(14, aim_screen))
	_check(game.waypoint_overlay.preview["mode"] == "look_direction", "Fresh aim gesture resets to Look")
	var canceled_aim := _touch(14, aim_screen, false)
	canceled_aim.canceled = true
	game._input(canceled_aim)
	_check(game.waypoint_facing.get(1, {}) == fixed_action and game.waypoint_overlay.preview.is_empty(), "Cancelled aim preserves previous saved action")
	# Extra contact during aim is quarantined; it never invokes a HUD control.
	game._unhandled_input(_touch(15, aim_anchor, true))
	game._process(0.4)
	game._input(_drag(15, aim_screen))
	game._input(_touch(16, modifier_screen, true))
	game._input(_touch(17, modifier_screen + Vector2(40, 0), true))
	_check(game.gesture_controller.ignored_touches.has(17) and game.pointer_owner == 15, "Third aim contact is owned without stealing primary gesture")
	game._input(_touch(15, aim_screen, false))
	game._input(_touch(16, modifier_screen, false))
	_check(game.route_cancel_lock, "Sequence remains locked until extra contact releases")
	game._input(_touch(17, modifier_screen, false))
	_check(not game.route_cancel_lock and game.gesture_controller.ignored_touches.is_empty(), "Extra contact release fully unlocks input")
	# App focus loss must discard a draft even if Android never delivers release.
	var saved_after_extra: Dictionary = game.waypoint_facing.duplicate(true)
	game._unhandled_input(_touch(18, aim_anchor, true))
	game._input(_drag(18, aim_screen))
	game.gesture_controller.interrupt(game)
	_check(game.map_touches.is_empty() and game.pointer_owner == game.NO_POINTER and not game.is_drawing_route and game.planned_route == aim_path and game.waypoint_facing == saved_after_extra, "Interrupted input clears draft without touching committed plan")
	game._input(_touch(18, aim_screen, false))
	_check(game.planned_route == aim_path, "Late release after focus loss cannot commit")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	var quick_cam: Camera2D = game.map_camera
	var quick_pos := Vector2(840, 240)
	var quick_anchor: Vector2 = game._screen_to_world(quick_pos)
	var quick_initial := quick_cam.zoom.x
	game._unhandled_input(_touch(20, quick_pos, true))
	game._input(_touch(20, quick_pos, false))
	_check(absf(quick_cam.zoom.x - quick_initial) < 0.001, "Single empty map tap does not zoom")
	game._unhandled_input(_touch(20, quick_pos, true))
	game._input(_touch(20, quick_pos, false))
	_check(absf(quick_cam.zoom.x - game.QUICK_ZOOM) < 0.001 and game._screen_to_world(quick_pos).distance_to(quick_anchor) < 0.1, "Double tap zooms at tapped world point")
	for i in range(2):
		game._unhandled_input(_touch(20, quick_pos, true))
		game._input(_touch(20, quick_pos, false))
	_check(absf(quick_cam.zoom.x - quick_initial) < 0.001, "Next double tap zooms out")
	var pause_before: bool = game.is_paused
	var quick_before_pos := quick_cam.global_position
	var quick_before_zoom := quick_cam.zoom
	for i in range(3):
		game._unhandled_input(_touch(20+i, quick_pos + Vector2(40*i, 0), true))
	_check(game.triple_tap_pending and game.is_paused == pause_before, "Three-finger tap waits for release")
	for i in range(3):
		game._input(_touch(20+i, quick_pos + Vector2(40*i, 0), false))
	_check(game.is_paused != pause_before and quick_cam.global_position == quick_before_pos and quick_cam.zoom == quick_before_zoom, "Three-finger tap toggles play pause without camera movement")
	var pause_after: bool = game.is_paused
	for i in range(3):
		game._unhandled_input(_touch(20+i, quick_pos + Vector2(40*i, 0), true))
	game._input(_drag(21, quick_pos + Vector2(40, 70)))
	for i in range(3):
		game._input(_touch(20+i, quick_pos + Vector2(40*i, 0), false))
	_check(game.is_paused == pause_after and not game.triple_tap_pending, "Three-finger drag cannot accidentally toggle pause")
	for i in range(4):
		game._unhandled_input(_touch(20+i, quick_pos + Vector2(40*i, 0), true))
	for i in range(4):
		game._input(_touch(20+i, quick_pos + Vector2(40*i, 0), false))
	_check(game.is_paused == pause_after and game.map_touches.is_empty() and game.gesture_controller.ignored_touches.is_empty(), "Four-finger sequence never triggers triple-tap shortcut")
	for i in range(3):
		game._unhandled_input(_touch(20+i, quick_pos + Vector2(40*i, 0), true))
	for i in range(3):
		game._input(_touch(20+i, quick_pos + Vector2(40*i, 0), false))
	_check(game.is_paused == pause_before, "Second three-finger tap resumes")
	game.free()
	# D8: moving operator replan, matching the user's two recordings.
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	var moving_old: Array[Vector2] = [start, start + Vector2(100, 0), start + Vector2(205, 0)]
	game.planned_route = moving_old.duplicate()
	game._commit_current_route()
	var moving_other: TacticalOperative = game.operator_roster[1]
	var moving_other_start := moving_other.global_position
	var moving_other_route: Array[Vector2] = [moving_other_start, moving_other_start + Vector2(205, 0)]
	game.select_operative(moving_other.name)
	game.planned_route = moving_other_route.duplicate()
	game._commit_current_route()
	game.select_operative(actor.name)
	for i in range(20):
		await physics_frame
	_check(not game.is_paused and actor.global_position.x > start.x + 10.0 and moving_other.global_position.x > moving_other_start.x + 10.0, "Both operators moving before replan")
	var moving_anchor := actor.global_position
	var other_frozen := moving_other.global_position
	var saved_moving_route: Array[Vector2] = game.planned_route.duplicate()
	var saved_moving_actions: Dictionary = game.waypoint_facing.duplicate(true)
	var touch_actor: Vector2 = root.get_canvas_transform() * moving_anchor
	game._unhandled_input(_touch(30, touch_actor, true))
	_check(game.is_paused and actor.execution_paused and moving_other.execution_paused and game.pause_button.text == "RESUME", "Touch moving operator immediately pauses entire mission")
	_check(game.gesture_actor_anchor and game.gesture_anchor_world.distance_to(moving_anchor) < 0.01, "New edit anchors at exact moving operator position")
	var new_moving_target := moving_anchor + Vector2(0, -90)
	var new_moving_screen: Vector2 = root.get_canvas_transform() * new_moving_target
	game._input(_drag(30, new_moving_screen))
	_check(game.is_drawing_route and game.draft_route.front().distance_to(moving_anchor) < 0.01 and game.discarded_route_line.get_point_count() >= 2, "Draft begins at frozen position with red old route")
	for i in range(12):
		await physics_frame
	_check(actor.global_position.distance_to(moving_anchor) < 0.01 and moving_other.global_position.distance_to(other_frozen) < 0.01, "Operators remain frozen during route drawing")
	game._input(_touch(31, Vector2(850, 200), true))
	game._input(_touch(31, Vector2(850, 200), false))
	game._input(_touch(30, new_moving_screen, false))
	_check(game.is_paused and game.planned_route == saved_moving_route and game.waypoint_facing == saved_moving_actions, "Cancel preserves old remaining route while keeping mission paused")
	game._unhandled_input(_touch(30, touch_actor, true))
	game._input(_drag(30, new_moving_screen))
	game._input(_touch(30, new_moving_screen, false))
	_check(game.is_paused and game.route_dirty and game.planned_route.front().distance_to(moving_anchor) < 0.01 and game.planned_route.back().distance_to(new_moving_target) < 0.1, "Release saves new route without auto-resume")
	_check(game.discarded_route_line.get_point_count() == 0 and not game.discarded_overlay.visible, "Release clears red old route preview")
	for i in range(12):
		await physics_frame
	_check(actor.global_position.distance_to(moving_anchor) < 0.01, "Committed plan waits for explicit Play")
	game._on_pause_pressed()
	for i in range(22):
		await physics_frame
	_check(not game.is_paused and actor.global_position.y < moving_anchor.y - 10.0 and absf(actor.global_position.x - moving_anchor.x) < 0.2, "Play follows new route from frozen location")
	_check(moving_other.global_position.x > other_frozen.x + 10.0, "Play also resumes unchanged other operator plan")
	for i in range(180):
		if not actor.route_executing:
			break
		await physics_frame
	_check(actor.global_position.distance_to(new_moving_target) < 1.0, "Replanned actor reaches new destination")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	var original: Array[Vector2] = [start, start + Vector2(60, 0), start + Vector2(120, 0), start + Vector2(180, 0), start + Vector2(250, 0)]
	game.planned_route = original.duplicate()
	game._commit_current_route()
	game.set_waypoint_facing(1, "fixed_direction", Vector2.UP)
	game.set_waypoint_facing(2, "look_direction", Vector2.DOWN, 0.5)
	game.set_waypoint_facing(3, "look_at_point", original[3] + Vector2(0, -70))
	game.set_waypoint_facing(4, "fixed_direction", Vector2.DOWN)
	var before_edit: Dictionary = game.waypoint_facing.duplicate(true)
	var edit_start: Vector2 = root.get_canvas_transform() * original[1]
	var detour: Vector2 = root.get_canvas_transform() * (original[2] + Vector2(0, -75))
	var rejoin: Vector2 = root.get_canvas_transform() * original[3]
	game._begin_route_gesture(edit_start)
	game._update_route_gesture(detour)
	_check(game.edit_departed and game.edit_join.is_empty() and game.discarded_route.back() == original.back(), "Departed draft previews full old suffix red")
	game._update_route_gesture(rejoin)
	_check(not game.edit_join.is_empty() and game.edit_join["point"].distance_to(original[3]) < 0.1, "Return to old path snaps to downstream node")
	_check(game.discarded_route.back().distance_to(original[3]) < 0.1 and game._displayed_route().back() == original.back(), "Rejoin preview keeps old tail and marks only replaced segment red")
	_check(game.planned_route == original and game.waypoint_facing == before_edit, "Rejoin preview never mutates committed plan")
	game._finish_route_gesture(rejoin)
	var final_markers: Array[Dictionary] = game.get_waypoint_markers()
	_check(game.planned_route.back() == original.back() and not game.planned_route.has(original[2]), "Middle replacement retains original destination")
	_check(final_markers.size() == 3 and final_markers[0]["origin"] == original[1] and final_markers[1]["origin"] == original[3] and final_markers[2]["origin"] == original[4], "Rejoin remaps prefix and tail actions, discards removed action")
	_check(game.undo_button.disabled == false, "Undo available after committed edit")
	game._undo_plan()
	_check(game.planned_route == original and game.waypoint_facing == before_edit, "Undo restores complete previous route and actions")
	var join_module = load("res://scripts/tactical/route_editor.gd")
	var partial: Dictionary = join_module.nearest_join(original, original[1], 2, original[2] + Vector2(30, 2), 10.0)
	var partial_draft: Array[Vector2] = [original[0], original[1], original[2] + Vector2(0, -60), original[2] + Vector2(30, 2)]
	var joined: Dictionary = join_module.compose(original, before_edit, partial_draft, 2, 2, partial)
	_check(not partial.is_empty() and not partial["exact"] and joined["points"].back() == original.back() and joined["commands"].size() == 3, "Interior segment rejoin preserves downstream nodes and actions")
	var squad_second: TacticalOperative = game.operator_roster[1]
	game.select_operative(squad_second.name)
	var second_original: Array[Vector2] = [squad_second.global_position, squad_second.global_position + Vector2(100, 0)]
	game.planned_route = second_original.duplicate()
	game._commit_current_route()
	game.set_waypoint_facing(1, "fixed_direction", Vector2.UP)
	game.select_operative(actor.name)
	game._reset_plans()
	_check(game.planned_route.size() == 1 and game.waypoint_facing.is_empty() and game.get_operator_plan(squad_second.name)["points"].size() == 1, "Reset clears pending plans for all operators")
	game._undo_plan()
	_check(game.planned_route == original and game.waypoint_facing == before_edit and game.get_operator_plan(squad_second.name)["points"] == second_original, "Single Undo restores squad after reset")
	game._reset_plans()
	game._on_pause_pressed()
	_check(game.undo_button.disabled and game.plan_history.is_empty() and not actor.route_executing and not squad_second.route_executing, "Reset followed by Play cannot execute discarded plans; no undo across live execution")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	_check(game.find_child("PrecisionMagnifier", true, false) == null, "Magnifier omitted as requested")
	var precision_path: Array[Vector2] = [start, start + Vector2(100, 0), start + Vector2(112, 0), start + Vector2(200, 0)]
	game.planned_route = precision_path.duplicate()
	game._commit_current_route()
	game.set_waypoint_facing(1, "fixed_direction", Vector2.UP)
	var precise_hit: Dictionary = game._anchor_at(precision_path[2], 38.0, true, true)
	_check(precise_hit["index"] == 2, "Exact touch on nearby plain vertex beats adjacent command")
	var precise_start: Vector2 = root.get_canvas_transform() * precision_path[1]
	var precise_target := precision_path[1] + Vector2(0, -70)
	var precise_screen: Vector2 = root.get_canvas_transform() * precise_target
	game._unhandled_input(_touch(40, precise_start, true))
	game._input(_drag(40, precise_screen))
	_check(game.is_drawing_route and game.draft_route.back().distance_to(precise_target) < 0.1, "Touch editing works without magnifier")
	game._input(_touch(41, Vector2(850, 200), true))
	game._input(_touch(41, Vector2(850, 200), false))
	game._input(_touch(40, precise_screen, false))
	_check(game.planned_route == precision_path, "Second-finger cancel preserves plan")
	game._unhandled_input(_touch(42, precise_start, true))
	game._process(0.4)
	game._input(_drag(42, precise_screen))
	game._input(_touch(43, Vector2(850, 200), true))
	game._input(_touch(43, Vector2(850, 200), false))
	_check(game.gesture_aim_mode == "look_at_point", "Aim mode cycling still works")
	game._input(_touch(42, precise_screen, false))
	_check(game.waypoint_facing[1]["mode"] == "look_at_point", "Aim release commits selected mode")
	_check(not game.group_details.visible and game.group_mode_button.is_visible_in_tree() and game.group_route_button.is_visible_in_tree(), "Compact HUD keeps frequent group tools visible")
	var compact_top: float = game.group_panel.offset_top
	game._toggle_group_details()
	_check(game.group_details.visible and game.group_save_button.is_visible_in_tree() and game.group_panel.offset_top < compact_top, "More expands secondary group controls upward")
	game._toggle_group_details()
	_check(not game.group_details.visible and game.group_panel.offset_top == compact_top, "Less restores compact group layout")
	var saved_zoom: float = game.map_camera.zoom.x
	game._zoom_camera_center(1.4)
	_check(absf(game.route_line.width * game.map_camera.zoom.x - 5.0) < 0.01 and absf(game.waypoint_overlay.visual_scale * game.map_camera.zoom.x - 1.0) < 0.01, "Route and marker size stay stable through zoom")
	game._zoom_camera_center(saved_zoom / game.map_camera.zoom.x)
	_check(game.waypoint_overlay.compact_glyph({"mode": "look_at_point"}) == "P" and game.waypoint_overlay.compact_glyph({"mode": "wait_sync", "code": 2}) == "SC", "Compact action glyphs retain action and wait identity")
	game._set_left_handed(true)
	_check(game.roster_panel.anchor_left == 1.0 and game.camera_panel.anchor_left == 0.0 and game.pause_button.get_index() == 0, "Left handed HUD mirrors side panels and pause placement")
	game._set_left_handed(false)
	_check(game.roster_panel.anchor_left == 0.0 and game.camera_panel.anchor_left == 1.0, "Right handed HUD restores default")
	game._set_touch_tolerance(2)
	game._set_quick_zoom(2)
	_check(absf(game.control_preferences.touch_tolerance - 1.25) < 0.001 and absf(game.control_preferences.quick_zoom - 2.5) < 0.001, "Control preference selectors update sensitivity and quick zoom")
	var frozen_time: float = game.mission_elapsed
	game._physics_process(1.2)
	_check(game.mission_elapsed == frozen_time, "Mission timer freezes during planning")
	game._on_pause_pressed()
	game._physics_process(1.2)
	_check(game.mission_elapsed >= frozen_time + 1.19 and game.mission_timer.text != "00:00", "Mission timer advances only in live play")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	var gate_path: Array[Vector2] = [start, start + Vector2(60, 0), start + Vector2(150, 0)]
	game.planned_route = gate_path.duplicate()
	game._commit_current_route()
	_check(not game.set_waypoint_facing(1, "wait_code", Vector2(8, 0)), "Reject out of range code")
	_check(game.set_waypoint_facing(1, "wait_code", Vector2(0, 0)) and game.append_waypoint_action(1, "fixed_direction", Vector2.UP), "Gate is finite action and supports queued facing")
	_check(game.get_waypoint_markers()[0]["code"] == 0, "Gate marker displays channel")
	game._refresh_gate_hud()
	_check(game.gate_panel.visible and game.gate_buttons[0].visible and game.gate_buttons[0].disabled and not game.gate_buttons[1].visible, "Only assigned planned go codes occupy HUD")
	_check(game.gate_buttons[0].text == "A 0/1", "Pending gate count is visible before execution")
	_check(not game.release_go_code(0), "Paused release rejected")
	game._on_pause_pressed()
	_check(not game.release_go_code(0), "Early signal does not latch")
	for i in range(120):
		if actor.waiting_code == 0:
			break
		await physics_frame
	_check(actor.waiting_code == 0 and actor.global_position.distance_to(gate_path[1]) < 0.1, "Actor stops exactly at manual gate")
	for i in range(12):
		await physics_frame
	_check(actor.global_position.distance_to(gate_path[1]) < 0.1 and actor.waiting_code == 0, "Manual gate holds until release")
	_check(not game.release_go_code(1) and game.release_go_code(0) and actor.waiting_code == -1 and actor.facing_mode == "fixed_direction", "Correct code releases and executes queued action")
	for i in range(180):
		if not actor.route_executing:
			break
		await physics_frame
	_check(actor.global_position.distance_to(gate_path.back()) < 1.0, "Actor completes route after signal")
	game._on_pause_pressed()
	var sync_other: TacticalOperative = game.operator_roster[1]
	var sync_first_start := actor.global_position
	var sync_other_start := sync_other.global_position
	var sync_first_path: Array[Vector2] = [sync_first_start, sync_first_start + Vector2(0, -40), sync_first_start + Vector2(0, -95)]
	var sync_other_path: Array[Vector2] = [sync_other_start, sync_other_start + Vector2(130, 0), sync_other_start + Vector2(180, 0)]
	game.planned_route = sync_first_path.duplicate()
	game._commit_current_route()
	game.set_waypoint_facing(1, "wait_sync", Vector2(7, 0))
	game.select_operative(sync_other.name)
	game.planned_route = sync_other_path.duplicate()
	game._commit_current_route()
	game.set_waypoint_facing(1, "wait_sync", Vector2(7, 0))
	game._on_pause_pressed()
	for i in range(120):
		if actor.waiting_code == 7:
			break
		await physics_frame
	_check(actor.waiting_code == 7 and sync_other.waiting_code != 7 and game.gate_state(7)["assigned"] == 2, "First sync actor waits for second assigned actor")
	for i in range(200):
		if not actor.route_executing and not sync_other.route_executing:
			break
		await physics_frame
	_check(actor.waiting_code == -1 and sync_other.waiting_code == -1 and actor.global_position.distance_to(sync_first_path.back()) < 1.0 and sync_other.global_position.distance_to(sync_other_path.back()) < 1.0, "Auto sync releases both after all arrive")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var group_other: TacticalOperative = game.operator_roster[1]
	_check(not game.set_group_speed_link(true) and not game.save_group(0), "Group needs at least two members")
	game._toggle_group_edit()
	_check(game.squad_groups.members.has(actor.name), "Multi selection starts with current actor")
	var multi_tap_screen: Vector2 = root.get_canvas_transform() * group_other.global_position
	game._begin_route_gesture(multi_tap_screen)
	game._finish_route_gesture(multi_tap_screen)
	_check(game.squad_groups.members.size() == 2 and actor.group_selected and group_other.group_selected and game.operative == actor, "Map multi select preserves primary editor")
	game._roster_pressed(group_other.name)
	_check(game.squad_groups.members.size() == 1, "Roster can deselect map-selected member")
	game._roster_pressed(group_other.name)
	_check(game.save_group(0) and game.squad_groups.slots[0].size() == 2, "Save reusable group")
	game.clear_group_selection()
	_check(game.squad_groups.members.is_empty() and not actor.group_selected and not group_other.group_selected, "Clear selection retains saved group")
	_check(game.recall_group(0) and game.squad_groups.members.size() == 2 and not game.group_edit_mode, "Recall saved group")
	game.cycle_operative()
	_check(game.operative == group_other and game.squad_groups.members.size() == 2, "Cycle primary operator within group")
	game.cycle_operative()
	_check(game.operative == actor, "Cycle wraps to first member")
	game._on_pause_pressed()
	var group_a_path: Array[Vector2] = [actor.global_position, actor.global_position + Vector2(210, 0)]
	var group_b_path: Array[Vector2] = [group_other.global_position, group_other.global_position + Vector2(210, 0)]
	game.planned_route = group_a_path.duplicate()
	game._commit_current_route()
	game.select_operative(group_other.name)
	game.planned_route = group_b_path.duplicate()
	game._commit_current_route()
	actor.move_speed = 150.0
	group_other.move_speed = 80.0
	_check(game.set_group_speed_link(true) and actor.effective_move_speed() == 80.0 and group_other.effective_move_speed() == 80.0, "Link caps game movement to lowest group speed")
	_check(game.get_operator_plan(actor.name)["points"] == group_a_path and game.get_operator_plan(group_other.name)["points"] == group_b_path, "Link never rewrites independent routes")
	game._toggle_group_edit()
	game.toggle_group_member(group_other.name)
	_check(game.reset_plans_button.text == "RESET MULTI", "Multi mode exposes scoped reset")
	game._reset_plans()
	_check(game.get_operator_plan(actor.name)["points"].size() == 1 and game.get_operator_plan(group_other.name)["points"] == group_b_path, "Multi reset clears selected plans only")
	game._undo_plan()
	_check(game.get_operator_plan(actor.name)["points"] == group_a_path, "Undo restores selected reset")
	game.toggle_group_member(group_other.name)
	_check(game.set_group_speed_link(true), "Re-enable speed link after reducing selection below two members")
	_check(game.set_group_route_mode(true) and not game.group_edit_mode and game.squad_groups.members.size() == 2, "Route mode leaves saved selection intact")
	game.set_group_route_mode(false)
	game._on_pause_pressed()
	for i in range(40):
		await physics_frame
	_check(actor.travel_speed <= 80.01 and group_other.travel_speed <= 80.01 and actor.global_position.distance_to(group_a_path[0]) > 20.0, "Linked speed applies during simulated motion")
	game.clear_group_selection()
	_check(actor.effective_move_speed() == 150.0 and group_other.effective_move_speed() == 80.0 and not game.squad_groups.linked_speed, "Unlink restores original speeds")
	var model = load("res://scripts/tactical/squad_groups.gd").new()
	for i in range(4):
		model.toggle(StringName("Test%d" % i))
	_check(not model.toggle(&"Test4") and model.members.size() == 4, "Selection model enforces four-member maximum")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var floor_other: TacticalOperative = game.operator_roster[1]
	_check(game.floor_registry.floors.size() == 2 and actor.floor_id == &"ground", "Two independent registered game floors")
	var upper_origin: Vector2 = game.floor_registry.origin(&"upper")
	var ground_origin: Vector2 = game.floor_registry.origin(&"ground")
	var camera_local: Vector2 = game.map_camera.global_position - ground_origin
	_check(game.switch_floor(&"upper") and game.map_camera.global_position.distance_to(upper_origin + camera_local) < 0.1 and not actor.visible and not game.route_line.visible, "Floor selector changes view without moving actors")
	var position_before := actor.global_position
	game._begin_route_gesture(Vector2(640, 360))
	_check(not game.gesture_candidate and actor.global_position == position_before, "Cannot edit off-floor actor by touching empty floor")
	game.select_operative(actor.name)
	_check(game.viewed_floor == &"ground" and actor.visible and game.route_line.visible, "Roster selection returns to actor floor")
	var stair: Vector2 = ground_origin + game.floor_registry.STAIRS_LOCAL
	actor.global_position = stair + Vector2(0, 80)
	game._on_pause_pressed()
	var walk_through: Array[Vector2] = [actor.global_position, stair, stair + Vector2(50, 0)]
	game.planned_route = walk_through.duplicate()
	game._commit_current_route()
	game._on_pause_pressed()
	for i in range(180):
		if not actor.route_executing:
			break
		await physics_frame
	_check(actor.floor_id == &"ground" and actor.global_position.distance_to(walk_through.back()) < 1.0, "Intermediate stair point does not change floor")
	game._on_pause_pressed()
	var stair_path: Array[Vector2] = [actor.global_position, stair]
	game.planned_route = stair_path.duplicate()
	game._commit_current_route()
	_check(actor.floor_id == &"ground", "Planning stair endpoint does not transfer before Play")
	game._on_pause_pressed()
	for i in range(180):
		if actor.floor_id == &"upper":
			break
		await physics_frame
	_check(actor.floor_id == &"upper" and actor.global_position.distance_to(upper_origin + game.floor_registry.LANDING_LOCAL) < 0.1, "Completed stairs route transfers to destination landing")
	_check(game.viewed_floor == &"upper" and floor_other.floor_id == &"ground" and not floor_other.visible, "Selected transfer follows floor while other actor stays")
	_check(game.get_operator_plan(actor.name)["floor_id"] == &"upper" and game.planned_route.is_empty(), "Transferred plan owns correct floor and clears completed route")
	game.select_operative(floor_other.name)
	_check(game.viewed_floor == &"ground" and floor_other.visible and not actor.visible, "Select other floor actor switches view")
	game.select_operative(actor.name)
	game._on_pause_pressed()
	var return_path: Array[Vector2] = [actor.global_position, upper_origin + game.floor_registry.STAIRS_LOCAL]
	game.planned_route = return_path.duplicate()
	game._commit_current_route()
	game._on_pause_pressed()
	for i in range(180):
		if actor.floor_id == &"ground":
			break
		await physics_frame
	_check(actor.floor_id == &"ground" and game.viewed_floor == &"ground" and actor.global_position.distance_to(ground_origin + game.floor_registry.LANDING_LOCAL) < 0.1, "Return stair transfers back without bouncing")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var prop = game.map_objects.get_object(&"ground:door")
	var locked_prop = game.map_objects.get_object(&"ground:locked_door")
	var window_prop = game.map_objects.get_object(&"ground:window")
	var upper_prop = game.map_objects.get_object(&"upper:door")
	_check(game.map_objects.objects.size() == 6 and game.object_ids.size() == 3, "Floor scoped object registry")
	_check(not game.request_object_state(&"missing", 2), "Unknown prop cannot be changed")
	_check(not game.request_object_state(&"ground:door", 2), "Out of range prop interaction rejected")
	actor.global_position = prop.global_position + Vector2(65, 0)
	var sweep_start: Vector2 = prop.global_position + Vector2(55, 0)
	var sweep_end: Vector2 = prop.global_position - Vector2(55, 0)
	await physics_frame
	var blocked_tip: Vector2 = game.route_validator.reachable_endpoint(game.get_world_2d().direct_space_state, sweep_start, sweep_end)
	_check(blocked_tip.distance_to(sweep_end) > 1.0, "Closed door blocks game route")
	game._on_pause_pressed()
	_check(not game.request_object_state(&"ground:door", 2) and prop.state == 0, "Pause cannot mutate object state")
	game._on_pause_pressed()
	_check(game.request_object_state(&"ground:door", 1) and prop.collision_layer == 1, "Partial door remains solid")
	_check(game.request_object_state(&"ground:door", 2) and prop.collision_layer == 0, "Open door removes game collision")
	await physics_frame
	var clear_tip: Vector2 = game.route_validator.reachable_endpoint(game.get_world_2d().direct_space_state, sweep_start, sweep_end)
	_check(clear_tip.distance_to(sweep_end) < 0.1, "Open prop permits validated segment")
	actor.global_position = prop.global_position
	_check(not game.request_object_state(&"ground:door", 0) and prop.state == 2, "Closing occupied doorway rejected")
	actor.global_position = prop.global_position + Vector2(65, 0)
	_check(game.request_object_state(&"ground:door", 0) and prop.collision_layer == 1, "Close restores collision")
	actor.global_position = locked_prop.global_position + Vector2(55, 0)
	_check(not game.request_object_state(&"ground:locked_door", 2) and locked_prop.state == 0, "Locked object does not open")
	actor.global_position = window_prop.global_position + Vector2(55, 0)
	_check(game.request_object_state(&"ground:window", 2) and window_prop.collision_layer == 1, "Window changes appearance but remains non traversable")
	game.switch_floor(&"upper")
	_check(game.object_ids.has(&"upper:door") and not game.request_object_state(&"upper:door", 2) and upper_prop.state == 0, "Off floor interaction rejected and object list changes")
	game.switch_floor(&"ground")
	_check(window_prop.state == 2 and game.object_ids.has(&"ground:window"), "Floor switching preserves object states")
	game.free()
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var shared_other: TacticalOperative = game.operator_roster[1]
	_check(game.squad_groups.members.is_empty() and game.set_group_route_mode(true), "Group route works without Multi-Select")
	_check(not game.group_edit_mode and not game.group_route_button.disabled, "Independent route tool is available")
	var untouched_b: Dictionary = game.get_operator_plan(shared_other.name)
	var shared_start: Vector2 = root.get_canvas_transform() * actor.global_position
	var shared_target := actor.global_position + Vector2(160, 0)
	var shared_screen: Vector2 = root.get_canvas_transform() * shared_target
	game._begin_route_gesture(shared_start)
	game._update_route_gesture(shared_screen)
	_check(game.is_paused and game.group_route_gesture and game.is_drawing_route, "Group draw pauses and starts at selected actor")
	game._finish_route_gesture(shared_screen)
	var shared_a: Dictionary = game.get_operator_plan(actor.name)
	_check(shared_a["points"].back().distance_to(shared_target) < 0.1, "First member gets its own route")
	_check(game.get_operator_plan(shared_other.name) == untouched_b, "First draw never auto-connects another member")
	var join_point := actor.global_position + Vector2(80, 0)
	var follower_start: Vector2 = root.get_canvas_transform() * shared_other.global_position
	var join_screen: Vector2 = root.get_canvas_transform() * join_point
	game._begin_route_gesture(follower_start)
	game._update_route_gesture(join_screen)
	_check(not game.group_join.is_empty(), "Drag near another member route previews an explicit join")
	game._finish_route_gesture(join_screen)
	var shared_b: Dictionary = game.get_operator_plan(shared_other.name)
	_check(shared_b["points"].size() >= 3 and shared_b["points"].back().distance_to(shared_target) < 0.1, "Follower joins chosen segment and shares remaining destination")
	_check(shared_b["points"][0] == shared_other.global_position and not shared_b["points"].has(actor.global_position), "Follower starts independently without visiting leader origin")
	var joined_a: Dictionary = game.get_operator_plan(actor.name)
	var leader_index: int = joined_a["points"].find(join_point)
	var follower_index: int = shared_b["points"].find(join_point)
	_check(leader_index >= 0 and follower_index >= 0 and joined_a["points"].back() == shared_a["points"].back(), "Join inserts matching rendezvous into both routes")
	var join_code := int(joined_a["commands"][leader_index]["value"].x)
	_check(join_code >= 8 and int(shared_b["commands"][follower_index]["value"].x) == join_code, "Both plans have the same private sync gate")
	var segment_record: Dictionary = game.get_shared_segment(join_code)
	_check(segment_record["geometry"][0] == join_point and segment_record["geometry"].back() == shared_target and segment_record["members"].size() == 2, "Stable shared segment owns canonical geometry and member references")
	_check(game._compiled_member_route(actor) == joined_a["points"] and game._compiled_member_route(shared_other) == shared_b["points"], "Shared compiler preserves prefixes and local sample indices")
	_check(game.plan_history.size() == 2 and game.is_paused, "Separate undo entries and no auto resume")
	# Shared segment actions must resolve only against the selected member.
	var ownership_target: Vector2 = shared_target
	var ownership_screen: Vector2 = root.get_canvas_transform() * ownership_target
	game._begin_route_gesture(root.get_canvas_transform() * actor.global_position)
	game._finish_route_gesture(root.get_canvas_transform() * actor.global_position)
	_check(game.operative == actor and not game.has_open_waypoint_menu(), "Tap selects leader without opening a waypoint menu")
	_check(game.route_line.get_point_count() == joined_a["points"].size() and game.to_global(game.route_line.get_point_position(0)) == actor.global_position, "Leader selection highlights complete route including shared suffix")
	game._begin_route_gesture(ownership_screen)
	game._finish_route_gesture(ownership_screen)
	_check(game.has_open_waypoint_menu() and game.context_title.text == str(actor.name), "Group mode permits selected leader waypoint menu on common segment")
	_check(game._apply_at_anchor(ownership_target, false, "fixed_direction", Vector2.UP), "Selected leader can add a shared segment action")
	_check(game.get_operator_plan(shared_other.name) == shared_b, "Leader action never edits follower")
	game._cancel_facing_selection()
	game._undo_plan()
	game._begin_route_gesture(root.get_canvas_transform() * shared_other.global_position)
	game._finish_route_gesture(root.get_canvas_transform() * shared_other.global_position)
	_check(game.operative == shared_other and game.route_line.get_point_count() == shared_b["points"].size() and game.to_global(game.route_line.get_point_position(0)) == shared_other.global_position, "Follower selection highlights its own prefix and common suffix")
	game._begin_route_gesture(ownership_screen)
	game._finish_route_gesture(ownership_screen)
	_check(game.has_open_waypoint_menu() and game.context_title.text == str(shared_other.name), "Shared point menu follows selected follower")
	_check(game._apply_at_anchor(ownership_target, false, "look_direction", Vector2.LEFT), "Follower can assign its own shared segment action")
	_check(game.get_operator_plan(actor.name)["commands"] == joined_a["commands"], "Follower action leaves leader commands unchanged")
	game._cancel_facing_selection()
	game._undo_plan()
	_check(game.set_waypoint_facing(follower_index, "fixed_direction", Vector2.UP), "Join node accepts a personal action")
	_check(game.waypoint_facing[follower_index]["mode"] == "group_sync" and game.waypoint_facing[follower_index]["queued"][0]["mode"] == "fixed_direction", "Personal action preserves structural automatic join")
	_check(game.remove_waypoint_command(follower_index) and game.waypoint_facing[follower_index]["mode"] == "group_sync", "Removing personal action leaves join wait intact")
	game._undo_plan()
	game._undo_plan()

	# Pending join integrity: inserting a collinear action point is not a split.
	var mid_action_point: Vector2 = join_point.lerp(shared_target, 0.5)
	_check(game._apply_at_anchor(mid_action_point, false, "fixed_direction", Vector2.UP), "Insert personal action along shared geometry")
	_check(game.pending_group_links.has(join_code), "Equivalent geometry retains join despite extra sampled vertex")
	_check(game.get_shared_segment(join_code)["geometry"] == segment_record["geometry"], "Personal action sample does not replace shared geometry")
	_check(game._compiled_member_route(shared_other).size() == game.planned_route.size(), "Compiler preserves personal action indexing")
	game._undo_plan()
	# A replacement after the join can retain the old gate index but no longer
	# represents a shared suffix. Both stale markers must disappear atomically.
	_check(game.set_waypoint_facing(follower_index, "fixed_direction", Vector2.UP), "Personal action queued at join")
	var before_split: Dictionary = game.get_operator_plan(shared_other.name)
	var split_points: Array[Vector2] = game.planned_route.slice(0, follower_index + 1)
	split_points.append(join_point + Vector2(0, 45))
	split_points.append(shared_target)
	game.planned_route = split_points
	game._commit_current_route()
	_check(not game.pending_group_links.has(join_code) and not game.get_operator_plan(actor.name)["commands"].has(leader_index), "Divergent geometry with same endpoint removes stale leader join")
	_check(game.waypoint_facing[follower_index]["mode"] == "fixed_direction", "Disconnect preserves queued personal action")
	_check(game.get_shared_segment(join_code).is_empty(), "Divergence removes the canonical segment record")
	game._undo_plan()
	_check(game.get_operator_plan(shared_other.name) == before_split and game.pending_group_links.has(join_code), "Undo restores join topology and personal actions")
	_check(game.get_shared_segment(join_code) == segment_record, "Undo restores stable segment ID and geometry")
	game._undo_plan()
	# Clear just one selected member; partner route remains, its stale gate is removed.
	game._toggle_group_edit()
	game._reset_plans()
	_check(not game.pending_group_links.has(join_code) and game.get_operator_plan(actor.name)["points"] == joined_a["points"] and not game.get_operator_plan(actor.name)["commands"].has(leader_index), "Scoped reset cleans partner synchronization without deleting geometry")
	game._undo_plan()
	_check(game.pending_group_links.has(join_code), "Undo scoped reset restores both connected plans")
	game.clear_group_selection()
	game.set_group_route_mode(true)

	game._undo_plan()
	_check(game.get_operator_plan(actor.name) == shared_a and game.get_operator_plan(shared_other.name)["points"].size() <= 1, "Undo removes only follower route")
	var far_target := shared_other.global_position + Vector2(100, 0)
	var far_screen: Vector2 = root.get_canvas_transform() * far_target
	game._begin_route_gesture(follower_start)
	game._update_route_gesture(far_screen)
	_check(game.group_join.is_empty(), "Release away from another route does not join")
	game._finish_route_gesture(far_screen)
	_check(game.get_operator_plan(shared_other.name)["points"].back().distance_to(far_target) < 0.1 and game.get_operator_plan(actor.name) == shared_a, "Independent second route leaves first route intact")
	game.set_group_route_mode(false)
	_check(not game.group_route_mode and game.squad_groups.members.is_empty(), "Shared route does not implicitly change Multi-Select membership")
	# Verify that a same-destination live replan cannot keep an obsolete spacing ID.
	var initial_group_points: Array[Vector2] = [actor.global_position, actor.global_position + Vector2(80, 0), shared_target]
	actor.assign_route(initial_group_points)
	actor.group_route_ids.append(join_code)
	actor.assign_route(initial_group_points)
	_check(actor.group_route_ids.has(join_code), "Equivalent remaining geometry retains consumed group spacing")
	var live_detour: Array[Vector2] = [actor.global_position, actor.global_position + Vector2(40, 25), shared_target]
	actor.assign_route(live_detour)
	_check(not actor.group_route_ids.has(join_code), "Same endpoint with different geometry drops stale group spacing")
	# Reuse exact committed plans to test either arrival order, without changing route geometry.
	var initial_a: Vector2 = actor.global_position
	var initial_b: Vector2 = shared_other.global_position
	for arrival_first in [actor, shared_other]:
		actor.global_position = initial_a
		shared_other.global_position = initial_b
		actor.assign_route(joined_a["points"], joined_a["commands"])
		shared_other.assign_route(shared_b["points"], shared_b["commands"])
		var arrival_second: TacticalOperative = shared_other if arrival_first == actor else actor
		arrival_first.set_execution_paused(false)
		arrival_second.set_execution_paused(true)
		game.is_paused = false
		for tick in range(180):
			await physics_frame
			if arrival_first.waiting_code == join_code:
				break
		_check(arrival_first.waiting_code == join_code and arrival_first.global_position.distance_to(join_point) < 0.1, "Whichever actor arrives first stops at group join")
		for tick in range(12):
			await physics_frame
		_check(arrival_first.waiting_code == join_code and arrival_first.global_position.distance_to(join_point) < 0.1, "First arrival holds while partner is en route")
		arrival_second.set_execution_paused(false)
		var closest_group_gap := INF
		var saw_group_release := false
		for tick in range(300):
			await physics_frame
			closest_group_gap = minf(closest_group_gap, arrival_first.global_position.distance_to(arrival_second.global_position))
			if arrival_first.waiting_code == -1 and arrival_second.waiting_code == -1:
				saw_group_release = true
			if not arrival_first.route_executing and not arrival_second.route_executing:
				break
		_check(saw_group_release and closest_group_gap >= TacticalOperative.GROUP_BODY_SPACING - 0.2, "Shared join and subsequent movement maintain body spacing")
		_check(arrival_first.waiting_code == -1 and arrival_second.waiting_code == -1 and not arrival_first.route_executing and not arrival_second.route_executing, "Both automatically resume and finish shared route")
		_check(arrival_first.global_position.distance_to(shared_target) < 1.0 and arrival_first.global_position.distance_to(arrival_second.global_position) >= TacticalOperative.GROUP_BODY_SPACING - 0.2 and arrival_second.global_position.distance_to(shared_target) <= TacticalOperative.GROUP_BODY_SPACING + 1.0, "Completed group holds distinct spaced endpoint positions")
	# Rebuild a real registry-backed plan, then pause with one consumed join.
	actor.global_position = initial_a
	shared_other.global_position = initial_b
	var first_commands: Dictionary = joined_a["commands"].duplicate(true)
	first_commands[leader_index] = game._group_sync_command(join_code, {"mode": "fixed_direction", "value": Vector2.UP, "duration": 0.0})
	game.shared_route_graph.restore({join_code: segment_record})
	game.operator_plans[actor.name].capture(joined_a["points"], first_commands, false)
	game.operator_plans[shared_other.name].capture(shared_b["points"], shared_b["commands"], false)
	# Direct fixture setup bypasses the normal editor; reload its selected cache.
	game._reload_selected_plan()
	actor.assign_route(joined_a["points"], first_commands)
	shared_other.assign_route(shared_b["points"], shared_b["commands"])
	actor.set_execution_paused(false)
	shared_other.set_execution_paused(true)
	game.is_paused = false
	for tick in range(180):
		await physics_frame
		if actor.waiting_code == join_code:
			break
	_check(actor.waiting_code == join_code, "Live lifecycle fixture reaches join")
	game.select_operative(actor.name)
	game._on_pause_pressed()
	var waiting_path: Array[Vector2] = game.planned_route.duplicate()
	_check(game.set_waypoint_facing(waiting_path.size() - 1, "fixed_direction", Vector2.LEFT), "Future action edit while waiting")
	_check(game.pending_group_links.has(join_code) and not game.get_shared_segment(join_code).is_empty(), "Consumed waiter validates against pending partner")
	game._on_pause_pressed()
	_check(actor.waiting_code == join_code and actor.pending_waypoint_actions.size() == 1, "Resume preserves current group wait and personal queue")
	# Diverging partner retains same destination but removes old gate.
	game._on_pause_pressed()
	game.select_operative(shared_other.name)
	var partner_path: Array[Vector2] = game.planned_route.duplicate()
	var partner_join_index: int = -1
	for key in game.waypoint_facing:
		if game.waypoint_facing[key].get("mode", "") == "group_sync":
			partner_join_index = int(key)
			break
	_check(partner_join_index >= 0, "Partner still owns pending join")
	if partner_join_index >= 0:
		var changed: Array[Vector2] = partner_path.slice(0, partner_join_index + 1)
		changed.append(join_point + Vector2(0, 45))
		changed.append(shared_target)
		game.planned_route = changed
		game._commit_current_route()
		_check(not game.pending_group_links.has(join_code) and not game.waypoint_facing.has(partner_join_index), "Waiting partner does not protect a divergent pending join")
		game._undo_plan()
		_check(game.pending_group_links.has(join_code) and game.waypoint_facing.has(partner_join_index), "Undo restores pending join with consumed waiter")
		game.planned_route = changed
		game._commit_current_route()
		game._on_pause_pressed()
		game._update_auto_gates()
		_check(actor.waiting_code == -1 and actor.facing_mode == "fixed_direction" and not actor.group_route_ids.has(join_code), "Orphaned live wait releases its personal action and old spacing")
	game.free()
	# S2: pure clearance and actual mutual-block recovery.
	var spacing_api = load("res://scripts/tactical/group_spacing.gd")
	_check(absf(spacing_api.allowed_distance(Vector2(40, 0), Vector2.RIGHT, 20.0, 34.0) - 6.0) < 0.01, "Swept clearance caps forward movement at body gap")
	_check(spacing_api.allowed_distance(Vector2(20, 0), Vector2.LEFT, 5.0, 34.0) == 5.0 and spacing_api.allowed_distance(Vector2(20, 0), Vector2.RIGHT, 5.0, 34.0) == 0.0, "Existing overlap permits separation but not deeper penetration")
	_check(spacing_api.find_cycle({&"A": &"B", &"B": &"C"}).is_empty(), "Ordinary following chain is not a deadlock")
	_check(spacing_api.find_cycle({&"A": &"B", &"B": &"C", &"C": &"A"}).size() == 3, "Three-member mutual blocking cycle detected")
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var stalled_peer: TacticalOperative = game.operator_roster[1]
	var stall_start: Vector2 = actor.global_position
	stalled_peer.global_position = stall_start + Vector2(TacticalOperative.GROUP_BODY_SPACING, 0)
	var stall_other_start: Vector2 = stalled_peer.global_position
	var stall_a: Array[Vector2] = [stall_start, stall_other_start]
	var stall_b: Array[Vector2] = [stall_other_start, stall_start]
	actor.assign_route(stall_a)
	stalled_peer.assign_route(stall_b)
	actor.group_route_ids.append(99)
	stalled_peer.group_route_ids.append(99)
	var stall_gap := INF
	for tick in range(180):
		await physics_frame
		stall_gap = minf(stall_gap, actor.global_position.distance_to(stalled_peer.global_position))
		if game.is_paused:
			break
	_check(game.is_paused and actor.execution_paused and stalled_peer.execution_paused and game.status_label.text.contains("GROUP BLOCKED"), "Mutual movement stall pauses with explicit recovery feedback")
	_check(stall_gap >= TacticalOperative.GROUP_BODY_SPACING - 0.1 and actor.active_route == stall_a and stalled_peer.active_route == stall_b, "Deadlock recovery preserves body gap and authored geometry")
	_check(actor.spacing_stall_seconds == 0.0 and stalled_peer.spacing_blocker == &"", "Pause clears transient stall observations")
	game.free()
	# P2 production overlap policy: actual scaled bodies, no peer obstruction.
	var overlap_fixture := Node2D.new()
	root.add_child(overlap_fixture)
	var overlap_scene := load("res://scenes/actors/operative.tscn") as PackedScene
	var passer := overlap_scene.instantiate() as TacticalOperative
	var blocker := overlap_scene.instantiate() as TacticalOperative
	passer.name = "Passer"
	blocker.name = "Blocker"
	overlap_fixture.add_child(passer)
	overlap_fixture.add_child(blocker)
	passer.configure_world_clearance(true)
	blocker.configure_world_clearance(true)
	passer.position = Vector2.ZERO
	blocker.position = Vector2(100, 0)
	await physics_frame
	_check(passer.allow_peer_overlap and blocker.allow_peer_overlap and passer.collision_mask == 1 and passer.collision_layer == 2, "P2 overlap enabled with static collision mask intact")
	var dense_path: Array[Vector2] = []
	for x in range(0, 225, 8):
		dense_path.append(Vector2(x, 0))
	passer.assign_route(dense_path, {dense_path.size() - 1: {"mode": "fixed_direction", "value": Vector2.UP}})
	var closest := INF
	var straight := true
	for tick in range(240):
		await physics_frame
		closest = minf(closest, passer.position.distance_to(blocker.position))
		straight = straight and absf(passer.position.y) < 0.1
		if not passer.route_executing:
			break
	_check(closest < 5.0 and straight and not passer.route_executing and passer.position.distance_to(dense_path.back()) < 0.1, "P2 dense route passes directly through stationary peer")
	_check(blocker.position == Vector2(100, 0) and passer.facing_mode == "fixed_direction" and passer.spacing_blocker == &"", "P2 stationary peer stays in place and final waypoint command executes")
	# Both directions and linked group IDs must not introduce peer blocking.
	passer.position = Vector2.ZERO
	blocker.position = Vector2(140, 0)
	var opposing_a: Array[Vector2] = [Vector2.ZERO, Vector2(220, 0)]
	var opposing_b: Array[Vector2] = [Vector2(140, 0), Vector2(-80, 0)]
	passer.assign_route(opposing_a)
	blocker.assign_route(opposing_b)
	passer.group_route_ids.append(99)
	blocker.group_route_ids.append(99)
	closest = INF
	for tick in range(240):
		await physics_frame
		closest = minf(closest, passer.position.distance_to(blocker.position))
		if not passer.route_executing and not blocker.route_executing:
			break
	_check(closest < 5.0 and not passer.route_executing and not blocker.route_executing and passer.position.distance_to(opposing_a.back()) < 0.1 and blocker.position.distance_to(opposing_b.back()) < 0.1, "P2 opposing linked routes cross without peer blocking")
	# Same exact destination is permitted, not prematurely completed.
	passer.position = Vector2.ZERO
	blocker.position = Vector2(100, 0)
	var same_endpoint: Array[Vector2] = [Vector2.ZERO, blocker.position]
	passer.assign_route(same_endpoint)
	blocker.assign_route([])
	for tick in range(180):
		await physics_frame
		if not passer.route_executing:
			break
	_check(not passer.route_executing and passer.position.distance_to(blocker.position) < 0.1, "P2 shared endpoint can overlap")
	# Narrow corridor: overlapping actors still cannot move through walls.
	passer.position = Vector2.ZERO
	blocker.position = Vector2(100, 0)
	for wall_y in [-40.0, 40.0]:
		var wall := StaticBody2D.new()
		wall.position = Vector2(100, wall_y)
		var shape := RectangleShape2D.new()
		shape.size = Vector2(600, 20)
		var collision := CollisionShape2D.new()
		collision.shape = shape
		wall.add_child(collision)
		overlap_fixture.add_child(wall)
	await physics_frame
	passer.assign_route(opposing_a)
	for tick in range(240):
		await physics_frame
		if not passer.route_executing:
			break
	_check(not passer.route_executing and passer.position.distance_to(opposing_a.back()) < 0.1 and blocker.position == Vector2(100, 0), "P2 narrow corridor permits peer overlap")
	var wall_path: Array[Vector2] = [passer.position, passer.position + Vector2(0, 100)]
	passer.assign_route(wall_path)
	for tick in range(120):
		await physics_frame
		if not passer.route_executing:
			break
	_check(not passer.route_executing and passer.position.y < 11.0, "P2 static wall remains impassable")
	# P2 batch A: after a stop against a wall, the real body fits but
	# the planner's extra two-unit cushion may already touch the wall.
	var batch_validator = load("res://scripts/tactical/route_validator.gd").new(20.0)
	var batch_space: PhysicsDirectSpaceState2D = passer.get_world_2d().direct_space_state
	var margin_start := Vector2(150, 9.5)
	var parallel_goal := margin_start + Vector2(50, 0)
	var escape_goal := margin_start + Vector2(0, -9.5)
	_check(not batch_space.intersect_shape(_batch_probe(batch_validator.shape, margin_start), 1).is_empty() and batch_space.intersect_shape(_batch_probe(batch_validator.physical_shape, margin_start), 1).is_empty(), "P2A fixture is inside only the planning cushion")
	_check(batch_validator.reachable_endpoint(batch_space, margin_start, parallel_goal).distance_to(parallel_goal) < 0.1, "P2A margin recovery permits parallel movement")
	_check(batch_validator.reachable_endpoint(batch_space, margin_start, escape_goal).distance_to(escape_goal) < 0.1, "P2A margin recovery permits moving away")
	var into_wall: Vector2 = batch_validator.reachable_endpoint(batch_space, margin_start, margin_start + Vector2(0, 100))
	_check(into_wall.y <= 10.0, "P2A recovery never crosses physical hull boundary")
	var embedded := Vector2(150, 15)
	_check(batch_validator.reachable_endpoint(batch_space, embedded, escape_goal) == embedded, "P2A true overlap is not bypassed")
	overlap_fixture.free()
	# P2A speed envelope: sample density and authored commands remain independent.
	var batch_profile = load("res://scripts/tactical/motion_profile.gd")
	var batch_straight: Array[Vector2] = [Vector2.ZERO, Vector2(8, 0), Vector2(16, 0), Vector2(100, 0)]
	var batch_corner: Array[Vector2] = [Vector2.ZERO, Vector2(8, 0), Vector2(16, 0), Vector2(16, 100)]
	var batch_fast: float = batch_profile.approach_limit(Vector2(14, 0), batch_straight, 2, {}, 100.0, 100.0)
	var batch_slow: float = batch_profile.approach_limit(Vector2(14, 0), batch_corner, 2, {}, 100.0, 100.0)
	_check(is_equal_approx(batch_fast, 100.0) and batch_slow < 90.0 and batch_slow > 40.0, "P2A straight samples preserve speed and a sharp turn slows approach")
	var batch_wait: float = batch_profile.approach_limit(Vector2(6, 0), batch_straight, 1, {2: {"mode": "wait_code", "value": Vector2.ZERO}}, 100.0, 100.0)
	_check(is_equal_approx(batch_wait, sqrt(2000.0)), "P2A braking anticipates explicit wait across multiple samples")
	_check(batch_profile.requires_stop({"mode": "look_direction", "duration": 1.0}) and not batch_profile.requires_stop({"mode": "fixed_direction"}) and not batch_profile.requires_stop({"mode": "look_direction", "duration": 0.0}), "P2A only stationary actions request braking to zero")
	# Thin diagonal furniture can fall between discrete directional rays.
	var batch_prop := StaticBody2D.new()
	batch_prop.position = Vector2.from_angle(PI / 8.0) * 33.0
	var batch_prop_shape := RectangleShape2D.new()
	batch_prop_shape.size = Vector2(2, 2)
	var batch_prop_collision := CollisionShape2D.new()
	batch_prop_collision.shape = batch_prop_shape
	batch_prop.add_child(batch_prop_collision)
	root.add_child(batch_prop)
	await physics_frame
	await physics_frame
	var batch_pose = load("res://scripts/rendering/compact_pose.gd")
	var batch_near: float = batch_pose.obstacle_distance(root.world_2d.direct_space_state, Vector2.ZERO)
	_check(batch_near > 30.0 and batch_near < 34.0, "P2A radial compact probe detects diagonal thin furniture")
	batch_prop.free()
	# P2B: a fully open integrated door retains its rotated leaf collider.
	var batch_door_api = load("res://scripts/world/interactive_map_object.gd")
	var batch_door = batch_door_api.new()
	batch_door.integrated = true
	batch_door.state = 2
	batch_door.configure(&"fixture:door", &"ground", "Fixture door", "door", false)
	root.add_child(batch_door)
	await physics_frame
	await physics_frame
	var open_leaf_geometry: Dictionary = batch_door.integrated_door_geometry(1.0)
	var open_leaf_bounds: Rect2 = open_leaf_geometry["leaf"]
	var open_leaf_hinge: Vector2 = open_leaf_geometry["hinge"]
	var open_leaf_angle: float = open_leaf_geometry["angle"]
	var open_leaf_center := open_leaf_hinge + (open_leaf_bounds.get_center() - open_leaf_hinge).rotated(open_leaf_angle)
	var batch_point := CircleShape2D.new()
	batch_point.radius = 1.0
	var batch_door_space: PhysicsDirectSpaceState2D = root.world_2d.direct_space_state
	_check(batch_door.collision_layer == 0 and batch_door.leaf_body.collision_layer == 1 and batch_door.leaf_collision.position.is_equal_approx(open_leaf_center) and is_equal_approx(batch_door.leaf_collision.rotation, open_leaf_angle), "P2B open aperture retains correctly rotated physical leaf")
	_check(not batch_door_space.intersect_shape(_batch_probe(batch_point, open_leaf_center), 1).is_empty() and batch_door_space.intersect_shape(_batch_probe(batch_point, Vector2.ZERO), 1).is_empty(), "P2B actual leaf blocks but open aperture center is clear")
	var swing_middle := open_leaf_hinge + (open_leaf_bounds.get_center() - open_leaf_hinge).rotated(-PI * 0.5)
	_check(batch_door.swing_intersects_circle(swing_middle, 5.0, 0) and not batch_door.swing_intersects_circle(Vector2(200, 200), 5.0, 0), "P2B swing occupancy covers intermediate positions but excludes distant actor")
	_check(batch_door.set_prop_state(0) and batch_door.collision_layer == 1 and is_equal_approx(batch_door.leaf_collision.rotation, open_leaf_angle), "P2E closing blocks aperture without teleporting leaf")
	batch_door.advance_door(0.12, true)
	_check(batch_door.visual_open_fraction == 1.0 and is_equal_approx(batch_door.leaf_collision.rotation, open_leaf_angle), "P2E occupied swing freezes physical and visual pose")
	batch_door.advance_door(0.12)
	var halfway: Dictionary = batch_door.integrated_door_geometry(batch_door.visual_open_fraction)
	_check(is_equal_approx(batch_door.visual_open_fraction, 0.5) and is_equal_approx(batch_door.leaf_collision.rotation, float(halfway["angle"])), "P2E intermediate collider follows artwork")
	batch_door.advance_door(0.12)
	_check(batch_door.collision_layer == 1 and is_zero_approx(batch_door.leaf_collision.rotation) and not batch_door.door_in_transition(), "P2E closed state settles")
	_check(batch_door.set_prop_state(2) and batch_door.collision_layer == 1, "P2E aperture remains blocked when opening begins")
	batch_door.advance_door(0.12)
	_check(batch_door.collision_layer == 1 and batch_door.door_in_transition(), "P2E halfway open remains conservatively blocked")
	batch_door.advance_door(0.12)
	_check(batch_door.collision_layer == 0 and is_equal_approx(batch_door.leaf_collision.rotation, open_leaf_angle), "P2E fully open aperture releases and leaf remains solid")
	batch_door.free()
	# A live actor may move after the touch starts. The committed route
	# must begin at the actual release position, not its old draft origin.
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	var batch_edit_origin: Vector2 = actor.global_position
	var batch_edit_target := batch_edit_origin + Vector2(100, -35)
	game._begin_route_gesture(root.get_canvas_transform() * batch_edit_origin)
	game._update_route_gesture(root.get_canvas_transform() * batch_edit_target)
	_check(game.is_drawing_route and game.draft_route[0] == batch_edit_origin, "P2B live edit captures initial actor anchor")
	actor.global_position += Vector2(15, 0)
	var batch_edit_release: Vector2 = actor.global_position
	game._finish_route_gesture(root.get_canvas_transform() * batch_edit_target)
	_check(game.planned_route.size() >= 2 and game.planned_route[0].distance_to(batch_edit_release) < 0.1 and game.planned_route.back().distance_to(batch_edit_target) < 0.1, "P2B live edit starts at release position without returning to stale origin")
	# A later obstruction must reject the whole changed route, even if
	# the first edited segment is clear.
	var batch_invalid_tail: Array[Vector2] = [batch_edit_release, batch_edit_release + Vector2(20, 0), Vector2(1000, 1000)]
	_check(not game._route_commit_clear(batch_invalid_tail, 1), "P2B commit rejects blocked later segment")
	game.free()
	# S3: active finite actions have explicit preserve/cancel semantics.
	game = _legacy_game()
	root.add_child(game)
	await process_frame
	await physics_frame
	actor = game.operative
	start = actor.global_position
	game._on_pause_pressed()
	var recovery_path: Array[Vector2] = [start, start + Vector2(60, 0), start + Vector2(160, 0)]
	game.planned_route = recovery_path.duplicate()
	game.set_waypoint_facing(1, "look_direction", Vector2.RIGHT, 1.5)
	game.append_waypoint_action(1, "wait_code", Vector2(1, 0))
	game.append_waypoint_action(1, "fixed_direction", Vector2.UP)
	game._on_pause_pressed()
	for tick in range(120):
		await physics_frame
		if actor.get_look_hold_remaining() > 0.0:
			break
	for tick in range(8):
		await physics_frame
	game._on_pause_pressed()
	var remaining_hold: float = actor.get_look_hold_remaining()
	var old_queue: Array[Dictionary] = actor.pending_waypoint_actions.duplicate(true)
	var recovery_remaining: Array[Vector2] = game.planned_route.duplicate()
	_check(remaining_hold > 0.0 and old_queue.size() == 2, "Recovery fixture enters timed hold with personal queue")
	game.set_waypoint_facing(recovery_remaining.size() - 1, "fixed_direction", Vector2.LEFT)
	game._on_pause_pressed()
	_check(absf(actor.get_look_hold_remaining() - remaining_hold) < 0.001 and actor.pending_waypoint_actions == old_queue, "Future edit preserves hold progress and ordered queue")
	for tick in range(160):
		await physics_frame
		if actor.waiting_code == 1:
			break
	_check(actor.waiting_code == 1 and actor.pending_waypoint_actions.size() == 1, "Preserved hold finishes into original manual wait")
	game._on_pause_pressed()
	game.set_waypoint_facing(game.planned_route.size() - 1, "fixed_direction", Vector2.DOWN)
	game._refresh_gate_hud()
	_check(game.gate_buttons[1].visible and game.gate_buttons[1].text == "B 1/1", "Dirty plan HUD includes preserved active wait")
	game._on_pause_pressed()
	_check(actor.waiting_code == 1 and actor.pending_waypoint_actions.size() == 1, "Future edit preserves manual wait")
	game._on_pause_pressed()
	var recovery_detour: Array[Vector2] = [actor.global_position, actor.global_position + Vector2(0, 45)]
	game.planned_route = recovery_detour
	game.waypoint_facing.clear()
	game._commit_current_route()
	game._on_pause_pressed()
	_check(actor.waiting_code == -1 and actor.pending_waypoint_actions.is_empty(), "Divergent route cancels obsolete wait and queue")
	# Stationary commands complete normally; resetting the plan cancels them.
	var stationary: Array[Vector2] = [actor.global_position]
	actor.assign_route(stationary, {0: {"mode": "look_direction", "value": Vector2.RIGHT, "duration": 0.2}})
	_check(actor.route_executing and actor.get_look_hold_remaining() > 0.0, "Stationary finite command has execution lifecycle")
	for tick in range(90):
		await physics_frame
		if not actor.route_executing:
			break
	_check(not actor.route_executing and actor.get_look_hold_remaining() == 0.0 and game.planned_route.is_empty(), "Stationary hold completes and clears planned route")
	game._on_pause_pressed()
	var endpoint_plan: Array[Vector2] = [actor.global_position]
	game.planned_route = endpoint_plan
	game.set_waypoint_facing(0, "wait_code", Vector2(2, 0))
	game._on_pause_pressed()
	_check(actor.waiting_code == 2 and actor.route_executing, "Stationary wait can be released or reset")
	game._on_pause_pressed()
	game._reset_plans()
	game._undo_plan()
	game._on_pause_pressed()
	_check(actor.waiting_code == 2, "Undo reset preserves active endpoint wait")
	game._on_pause_pressed()
	game._reset_plans()
	game._on_pause_pressed()
	_check(actor.waiting_code == -1 and not actor.route_executing and actor.pending_waypoint_actions.is_empty(), "Explicit reset cancels active endpoint wait")
	# G1: assets import and rendering stays independent of gameplay state.
	var character_visual = load("res://scripts/rendering/character_visual.gd")
	var lower_texture: Texture2D = character_visual.LOWER
	var upper_texture: Texture2D = character_visual.UPPER
	_check(lower_texture.get_size() == Vector2(128, 128) and upper_texture.get_size() == Vector2(128, 128), "Original layered character art imports")
	_check(absf(character_visual.visual_heading(Vector2.UP) + PI * 0.5) < 0.001 and character_visual.visual_heading(Vector2.ZERO) == 0.0, "Character art uses continuous facing angle and zero fallback")
	var world_scale = load("res://scripts/world/world_scale.gd")
	_check(is_equal_approx(character_visual.DETAILED_SIZE, world_scale.OPERATOR_ORTHO_METERS * world_scale.UNITS_PER_METER) and character_visual.SIZE == Vector2(80, 80), "Both character renderers follow shared metre scale")
	_check(character_visual.SELECTION_RADIUS >= world_scale.UNITS_PER_METER * 0.4 and character_visual.GROUP_RADIUS > character_visual.SELECTION_RADIUS, "Selection markers match projected body rather than transparent canvas")
	_check(TacticalFloor.ROOM_SIZE == world_scale.BUILDING_METERS * world_scale.UNITS_PER_METER and is_equal_approx(TacticalFloor.WALL_THICKNESS, world_scale.WALL_METERS * world_scale.UNITS_PER_METER), "Building proportions share the character scale")
	var prop_scale = load("res://scripts/world/interactive_map_object.gd")
	_check(prop_scale.BODY_SIZE == world_scale.DOOR_METERS * world_scale.UNITS_PER_METER, "Door width follows shared metre scale")
	var body_shape := actor.get_node("CollisionShape2D") as CollisionShape2D
	_check((body_shape.shape as CircleShape2D).radius == 12.0 and actor.collision_layer == 2 and actor.collision_mask == 1, "Graphics upgrade retains original gameplay collision")
	var visual_position: Vector2 = actor.global_position
	var visual_heading: Vector2 = actor.facing_direction
	var visual_route: Array[Vector2] = actor.active_route.duplicate()
	actor.queue_redraw()
	await process_frame
	_check(actor.global_position == visual_position and actor.facing_direction == visual_heading and actor.active_route == visual_route, "Character rendering does not modify executor state")
	# G2: gait follows displacement, not facing or intended velocity.
	var gait_api = load("res://scripts/rendering/character_gait.gd")
	var gait = gait_api.new()
	_check(gait_api.classify(Vector2.RIGHT, Vector2.RIGHT) == "walk" and gait_api.classify(Vector2.LEFT, Vector2.RIGHT) == "walk_b", "Forward and backward gait are independent of heading")
	_check(gait_api.classify(Vector2.UP, Vector2.RIGHT) == "strafe_l" and gait_api.classify(Vector2.DOWN, Vector2.RIGHT) == "strafe_r", "Sideways gait classified in local facing space")
	gait.advance(Vector2.LEFT * 12.5, Vector2.RIGHT, 0.125, false)
	_check(gait.mode == "walk_b" and gait.foot_offset(1.0).x < 0.0 and gait.foot_offset(-1.0).x > 0.0, "Alternating foot offsets follow actual travel")
	var frozen_phase: float = gait.phase
	var frozen_blend: float = gait.blend
	gait.advance(Vector2.UP * 12.5, Vector2.RIGHT, 0.5, true)
	_check(gait.phase == frozen_phase and gait.blend == frozen_blend and gait.mode == "walk_b", "Pause freezes gait without changing movement state")
	gait.advance(Vector2.ZERO, Vector2.RIGHT, 0.5, false)
	_check(gait.mode == "idle" and gait.blend == 0.0 and gait.foot_offset(1.0) == Vector2.ZERO, "No actual movement settles feet to idle")
	var pivot_gait = gait_api.new()
	pivot_gait.advance(Vector2.ZERO, Vector2.RIGHT.rotated(PI / 4.0), 0.1, false, Vector2.RIGHT)
	_check(pivot_gait.mode == "idle" and pivot_gait.pivot_blend > 0.0 and pivot_gait.foot_offset(1.0).length() > 0.01, "Stationary facing change drives a small pivot step")
	_check(pivot_gait.foot_offset(1.0).length() <= 0.0651 and pivot_gait.foot_offset(1.0).is_equal_approx(-pivot_gait.foot_offset(-1.0)), "Pivot steps stay bounded and alternate without body translation")
	var pivot_phase_before: float = pivot_gait.pivot_phase
	pivot_gait.advance(Vector2.ZERO, Vector2.DOWN, 0.2, true, Vector2.RIGHT.rotated(PI / 4.0))
	_check(pivot_gait.pivot_phase == pivot_phase_before, "Pause freezes pivot gait")
	pivot_gait.advance(Vector2.ZERO, Vector2.RIGHT.rotated(PI / 4.0), 0.2, false, Vector2.RIGHT.rotated(PI / 4.0))
	_check(pivot_gait.pivot_blend == 0.0 and pivot_gait.foot_offset(1.0) == Vector2.ZERO, "Stationary pivot settles to idle")
	pivot_gait.advance(Vector2.LEFT * 12.5, Vector2.RIGHT, 0.125, false, Vector2.DOWN)
	_check(pivot_gait.mode == "walk_b" and pivot_gait.pivot_blend == 0.0 and pivot_gait.foot_offset(1.0).x < 0.0, "Moving facing changes retain displacement-driven gait")
	# P2D: measure the foot in world space, not just animation phase.
	var stance_gait = gait_api.new()
	stance_gait.advance(Vector2.RIGHT * 12.5, Vector2.RIGHT, 0.125, false)
	var planted_before: Vector2 = stance_gait.foot_offset(1.0)
	stance_gait.advance(Vector2.RIGHT * 5.0, Vector2.RIGHT, 0.125, false)
	var planted_after: Vector2 = stance_gait.foot_offset(1.0)
	_check(absf((planted_after.x - planted_before.x) * 80.0 + 5.0) < 0.001 and stance_gait.foot_lift(1.0) == 0.0, "Grounded foot cancels straight body travel at full blend")
	_check(stance_gait.foot_lift(-1.0) > 0.0 and stance_gait.foot_lift(-1.0) <= 0.0651, "Opposite foot lifts within swing height budget")
	var step_start: Vector2 = gait_api.step_sample(TAU * 0.25, 1.0)
	var step_end: Vector2 = gait_api.step_sample(TAU * 0.75, 1.0)
	_check(step_start.x > 0.0 and step_end.x < 0.0 and absf(step_start.y) < 0.00001 and absf(step_end.y) < 0.00001, "Stance and swing meet at floor level")
	var wrap_before: Vector2 = gait_api.step_sample(TAU - 0.00001, 1.0)
	var wrap_after: Vector2 = gait_api.step_sample(0.00001, 1.0)
	_check(wrap_before.distance_to(wrap_after) < 0.00001, "Gait loop has continuous foot position and height")
	game._set_detailed_characters(false)
	_check(not game.control_preferences.detailed_characters and not actor.detailed_characters, "Lightweight graphics option applies to all operators")
	game._set_detailed_characters(true)
	_check(game.control_preferences.detailed_characters and actor.detailed_characters and actor.get_node("CollisionShape2D") == body_shape, "Detailed option leaves collision and executor untouched")
	# The graphical viewport is intentionally not allocated under headless CI.
	var rig_api = load("res://scripts/rendering/character_rig.gd")
	_check(rig_api.RESOLUTION == Vector2i(320, 320), "Detailed renderer uses bounded viewport resolution")
	_check(absf(rig_api.CAMERA_POSITION.z - rig_api.CAMERA_TARGET.z) / (rig_api.CAMERA_POSITION.y - rig_api.CAMERA_TARGET.y) < 0.15, "Detailed operator camera uses near-vertical projection")
	# G5.8: fitted meshes are reusable, closed-height geometry with UVs and tangents.
	var mesh_library = load("res://scripts/rendering/operator_mesh_library.gd")
	for part_name in ["Torso", "Thigh", "Shin", "Arm", "Helmet", "Face"]:
		var fitted_mesh: ArrayMesh = mesh_library.mesh_for(part_name)
		_check(is_instance_valid(fitted_mesh) and fitted_mesh.get_surface_count() == 1, "G5.8 fitted operator mesh exists")
		if is_instance_valid(fitted_mesh) and fitted_mesh.get_surface_count() == 1:
			var mesh_arrays: Array = fitted_mesh.surface_get_arrays(0)
			var vertex_count: int = mesh_arrays[Mesh.ARRAY_VERTEX].size()
			_check(vertex_count > 100 and mesh_arrays[Mesh.ARRAY_NORMAL].size() == vertex_count and mesh_arrays[Mesh.ARRAY_TEX_UV].size() == vertex_count and mesh_arrays[Mesh.ARRAY_TANGENT].size() == vertex_count * 4, "G5.8 fitted mesh has complete normal-mapped geometry")
			var mesh_bounds: AABB = fitted_mesh.get_aabb()
			_check(is_equal_approx(mesh_bounds.size.y, 1.0) and mesh_bounds.size.x <= 1.10 and mesh_bounds.size.z <= 1.10, "G5.8 fitted mesh retains original normalized height and footprint")
			_check(mesh_library.mesh_for(part_name) == fitted_mesh, "G5.8 operators reuse immutable mesh resources")
	# P2F: equipment replaces spherical/box placeholders without expanding
	# the authored part dimensions or allocating one mesh per operator.
	for equipment_name in mesh_library.EQUIPMENT:
		var equipment_mesh: ArrayMesh = mesh_library.mesh_for(equipment_name)
		_check(is_instance_valid(equipment_mesh) and equipment_mesh.get_surface_count() == 1, "P2F fitted equipment resource exists: " + equipment_name)
		if is_instance_valid(equipment_mesh):
			var equipment_bounds: AABB = equipment_mesh.get_aabb()
			var equipment_arrays: Array = equipment_mesh.surface_get_arrays(0)
			var equipment_vertices: int = equipment_arrays[Mesh.ARRAY_VERTEX].size()
			_check(is_equal_approx(equipment_bounds.size.y, 1.0) and equipment_bounds.size.x <= 1.001 and equipment_bounds.size.z <= 1.001, "P2F equipment remains inside original authored dimensions")
			_check(equipment_vertices > 100 and equipment_arrays[Mesh.ARRAY_NORMAL].size() == equipment_vertices and equipment_arrays[Mesh.ARRAY_TANGENT].size() == equipment_vertices * 4, "P2F equipment has complete shading geometry")
			_check(equipment_arrays[Mesh.ARRAY_INDEX].size() <= 576 and mesh_library.mesh_for(equipment_name) == equipment_mesh, "P2F shared equipment mesh remains within triangle budget")
	# G5.7: visual two-segment gait preserves bone lengths and hip anchor.
	var gait_hip := Vector3(0.0, rig_api.HIP_HEIGHT, 0.0)
	for gait_target in [Vector3(0.0, 0.11, 0.0), Vector3(0.12, 0.16, 0.0), Vector3(-0.12, 0.11, 0.0), Vector3(0.0, 0.14, 0.12), Vector3(0.0, -1.0, 0.0)]:
		var gait_solution: Dictionary = rig_api.solve_leg(gait_hip, gait_target)
		var gait_knee: Vector3 = gait_solution["knee"]
		var gait_ankle: Vector3 = gait_solution["ankle"]
		_check(is_equal_approx(gait_hip.distance_to(gait_knee), rig_api.THIGH_LENGTH) and is_equal_approx(gait_knee.distance_to(gait_ankle), rig_api.SHIN_LENGTH), "G5.7 articulated gait retains both segment lengths")
		if gait_hip.distance_to(gait_target) < rig_api.THIGH_LENGTH + rig_api.SHIN_LENGTH - 0.001:
			_check(gait_ankle.is_equal_approx(gait_target), "G5.7 foot follows reachable gait target")
	# G3: rendered wall geometry and furniture use their actual collision bounds.
	var environment_api = load("res://scripts/rendering/environment_visual.gd")
	for material in [environment_api.WOOD, environment_api.TILE, environment_api.CONCRETE, environment_api.WALL]:
		_check(material.get_width() >= 512 and material.get_height() >= 512 and material.resource_path.begins_with("res://assets/environment/licensed/"), "Licensed high-resolution material imports from bundled JPEG")
		var material_world_scale: Vector2 = environment_api.material_scale(material, 200.0)
		_check(absf(material_world_scale.x * material.get_width() - 200.0) < 0.01 and material_world_scale.x == material_world_scale.y, "Material repeats at world scale independent of source resolution")
	for floor_key in game.floor_registry.floors:
		var decorated_floor: TacticalFloor = game.floor_registry.floors[floor_key]
		var decorated_partition := decorated_floor.get_node("Geometry/Partition") as CollisionShape2D
		var partition_bounds: Rect2 = environment_api.bounds_for_shape(decorated_partition)
		_check(partition_bounds.get_center() == decorated_partition.position and partition_bounds.size == Vector2(28, 210), "Wall rendering follows each floor collision geometry")
		for wall_shape in decorated_floor.get_node("Geometry").get_children():
			if wall_shape is CollisionShape2D and wall_shape.shape is RectangleShape2D:
				var wall_bounds: Rect2 = environment_api.bounds_for_shape(wall_shape)
				var profile: Dictionary = environment_api.wall_profile(wall_bounds, -wall_shape.position.sign())
				var cap_bounds: Rect2 = profile["cap"]
				_check(profile["base"] == wall_bounds and wall_bounds.encloses(cap_bounds) and cap_bounds.size.x > 0 and cap_bounds.size.y > 0 and profile["faces"].size() == 4, "Cutaway cap and side faces remain inside physical wall")
				var all_inside := true
				for face in profile["faces"]:
					for vertex in face:
						all_inside = all_inside and wall_bounds.grow(0.01).has_point(vertex)
				_check(all_inside, "Projected wall vertices do not cover adjacent walkable space")
		var east_face: Rect2 = environment_api.wall_profile(partition_bounds, Vector2.RIGHT)["cap"]
		var west_face: Rect2 = environment_api.wall_profile(partition_bounds, Vector2.LEFT)["cap"]
		_check(east_face.position.x < west_face.position.x and east_face.size == west_face.size, "Wall face profile mirrors toward room side")
		var furniture_body := decorated_floor.get_node("Furniture") as StaticBody2D
		_check(furniture_body.collision_layer == 1 and furniture_body.get_child_count() == decorated_floor.furniture_specs().size(), "Furniture participates in existing route collision mask")
		for spec in decorated_floor.furniture_specs():
			var furniture_shape := furniture_body.get_node(str(spec["id"])) as CollisionShape2D
			_check(environment_api.bounds_for_shape(furniture_shape) == spec["bounds"], "Furniture collision and art share exact bounds")
			var furniture_bounds: Rect2 = spec["bounds"]
			var expected_size: Vector2 = world_scale.SOFA_METERS if spec["kind"] == "sofa" else world_scale.CABINET_METERS
			_check(furniture_bounds.size == expected_size * world_scale.UNITS_PER_METER, "Furniture uses shared metre proportions")
	var decorated_origin: Vector2 = game.floor_registry.origin(&"ground")
	var furniture_start := decorated_origin + Vector2(260, 244)
	var furniture_end := decorated_origin + Vector2(425, 244)
	var furniture_tip: Vector2 = game.route_validator.reachable_endpoint(game.get_world_2d().direct_space_state, furniture_start, furniture_end)
	_check(furniture_tip.x < decorated_origin.x + 287.0 and furniture_tip.x > furniture_start.x, "Route cannot cross solid cabinet")
	var rug_start := decorated_origin + Vector2(260, 165)
	var rug_end := decorated_origin + Vector2(350, 165)
	_check(game.route_validator.reachable_endpoint(game.get_world_2d().direct_space_state, rug_start, rug_end).distance_to(rug_end) < 0.1, "Decorative rug remains walkable")
	game.free()
	# G4.6: real imported mesh and deterministic fit, without GPU allocation.
	var projection_api = load("res://scripts/rendering/furniture_projection.gd")
	var imported_table = projection_api.MODEL.instantiate()
	var table_meshes: Array[Node] = imported_table.find_children("*", "MeshInstance3D", true, false)
	if imported_table is MeshInstance3D:
		table_meshes.push_front(imported_table)
	_check(table_meshes.size() == 1, "Licensed dining table imports as a single mesh")
	if table_meshes.size() == 1:
		var table_bounds: AABB = (table_meshes[0] as MeshInstance3D).get_aabb()
		var scaled_bounds: Vector3 = table_bounds.size * projection_api.fit_scale(table_bounds)
		_check(table_bounds.has_volume() and scaled_bounds.is_equal_approx(projection_api.TARGET_SIZE), "Imported mesh fits normalized footprint")
	imported_table.free()
	_check(projection_api.RESOLUTION == Vector2i(192, 128), "Static furniture rendering baseline has bounded texture resolution")
	for id in ["DiningTable", "CoffeeTable", "Bed", "Sofa", "Cabinet"]:
		var source: PackedScene = projection_api.source_for(id)
		var instance := source.instantiate()
		_check(instance is Node3D and (instance is MeshInstance3D or not instance.find_children("*", "MeshInstance3D", true, false).is_empty()), "Sourced furniture model imports with mesh geometry")
		instance.free()
	_check(projection_api.source_for("KitchenCounter") == null, "Custom sink and stove retain existing fallback")
	# G5.2: mesh-based depth intervals must preserve the space under a table.
	var shared_furniture_api = load("res://scripts/rendering/shared_furniture_scene.gd")
	var shared_furniture = shared_furniture_api.new()
	var model_root := Node3D.new()
	root.add_child(model_root)
	shared_furniture.build_geometry(model_root, [{"id": "DiningTable", "kind": "table", "bounds": Rect2(-56, -32, 112, 64)}])
	var has_tabletop := false
	var blocked_under_table := false
	for volume in shared_furniture.depth_boxes:
		var box: AABB = volume
		if box.has_point(Vector3(0.0, 0.72, 0.0)):
			has_tabletop = true
		if box.has_point(Vector3(0.0, 0.30, 0.0)):
			blocked_under_table = true
	_check(shared_furniture.depth_boxes.size() >= 6 and has_tabletop, "G5.2 occlusion includes actual elevated tabletop and legs")
	_check(not blocked_under_table, "G5.2 furniture depth preserves space below table")
	# A1.0: downloaded art must fit the current footprint without altering proxies.
	var licensed_api = load("res://scripts/assets/realistic_visuals.gd")
	for excluded in ["bed","cabinet","electric_stove","television","tea_set","nightstand"]:
		_check(not licensed_api.approved_for_scene(excluded,excluded), "A1.9.1 unsuitable art remains library only: " + excluded)
	_check(licensed_api.approved_for_scene("sofa","Sofa") and licensed_api.approved_for_scene("cutting_board","Board"), "A1.9.1 accepted models remain available in rooms")
	for fixture in [["sofa","Sofa"],["table","DiningTable"],["table","CoffeeTable"],["chair","Chair"],["cabinet","Cabinet"],["bed","Bed"],["electric_stove","Stove"],["nightstand","Nightstand"],["cutting_board","Board"],["television","TV"],["alarm_clock","Clock"],["tea_set","TeaSet"]]:
		var licensed_path: String = licensed_api.path_for(fixture[0],fixture[1])
		if not ResourceLoader.exists(licensed_path):
			_check(OS.get_environment("CI") != "true", "A1.0 CI imported licensed asset: " + licensed_path)
			continue
		var mount := Node3D.new()
		model_root.add_child(mount)
		var visual: Node3D = licensed_api.attach(mount,fixture[0],fixture[1],Vector2(1.5,1.0))
		_check(visual != null, "A1.0 licensed visual instantiates: " + licensed_path)
		if visual != null:
			var fitted: AABB = licensed_api._bounds(visual,mount)
			_check(fitted.has_volume() and fitted.size.x <= 1.501 and fitted.size.z <= 1.001 and absf(fitted.position.y) <= 0.001, "A1.0 uniform fit and grounded mesh")
		mount.free()
	# A1.9.3: semantic IDs preserve the original upload filenames.
	var generated_api = load("res://scripts/assets/generated_visuals.gd")
	_check(generated_api.path_for("STOVE").ends_with("SE-WARDROBE-001.glb") and generated_api.path_for("DOOR").ends_with("SE-CABINET-001.glb"), "A1.9.3 inspected semantic mapping")
	for key in ["BED","STOVE","DOOR","COUNTER"]:
		var generated_path: String = generated_api.path_for(key)
		if not ResourceLoader.exists(generated_path):
			_check(OS.get_environment("CI") != "true", "A1.9.3 generated asset imported: " + key)
			continue
		var generated_mount := Node3D.new()
		model_root.add_child(generated_mount)
		var generated_model: Node3D = generated_api.attach(generated_mount,key,Vector2(1.6,2.1) if key == "BED" else Vector2.ZERO)
		_check(generated_model != null, "A1.9.3 calibrated asset instantiates: " + key)
		if generated_model != null:
			var measured: AABB = generated_api.exact_bounds(generated_model,generated_mount)
			_check(measured.has_volume() and absf(measured.position.y) < 0.002, "A1.9.3 grounded asset: " + key)
			if key == "BED":
				_check(absf(measured.size.x - 1.6) < 0.002 and absf(measured.size.z - 2.1) < 0.002 and absf(measured.size.y - 0.83) < 0.002, "A1.9.3 bed fits gameplay footprint")
				for child in generated_model.find_children("*","MeshInstance3D",true,false):
					var bed_part := child as MeshInstance3D
					var bed_mat := bed_part.get_active_material(0) as StandardMaterial3D
					if bed_mat != null:
						_check(bed_mat.albedo_color.r < 0.85 and float(bed_mat.get_meta("generated_ambient_scale",1.0)) < 0.5, "A1.9.4 generated bed highlights and ambient correction")
		generated_mount.free()
	# A1.1 source skeleton and all directional clips must resolve in CI.
	var licensed_character = load("res://scripts/assets/licensed_character.gd")
	if ResourceLoader.exists(licensed_character.MODEL):
		var character_mount := Node3D.new()
		model_root.add_child(character_mount)
		var real_character: Node3D = licensed_character.attach(character_mount)
		_check(real_character != null, "A1.1 imported skeletal character instantiates")
		if real_character != null:
			var player: AnimationPlayer = licensed_character.animation_player(real_character)
			for mode in ["idle","walk","walk_b","strafe_l","strafe_r"]:
				licensed_character.sample(real_character,mode,0.4)
				_check(player.current_animation == licensed_character.clip_for(player,mode), "A1.1 directional animation samples " + mode)
		character_mount.free()
	else:
		_check(OS.get_environment("CI") != "true", "A1.1 CI includes licensed character resource")
	# G5.6 shadows use actual height and preserve room boundaries.
	var ground_shadow_api = load("res://scripts/rendering/ground_shadow.gd")
	var shadow_hull: PackedVector2Array = ground_shadow_api.wall(Rect2(0, 0, 20, 40), 100.0)
	var extends_right := false
	var extends_up := false
	for vertex in shadow_hull:
		extends_right = extends_right or vertex.x > 20.0
		extends_up = extends_up or vertex.y < 0.0
	_check(shadow_hull.size() >= 4 and extends_right and extends_up, "G5.6 wall shadow projects height along shared key light direction")
	var shadow_room := Rect2(-10, -20, 40, 70)
	var clipped_shadows: Array = ground_shadow_api.clip_to_room(shadow_hull, shadow_room)
	var shadow_inside := not clipped_shadows.is_empty()
	for polygon in clipped_shadows:
		for vertex in polygon:
			shadow_inside = shadow_inside and shadow_room.grow(0.01).has_point(vertex)
	_check(shadow_inside, "G5.6 projected shadows are clipped to room bounds")
	_check(shared_furniture.ground_shadows.size() == 1 and shared_furniture.ground_shadows[0].size() >= 3, "G5.6 furniture shadow is derived from actual mesh parts")
	# G5.9: shared walls use actual mesh depth, retain openings and never
	# contaminate the independent furniture-only occlusion volumes.
	var prop_depth_count: int = shared_furniture.depth_boxes.size()
	var joined_wall_fixture := {"strips": [Rect2(-160, -8, 120, 16), Rect2(40, -8, 120, 16)], "edges": []}
	var shared_walls: Node3D = shared_furniture.build_wall_geometry(model_root, joined_wall_fixture, TacticalFloor.WALL_RENDER_HEIGHT)
	_check(shared_furniture.walls_in_scene and shared_walls.get_child_count() == 4, "G5.9 wall body and cap geometry share the furniture scene")
	var opening_clear := true
	var full_height := 0.0
	for wall_piece in shared_walls.get_children():
		var wall_part := wall_piece as MeshInstance3D
		var wall_bounds: AABB = wall_part.global_transform * wall_part.get_aabb()
		opening_clear = opening_clear and not wall_bounds.has_point(Vector3(0, 0.7, 0))
		full_height = maxf(full_height, wall_bounds.end.y)
	_check(opening_clear and is_equal_approx(full_height, world_scale.WALL_CUTAWAY_METERS), "G5.9 walls preserve openings and exact cutaway height")
	_check(is_equal_approx(TacticalFloor.WALL_RENDER_HEIGHT / world_scale.UNITS_PER_METER, world_scale.WALL_CUTAWAY_METERS) and world_scale.WALL_CUTAWAY_METERS > world_scale.OPERATOR_ORTHO_METERS, "shared wall section exceeds standing operator height")
	for zoom_value in [0.65, 1.1, 2.0, 3.8]:
		var prior_ratio: float = 0.28 * (1.0 - exp(-(112.0 * float(zoom_value) / (270.0 / tan(deg_to_rad(36.0 * 0.5)))) / 0.28))
		var revised_ratio: float = TacticalFloor.perspective_height_ratio(float(zoom_value), 540.0)
		_check(is_equal_approx(1.4 / prior_ratio, world_scale.WALL_CUTAWAY_METERS / revised_ratio), "wall section height change preserves conceptual camera distance")
	_check(shared_furniture.depth_boxes.size() == prop_depth_count, "G5.9 wall volumes are not duplicated into furniture occlusion")
	var cap_part := shared_walls.get_child(1) as MeshInstance3D
	_check(cap_part.material_override is ShaderMaterial and (cap_part.material_override as ShaderMaterial).shader != null, "A1.11 architectural cut section uses shared world-space markings")
	var rim_fixture := [{"strips": [Rect2(-80,-8,160,16)], "edges": [[Vector2(-80,-8), Vector2(80,-8), Vector2.UP]]}]
	var rim_wall: Node3D = shared_furniture.build_wall_geometry(model_root, rim_fixture[0], TacticalFloor.WALL_RENDER_HEIGHT)
	var rim := rim_wall.get_node_or_null("CutawayRim") as MeshInstance3D
	_check(rim != null and rim.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and rim.mesh.get_surface_count() == 1, "A1.11 perimeter marking uses one non-shadow-casting mesh")
	# G6.0: real ground receivers use the gameplay plane without new collisions.
	var ground_fixture := [
		{"id": "Foundation", "bounds": Rect2(-160, -120, 320, 240), "material": "concrete", "tint": Color.WHITE, "repeat": 256.0, "height": -0.008},
		{"id": "Room", "bounds": Rect2(-120, -80, 240, 160), "material": "wood", "tint": Color.WHITE, "repeat": 200.0, "height": 0.0},
		{"id": "Rug", "bounds": Rect2(-40, -30, 80, 60), "material": "carpet", "tint": Color.WHITE, "repeat": 180.0, "height": 0.009}
	]
	var shared_ground: Node3D = shared_furniture.build_ground_geometry(model_root, ground_fixture)
	_check(shared_furniture.ground_in_scene and shared_ground.get_child_count() == ground_fixture.size(), "G6.0 ground surfaces share 3D world with walls and furniture")
	for ground_spec in ground_fixture:
		var receiver := shared_ground.get_node(String(ground_spec["id"])) as MeshInstance3D
		var receiver_plane := receiver.mesh as PlaneMesh
		var ground_bounds: Rect2 = ground_spec["bounds"]
		_check(receiver_plane.size.is_equal_approx(ground_bounds.size / world_scale.UNITS_PER_METER) and is_equal_approx(receiver.position.y, float(ground_spec["height"])), "G6.0 receiver preserves exact map footprint and height")
		_check(receiver.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and receiver.material_override is StandardMaterial3D, "G6.0 receiver uses lit material without casting ground shadows")
	_check(shared_furniture.depth_boxes.size() == prop_depth_count, "G6.0 ground receivers do not alter operator occlusion volumes")
	var contact_api = load("res://scripts/rendering/contact_ambient.gd")
	var contact_rects: Array[Rect2] = [Rect2(40, 40, 20, 20)]
	var contact_image: Image = contact_api.mask(Rect2(0, 0, 100, 100), contact_rects, Vector2i(100, 100), 12.0)
	_check(contact_image.get_pixel(50, 50).a > 0.30 and contact_image.get_pixel(65, 50).a > contact_image.get_pixel(70, 50).a and is_zero_approx(contact_image.get_pixel(90, 90).a), "A1.12 contact layer fades outside footprint")
	contact_rects.append(contact_rects[0])
	var duplicated_contact: Image = contact_api.mask(Rect2(0, 0, 100, 100), contact_rects, Vector2i(100, 100), 12.0)
	_check(contact_image.get_data() == duplicated_contact.get_data(), "A1.12 overlapping contact shadows do not accumulate")
	# Actual native-size room set is exercised without a viewport.
	var room_trial_root := Node3D.new()
	model_root.add_child(room_trial_root)
	var room_trial_specs: Array = []
	for spec in load("res://scripts/world/interior_layout.gd").furniture_specs(false):
		if bool(spec.get("room_trial", false)):
			room_trial_specs.append(spec)
	var room_trial_renderer = shared_furniture_api.new()
	room_trial_renderer.build_geometry(room_trial_root, room_trial_specs)
	_check(room_trial_specs.size() == 3, "A1.13 coordinated bedroom furniture set")
	for spec in room_trial_specs:
		var trial_prop := room_trial_root.get_node(String(spec["id"])) as Node3D
		var resource_path: String = licensed_api.path_for(String(spec["kind"]), String(spec["id"]))
		if ResourceLoader.exists(resource_path):
			var imported := trial_prop.get_node_or_null("LicensedVisual") as Node3D
			_check(imported != null and imported.has_meta("room_trial") and imported.scale.is_equal_approx(Vector3.ONE), "A1.13 verified native room model: " + String(spec["id"]))
			if imported != null:
				var fit_bounds: AABB = licensed_api._bounds(imported, trial_prop)
				var footprint: Rect2 = spec["bounds"]
				_check(absf(fit_bounds.position.y) < 0.005 and fit_bounds.size.x <= footprint.size.x / 80.0 + 0.005 and fit_bounds.size.z <= footprint.size.y / 80.0 + 0.005, "A1.13 native model grounded inside collision footprint")
		else:
			_check(OS.get_environment("CI") != "true", "A1.13 CI imported room model: " + resource_path)
	_check(not room_trial_renderer.depth_boxes.is_empty(), "A1.13 imported art participates in occlusion")
	if ResourceLoader.exists(licensed_api.path_for("alarm_clock","BedroomClock")) and ResourceLoader.exists(licensed_api.path_for("nightstand","BedroomNightstand")):
		_check(room_trial_root.has_node("BedroomNightstand/ClockSocket/LicensedVisual"), "A1.13 clock placed on measured nightstand surface")
	room_trial_root.free()
	room_trial_renderer.free()
	var environment_mode_api = load("res://scripts/world/environment_mode.gd")
	var classic_specs: Array = environment_mode_api.furniture(false, 0)
	_check(classic_specs == load("res://scripts/world/interior_layout.gd").furniture_specs(false), "A1.15 Classic layout unchanged")
	for variant in [1,2]:
		_check(environment_mode_api.preview_spawns(22.0, variant).size() == 2, "A1.15 preview room has independent clear deployment points")
		var preview_specs: Array = environment_mode_api.furniture(false, variant)
		var preview_root := Node3D.new()
		model_root.add_child(preview_root)
		var preview_renderer = shared_furniture_api.new()
		preview_renderer.build_geometry(preview_root, preview_specs.slice(0,3))
		for preview_spec in preview_specs.slice(0,3):
			var preview_mount := preview_root.get_node(String(preview_spec["id"])) as Node3D
			var authored_model := preview_mount.get_node_or_null("BlenderRuntime") as Node3D
			if authored_model != null:
				var authored_bounds: AABB = licensed_api._bounds(authored_model, preview_mount)
				var target: Rect2 = preview_spec["bounds"]
				_check(authored_bounds.size.x <= target.size.x / 80.0 + 0.005 and authored_bounds.size.z <= target.size.y / 80.0 + 0.005 and absf(authored_bounds.position.y) < 0.005, "A1.15 Blender model fits solid footprint")
				_check(authored_model.get_meta("blender_palette") == environment_mode_api.palette(variant), "A1.15 requested finish selected")
			else:
				_check(OS.get_environment("CI") != "true", "A1.15 CI must load authored Blender model")
		_check(not preview_renderer.depth_boxes.is_empty(), "A1.15 Blender depth bounds populated")
		preview_root.free()
		preview_renderer.free()
	var bedding_root := Node3D.new()
	model_root.add_child(bedding_root)
	shared_furniture._build_prop(bedding_root, "bed", "Bed", Vector2(1.6, 2.1))
	var spread := bedding_root.get_node_or_null("DrapedBedspread") as MeshInstance3D
	_check(spread != null and spread.mesh is ArrayMesh and spread.get_aabb().size.x <= 1.6 and spread.get_aabb().size.z <= 2.1 and spread.get_aabb().size.y > 0.05, "A1.12 draped textile stays inside bed footprint with actual fold depth")
	bedding_root.free()
	if ResourceLoader.exists("res://assets/environment/realistic/terrain/interior_wood_diff.jpg"):
		var wood_receiver := shared_ground.get_node("Room") as MeshInstance3D
		var wood_material := wood_receiver.material_override as StandardMaterial3D
		_check(wood_material.normal_enabled and wood_material.normal_texture != null and wood_material.roughness_texture != null, "A1.11 scanned wood uses matched PBR channels")
		var plaster_part := shared_walls.get_child(0) as MeshInstance3D
		var plaster_material := plaster_part.material_override as StandardMaterial3D
		_check(plaster_material.normal_enabled and plaster_material.roughness_texture != null, "A1.11 scanned plaster uses matched PBR channels")
	# G6.1: lighting zones are independent of zoom and collision geometry.
	var lighting_api = load("res://scripts/rendering/map_lighting_profile.gd")
	var lighting_fixture := [{"bounds": Rect2(-160, -80, 160, 160)}, {"bounds": Rect2(0, -80, 160, 160)}]
	var light_zones: Array = lighting_api.zones_for_rooms(lighting_fixture)
	var first_layer: int = lighting_api.layer_at(Vector2(-80, 0), light_zones)
	var second_layer: int = lighting_api.layer_at(Vector2(80, 0), light_zones)
	_check(first_layer != second_layer and (first_layer & second_layer) == 0 and lighting_api.layer_at(Vector2(500, 500), light_zones) == lighting_api.OUTSIDE_LAYER, "G6.1 indoor zones and exterior have distinct lighting layers")
	shared_furniture.lighting_zones = light_zones
	var zone_lights: Node3D = shared_furniture.build_zone_lights(model_root)
	_check(zone_lights.get_child_count() == 2 and (zone_lights.get_child(0) as OmniLight3D).light_cull_mask == first_layer and (zone_lights.get_child(1) as OmniLight3D).light_cull_mask == second_layer, "G6.1 room lights use their own layer masks")
	for camera_height in [5.0, 20.0, 50.0, 120.0]:
		var clip_depth: Vector2 = lighting_api.camera_depth(camera_height, 2.5)
		_check(clip_depth.x < camera_height - 2.5 and clip_depth.y > camera_height and lighting_api.shadow_distance(camera_height) >= camera_height + 1.0, "G6.1 camera and shadow depth include scene at all tested zooms")
	_check(lighting_api.INDOOR != lighting_api.OUTDOOR, "G6.1 separate indoor and outdoor ambient profiles")
	var preview_art_api = load("res://scripts/rendering/preview_art_profile.gd")
	var preview_lights: Array = preview_art_api.zones(light_zones)
	_check(preview_lights[0]["layer"] == light_zones[0]["layer"] and preview_lights[0]["energy"] < light_zones[0]["energy"], "A1.19 preview lighting retains room masks with balanced energy")
	_check(preview_lights[0]["height"] != light_zones[0]["height"], "A1.19 preview lighting does not mutate Classic source")
	var finish_renderer = shared_furniture_api.new()
	finish_renderer.preview_art = true
	finish_renderer.lighting_zones = preview_lights
	var finish_base := StandardMaterial3D.new()
	var finish_edges := [[Vector2(-140,-60),Vector2(-20,-60),Vector2.DOWN],[Vector2(-140,-60),Vector2(-20,-60),Vector2.UP],[Vector2(400,400),Vector2(500,400),Vector2.DOWN]]
	var finish_mount: Node3D = finish_renderer._build_room_wall_finishes(model_root,finish_edges,1.375,finish_base)
	_check(finish_mount.get_child_count() == 4, "A1.19 room finishes exclude exterior edges and create paired panel and trim")
	for finish_part in finish_mount.get_children():
		_check(finish_part is MeshInstance3D and finish_part.layers == first_layer and finish_part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "A1.19 wall finish is room-lit render-only geometry")
	_check(finish_renderer.depth_boxes.is_empty(), "A1.19 wall finishes do not modify existing prop occlusion")
	finish_mount.free()
	finish_renderer.free()
	shared_furniture.free()
	model_root.free()
	# A0.3 asset-only modules must stay independent of runtime collisions.
	var asset_api = load("res://scripts/assets/asset_catalog.gd")
	var architecture_api = load("res://scripts/assets/architecture_models.gd")
	var asset_errors: PackedStringArray = asset_api.validate()
	_check(asset_errors.is_empty(), "A0.3 catalog resources resolve")
	_check(asset_api.query("architecture").size() == 12, "A0.3 architectural catalog coverage")
	_check(asset_api.audio_stream("footsteps", "wood", 0) is AudioStream and asset_api.audio_stream("weather", "rain") is AudioStream, "A0.2 imported audio streams resolve")
	for architecture_id in architecture_api.ids():
		var architecture_instance: Node3D = asset_api.build_architecture(architecture_id)
		_check(is_instance_valid(architecture_instance) and architecture_instance.get_child_count() > 0, "A0.3 original architectural model builds")
		if is_instance_valid(architecture_instance):
			_check(architecture_instance.get_meta("asset_id") == architecture_id and architecture_instance.find_children("*", "MeshInstance3D", true, false).size() > 0, "A0.3 model has mesh and stable identity")
			architecture_instance.free()
	_check(architecture_api.solid_footprint("wall_plaster").size.is_equal_approx(Vector2(2.0, 0.35)), "A0.3 wall footprint matches metre dimensions")
	_check(not architecture_api.solid_footprint("door_wood").has_area() and not architecture_api.solid_footprint("stairs_straight").has_area(), "A0.3 openings and floor links need explicit map interaction")
	_check(asset_api.build_architecture("unknown") == null, "A0.3 unknown asset returns null")
	_test_a04_interior_library()
	_test_a05_outdoor_library()
	_test_a06_vehicle_library()
	_test_a07_character_library()
	_test_a08_effect_library()
	# C0.1: campaign metadata and building plan share the current layout.
	var campaign_api = load("res://scripts/campaign/campaign_catalog.gd")
	var building_api = load("res://scripts/world/building_plan.gd")
	var campaign_context: Dictionary = campaign_api.initial_context()
	var campaign_plan: Dictionary = campaign_context["building"]
	var campaign_errors: PackedStringArray = building_api.validate(campaign_plan)
	_check(campaign_errors.is_empty() and campaign_plan["floors"].size() == 2, "C0.1 existing two-floor building plan validates")
	_check(campaign_api.can_launch("training_01", []) and not campaign_api.can_launch("training_02", ["training_01"]) and not campaign_api.can_launch("unknown", []), "C0.1 unavailable and unknown missions cannot launch")
	var broken_plan: Dictionary = campaign_plan.duplicate(true)
	broken_plan["floors"][0]["deployment"] = [Vector2(-250, 120)]
	var blocked_errors: PackedStringArray = building_api.validate(broken_plan)
	_check(not blocked_errors.is_empty(), "C0.1 plan rejects blocked deployment")
	# G4.4: default map uses real openings on both floors, not the fixture.
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	_check(is_equal_approx(game.route_validator.shape.radius, world_scale.OPERATOR_BODY_RADIUS + 2.0), "Default route sweep uses scaled operator clearance")
	for member in game.operator_roster:
		var shape_node := member.get_node("CollisionShape2D") as CollisionShape2D
		_check(is_equal_approx((shape_node.shape as CircleShape2D).radius, world_scale.OPERATOR_BODY_RADIUS) and member.allow_peer_overlap and member.scaled_world_clearance, "Default world keeps scaled physical body and permits peer overlap")
	var layout_api = load("res://scripts/world/interior_layout.gd")
	var clearance: float = game.route_validator.shape.radius
	var spawn_positions: Array = []
	for member in game.operator_roster:
		_check(layout_api.spawn_is_clear(member.position, false, clearance, spawn_positions), "G5.3 operator starts outside furniture and walls with full clearance")
		spawn_positions.append(member.position)
	_check(not layout_api.spawn_is_clear(Vector2(-250, 120), false, clearance), "G5.3 former spawn is correctly rejected inside the coffee table")
	var repaired_spawn: Vector2 = layout_api.find_clear_spawn(Vector2(-250, 120), false, clearance)
	_check(repaired_spawn.is_finite() and layout_api.spawn_is_clear(repaired_spawn, false, clearance), "G5.3 blocked spawn resolves to free floor")
	for floor_key in game.floor_registry.floors:
		var current_floor: TacticalFloor = game.floor_registry.floors[floor_key]
		for point in layout_api.START_POINTS:
			_check(layout_api.spawn_is_clear(point, floor_key == &"upper", clearance), "G5.3 planned start has clearance on both floor layouts")
		var expected_props := ["Bed", "BedroomNightstand", "BedroomCabinet", "KitchenCounter", "Sofa", "CoffeeTable", "Cabinet", "DiningTable", "DiningChair"]
		var actual_props: Array = []
		var interior_body := current_floor.get_node("Furniture") as StaticBody2D
		for item in current_floor.furniture_specs():
			actual_props.append(item["id"])
			var collision := interior_body.get_node_or_null(str(item["id"])) as CollisionShape2D
			_check(is_instance_valid(collision) and environment_api.bounds_for_shape(collision) == item["bounds"], "G5 furnished interior collision matches prop footprint")
			if item["id"] == "DiningChair":
				var chair_bounds: Rect2 = item["bounds"]
				_check(chair_bounds.size.is_equal_approx(Vector2(0.70, 0.70) * world_scale.UNITS_PER_METER), "G5 dining chair uses metre-scale footprint")
		actual_props.sort()
		expected_props.sort()
		_check(not current_floor.legacy_test_layout and actual_props == expected_props and interior_body.get_child_count() == expected_props.size(), "Default floor uses complete G5 furnished interior")
		for spec in current_floor.furniture_specs():
			var bounds: Rect2 = spec["bounds"]
			var furniture_profile: Dictionary = environment_api.furniture_profile(bounds)
			var top: Rect2 = furniture_profile["top"]
			var apron: Rect2 = furniture_profile["apron"]
			_check(top.has_area() and apron.has_area() and bounds.encloses(top) and bounds.encloses(apron), "Furniture depth stays within collision footprint")
			_check(is_equal_approx(top.end.y, apron.position.y) and top.size.x == apron.size.x, "Furniture top and apron meet without a visual gap")
		var door = game.map_objects.get_object(StringName(str(floor_key) + ":door"))
		var origin: Vector2 = door.global_position
		var closed_geometry: Dictionary = door.integrated_door_geometry(0.0)
		var open_geometry: Dictionary = door.integrated_door_geometry(1.0)
		var partial_geometry: Dictionary = door.integrated_door_geometry(0.5)
		var leaf: Rect2 = closed_geometry["leaf"]
		var hinge: Vector2 = closed_geometry["hinge"]
		_check(is_zero_approx(float(closed_geometry["angle"])) and leaf.position.y < float(closed_geometry["start"]) and leaf.end.y > float(closed_geometry["end"]), "A1.7.1 closed leaf seats into both jambs")
		_check(is_equal_approx(float(partial_geometry["angle"]), -PI * 0.25) and is_equal_approx(float(open_geometry["angle"]), -deg_to_rad(168.0)), "A1.7.2 partial pose and angled fully open pose")
		var open_angle: float = open_geometry["angle"]
		var near_edge := hinge + (Vector2(leaf.end.x, leaf.position.y) - hinge).rotated(open_angle)
		var far_edge := hinge + (Vector2(leaf.end.x, leaf.end.y) - hinge).rotated(open_angle)
		var wall_face: float = closed_geometry["half_wall"]
		_check(near_edge.x >= wall_face - 0.5 and far_edge.x - near_edge.x > 12.0, "A1.7.2 open door maintains a widening angled wall gap")
		_check(hinge.is_equal_approx(open_geometry["hinge"]), "A1.7.2 hinge stays fixed throughout the swing")
		var opening_renderer = load("res://scripts/rendering/shared_furniture_scene.gd").new()
		var opening_root := Node3D.new()
		root.add_child(opening_root)
		var depth_model: Node3D = opening_renderer.build_opening_model(opening_root, "DoorDepthTest", door.position, door.rotation, "door", closed_geometry, TacticalFloor.WALL_RENDER_HEIGHT)
		var depth_pivot := depth_model.get_node("LeafPivot") as Node3D
		_check(is_equal_approx(depth_model.rotation.y, -door.rotation) and is_zero_approx(depth_pivot.rotation.y), "A1.7.3 shared model matches map transform and closed pose")
		opening_renderer.update_opening_model(depth_model, "door", open_geometry)
		_check(is_equal_approx(depth_pivot.rotation.y, deg_to_rad(168.0)), "A1.7.3 depth-tested leaf preserves angled open pose")
		_check(depth_model.find_children("*", "MeshInstance3D", true, false).size() >= 6, "A1.7.3 jambs, leaf and hardware are actual shared meshes")
		opening_root.free()
		opening_renderer.free()
		_check(door.body_size().y > game.route_validator.shape.radius * 2.0, "Integrated doorway fits the scaled swept body")
		_check(game.map_objects.object_at(floor_key, origin, 0.0) == door and game.map_objects.object_at(floor_key, origin + Vector2(0, 55), 0.0) == null, "Rotated integrated door hit test follows its footprint")
		var from := origin + Vector2(0, 55)
		var to := origin - Vector2(0, 55)
		var space: PhysicsDirectSpaceState2D = game.get_world_2d().direct_space_state
		_check(game.route_validator.reachable_endpoint(space, from, to).distance_to(to) > 1.0, "Integrated closed door blocks the actual wall opening")
		_check(door.set_prop_state(2), "Integrated door can open")
		var before_pause: float = door.visual_open_fraction
		var was_paused: bool = game.is_paused
		game.is_paused = true
		game._advance_map_doors(0.24)
		_check(door.visual_open_fraction == before_pause, "P2E mission pause freezes integrated door clock")
		game.is_paused = was_paused
		# Geometry fixture explicitly completes the swing independently of
		# any operator positions. The gameplay clock has its own guard.
		door.advance_door(0.24)
		await physics_frame
		await physics_frame
		_check(game.route_validator.reachable_endpoint(space, from, to).distance_to(to) < 0.1, "Integrated open door permits movement through the wall gap")
		var off_center := Vector2(15, 0)
		_check(game.route_validator.reachable_endpoint(space, from + off_center, to + off_center).distance_to(to + off_center) < 0.1, "Compact body fits an off-center doorway path")
		var side_start := from + Vector2(70, 0)
		var side_end := to + Vector2(70, 0)
		var wall_stop: Vector2 = game.route_validator.reachable_endpoint(space, side_start, side_end)
		_check(wall_stop.distance_to(side_end) > 1.0 and wall_stop.y >= origin.y + TacticalFloor.WALL_THICKNESS * 0.5 + world_scale.OPERATOR_BODY_RADIUS, "Wall next to opening preserves visible body clearance")
	var pose_api = load("res://scripts/rendering/compact_pose.gd")
	var adaptive_pose = pose_api.new()
	_check(is_equal_approx(game.route_validator.shape.radius, 22.0), "Compact navigation keeps a small independent safety margin")
	adaptive_pose.advance(23.0, 0.2, false)
	_check(adaptive_pose.amount > 0.99, "Obstacle proximity blends compact visual pose")
	adaptive_pose.advance(100.0, 0.2, true)
	_check(adaptive_pose.amount > 0.99, "Pause freezes adaptive pose")
	adaptive_pose.advance(100.0, 0.2, false)
	_check(adaptive_pose.amount < 0.01, "Clear space restores relaxed visual pose")
	# Exercise the exact rig pose method without allocating a GPU viewport.
	var pose_rig = rig_api.new()
	var shoulder := Node3D.new()
	var elbow := Node3D.new()
	var fixed_torso := Node3D.new()
	pose_rig.add_child(fixed_torso)
	fixed_torso.add_child(shoulder)
	shoulder.add_child(elbow)
	pose_rig.upper = fixed_torso
	pose_rig.arm_joints.append({"shoulder": shoulder, "elbow": elbow, "side": 1.0})
	var original_shoulder := shoulder.position
	pose_rig._apply_compact_pose(1.0)
	_check(fixed_torso.scale == Vector3.ONE and shoulder.scale == Vector3.ONE and elbow.scale == Vector3.ONE and shoulder.position == original_shoulder, "Close obstacle pose never rescales character or moves joint anchors")
	_check(shoulder.rotation.length() > 0.1 and elbow.rotation.length() > 0.1, "Close obstacle pose rotates shoulder and elbow joints")
	pose_rig._apply_compact_pose(0.0)
	_check(shoulder.rotation.is_zero_approx() and elbow.rotation.is_zero_approx(), "Open space restores original arm pose")
	pose_rig.free()
	_check(character_visual.TORSO.get_size() == Vector2(128, 128) and character_visual.ARM_LEFT.get_size() == Vector2(128, 128) and character_visual.ARM_RIGHT.get_size() == Vector2(128, 128), "Fallback body and arm layers retain fixed source scale")
	var tap_door = game.map_objects.get_object(&"ground:door")
	var tap_position: Vector2 = root.get_canvas_transform() * tap_door.global_position
	_check(game._try_map_object_tap(tap_position) and game.object_panel.visible and game._selected_map_object() == tap_door, "Direct map tap selects the correct object panel")
	game.free()
	print("Movement regression failures: %d" % failures)
	quit(1 if failures > 0 else 0)


func _test_a04_interior_library() -> void:
	var catalog = load("res://scripts/assets/asset_catalog.gd")
	var factory = load("res://scripts/assets/interior_models.gd")
	_check(catalog.query("interior").size() == 18 and factory.ids().size() == 18, "A0.4 complete interior catalog")
	_check(catalog.validate().is_empty(), "A0.4 asset resources resolve")
	for interior_id in factory.ids():
		var interior_instance: Node3D = catalog.build_interior(interior_id)
		_check(is_instance_valid(interior_instance), "A0.4 build " + String(interior_id))
		if not is_instance_valid(interior_instance):
			continue
		var dimensions: Vector3 = factory.specification(interior_id)["size"]
		var footprint: Rect2 = factory.solid_footprint(interior_id)
		_check(footprint.size.is_equal_approx(Vector2(dimensions.x, dimensions.z)) and interior_instance.get_meta("asset_id") == interior_id, "A0.4 metre footprint and identity")
		_check(interior_instance.find_children("*", "MeshInstance3D", true, false).size() >= 3, "A0.4 visual mesh parts")
		interior_instance.free()
	_check(catalog.build_interior("unknown") == null, "A0.4 unknown model handled safely")


func _test_a05_outdoor_library() -> void:
	var catalog = load("res://scripts/assets/asset_catalog.gd")
	var factory = load("res://scripts/assets/outdoor_models.gd")
	_check(catalog.query("outdoor").size() == 16 and factory.ids().size() == 16, "A0.5 complete outdoor catalog")
	_check(catalog.validate().is_empty(), "A0.5 catalog resources resolve")
	for outdoor_id in factory.ids():
		var instance: Node3D = catalog.build_outdoor(outdoor_id, 42)
		_check(is_instance_valid(instance), "A0.5 build " + String(outdoor_id))
		if not is_instance_valid(instance):
			continue
		var declared: Vector2 = factory.specification(outdoor_id)["footprint"]
		_check(factory.solid_footprint(outdoor_id).size.is_equal_approx(declared), "A0.5 footprint matches metadata")
		_check(instance.get_meta("asset_id") == outdoor_id and not instance.find_children("*", "MeshInstance3D", true, false).is_empty(), "A0.5 visual geometry and identity")
		if outdoor_id == "streetlight":
			_check(instance.get_node_or_null("LightSocket") is Marker3D, "A0.5 streetlight placement socket")
		if outdoor_id == "grass_patch":
			_check(instance.get_child_count() == 1, "A0.5 grass batched into one mesh")
		instance.free()
	_check(factory.solid_footprint("tree_broadleaf").size.x < 0.5 and not factory.solid_footprint("grass_patch").has_area(), "A0.5 trunk clearance and nonblocking grass")
	_check(catalog.build_outdoor("unknown") == null, "A0.5 unknown model handled safely")


func _test_a06_vehicle_library() -> void:
	var catalog = load("res://scripts/assets/asset_catalog.gd")
	var factory = load("res://scripts/assets/vehicle_models.gd")
	_check(catalog.query("vehicle").size() == 9 and factory.ids().size() == 9, "A0.6 complete vehicle catalog")
	_check(catalog.validate().is_empty(), "A0.6 catalog resources resolve")
	for vehicle_id in factory.ids():
		var instance: Node3D = catalog.build_vehicle(vehicle_id)
		_check(is_instance_valid(instance), "A0.6 build " + String(vehicle_id))
		if not is_instance_valid(instance):
			continue
		var dimensions: Vector3 = factory.specification(vehicle_id)["size"]
		var footprint: Rect2 = factory.solid_footprint(vehicle_id)
		_check(footprint.size.is_equal_approx(Vector2(dimensions.x, dimensions.z)) and instance.get_meta("asset_id") == vehicle_id, "A0.6 metre footprint and identity")
		var parts := instance.find_children("*", "MeshInstance3D", true, false)
		_check(parts.size() >= 16, "A0.6 assembled vehicle geometry")
		var shell_found := false
		for piece in parts:
			var mesh_part := piece as MeshInstance3D
			if mesh_part.mesh is ArrayMesh and mesh_part.mesh.get_aabb().size.z > dimensions.z * 0.85:
				shell_found = true
		_check(shell_found, "A0.6 bevelled body shell")
		instance.free()
	_check(catalog.build_vehicle("unknown") == null and not factory.solid_footprint("unknown").has_area(), "A0.6 unknown model handled safely")


func _test_a07_character_library() -> void:
	var catalog = load("res://scripts/assets/asset_catalog.gd")
	var characters = load("res://scripts/assets/character_models.gd")
	var animations = load("res://scripts/assets/character_animations.gd")
	_check(catalog.query("character").size() == 7 and catalog.query("animation").size() == 6 and catalog.validate().is_empty(), "A0.7 character and animation catalog resolves")
	for character_id in characters.ids():
		var preview: Node3D = catalog.build_character(character_id)
		_check(is_instance_valid(preview), "A0.7 build " + String(character_id))
		if not is_instance_valid(preview):
			continue
		var player := preview.get_node_or_null("PreviewAnimations") as AnimationPlayer
		_check(player != null and player.get_animation_list().size() == 6, "A0.7 shared animation player")
		var required_parts := ["Body/TorsoPivot/Torso", "Body/TorsoPivot/Face", "Body/TorsoPivot/ShoulderL/Arm", "Body/TorsoPivot/ShoulderR/Arm", "Body/HipL/Thigh", "Body/HipR/Thigh", "Body/HipL/Knee/Ankle/Shoe", "Body/HipR/Knee/Ankle/Shoe"]
		var complete_body := true
		for required_part in required_parts:
			if not preview.get_node_or_null(required_part) is MeshInstance3D:
				complete_body = false
		_check(complete_body and preview.find_children("*", "MeshInstance3D", true, false).size() >= 17, "A0.7 articulated body mesh")
		_check(is_equal_approx(float(preview.get_meta("height_metres")), float(characters.specification(character_id)["height"])), "A0.7 height metadata")
		for clip_id in animations.ids():
			var clip: Animation = player.get_animation(clip_id)
			_check(clip != null and clip.length > 0.0, "A0.7 valid animation " + String(clip_id))
			if clip == null:
				continue
			for track in range(clip.get_track_count()):
				var target_path := String(clip.track_get_path(track)).get_slice(":", 0)
				_check(preview.has_node(NodePath(target_path)), "A0.7 animation track resolves")
		preview.free()
	_check(catalog.build_character("unknown") == null and catalog.build_animation("unknown") == null, "A0.7 unknown assets handled safely")


func _test_a08_effect_library() -> void:
	var catalog = load("res://scripts/assets/asset_catalog.gd")
	var effects = load("res://scripts/assets/effect_library.gd")
	_check(catalog.query("effect").size() == 10 and catalog.validate().is_empty(), "A0.8 effect catalog resolves")
	for effect_id in effects.ids():
		var full: Node3D = catalog.build_effect(effect_id)
		var reduced: Node3D = catalog.build_effect(effect_id, 0.5)
		_check(is_instance_valid(full) and is_instance_valid(reduced), "A0.8 build " + String(effect_id))
		if full == null or reduced == null:
			if full != null:
				full.free()
			if reduced != null:
				reduced.free()
			continue
		var full_count := 0
		var reduced_count := 0
		var emitters_valid := true
		for child in full.get_children():
			var emitter := child as CPUParticles3D
			if emitter == null:
				emitters_valid = false
				continue
			full_count += emitter.amount
			emitters_valid = emitters_valid and emitter.mesh != null and emitter.lifetime > 0.0 and not emitter.emitting
		for child in reduced.get_children():
			var emitter := child as CPUParticles3D
			if emitter != null:
				reduced_count += emitter.amount
		_check(emitters_valid and full_count == effects.particle_count(effect_id) and full_count <= effects.MAX_PARTICLES_PER_EFFECT and reduced_count <= full_count, "A0.8 bounded emitters and quality")
		full.free()
		reduced.free()
	_check(catalog.build_effect("rain", 1.0, false) == null and catalog.build_effect("unknown") == null, "A0.8 outdoor rain rule and unknown effect")
