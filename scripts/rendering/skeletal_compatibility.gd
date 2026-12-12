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

# Create an instance-local skin with explicit skeleton indices. Preserve
# the original bind slot order and inverse bind transforms: mesh joint
# indices refer to these slots, not directly to the skeleton bone order.
static func indexed_skin(skeleton: Skeleton3D, source: Skin) -> Skin:
	if not validate_skin(skeleton, source):
		return null
	var result := Skin.new()
	for index in range(source.get_bind_count()):
		result.add_bind(resolve_bind(skeleton, source, index), source.get_bind_pose(index))
	return result


static func prepare(root: Node3D) -> Dictionary:
	var report := {"meshes": 0, "skinned": 0, "valid": 0, "rebound": 0, "indexed": 0, "invalid": 0, "surfaces": 0}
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
		var normalized := indexed_skin(skeleton, skin)
		if normalized == null:
			report["invalid"] += 1
			continue
		# Assign an explicit relative skeleton path before registering the
		# new skin. Keep imported resources immutable for other renderers.
		part.skeleton = part.get_path_to(skeleton)
		part.skin = normalized
		report["indexed"] += 1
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

# One-shot diagnostic only. A frozen mesh has no skeleton attachment.
# Compare an unshaded silhouette or a lit licensed-material pose.
static func pose_snapshot(root: Node3D, parent: Node3D, rest: bool = false, lit: bool = false) -> Dictionary:
	var mount := Node3D.new()
	mount.name = "FrozenPoseDiagnostic"
	parent.add_child(mount)
	var count := 0
	var vertices := 0
	var failures: Array[String] = []
	var bounds := AABB()
	var first := true
	for child in root.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		if not part.has_meta("diagnostic_valid_skin"):
			continue
		var result: Dictionary = load("res://scripts/rendering/cpu_skin_diagnostic.gd").build(part, rest, lit)
		var baked: ArrayMesh = result.get("mesh")
		if baked == null or baked.get_surface_count() == 0:
			failures.append(str(result.get("reason", "empty")))
			continue
		vertices += int(result.get("vertices", 0))
		var local_bounds := baked.get_aabb()
		if not local_bounds.has_volume() or not local_bounds.position.is_finite() or not local_bounds.size.is_finite():
			failures.append("local bounds")
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = baked
		copy.skeleton = NodePath("")
		if lit:
			# Reuse the licensed material palette/maps, not the diagnostic
			# yellow color. Copy overrides so the source stays untouched.
			for surface in range(baked.get_surface_count()):
				var source := part.get_active_material(surface) as StandardMaterial3D
				var material := source.duplicate() as StandardMaterial3D if source != null else StandardMaterial3D.new()
				material.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				material.cull_mode = BaseMaterial3D.CULL_DISABLED
				if not (baked.surface_get_format(surface) & Mesh.ARRAY_FORMAT_TANGENT):
					material.normal_enabled = false
				copy.set_surface_override_material(surface, material)
		else:
			var material := StandardMaterial3D.new()
			material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			material.albedo_color = Color("#e8a94c")
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			copy.material_override = material
		mount.add_child(copy)
		copy.global_transform = part.global_transform
		var box: AABB = (parent.global_transform.affine_inverse() * copy.global_transform) * local_bounds
		bounds = box if first else bounds.merge(box)
		first = false
		count += 1
	var usable := count > 0 and failures.is_empty() and plausible_pose_bounds(bounds)
	if count > 0 and not plausible_pose_bounds(bounds):
		failures.append("actor bounds")
	print("FROZEN_POSE_DIAGNOSTIC meshes=", count, " bounds=", bounds, " usable=", usable)
	if not usable:
		mount.free()
		mount = null
	return {"mount": mount, "count": count, "bounds": bounds, "usable": usable, "vertices": vertices, "reason": "ok" if usable else (", ".join(failures) if not failures.is_empty() else "no meshes")}

static func plausible_pose_bounds(bounds: AABB) -> bool:
	if not bounds.has_volume() or not bounds.position.is_finite() or not bounds.size.is_finite():
		return false
	# Broad diagnostic limits in actor-local metres, not a production fit rule.
	return bounds.size.y >= 0.5 and bounds.size.y <= 3.5 and bounds.size.length() < 5.0 and bounds.get_center().length() < 3.0
