extends RefCounted
# Diagnostic linear blend skinning using imported arrays and skeleton poses.
# Only runs on explicit snapshot request, not during live animation.
const Compatibility = preload("res://scripts/rendering/skeletal_compatibility.gd")

static func deform(vertices: PackedVector3Array, joints: PackedInt32Array, weights: PackedFloat32Array, matrices: Array[Transform3D]) -> PackedVector3Array:
	var result := PackedVector3Array()
	if vertices.is_empty() or joints.size() != weights.size() or joints.size() % vertices.size() != 0:
		return result
	var stride := joints.size() / vertices.size()
	if stride != 4 and stride != 8:
		return result
	result.resize(vertices.size())
	for i in range(vertices.size()):
		var value := Vector3.ZERO
		var sum := 0.0
		for j in range(stride):
			var index: int = i * stride + j
			var weight := weights[index]
			if not is_finite(weight) or weight < 0.0:
				return PackedVector3Array()
			if weight == 0.0:
				continue
			var joint := joints[index]
			if joint < 0 or joint >= matrices.size():
				return PackedVector3Array()
			value += (matrices[joint] * vertices[i]) * weight
			sum += weight
		if sum < 0.00001 or not value.is_finite():
			return PackedVector3Array()
		result[i] = value / sum
	return result

# Blend directions without translation. Inverse-transpose bases are
# supplied for normals; ordinary linear bases for tangent vectors.
static func deform_directions(vectors: PackedVector3Array, joints: PackedInt32Array, weights: PackedFloat32Array, bases: Array[Basis]) -> PackedVector3Array:
	var result := PackedVector3Array()
	if vectors.is_empty() or joints.size() != weights.size() or joints.size() % vectors.size() != 0:
		return result
	var stride := joints.size() / vectors.size()
	if stride != 4 and stride != 8:
		return result
	result.resize(vectors.size())
	for i in range(vectors.size()):
		var value := Vector3.ZERO
		for j in range(stride):
			var index: int = i * stride + j
			var weight := weights[index]
			if not is_finite(weight) or weight < 0.0:
				return PackedVector3Array()
			if weight == 0.0:
				continue
			var joint := joints[index]
			if joint < 0 or joint >= bases.size():
				return PackedVector3Array()
			value += (bases[joint] * vectors[i]) * weight
		if not value.is_finite() or value.length_squared() < 0.00000001:
			return PackedVector3Array()
		result[i] = value.normalized()
	return result


static func build(part: MeshInstance3D, rest: bool = false, lit: bool = false) -> Dictionary:
	var source := part.mesh as ArrayMesh
	var skeleton := part.get_node_or_null(part.skeleton) as Skeleton3D
	var skin := part.skin
	if source == null or not Compatibility.validate_skin(skeleton, skin):
		return {"reason": "binding"}
	var matrices: Array[Transform3D] = []
	for index in range(skin.get_bind_count()):
		var bone := Compatibility.resolve_bind(skeleton, skin, index)
		var pose := skeleton.get_bone_global_rest(bone) if rest else skeleton.get_bone_global_pose(bone)
		var matrix := pose * skin.get_bind_pose(index)
		if not matrix.is_finite():
			return {"reason": "matrix"}
		matrices.append(matrix)
	var normal_bases: Array[Basis] = []
	var tangent_bases: Array[Basis] = []
	if lit:
		for matrix in matrices:
			if absf(matrix.basis.determinant()) < 0.00000001:
				return {"reason": "singular normal basis"}
			normal_bases.append(matrix.basis.inverse().transposed())
			tangent_bases.append(matrix.basis)
	var output := ArrayMesh.new()
	var count := 0
	for surface in range(source.get_surface_count()):
		if source.surface_get_primitive_type(surface) != Mesh.PRIMITIVE_TRIANGLES:
			return {"reason": "primitive"}
		var arrays := source.surface_get_arrays(surface)
		if arrays[Mesh.ARRAY_VERTEX] == null or arrays[Mesh.ARRAY_BONES] == null or arrays[Mesh.ARRAY_WEIGHTS] == null:
			return {"reason": "arrays"}
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var joints: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
		var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
		if vertices.size() > 100000:
			return {"reason": "budget"}
		var posed := deform(vertices, joints, weights, matrices)
		if posed.size() != vertices.size() or posed.is_empty():
			return {"reason": "weights"}
		# Always omit skin arrays. The lit comparison preserves UVs and
		# deforms shading directions without requiring GPU skinning.
		var static_arrays := []
		static_arrays.resize(Mesh.ARRAY_MAX)
		static_arrays[Mesh.ARRAY_VERTEX] = posed
		static_arrays[Mesh.ARRAY_INDEX] = arrays[Mesh.ARRAY_INDEX]
		if lit:
			if arrays[Mesh.ARRAY_NORMAL] == null:
				return {"reason": "missing normals"}
			var normals := deform_directions(arrays[Mesh.ARRAY_NORMAL], joints, weights, normal_bases)
			if normals.size() != posed.size():
				return {"reason": "normal deformation"}
			static_arrays[Mesh.ARRAY_NORMAL] = normals
			for slot in [Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2, Mesh.ARRAY_COLOR]:
				static_arrays[slot] = arrays[slot]
			if arrays[Mesh.ARRAY_TANGENT] != null:
				var source_tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT]
				if source_tangents.size() != posed.size() * 4:
					return {"reason": "tangent array"}
				var directions := PackedVector3Array()
				directions.resize(posed.size())
				for i in range(posed.size()):
					directions[i] = Vector3(source_tangents[i * 4], source_tangents[i * 4 + 1], source_tangents[i * 4 + 2])
				var tangents := deform_directions(directions, joints, weights, tangent_bases)
				if tangents.size() != posed.size():
					return {"reason": "tangent deformation"}
				var result_tangents := PackedFloat32Array()
				result_tangents.resize(posed.size() * 4)
				for i in range(posed.size()):
					var tangent := tangents[i] - normals[i] * tangents[i].dot(normals[i])
					if tangent.length_squared() < 0.00000001:
						return {"reason": "degenerate tangent"}
					tangent = tangent.normalized()
					result_tangents[i * 4] = tangent.x
					result_tangents[i * 4 + 1] = tangent.y
					result_tangents[i * 4 + 2] = tangent.z
					result_tangents[i * 4 + 3] = source_tangents[i * 4 + 3]
				static_arrays[Mesh.ARRAY_TANGENT] = result_tangents
		output.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, static_arrays)
		count += posed.size()
	if count == 0 or output.get_surface_count() != source.get_surface_count():
		return {"reason": "empty"}
	return {"mesh": output, "vertices": count, "reason": "ok"}
