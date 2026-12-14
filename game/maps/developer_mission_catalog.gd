extends RefCounted
## Explicit developer-only catalog. Never registers an approved release mission.
const Map=preload("res://game/maps/map_document.gd")
const Goals=preload("res://game/maps/mission_objectives_document.gd")
const MAX_MISSIONS:=16
var _rows: Dictionary={}
var _order: Array[String]=[]
var default_id: String=""

func configure(map: Dictionary,manifest: Variant,documents: Dictionary,population: Variant=null,population_overrides: Dictionary={}) -> bool:
	if not _rows.is_empty() or not manifest is Dictionary or manifest.get("schema")!=1 or manifest.get("map_id")!=map.get("id") or not manifest.get("missions") is Array or manifest["missions"].is_empty() or manifest["missions"].size()>MAX_MISSIONS:
		return false
	var rows: Dictionary={}
	var order: Array[String]=[]
	for row in manifest["missions"]:
		if not row is Dictionary or not Map._id(row.get("id")) or rows.has(row["id"]) or not row.get("title") is String or row["title"].strip_edges().is_empty() or row["title"].length()>64:
			return false
		var id: String=row["id"]
		if not documents.has(id):
			return false
		var selected_population: Variant=population_overrides.get(id,population)
		var definition:=Goals.resolve(map,documents[id],selected_population)
		if definition.is_empty() or definition["id"]!=id:
			return false
		rows[id]={"title":row["title"],"document":documents[id].duplicate(true),"total":definition["objectives"].size(),"limit":definition["time_limit"],"population":selected_population.duplicate(true) if selected_population is Dictionary else null}
		order.append(id)
	if not rows.has(manifest.get("default_id")) or documents.size()!=rows.size():
		return false
	for id in population_overrides:
		if not rows.has(id) or not population_overrides[id] is Dictionary:
			return false
	_rows=rows
	_order=order
	default_id=manifest["default_id"]
	return true

func ids() -> Array[String]:
	return _order.duplicate()

func contains(id: String) -> bool:
	return _rows.has(id)

func title(id: String) -> String:
	return String(_rows[id]["title"]) if contains(id) else ""

func document(id: String) -> Dictionary:
	return _rows[id]["document"].duplicate(true) if contains(id) else {}

func population(id: String) -> Dictionary:
	if not contains(id) or not _rows[id]["population"] is Dictionary:
		return {}
	return _rows[id]["population"].duplicate(true)
