extends SceneTree
const Document = preload("res://game/maps/map_document.gd")
const Geometry = preload("res://game/maps/map_geometry.gd")
const Union = preload("res://game/maps/plan_union.gd")
const Architecture = preload("res://game/maps/architecture_mesh.gd")
const Collision = preload("res://game/maps/map_collision.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func _rect(x:float,z:float,w:float,d:float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x,z),Vector2(x+w,z),Vector2(x+w,z+d),Vector2(x,z+d)])

func _area(polygons: Array[PackedVector2Array]) -> float:
	var result := 0.0
	for slab in Union.slabs(polygons):
		for interval in slab["ranges"]:
			result += (float(slab["right"])-float(slab["left"]))*0.5*(float(interval["high"]["l"])-float(interval["low"]["l"])+float(interval["high"]["r"])-float(interval["low"]["r"]))
	return result

func _run() -> void:
	var ring: Array[PackedVector2Array] = [_rect(0,0,4,1),_rect(0,3,4,1),_rect(0,1,1,2),_rect(3,1,1,2)]
	check(is_equal_approx(_area(ring),12.0),"Wall union preserves courtyard hole")
	var overlap: Array[PackedVector2Array] = [_rect(0,0,2,2),_rect(1,1,2,2)]
	check(is_equal_approx(_area(overlap),7.0),"Overlapping wall faces have no double area")
	var angled: Array[PackedVector2Array] = [_rect(0,0,2,2),PackedVector2Array([Vector2(1,-1),Vector2(3,1),Vector2(1,3),Vector2(-1,1)])]
	check(is_equal_approx(_area(angled),8.0),"Crossing angled edges preserve exact union area")
	var loaded := Document.load_document("res://editor/review/architecture_layout.json")
	check(bool(loaded["ok"]),"Original architecture layout is valid")
	if not loaded["ok"]:
		quit(1)
		return
	var data: Dictionary = loaded["document"]
	var joins := Geometry.junctions(data)
	check(joins.size()>=4,"Connected wall corners generate physical junctions")
	var kinds := {}
	for piece in Geometry.pieces(data):
		kinds[piece["kind"]]=true
	check(kinds.has("wall") and kinds.has("floor") and kinds.has("blocker"),"Geometry identifies invisible movement blockers")
	check(Architecture.build(data,null,null)==null,"No fallback art if materials missing")
	var material := StandardMaterial3D.new()
	var world := Architecture.build(data,material,material)
	check(world!=null and world.get_child_count()==2,"Batch floor and wall meshes only")
	if world!=null:
		for instance in world.get_children():
			var mesh: ArrayMesh = instance.mesh
			var arrays := mesh.surface_get_arrays(0)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
			var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
			var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
			check(vertices.size()>0 and vertices.size()==normals.size() and vertices.size()==uv.size() and tangents.size()==4*vertices.size(),"Mesh has complete PBR vertex attributes")
			for index in range(0,vertices.size(),3):
				var cross := (vertices[index+1]-vertices[index]).cross(vertices[index+2]-vertices[index])
				if cross.dot(normals[index])>=0:
					check(false,"Clockwise outward-facing triangle winding")
					break
		world.free()
	var detailed := Geometry.opening_details(data)
	var counts := {"frame":0,"trim":0,"glass":0}
	for piece in detailed:
		counts[piece["kind"]]+=1
		var size_m: Vector3 = piece["size"]
		check(size_m.x>0 and size_m.y>0 and size_m.z>0,"Detail geometry has positive physical dimensions")
		if piece["kind"]=="glass":
			check(int(piece["channels"])==0,"Glazing does not introduce opaque collision")
	check(counts["frame"]==8 and counts["glass"]==2 and counts["trim"]>0,"Door and window reusable assemblies complete")
	var cap := StandardMaterial3D.new()
	var capped := Architecture.build(data,material,material,cap)
	check(capped!=null,"Cap material build")
	if capped!=null:
		var wall_mesh: Mesh = capped.get_node("Walls").mesh
		check(wall_mesh.get_surface_count()==2 and wall_mesh.surface_get_material(1)==cap,"Wall top material is separate actual geometry")
		capped.free()
	var detail_mesh := Architecture.build_details(data,material,material,material)
	check(detail_mesh!=null and detail_mesh.get_child_count()==3,"Three batched detail materials")
	if detail_mesh!=null:
		var glaze := detail_mesh.get_node("Glazing") as MeshInstance3D
		check(glaze.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"Glazing does not cast opaque shadows")
		detail_mesh.free()
	check(Architecture.build_details(data,null,material,material)==null,"No missing-material fallback")
	var physics := Collision.build(data)
	check(physics!=null and physics.get_child_count()>=Geometry.pieces(data).size()+joins.size(),"Collision includes shared junction geometry")
	if physics!=null:
		root.add_child(physics)
		await physics_frame
		await physics_frame
		var space := root.find_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(5,1,3.7),Vector3(7,1,3.7),Collision.MOVEMENT_LAYER)
		check(space.intersect_ray(q).is_empty(),"Door opening is traversable")
		q=PhysicsRayQueryParameters3D.create(Vector3(5,1,3.2125),Vector3(7,1,3.2125),Collision.MOVEMENT_LAYER)
		check(not space.intersect_ray(q).is_empty(),"Physical door jamb occupies authored clearance")
		q=PhysicsRayQueryParameters3D.create(Vector3(2.8,1.3,0.5),Vector3(2.8,1.3,1.5),Collision.MOVEMENT_LAYER)
		check(not space.intersect_ray(q).is_empty(),"Window retains movement-only barrier")
		q.collision_mask=Collision.VISION_LAYER
		check(space.intersect_ray(q).is_empty(),"Window aperture does not acquire an opaque render blocker")
		physics.free()
	print("V2_ARCHITECTURE failures=",failures)
	quit(0 if failures==0 else 1)
