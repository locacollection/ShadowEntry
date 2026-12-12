extends RefCounted
## Experimental shared-world skin diagnostics. Never changes gameplay transforms.
static func resolve_bind(skeleton: Skeleton3D, skin: Skin, index: int) -> int:
	var name_value := skin.get_bind_name(index)
	if not name_value.is_empty():
		return skeleton.find_bone(name_value)
	var bone := skin.get_bind_bone(index)
	return bone if bone >= 0 and bone < skeleton.get_bone_count() else -1

static func validate_skin(skeleton: Skeleton3D, skin: Skin) -> bool:
	if skeleton == null or skin == null or skin.get_bind_count() == 0:
		return false
	for index in range(skin.get_bind_count()):
		if resolve_bind(skeleton, skin, index) < 0 or not skin.get_bind_pose(index).is_finite():
			return false
	return true

static func prepare(root: Node3D) -> Dictionary:
	var report := {"meshes": 0, "skinned": 0, "valid": 0, "rebound": 0, "invalid": 0, "surfaces": 0}
	var skeletons := root.find_children("*", "Skeleton3D", true, false)
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if part.mesh == null:
			continue
		report["meshes"] += 1
		var skin: Skin = part.skin
		if skin == null:
			# Some imports register an implicit skin. Never assign a guessed
			# rest skin to a mesh with unknown joint-index ordering.
			if part.mesh is ArrayMesh:
				var array_mesh := part.mesh as ArrayMesh
				for surface in range(array_mesh.get_surface_count()):
					if array_mesh.surface_get_format(surface) & Mesh.ARRAY_FORMAT_BONES:
						report["skinned"] += 1
						report["invalid"] += 1
						break
			continue
		report["skinned"] += 1
		var skeleton: Skeleton3D
		if not part.skeleton.is_empty():
			skeleton = part.get_node_or_null(part.skeleton) as Skeleton3D
		if skeleton == null and skeletons.size() == 1:
			var candidate := skeletons[0] as Skeleton3D
			if validate_skin(candidate, skin):
				part.skeleton = part.get_path_to(candidate)
				skeleton = candidate
				report["rebound"] += 1
		if not validate_skin(skeleton, skin):
			report["invalid"] += 1
			continue
		report["valid"] += 1
		# Account for animated limbs extending outside the imported bind-pose box.
		var bounds := part.get_aabb()
		if bounds.has_volume() and bounds.position.is_finite() and bounds.size.is_finite():
			part.custom_aabb = bounds.grow(maxf(bounds.size.length() * 0.5, 0.01))
		part.layers = 1
		part.visible = true
		var original_materials: Array[Material] = []
		for surface in range(part.mesh.get_surface_count()):
			original_materials.append(part.get_surface_override_material(surface))
			report["surfaces"] += 1
		part.set_meta("diagnostic_original_materials", original_materials)
		part.set_meta("diagnostic_original_override", [part.material_override])
		part.set_meta("diagnostic_valid_skin", true)
	report["usable"] = report["valid"] > 0 and report["invalid"] == 0
	return report

static func set_opaque(root: Node3D, enabled: bool) -> void:
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if not part.has_meta("diagnostic_valid_skin"):
			continue
		var originals: Array = part.get_meta("diagnostic_original_materials")
		var original_override: Material = part.get_meta("diagnostic_original_override")[0]
		if not enabled:
			part.material_override = original_override
			for surface in range(originals.size()):
				part.set_surface_override_material(surface, originals[surface])
			continue
		part.material_override = null
		for surface in range(originals.size()):
			var source: Material = original_override if original_override != null else originals[surface]
			if source == null:
				source = part.mesh.surface_get_material(surface)
			var material: StandardMaterial3D = source.duplicate() as StandardMaterial3D if source is StandardMaterial3D else StandardMaterial3D.new()
			material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			var color := material.albedo_color
			color.a = 1.0
			material.albedo_color = color
			part.set_surface_override_material(surface, material)
