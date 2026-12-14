extends RefCounted
## Developer candidate registry, never a production asset approval mechanism.
const Document = preload("res://game/maps/map_document.gd")
const Geometry = preload("res://game/maps/map_geometry.gd")
const DIM_TOL := 0.015
const IDS := ["double_bed","painted_wooden_nightstand","painted_wooden_cabinet"]

static func _failure(message: String) -> Dictionary:
	return {"ok":false,"error":message,"map":{},"root":null}

static func _dimensions(v: Variant) -> bool:
	if not v is Array or v.size()!=3:
		return false
	for item in v:
		if not Document._number(item,0.04,4.0):
			return false
	return true

static func load_candidates(directory: String) -> Dictionary:
	var path := directory.path_join("room_report.json")
	if not FileAccess.file_exists(path):
		return {}
	var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not report is Dictionary or report.get("schema")!=1 or report.get("status")!="candidate" or report.get("approval")!=false or not report.get("assets") is Array or report["assets"].size()!=IDS.size():
		return {}
	var result := {}
	for entry in report["assets"]:
		if not entry is Dictionary or entry.get("id") not in IDS or result.has(entry["id"]) or entry.get("status")!="candidate" or entry.get("approval")!=false or entry.get("uniform_scale")!=1.0 or not _dimensions(entry.get("dimensions_m")) or not Document._number(entry.get("triangles"),1,100000):
			return {}
		var id := String(entry["id"])
		var model := directory.path_join(id+".glb")
		var validation := directory.path_join(id+"-validation.json")
		if not FileAccess.file_exists(model) or not FileAccess.file_exists(validation) or FileAccess.get_sha256(model)!=entry.get("sha256"):
			return {}
		var checked: Variant = JSON.parse_string(FileAccess.get_file_as_string(validation))
		if not checked is Dictionary or not checked.get("issues") is Dictionary or checked["issues"].get("numErrors")!=0:
			return {}
		result[id]=entry.duplicate(true)
		result[id]["path"]=model
	return result

## Bounds in the root's local coordinate system, including imported transforms.
static func _collect_bounds(node: Node, parent: Transform3D, points: Array[Vector3]) -> void:
	var transform := parent
	var spatial := node as Node3D
	if spatial != null:
		transform=parent*spatial.transform
	var instance := node as MeshInstance3D
	if instance != null and instance.mesh != null:
		var bounds: AABB = instance.mesh.get_aabb()
		for index in range(8):
			points.append(transform*bounds.get_endpoint(index))
	for child in node.get_children():
		_collect_bounds(child,transform,points)

static func native_bounds(node: Node3D) -> AABB:
	var points: Array[Vector3] = []
	_collect_bounds(node,Transform3D.IDENTITY,points)
	if points.is_empty():
		return AABB()
	var box := AABB(points[0],Vector3.ZERO)
	for p in points:
		box=box.expand(p)
	return box

static func _filter_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh!=null:
		for i in range(node.mesh.get_surface_count()):
			var material: Material=node.get_active_material(i)
			if material is StandardMaterial3D:
				material.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for child in node.get_children():
		_filter_materials(child)

static func _load_model(candidate: Dictionary) -> Node3D:
	var document := GLTFDocument.new()
	var state := GLTFState.new()
	if document.append_from_file(candidate["path"],state)!=OK:
		return null
	var model := document.generate_scene(state) as Node3D
	if model==null:
		return null
	var b := native_bounds(model)
	var d: Array = candidate["dimensions_m"]
	var expected := Vector3(float(d[0]),float(d[2]),float(d[1]))
	if (b.size-expected).abs().length()>DIM_TOL or absf(b.position.y)>DIM_TOL or absf(b.get_center().x)>DIM_TOL or absf(b.get_center().z)>DIM_TOL:
		model.free()
		return null
	_filter_materials(model)
	return model

static func _plan_polygon(rect: Rect2) -> PackedVector2Array:
	return PackedVector2Array([rect.position,Vector2(rect.end.x,rect.position.y),rect.end,Vector2(rect.position.x,rect.end.y)])

static func _intersects(a: PackedVector2Array,b: PackedVector2Array) -> bool:
	for overlap in Geometry2D.intersect_polygons(a,b):
		if overlap.size()>=3:
			var area := 0.0
			for i in range(overlap.size()):
				area+=overlap[i].cross(overlap[(i+1)%overlap.size()])
			if absf(area)>0.00002:
				return true
	return false

static func build(map: Dictionary, directory: String, placements: Variant) -> Dictionary:
	if not Document.validate(map).is_empty() or not map["props"].is_empty():
		return _failure("Expected valid empty benchmark map")
	var registry := load_candidates(directory)
	if registry.size()!=IDS.size():
		return _failure("Candidate registry or validation evidence invalid")
	if not placements is Array or placements.size()!=IDS.size():
		return _failure("Complete bedroom placement set required")
	var result := map.duplicate(true)
	var occupied: Array[PackedVector2Array] = []
	for piece in Geometry.pieces(map):
		if piece["kind"] in ["wall","frame","blocker"]:
			occupied.append(Geometry.footprint(piece))
	for joint in Geometry.junctions(map):
		occupied.append(joint["polygon"])
	var root := Node3D.new()
	root.name="FurnitureCandidates"
	var used := {}
	for item in placements:
		if not item is Dictionary or item.get("asset_id") not in IDS or used.has(item["asset_id"]) or not Document._vector(item.get("center_m"),2) or not Document._id(item.get("room_id")):
			root.free()
			return _failure("Invalid or duplicate placement")
		var id := String(item["asset_id"])
		var candidate: Dictionary = registry[id]
		var center := Document.point(item["center_m"])
		var dims: Array = candidate["dimensions_m"]
		var size := Vector2(float(dims[0]),float(dims[1]))
		var area := Rect2(center-size*0.5,size)
		var inside := false
		for room in map["rooms"]:
			if room["id"]==item["room_id"]:
				var room_rect := Document.rect(room["rect_m"]).grow(-0.05)
				inside=Document._rect_inside(room_rect,area)
		if not inside:
			root.free()
			return _failure("Furniture outside room clearance: "+id)
		var polygon := _plan_polygon(area)
		for other in occupied:
			if _intersects(polygon,other):
				root.free()
				return _failure("Furniture overlaps wall or other model: "+id)
		var model := _load_model(candidate)
		if model==null:
			root.free()
			return _failure("Native import dimensions or pivot mismatch: "+id)
		# A wrapper sets only position. Never change the imported model scale.
		var wrapper := Node3D.new()
		wrapper.name=id
		wrapper.position=Vector3(center.x,0.0,center.y)
		root.add_child(wrapper)
		wrapper.add_child(model)
		occupied.append(polygon)
		used[id]=true
		result["props"].append({"id":"prop_"+id,"asset_id":id,"footprint_m":[area.position.x,area.position.y,area.end.x,area.end.y],"height_m":float(dims[2]),"channels":{"movement":true,"vision":true,"cover":false}})
	var errors := Document.validate(result)
	if not errors.is_empty():
		root.free()
		return _failure("Furnished map invalid: "+str(errors))
	return {"ok":true,"error":"","map":result,"root":root}
