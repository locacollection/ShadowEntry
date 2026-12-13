extends RefCounted
## Only explicit, reviewed production content belongs in this catalog.
const CATALOG_PATH := "res://content/mission_catalog.json"

static func load_catalog(path: String = CATALOG_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "missions": [], "error": "Mission catalog missing"}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		return {"ok": false, "missions": [], "error": "Invalid mission catalog JSON"}
	var data: Variant = json.data
	if not data is Dictionary or data.get("schema") != 1 or not data.get("missions") is Array:
		return {"ok": false, "missions": [], "error": "Unsupported mission catalog"}
	var ids := {}
	for entry in data["missions"]:
		if not entry is Dictionary:
			return {"ok": false, "missions": [], "error": "Invalid mission record"}
		var id: Variant = entry.get("id")
		var title: Variant = entry.get("title")
		var map_path: Variant = entry.get("map")
		var scene_path: Variant = entry.get("scene")
		if not id is String or id.is_empty() or ids.has(id) or not title is String or title.is_empty():
			return {"ok": false, "missions": [], "error": "Invalid mission identity"}
		if entry.get("status") != "approved" or not entry.get("review_id") is String or String(entry["review_id"]).is_empty():
			return {"ok": false, "missions": [], "error": "Unreviewed mission in production catalog"}
		if not _safe_path(map_path, "res://content/maps/", ".json") or not _safe_path(scene_path, "res://content/maps/", ".tscn"):
			return {"ok": false, "missions": [], "error": "Invalid mission content path"}
		if not FileAccess.file_exists(map_path) or not ResourceLoader.exists(scene_path, "PackedScene"):
			return {"ok": false, "missions": [], "error": "Approved mission files missing"}
		ids[id] = true
	return {"ok": true, "missions": data["missions"], "error": ""}

static func _safe_path(value: Variant, prefix: String, suffix: String) -> bool:
	if not value is String:
		return false
	var path: String = value
	return path.begins_with(prefix) and path.ends_with(suffix) and not path.contains("..") and not path.contains("\\") and not path.substr(6).contains("//")
