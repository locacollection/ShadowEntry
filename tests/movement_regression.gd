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

func _run() -> void:
	var game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
	var start: Vector2 = game.operative.global_position
	game._begin_route_gesture(root.get_canvas_transform() * start)
	game._update_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	game._finish_route_gesture(root.get_canvas_transform() * Vector2(150, -145))
	var route: Array[Vector2] = game.planned_route.duplicate()
	_check(route.size() < 2 or route.back().x < 66.0, "Blocked segment cannot cross partition")
	# Reset using a fresh scene to isolate gesture cases.
	game.free()
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	await physics_frame
	await physics_frame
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
	game.free()
	print("Movement regression failures: %d" % failures)
	quit(1 if failures > 0 else 0)
