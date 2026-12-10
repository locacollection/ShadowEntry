extends RefCounted
# Original upload names are immutable for manifest/checksum provenance.
# Semantic IDs below are based on inspection of the embedded color textures.
const ROOT := "res://assets/environment/generated/"
const PROFILES := {
	"BED": {"file":"SE-BED-001.glb","yaw":152.0,"height":0.83,"metal":0.0,"rough":0.88,"albedo":Color(0.79,0.79,0.79),"ambient_scale":0.35},
	"STOVE": {"file":"SE-WARDROBE-001.glb","yaw":164.0,"height":0.90,"metal":0.45,"rough":0.38},
	"DOOR": {"file":"SE-CABINET-001.glb","yaw":0.0,"height":2.05,"metal":0.0,"rough":0.72},
	"COUNTER": {"file":"SE-COUNTER-001.glb","yaw":159.0,"height":1.08,"metal":0.0,"rough":0.68}
}

static func path_for(key: String) -> String:
	if not PROFILES.has(key):
		return ""
	return ROOT + String(PROFILES[key]["file"])

# Measure actual transformed vertices, not rotated axis-aligned source boxes.
static func exact_bounds(model: Node3D, reference: Node3D) -> AABB:
	var bounds := AABB()
	var found := false
	for node in model.find_children("*","MeshInstance3D",true,false):
		var part := node as MeshInstance3D
		if part.mesh == null:
			continue
		var transform := reference.global_transform.affine_inverse() * part.global_transform
		for surface in range(part.mesh.get_surface_count()):
			var arrays := part.mesh.surface_get_arrays(surface)
			if arrays.is_empty() or arrays[Mesh.ARRAY_VERTEX] == null:
				continue
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			for vertex in vertices:
				var point := transform * vertex
				if not found:
					bounds = AABB(point,Vector3.ZERO)
					found = true
				else:
					bounds = bounds.expand(point)
	return bounds

static func attach(parent: Node3D, key: String, footprint: Vector2 = Vector2.ZERO) -> Node3D:
	var path := path_for(key)
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var source := load(path) as PackedScene
	if source == null:
		return null
	var profile: Dictionary = PROFILES[key]
	var wrapper := Node3D.new()
	wrapper.name = "Generated_" + key
	parent.add_child(wrapper)
	var pivot := Node3D.new()
	wrapper.add_child(pivot)
	var model := source.instantiate() as Node3D
	if model == null:
		wrapper.free()
		return null
	pivot.add_child(model)
	pivot.rotation.y = deg_to_rad(float(profile["yaw"]))
	var bounds := exact_bounds(model,wrapper)
	if not bounds.has_volume():
		wrapper.free()
		return null
	var height := float(profile["height"])
	var fit := Vector3.ONE * (height / bounds.size.y)
	# Bed pilot uses known real-world footprint and headboard height.
	# Reject major distortions and preserve the existing collision proxy.
	if key == "BED" and footprint.x > 0.0 and footprint.y > 0.0:
		fit = Vector3(footprint.x / bounds.size.x,height / bounds.size.y,footprint.y / bounds.size.z)
		if maxf(fit.x,maxf(fit.y,fit.z)) / minf(fit.x,minf(fit.y,fit.z)) > 2.4:
			wrapper.free()
			return null
	pivot.position = -Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	wrapper.scale = fit
	for child in model.find_children("*","MeshInstance3D",true,false):
		var part := child as MeshInstance3D
		if part.mesh == null:
			continue
		for surface in range(part.mesh.get_surface_count()):
			var original := part.get_active_material(surface) as StandardMaterial3D
			if original == null:
				continue
			var material := original.duplicate() as StandardMaterial3D
			material.metallic = float(profile["metal"])
			material.roughness = float(profile["rough"])
			# The generator bakes some lighting into the color atlas. Reduce
			# imported highlight intensity, without changing shared room lights.
			material.albedo_color *= Color(profile.get("albedo",Color.WHITE))
			material.set_meta("generated_ambient_scale",float(profile.get("ambient_scale",1.0)))
			part.set_surface_override_material(surface,material)
	wrapper.set_meta("source_file",path)
	wrapper.set_meta("semantic_id",key)
	return wrapper
