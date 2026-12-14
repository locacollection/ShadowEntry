extends RefCounted
## Preview mission population is authored independently of map geometry.
const Map=preload("res://game/maps/map_document.gd")
const Civilian=preload("res://game/actors/civilian_state.gd")
const MAX_ENTITIES:=8

static func resolve(map: Dictionary,document: Variant) -> Dictionary:
	if not Map.validate(map).is_empty() or not document is Dictionary or document.get("schema")!=1 or document.get("map_id")!=map["id"] or not document.get("entities") is Array or document["entities"].size()>MAX_ENTITIES:
		return {"ok":false,"entities":{}}
	var entities: Dictionary={}
	var bounds:=Map.rect(map["bounds_m"])
	for row in document["entities"]:
		if not row is Dictionary or not Map._id(row.get("id")) or entities.has(row["id"]) or row.get("role")!="civilian" or not Map._number(row.get("radius_m"),0.25,0.4) or not row.get("loop_m") is Array or row["loop_m"].is_empty() or row["loop_m"].size()>Civilian.MAX_POINTS:
			return {"ok":false,"entities":{}}
		if not Map._number(row.get("dwell_s",Civilian.WAIT_SECONDS),0.1,10.0):
			return {"ok":false,"entities":{}}
		var behavior: Variant=row.get("behavior","loop")
		if behavior not in ["loop","once","stationary"]:
			return {"ok":false,"entities":{}}
		if (behavior=="stationary" and row["loop_m"].size()!=1) or (behavior!="stationary" and row["loop_m"].size()<2):
			return {"ok":false,"entities":{}}
		if row.has("speed_m_s") and not Map._number(row["speed_m_s"],0.1,1.5):
			return {"ok":false,"entities":{}}
		if row.has("facing_deg") and (behavior!="stationary" or not Map._number(row["facing_deg"],-180.0,180.0)):
			return {"ok":false,"entities":{}}
		var points:=PackedVector2Array()
		for point in row["loop_m"]:
			if not Map._vector(point,2) or not bounds.has_point(Map.point(point)):
				return {"ok":false,"entities":{}}
			points.append(Map.point(point))
		for i in range(points.size() if behavior=="loop" else points.size()-1):
			if points[i].distance_to(points[(i+1)%points.size()])<0.1:
				return {"ok":false,"entities":{}}
		var definition: Dictionary={"role":"civilian","radius":float(row["radius_m"]),"points":points,"dwell_s":float(row.get("dwell_s",Civilian.WAIT_SECONDS)),"behavior":behavior,"stationary_yaw":deg_to_rad(float(row.get("facing_deg",0.0)))}
		if row.has("speed_m_s"):
			definition["speed_m_s"]=float(row["speed_m_s"])
		entities[row["id"]]=definition
	return {"ok":true,"entities":entities}
