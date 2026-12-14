extends RefCounted
## Authored developer mission goals, separate from geometry and AI.
const Map=preload("res://game/maps/map_document.gd")
const Population=preload("res://game/maps/mission_entities_document.gd")
const MAX_OBJECTIVES:=16

static func resolve(map: Dictionary,document: Variant,population: Variant=null) -> Dictionary:
	if not Map.validate(map).is_empty() or not document is Dictionary or document.get("schema")!=1 or document.get("map_id")!=map["id"] or not Map._id(document.get("id")) or not Map._number(document.get("time_limit_s"),5.0,1800.0) or not document.get("objectives") is Array or document["objectives"].is_empty() or document["objectives"].size()>MAX_OBJECTIVES:
		return {}
	var rooms: Dictionary={}
	var spawns: Dictionary={}
	var doorways: Dictionary={}
	for room in map["rooms"]:
		rooms[room["id"]]=Map.rect(room["rect_m"])
	for spawn in map["spawns"]:
		spawns[spawn["id"]]=true
	for wall in map["walls"]:
		for opening in wall["openings"]:
			if opening["kind"]=="doorway":
				doorways[opening["id"]]=true
	var entities: Dictionary={}
	if population!=null:
		var resolved:=Population.resolve(map,population)
		if not resolved["ok"]:
			return {}
		entities=resolved["entities"]
	var goals: Array[Dictionary]=[]
	var ids: Dictionary={}
	for row in document["objectives"]:
		if not row is Dictionary or not Map._id(row.get("id")) or ids.has(row["id"]) or not row.get("label") is String or row["label"].strip_edges().is_empty() or row["label"].length()>96:
			return {}
		ids[row["id"]]=true
		var goal: Dictionary={"id":row["id"],"label":row["label"],"type":row.get("type")}
		match row.get("type"):
			"reach":
				if not rooms.has(row.get("room_id")) or not spawns.has(row.get("actor_id")) or not Map._vector(row.get("point_m"),2) or not Map._number(row.get("radius_m"),0.15,1.0):
					return {}
				var center:=Map.point(row["point_m"])
				var radius:=float(row["radius_m"])
				if not Map._circle_inside(rooms[row["room_id"]],center,radius):
					return {}
				goal["point"]=center
				goal["radius"]=radius
				goal["actor_id"]=row["actor_id"]
			"door_state":
				if not doorways.has(row.get("door_id")) or row.get("state") not in ["open","closed"]:
					return {}
				goal["door_id"]=row["door_id"]
				goal["state"]=row["state"]
			"civilian_check_in":
				if not Map._id(row.get("entity_id")) or not entities.has(row["entity_id"]):
					return {}
				goal["entity_id"]=row["entity_id"]
			"civilian_arrival":
				if not Map._id(row.get("entity_id")) or not entities.has(row["entity_id"]) or entities[row["entity_id"]]["behavior"]!="once":
					return {}
				goal["entity_id"]=row["entity_id"]
			_:
				return {}
		goals.append(goal)
	return {"id":document["id"],"time_limit":float(document["time_limit_s"]),"objectives":goals}
