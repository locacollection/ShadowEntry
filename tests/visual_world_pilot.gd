extends SceneTree
const Pilot = preload("res://scripts/world/visual_world_pilot.gd")
const Layout = preload("res://scripts/world/interior_layout.gd")
const Scale = preload("res://scripts/world/world_scale.gd")
const Fixture = preload("res://scenes/world/visual_world_pilot.tscn")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(condition: bool, description: String) -> void:
	if not condition:
		failures += 1
		push_error(description)

func _run() -> void:
	for p in [Vector2.ZERO, Vector2(80, -160), Vector2(-446, 296), Vector2(0.3, -0.7)]:
		_check(Pilot.to_game(Pilot.to_world(p, 2.0)).is_equal_approx(p), "meter round-trip")
	_check(Pilot.to_world(Vector2(80, -160)).is_equal_approx(Vector3(1, 0, -2)), "80 units = 1 meter")
	var hit: Variant = Pilot.ground_intersection(Vector3(1, 4, -2), Vector3.DOWN)
	_check(hit == Vector2(80, -160), "ray to gameplay plane")
	_check(Pilot.ground_intersection(Vector3.UP, Vector3.RIGHT) == null, "parallel ray rejected")
	_check(Pilot.ground_intersection(Vector3.UP, Vector3.UP) == null, "backward ray rejected")
	var rectangles: Array[Rect2] = [Rect2(0, 0, 80, 40), Rect2(40, 0, 80, 40)]
	var cap_area := 0.0
	var side_area := 0.0
	for quad in Pilot.wall_quads(rectangles, 2.0):
		var p: Array = quad["points"]
		var a: Vector3 = p[0]
		var b: Vector3 = p[1]
		var d: Vector3 = p[3]
		var area := (b - a).cross(d - a).length()
		if quad["normal"] == Vector3.UP:
			cap_area += area
		else:
			side_area += area
	_check(is_equal_approx(cap_area, 0.75), "union cap area, no duplicated overlap")
	_check(is_equal_approx(side_area, 8.0), "union perimeter, no hidden internal sides")
	var map_rects: Array[Rect2] = []
	for spec in Layout.wall_specs():
		map_rects.append(spec["bounds"])
	for opening in Layout.OPENINGS:
		for bounds in map_rects:
			_check(not bounds.has_point(opening["position"]), "wall opening preserved")
	var scene := Fixture.instantiate()
	root.add_child(scene)
	await process_frame
	var camera := scene.get_node_or_null("PilotCamera") as Camera3D
	_check(camera != null and camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "perspective pilot camera")
	var wall := scene.get_node_or_null("JoinedWalls") as MeshInstance3D
	_check(wall != null and wall.mesh != null, "joined wall mesh present")
	var actor_count := 0
	var reserved: Array = []
	for node in scene.get_children():
		if node is MeshInstance3D and node.mesh is CapsuleMesh:
			var p := Pilot.to_game(node.position)
			_check(Layout.spawn_is_clear(p, false, Scale.OPERATOR_BODY_RADIUS, reserved), "visual spawn matches gameplay clearance")
			reserved.append(p)
			actor_count += 1
	_check(actor_count == Layout.START_POINTS.size(), "all actors represented")
	scene.queue_free()
	await process_frame
	print("P1 visual world fixture: ", failures, " failure(s)")
	quit(0 if failures == 0 else 1)
