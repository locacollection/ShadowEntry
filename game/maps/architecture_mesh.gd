extends RefCounted
## Actual architectural render mesh. No props or query-only blockers are rendered.
## UVs use metre coordinates; materials choose their verified physical repeat.
const Document = preload("res://game/maps/map_document.gd")
const Geometry = preload("res://game/maps/map_geometry.gd")
const Union = preload("res://game/maps/plan_union.gd")
const MAX_WALL_VOLUMES := 256
const EPS := 0.00001

## Visual-only wall document. Never pass this copy to collision, cover or vision.
## Restrict cutaway to solid walls so functional door/window geometry stays intact.
static func cutaway_document(data: Dictionary, heights: Dictionary) -> Dictionary:
	if not Document.validate(data).is_empty():
		return {}
	var result:=data.duplicate(true)
	var applied:=0
	for wall in result["walls"]:
		var id: String=wall["id"]
		if not heights.has(id):
			continue
		if not wall["openings"].is_empty() or not Document._number(heights[id],0.2,float(wall["height_m"])):
			return {}
		wall["height_m"]=float(heights[id])
		applied+=1
	if applied!=heights.size() or not Document.validate(result).is_empty():
		return {}
	return result

static func build(data: Dictionary, floor_material: Material, wall_material: Material, cap_material: Material = null, room_materials: Dictionary = {}) -> Node3D:
	if floor_material == null or wall_material == null or not Document.validate(data).is_empty():
		return null
	var floors: Array[Dictionary] = []
	var walls: Array[Dictionary] = []
	var special_floors: Dictionary={}
	for room in data["rooms"]:
		var id: String=room["id"]
		if room_materials.has(id):
			if not room_materials[id] is Material:
				return null
			special_floors[id+"_floor"]={"material":room_materials[id],"volumes":[]}
	if special_floors.size()!=room_materials.size():
		return null
	for piece in Geometry.pieces(data):
		if piece["kind"] not in ["floor","wall"]:
			continue
		var center: Vector3 = piece["center"]
		var size_m: Vector3 = piece["size"]
		var volume := {"polygon":Geometry.footprint(piece),"bottom":center.y-size_m.y*0.5,"top":center.y+size_m.y*0.5}
		if piece["kind"]=="floor":
			if special_floors.has(piece["id"]):
				special_floors[piece["id"]]["volumes"].append(volume)
			else:
				floors.append(volume)
		else:
			walls.append(volume)
	for joint in Geometry.junctions(data):
		walls.append({"polygon":joint["polygon"],"bottom":0.0,"top":joint["height"]})
	if walls.size()>MAX_WALL_VOLUMES or floors.size()>MAX_WALL_VOLUMES:
		return null
	var root := Node3D.new()
	root.name = "Architecture"
	_add_mesh(root,"Floors",floors,floor_material)
	for id in special_floors:
		var volumes: Array[Dictionary]=[]
		volumes.assign(special_floors[id]["volumes"])
		_add_mesh(root,"Floor_"+id,volumes,special_floors[id]["material"])
	_add_mesh(root,"Walls",walls,wall_material,cap_material)
	return root

static func _add_mesh(root: Node3D, name: String, volumes: Array[Dictionary], material: Material, cap_material: Material = null) -> void:
	if volumes.is_empty():
		return
	var heights: Array[float] = []
	for volume in volumes:
		heights.append(float(volume["bottom"]))
		heights.append(float(volume["top"]))
	heights.sort()
	var bands: Array[float] = []
	for h in heights:
		if bands.is_empty() or h-bands[-1]>EPS:
			bands.append(h)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	var caps: SurfaceTool = null
	if cap_material != null:
		caps = SurfaceTool.new()
		caps.begin(Mesh.PRIMITIVE_TRIANGLES)
		caps.set_material(cap_material)
	for i in range(bands.size()-1):
		var bottom := bands[i]
		var top := bands[i+1]
		var mid := (bottom+top)*0.5
		var polys: Array[PackedVector2Array] = []
		for volume in volumes:
			if mid>float(volume["bottom"]) and mid<float(volume["top"]):
				polys.append(volume["polygon"])
		if polys.is_empty():
			continue
		_band(st,Union.slabs(polys),bottom,top,caps if i==bands.size()-2 else null)
	st.generate_tangents()
	var mesh := st.commit()
	if mesh == null or mesh.get_surface_count()==0:
		return
	if caps != null:
		caps.generate_tangents()
		caps.commit(mesh)
	var instance := MeshInstance3D.new()
	instance.name = name
	instance.mesh = mesh
	root.add_child(instance)

