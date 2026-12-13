extends RefCounted
## Canonical authoring transactions. Drafts can be incomplete but never malformed.
const Document = preload("res://game/maps/map_document.gd")
const HISTORY_LIMIT := 64
const COLLECTIONS := ["rooms", "walls", "props", "spawns"]
var data: Dictionary = {}
var error := ""
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _next_id := 1

func _init() -> void:
	new_map()

func new_map() -> void:
	data = {"schema": 1, "id": "interior_draft", "title": "Interior draft", "bounds_m": [0.0, 0.0, 12.0, 8.0], "rooms": [], "walls": [], "props": [], "spawns": []}
	_undo.clear()
	_redo.clear()
	_next_id = 1
	error = ""

func _commit(candidate: Dictionary) -> bool:
	var errors := Document.validate(candidate, true)
	if not errors.is_empty():
		error = "\n".join(errors)
		return false
	_undo.append(data.duplicate(true))
	if _undo.size() > HISTORY_LIMIT:
		_undo.pop_front()
	_redo.clear()
	data = candidate
	error = ""
	return true

func _id_exists(id: String) -> bool:
	for key in COLLECTIONS:
		for item in data[key]:
			if item["id"] == id:
				return true
			if key == "walls":
				for opening in item["openings"]:
					if opening["id"] == id:
						return true
	return false

func _id(prefix: String) -> String:
	while true:
		var candidate := "%s_%d" % [prefix, _next_id]
		_next_id += 1
		if not _id_exists(candidate):
			return candidate
	return ""

static func _point(p: Vector2) -> Array:
	return [p.x, p.y]

static func _rect(a: Vector2, b: Vector2) -> Array:
	return [minf(a.x,b.x), minf(a.y,b.y), maxf(a.x,b.x), maxf(a.y,b.y)]

func add_room(a: Vector2, b: Vector2) -> bool:
	var candidate := data.duplicate(true)
	candidate["rooms"].append({"id": _id("room"), "rect_m": _rect(a,b)})
	return _commit(candidate)

func add_wall(a: Vector2, b: Vector2, thickness: float, height: float, channels: Dictionary) -> bool:
	var candidate := data.duplicate(true)
	candidate["walls"].append({"id": _id("wall"), "a": _point(a), "b": _point(b), "thickness_m": thickness, "height_m": height, "channels": channels.duplicate(), "openings": []})
	return _commit(candidate)

func add_opening(wall_id: String, center_m: float, width: float, height: float, sill: float, kind: String) -> bool:
	var candidate := data.duplicate(true)
	for wall in candidate["walls"]:
		if wall["id"] == wall_id:
			wall["openings"].append({"id": _id("opening"), "kind": kind, "start_m": center_m - width * 0.5, "width_m": width, "height_m": height, "sill_m": sill})
			return _commit(candidate)
	error = "Select an existing wall."
	return false

func add_prop(a: Vector2, b: Vector2, asset_id: String, height: float, channels: Dictionary) -> bool:
	var candidate := data.duplicate(true)
	candidate["props"].append({"id": _id("prop"), "asset_id": asset_id, "footprint_m": _rect(a,b), "height_m": height, "channels": channels.duplicate()})
	return _commit(candidate)

func add_spawn(p: Vector2, radius: float, facing: float) -> bool:
	for room in data["rooms"]:
		var area := Document.rect(room["rect_m"])
		if area.has_point(p):
			var candidate := data.duplicate(true)
			candidate["spawns"].append({"id": _id("spawn"), "room_id": room["id"], "position_m": _point(p), "radius_m": radius, "facing_deg": facing})
			return _commit(candidate)
	error = "Spawn must be inside a room."
	return false

## Replace one entity without changing its stable ID. Invalid edits are atomic.
func replace_item(id: String, replacement: Dictionary) -> bool:
	if replacement.get("id") != id:
		error = "Entity identity cannot change."
		return false
	var candidate := data.duplicate(true)
	for key in COLLECTIONS:
		var items: Array = candidate[key]
		for i in range(items.size()):
			if items[i]["id"] == id:
				items[i] = replacement.duplicate(true)
				return _commit(candidate)
			if key == "walls":
				var openings: Array = items[i]["openings"]
				for j in range(openings.size()):
					if openings[j]["id"] == id:
						openings[j] = replacement.duplicate(true)
						return _commit(candidate)
	error = "Unknown entity."
	return false

func remove_item(id: String) -> bool:
	var candidate := data.duplicate(true)
	for key in COLLECTIONS:
		var items: Array = candidate[key]
		for i in range(items.size()):
			if items[i]["id"] == id:
				items.remove_at(i)
				return _commit(candidate)
			if key == "walls":
				var openings: Array = items[i]["openings"]
				for j in range(openings.size()):
					if openings[j]["id"] == id:
						openings.remove_at(j)
						return _commit(candidate)
	error = "Unknown entity."
	return false

func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(data.duplicate(true))
	data = _undo.pop_back()
	error = ""
	return true

func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(data.duplicate(true))
	data = _redo.pop_back()
	error = ""
	return true

func validation_errors() -> Array[String]:
	return Document.validate(data)

## Save only complete valid maps, to a private authoring slot, never content/.
const SAVE_PATH := "user://map_authoring_draft.json"
func save(path: String = SAVE_PATH) -> bool:
	if not _private_slot(path):
		error = "Invalid private draft path."
		return false
	var errors := validation_errors()
	if not errors.is_empty():
		error = "\n".join(errors)
		return false
	var temp := path + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		error = "Cannot open draft file."
		return false
	file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp), ProjectSettings.globalize_path(path)) != OK:
		error = "Cannot save draft."
		return false
	error = ""
	return true

func load_saved(path: String = SAVE_PATH) -> bool:
	if not _private_slot(path):
		error = "Invalid private draft path."
		return false
	var loaded := Document.load_document(path)
	if not loaded["ok"]:
		error = "\n".join(loaded["errors"])
		return false
	return _commit(loaded["document"])

static func _private_slot(path: String) -> bool:
	return path.begins_with("user://map_authoring_") and path.ends_with(".json") and not path.substr(7).contains("/") and not path.contains("..") and not path.contains("\\")
