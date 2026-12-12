extends RefCounted
# Analytic soft contact shadow on the existing floor. No new textures,
# lights, physics bodies or per-frame allocations. Shared by all actors.
const SIZE := Vector2(0.68, 0.54)
const RECEIVER_OFFSET := 0.018
const MAX_OPACITY := 0.34
const SHADOW_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float strength : hint_range(0.0, 1.0) = 0.34;
void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float radius = length(p);
	float core = 1.0 - smoothstep(0.06, 0.66, radius);
	float penumbra = 1.0 - smoothstep(0.25, 1.0, radius);
	ALBEDO = vec3(0.025, 0.022, 0.020);
	ALPHA = strength * (0.60 * core + 0.40 * penumbra);
}
"""
static var shared_mesh: PlaneMesh
static var shared_material: ShaderMaterial


static func receiver_height(point: Vector2, specs: Array) -> float:
	var height := -INF
	for value in specs:
		if not value is Dictionary:
			continue
		var spec: Dictionary = value
		var bounds: Rect2 = spec.get("bounds", Rect2())
		if not bounds.has_point(point):
			continue
		var level: float = float(spec.get("height", 0.0))
		if is_finite(level):
			height = maxf(height, level)
	return (height if is_finite(height) else 0.0) + RECEIVER_OFFSET


static func attach(parent: Node3D) -> MeshInstance3D:
	if shared_mesh == null:
		shared_mesh = PlaneMesh.new()
		shared_mesh.size = SIZE
	if shared_material == null:
		var shader := Shader.new()
		shader.code = SHADOW_SHADER
		shared_material = ShaderMaterial.new()
		shared_material.shader = shader
		shared_material.set_shader_parameter("strength", MAX_OPACITY)
		shared_material.render_priority = 1
	var shadow := MeshInstance3D.new()
	shadow.name = "OperatorContactShadow"
	shadow.mesh = shared_mesh
	shadow.material_override = shared_material
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position.y = RECEIVER_OFFSET
	parent.add_child(shadow)
	return shadow
