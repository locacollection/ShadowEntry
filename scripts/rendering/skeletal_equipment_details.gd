extends RefCounted
# Low-profile cover panels cut from the verified artist mesh, with the
# original joint weights retained. Geometry follows existing animation.
# Dimensions are in the pinned normalized mesh's rest-space metres.
const OFFSET := 0.0025
const MAX_TRIANGLES := 512
const PATCH: Texture2D = preload("res://assets/characters/identification/police_vest.svg")
const MaterialCache = preload("res://scripts/rendering/shared_furniture_scene.gd")
const PALETTE := {"helmet": Color("#414d5b"), "armor": Color("#344353")}
static var cached_mesh: ArrayMesh
static var cached_source: Mesh


static func region(material_name: String, center: Vector3) -> String:
	match material_name.to_lower():
		"soldier_iron":
			if center.y > 2.0 and absf(center.x) < 0.045:
				return "helmet"
		"soldier_armor":
			if center.y > 1.50 and center.y < 1.73 and absf(center.x) < 0.12 and absf(center.z) > 0.095:
				return "armor"
	return ""


# Project onto the fitted rest-space panel. Mirror the back in X so
# identification reads correctly from both sides, without changing skinning.
static func armor_uv(point: Vector3) -> Vector2:
	var horizontal := point.x if point.z >= 0.0 else -point.x
	return Vector2(clampf((horizontal + 0.12) / 0.24, 0.0, 1.0), clampf((1.73 - point.y) / 0.23, 0.0, 1.0))


static func make_mesh(source: ArrayMesh) -> ArrayMesh:
	if cached_mesh != null and cached_source == source:
		return cached_mesh
	var result := ArrayMesh.new()
	var triangles := 0
	for surface in range(source.get_surface_count()):
		var authored := source.surface_get_material(surface)
		if authored == null:
			continue
		var source_name := authored.resource_name.to_lower()
		if source_name not in ["soldier_iron", "soldier_armor"]:
			continue
		if source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var arrays := source.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_NORMAL] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null or arrays[Mesh.ARRAY_INDEX] == null:
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var bones: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if vertices.is_empty() or normals.size() != vertices.size() or bones.size() != weights.size() or bones.size() % vertices.size() != 0:
			continue
		var stride: int = bones.size() / vertices.size()
		if stride not in [4, 8]:
			continue
		var out_vertices := PackedVector3Array()
		var out_normals := PackedVector3Array()
		var out_uv := PackedVector2Array()
		var out_bones := PackedInt32Array()
		var out_weights := PackedFloat32Array()
		var out_indices := PackedInt32Array()
		var remap: Dictionary = {}
		var panel := ""
		for i in range(0, indices.size() - 2, 3):
			var a := indices[i]
			var b := indices[i + 1]
			var c := indices[i + 2]
			if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= vertices.size():
				return null
			var selected := region(source_name, (vertices[a] + vertices[b] + vertices[c]) / 3.0)
			if selected.is_empty():
				continue
			panel = selected
			triangles += 1
			if triangles > MAX_TRIANGLES:
				return null
			for index in [a, b, c]:
				if not remap.has(index):
					remap[index] = out_vertices.size()
					out_vertices.append(vertices[index] + normals[index].normalized() * OFFSET)
					out_normals.append(normals[index])
					if selected == "armor":
						out_uv.append(armor_uv(vertices[index]))
					for j in range(stride):
						out_bones.append(bones[index * stride + j])
						out_weights.append(weights[index * stride + j])
				out_indices.append(remap[index])
		if out_indices.is_empty():
			continue
		var detail := []
		detail.resize(Mesh.ARRAY_MAX)
		detail[Mesh.ARRAY_VERTEX] = out_vertices
		detail[Mesh.ARRAY_NORMAL] = out_normals
		if panel == "armor":
			detail[Mesh.ARRAY_TEX_UV] = out_uv
		detail[Mesh.ARRAY_BONES] = out_bones
		detail[Mesh.ARRAY_WEIGHTS] = out_weights
		detail[Mesh.ARRAY_INDEX] = out_indices
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if stride == 8 else 0
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, detail, [], {}, flags)
		var material := StandardMaterial3D.new()
		material.resource_name = "SE_Police_" + panel
		material.albedo_color = PALETTE[panel]
		if panel == "armor":
			material.albedo_color = Color.WHITE
			material.albedo_texture = MaterialCache.mipmapped(PATCH)
			material.texture_repeat = false
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		material.roughness = 0.86
		material.metallic = 0.0
		material.metallic_specular = 0.2
		material.cull_mode = BaseMaterial3D.CULL_DISABLED
		result.surface_set_material(result.get_surface_count() - 1, material)
	if result.get_surface_count() != 2:
		return null
	cached_source = source
	cached_mesh = result
	return result


static func attach(model: Node3D) -> int:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var part := node as MeshInstance3D
		var source := part.mesh as ArrayMesh
		if source == null or part.skin == null or part.has_node("PoliceProtectiveDetails"):
			continue
		var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
		if skeleton == null:
			continue
		var detail := make_mesh(source)
		if detail == null:
			continue
		var instance := MeshInstance3D.new()
		instance.name = "PoliceProtectiveDetails"
		instance.mesh = detail
		part.add_child(instance)
		instance.skeleton = instance.get_path_to(skeleton)
		instance.skin = part.skin
		for surface in range(detail.get_surface_count()):
			instance.set_surface_override_material(surface, detail.surface_get_material(surface))
		return detail.get_surface_count()
	return 0
