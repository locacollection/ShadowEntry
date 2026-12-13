extends SceneTree
const Document = preload("res://game/maps/map_document.gd")
const Collision = preload("res://game/maps/map_collision.gd")
const Catalog = preload("res://app/mission_catalog.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var loaded := Document.load_document("res://tests/fixtures/map_contract.json")
	check(bool(loaded["ok"]), "Fresh map fixture valid: " + str(loaded["errors"]))
	if not bool(loaded["ok"]):
		quit(1)
		return
	var data: Dictionary = loaded["document"]
	var spans := Document.wall_spans(data["walls"][0])
	check(spans.size() == 2 and spans[0].is_equal_approx(Vector2(0, 2)) and spans[1].is_equal_approx(Vector2(3, 5.6)), "Wall split at authored opening")
	var geometry := Collision.build(data)
	check(geometry != null, "Collision geometry built")
	if geometry != null:
		root.add_child(geometry)
		check(geometry.get_child_count() == 10, "Expected floors, wall spans, header, three physical jamb pieces, vision wall and prop")
		var solid := geometry.get_node_or_null("wall_a_solid_0") as StaticBody3D
		var sight := geometry.get_node_or_null("wall_b_solid_0") as StaticBody3D
		check(solid != null and solid.collision_layer == 7, "Independent movement, vision and cover bits")
		check(sight != null and sight.collision_layer == Collision.VISION_LAYER, "Vision-only geometry does not block movement")
		await physics_frame
		await physics_frame
		var space := root.find_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(3, 1, 2.7), Vector3(5, 1, 2.7), Collision.MOVEMENT_LAYER)
		check(space.intersect_ray(q).is_empty(), "Door aperture clear at walking height")
		q = PhysicsRayQueryParameters3D.create(Vector3(3, 1, 1.5), Vector3(5, 1, 1.5), Collision.MOVEMENT_LAYER)
		check(not space.intersect_ray(q).is_empty(), "Wall blocks movement query")
		q = PhysicsRayQueryParameters3D.create(Vector3(3, 1, 0.05), Vector3(3, 1, 0.6), Collision.VISION_LAYER)
		check(not space.intersect_ray(q).is_empty(), "Vision-only wall blocks vision query")
		q.collision_mask = Collision.MOVEMENT_LAYER
		check(space.intersect_ray(q).is_empty(), "Vision-only wall leaves movement query clear")
		geometry.free()
	var bad := data.duplicate(true)
	bad["spawns"][0]["position_m"] = [1.5, 1.5]
	check(not Document.validate(bad).is_empty() and Collision.build(bad) == null, "Reject obstructed spawn")
	bad = data.duplicate(true)
	bad["walls"][0]["openings"].append({"id": "door_b", "kind": "doorway", "start_m": 2.5, "width_m": 1.0, "height_m": 2.1, "sill_m": 0.0})
	check(not Document.validate(bad).is_empty(), "Reject overlapping apertures")
	bad = data.duplicate(true)
	bad["spawns"][1]["id"] = "spawn_a"
	check(not Document.validate(bad).is_empty(), "Reject duplicate identity")
	bad = data.duplicate(true)
	bad["walls"][0]["channels"]["cover"] = "yes"
	check(not Document.validate(bad).is_empty(), "Reject nonboolean channel")
	bad = data.duplicate(true)
	bad["rooms"][1]["rect_m"] = [3, .2, 7.8, 5.8]
	check(not Document.validate(bad).is_empty(), "Reject overlapping room interiors")
	bad = data.duplicate(true)
	bad["walls"][0]["openings"][0]["sill_m"] = 1.0
	check(not Document.validate(bad).is_empty(), "Reject elevated doorway")
	check(not Document.validate({"schema": 1}).is_empty(), "Malformed document rejected")
	var catalog := Catalog.load_catalog()
	check(bool(catalog["ok"]) and catalog["missions"].is_empty(), "No fixture registered as playable content")
	var packed := load("res://scenes/main.tscn") as PackedScene
	var app := packed.instantiate()
	root.add_child(app)
	await process_frame
	check(app.get_node("%OpenMission").disabled, "No mission open action without approved content")
	check(app.get_node("%Status").text == "No approved missions installed.", "App shows clear content status")
	app.free()
	print("V2_MAP_CONTRACT failures=", failures)
	quit(0 if failures == 0 else 1)
