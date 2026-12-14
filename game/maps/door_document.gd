extends RefCounted
## Separate versioned door definitions reference existing validated map openings.
## Schema 1 map apertures remain unchanged.
const Map=preload("res://game/maps/map_document.gd")
const Geometry=preload("res://game/maps/map_geometry.gd")

# Godot JSON numeric values are floats, while an authored GDScript
# dictionary can contain ints. Normalize only after validating exact values.
static func _valid_swing(value: Variant) -> bool:
	return Map._number(value,-1.0,1.0) and absf(float(value))==1.0

static func resolve(map: Dictionary,document: Variant) -> Dictionary:
	if not Map.validate(map).is_empty() or not document is Dictionary or document.get("schema")!=1 or document.get("map_id")!=map["id"] or not document.get("doors") is Array or document["doors"].size()>64:
		return {"ok":false,"doors":{},"error":"Invalid door document"}
	var result: Dictionary={}
	for row in document["doors"]:
		if not row is Dictionary or not Map._id(row.get("opening_id")) or result.has(row["opening_id"]) or row.get("hinge") not in ["start","end"] or not _valid_swing(row.get("swing")) or row.get("initial") not in ["open","closed"] or not Map._number(row.get("thickness_m"),0.025,0.065) or not Map._number(row.get("seconds"),0.3,3.0) or not Map._channels(row.get("channels")):
			return {"ok":false,"doors":{},"error":"Invalid door document"}
		var found: Dictionary={}
		for wall in map["walls"]:
			for opening in wall["openings"]:
				if opening["id"]!=row["opening_id"]:
					continue
				if opening["kind"]!="doorway" or float(opening["width_m"])<0.75 or float(opening["height_m"])<1.8:
					return {"ok":false,"doors":{},"error":"Invalid door document"}
				var width:=float(opening["width_m"])
				var height:=float(opening["height_m"])
				var jamb:=Map.jamb_width(width,height)
				var gap:=jamb+float(row["thickness_m"])*0.5+0.005
				var a:=Map.point(wall["a"])
				var along: Vector2=(Map.point(wall["b"])-a).normalized()
				var start:=float(opening["start_m"])
				var hinge_at:=start+gap if row["hinge"]=="start" else start+width-gap
				var direction:=along if row["hinge"]=="start" else -along
				found={"id":row["opening_id"],"hinge":a+along*hinge_at,"direction":direction,"width":width-2.0*gap,"height":height-jamb-0.035,"thickness":float(row["thickness_m"]),"swing":float(row["swing"]),"seconds":float(row["seconds"]),"initial":row["initial"],"channels":Geometry._mask(row["channels"]),"center":a+along*(start+width*0.5)}
		if found.is_empty():
			return {"ok":false,"doors":{},"error":"Unknown opening: "+String(row["opening_id"])}
		result[row["opening_id"]]=found
	return {"ok":true,"doors":result,"error":""}
