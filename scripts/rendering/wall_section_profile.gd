extends RefCounted
# Shared original architectural section specification in metres.
const THICKNESS := 0.045
const TOP := Color("#c8c1b3")
const MARK := Color("#8d887d")
const EDGE := Color("#a49b8a")
const RIM := Color("#e0d5bf")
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
