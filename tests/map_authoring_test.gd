extends SceneTree
const Authoring = preload("res://editor/map_authoring.gd")
const Document = preload("res://game/maps/map_document.gd")
const Geometry = preload("res://game/maps/map_geometry.gd")
const Collision = preload("res://game/maps/map_collision.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _run() -> void:
	var model := Authoring.new()
	var channels := {"movement": true, "vision": true, "cover": true}
	check(Document.validate(model.data, true).is_empty() and not Document.validate(model.data).is_empty(), "Empty draft is editable, not playable")
	check(model.add_room(Vector2(1,1), Vector2(6,6)), "Create first room")
	check(model.add_room(Vector2(6,1), Vector2(11,6)), "Create adjacent room")
	var before := JSON.stringify(model.data)
	check(not model.add_room(Vector2(2,2), Vector2(5,5)) and JSON.stringify(model.data) == before, "Invalid room does not mutate draft")
	check(model.add_wall(Vector2(6,1), Vector2(6,6), .2, 2.6, channels), "Create wall")
	var wall_id: String = model.data["walls"][0]["id"]
	check(model.add_opening(wall_id, 2.5, 1.0, 2.1, 0.0, "doorway"), "Insert opening in wall")
	var opening_id: String = model.data["walls"][0]["openings"][0]["id"]
	check(not model.add_opening(wall_id, 2.5, .5, 2.1, 0.0, "doorway"), "Reject overlapping opening")
	check(model.add_prop(Vector2(2,2), Vector2(3,3), "fixture_only", .8, channels), "Create prop footprint")
	check(not model.add_spawn(Vector2(2.5,2.5), .3, 0), "Reject spawn in prop")
	check(model.add_spawn(Vector2(4,3), .3, 90), "Add clear spawn")
	check(model.validation_errors().is_empty(), "Complete map validates")
	var changed: Dictionary = model.data["walls"][0]["openings"][0].duplicate(true)
	changed["width_m"] = .8
	check(model.replace_item(opening_id, changed), "Edit opening without identity changes")
	check(model.undo() and is_equal_approx(float(model.data["walls"][0]["openings"][0]["width_m"]),1.0), "Undo opening edit")
	check(model.redo() and model.data["walls"][0]["openings"][0]["id"] == opening_id, "Redo retains ID")
	check(not model.remove_item(model.data["rooms"][0]["id"]), "Reject deleting room with dependent spawn")
	check(model.remove_item(opening_id), "Remove opening")
	check(model.undo(), "Undo deletion")
	var pieces := Geometry.pieces(model.data)
	var geometry := Collision.build(model.data)
	check(geometry != null and geometry.get_child_count() == pieces.size(), "One canonical geometry source for collision")
	if geometry != null:
		geometry.free()
	var path := "user://map_authoring_test_%d.json" % Time.get_ticks_usec()
	check(model.save(path), "Save complete draft")
	var reload := Authoring.new()
	check(reload.load_saved(path) and reload.data["walls"][0]["openings"][0]["id"] == opening_id, "Reload preserves stable identity")
	check(not reload.save("res://content/test.json"), "Editor cannot save to production catalog")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var scene := load("res://editor/map_editor.tscn") as PackedScene
	var editor := scene.instantiate()
	root.add_child(editor)
	await process_frame
	check(editor.canvas != null and editor.canvas.model.data["rooms"].is_empty(), "Standalone editor initializes empty")
	editor.canvas.tool = "Room"
	editor.canvas._start = Vector2(1,1)
	editor.canvas._finish(Vector2(4,4))
	check(editor.canvas.model.data["rooms"].size() == 1, "Canvas authoring invokes canonical document")
	editor.canvas.select_at(Vector2(2,2))
	check(not editor.canvas.selected_id.is_empty() and not editor.inspector.text.is_empty(), "Canvas selection populates inspector")
	editor.free()
	print("V2_MAP_AUTHORING failures=", failures)
	quit(0 if failures == 0 else 1)
