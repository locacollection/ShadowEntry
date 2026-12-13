extends RefCounted
# Shared original architectural section specification in metres.
const THICKNESS := 0.045
const TOP := Color("#c8c1b3")
const MARK := Color("#8d887d")
const EDGE := Color("#a49b8a")
const RIM := Color("#e0d5bf")
const RIM_INNER := Color("#ada495")
const RIM_WIDTH := 0.028
const RIM_OFFSET := 0.0008
const Scale = preload("res://scripts/world/world_scale.gd")
const HATCH_PERIOD := 0.10
const HATCH_SLOPE := 0.62
const SHADER = preload("res://scripts/rendering/wall_section.gdshader")

static func thickness(height: float) -> float:
	return minf(THICKNESS, height * 0.1)

static func material() -> ShaderMaterial:
	var result := ShaderMaterial.new()
	result.shader = SHADER
	result.set_shader_parameter("section_color", TOP)
	result.set_shader_parameter("mark_color", MARK)
	result.set_shader_parameter("edge_color", EDGE)
	result.set_shader_parameter("hatch_period", HATCH_PERIOD)
	result.set_shader_parameter("hatch_slope", HATCH_SLOPE)
	return result


# Edges are the exposed perimeter of a joined wall footprint, in map units.
# One non-casting mesh per wall assembly; no decoration at internal joins.
static func attach_rim(parent: Node3D, edges: Array, height: float) -> MeshInstance3D:
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	for edge in edges:
		var a: Vector2 = edge[0] / Scale.UNITS_PER_METER
		var b: Vector2 = edge[1] / Scale.UNITS_PER_METER
		if a.is_equal_approx(b):
			continue
		var inward: Vector2 = -Vector2(edge[2]).normalized() * RIM_WIDTH
		for index in [0, 1, 2, 0, 2, 3]:
			var points: Array[Vector2] = [a, b, b + inward, a + inward]
			var point: Vector2 = points[index]
			vertices.append(Vector3(point.x, height + RIM_OFFSET, point.y))
			colors.append(RIM if index < 2 else RIM_INNER)
	if vertices.is_empty():
		return null
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var rim := MeshInstance3D.new()
	rim.name = "CutawayRim"
	rim.mesh = mesh
	var border := StandardMaterial3D.new()
	border.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	border.cull_mode = BaseMaterial3D.CULL_DISABLED
	border.vertex_color_use_as_albedo = true
	rim.material_override = border
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(rim)
	return rim