static func _band(st: SurfaceTool, slabs: Array[Dictionary], bottom: float, top: float, caps: SurfaceTool = null) -> void:
	for i in range(slabs.size()):
		var slab: Dictionary = slabs[i]
		var l := float(slab["left"])
		var r := float(slab["right"])
		for interval in slab["ranges"]:
			var a := Vector2(l,float(interval["low"]["l"]))
			var b := Vector2(r,float(interval["low"]["r"]))
			var c := Vector2(r,float(interval["high"]["r"]))
			var d := Vector2(l,float(interval["high"]["l"]))
			_quad(caps if caps != null else st,_v(a,top),_v(b,top),_v(c,top),_v(d,top),Vector3.UP)
			_quad(st,_v(a,bottom),_v(b,bottom),_v(c,bottom),_v(d,bottom),Vector3.DOWN)
			var low := b-a
			var high := c-d
			_side(st,a,b,bottom,top,Vector3(low.y,0,-low.x).normalized())
			_side(st,d,c,bottom,top,Vector3(-high.y,0,high.x).normalized())
		var previous: Dictionary = slabs[i-1] if i>0 else {}
		var following: Dictionary = slabs[i+1] if i+1<slabs.size() else {}
		for span in Union.difference(Union.endpoint(slab,"l"),Union.endpoint(previous,"r")):
			_side(st,Vector2(l,span.x),Vector2(l,span.y),bottom,top,Vector3.LEFT)
		for span in Union.difference(Union.endpoint(slab,"r"),Union.endpoint(following,"l")):
			_side(st,Vector2(r,span.x),Vector2(r,span.y),bottom,top,Vector3.RIGHT)

static func _v(p: Vector2, h: float) -> Vector3:
	return Vector3(p.x,h,p.y)

static func _side(st: SurfaceTool,a: Vector2,b: Vector2,bottom: float,top: float,n: Vector3) -> void:
	_quad(st,_v(a,bottom),_v(b,bottom),_v(b,top),_v(a,top),n)

static func _quad(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3,n: Vector3) -> void:
	_triangle(st,a,b,c,n)
	_triangle(st,a,c,d,n)

static func _triangle(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,n: Vector3) -> void:
	var cross := (b-a).cross(c-a)
	if cross.length_squared()<EPS*EPS:
		return
	# Godot front faces use clockwise winding. Keep explicit outward normals.
	_vertex(st,a,n)
	if cross.dot(n)<0.0:
		_vertex(st,b,n)
		_vertex(st,c,n)
	else:
		_vertex(st,c,n)
		_vertex(st,b,n)

static func _vertex(st: SurfaceTool,p: Vector3,n: Vector3) -> void:
	var uv := Vector2(p.x,p.z)
	if absf(n.y)<0.5:
		uv=Vector2(p.dot(Vector3(-n.z,0,n.x)),p.y)
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)

## Decorative assemblies are authored from dimensions; no runtime proxy props.
static func build_details(data: Dictionary, frame_material: Material, trim_material: Material, glass_material: Material) -> Node3D:
	if frame_material==null or trim_material==null or glass_material==null or not Document.validate(data).is_empty():
		return null
	var details := Geometry.opening_details(data)
	if details.size()>MAX_WALL_VOLUMES:
		return null
	var root := Node3D.new()
	root.name="ArchitecturalDetails"
	var groups := {"frame":[],"trim":[],"glass":[]}
	for piece in details:
		var center: Vector3 = piece["center"]
		var size_m: Vector3 = piece["size"]
		groups[piece["kind"]].append({"polygon":Geometry.footprint(piece),"bottom":center.y-size_m.y*0.5,"top":center.y+size_m.y*0.5})
	var frames: Array[Dictionary] = []
	frames.assign(groups["frame"])
	var trim: Array[Dictionary] = []
	trim.assign(groups["trim"])
	var glass: Array[Dictionary] = []
	glass.assign(groups["glass"])
	_add_mesh(root,"Frames",frames,frame_material)
	_add_mesh(root,"Trim",trim,trim_material)
	_add_mesh(root,"Glazing",glass,glass_material)
	var glazing := root.get_node_or_null("Glazing") as MeshInstance3D
	if glazing != null:
		glazing.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return root
