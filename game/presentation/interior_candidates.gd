extends RefCounted
## Verified additional furniture; measured native footprints drive collision.
const Map=preload("res://game/maps/map_document.gd")
const Geometry=preload("res://game/maps/map_geometry.gd")
const Candidates=preload("res://editor/review/bedroom_candidates.gd")
const CENTERS={"sofa_03":Vector2(7.55,1.75),"modern_coffee_table_01":Vector2(7.5,2.8)}

static func build(map: Dictionary,directory: String) -> Dictionary:
	var root:=Node3D.new()
	root.name="LivingRoomCandidates"
	var result:=map.duplicate(true)
	var report: Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("interior_report.json")))
	if not report is Dictionary or report.get("schema")!=1 or report.get("status")!="candidate" or report.get("approval")!=false or not report.get("assets") is Array or report["assets"].size()!=CENTERS.size():
		root.free()
		return {"ok":false}
	var occupied: Array[PackedVector2Array]=[]
	for piece in Geometry.pieces(map):
		if piece["kind"] in ["wall","frame","blocker","prop"]:
			occupied.append(Geometry.footprint(piece))
	for joint in Geometry.junctions(map):
		occupied.append(joint["polygon"])
	var used: Dictionary={}
	var hall:=Rect2()
	for room in map["rooms"]:
		if room["id"]=="hall":
			hall=Map.rect(room["rect_m"]).grow(-0.12)
	for row in report["assets"]:
		if not row is Dictionary or not CENTERS.has(row.get("id")) or used.has(row["id"]) or row.get("approval")!=false or row.get("status")!="candidate" or row.get("uniform_scale")!=1.0 or not Candidates._dimensions(row.get("dimensions_m")) or not Map._number(row.get("triangles"),1,100000):
			root.free()
			return {"ok":false}
		var id: String=row["id"]
		var model_path:=directory.path_join(id+".glb")
		var validation: Variant=JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(id+"-validation.json")))
		if FileAccess.get_sha256(model_path)!=row.get("sha256") or not validation is Dictionary or not validation.get("issues") is Dictionary or validation["issues"].get("numErrors")!=0:
			root.free()
			return {"ok":false}
		var dims: Array=row["dimensions_m"]
		var center: Vector2=CENTERS[id]
		var size:=Vector2(float(dims[0]),float(dims[1]))
		var area:=Rect2(center-size*0.5,size)
		if not Map._rect_inside(hall,area):
			root.free()
			return {"ok":false}
		var polygon:=Candidates._plan_polygon(area)
		for other in occupied:
			if Candidates._intersects(polygon,other):
				root.free()
				return {"ok":false}
		var candidate: Dictionary=row.duplicate(true)
		candidate["path"]=model_path
		var model:=Candidates._load_model(candidate)
		if model==null:
			root.free()
			return {"ok":false}
		var wrapper:=Node3D.new()
		wrapper.name=id
		wrapper.position=Vector3(center.x,0,center.y)
		root.add_child(wrapper)
		wrapper.add_child(model)
		occupied.append(polygon)
		used[id]=true
		result["props"].append({"id":"prop_"+id,"asset_id":id,"footprint_m":[area.position.x,area.position.y,area.end.x,area.end.y],"height_m":float(dims[2]),"channels":{"movement":true,"vision":true,"cover":false}})
	if not Map.validate(result).is_empty():
		root.free()
		return {"ok":false}
	return {"ok":true,"map":result,"root":root}
