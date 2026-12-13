shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 section_color : source_color = vec4(0.784, 0.757, 0.702, 1.0);
uniform vec4 mark_color : source_color = vec4(0.553, 0.533, 0.490, 1.0);
uniform vec4 edge_color : source_color = vec4(0.643, 0.608, 0.541, 1.0);
uniform float hatch_period = 0.10;
uniform float hatch_slope = 0.62;
varying vec3 world_position;
varying float top_face;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top_face = step(0.7, (MODEL_NORMAL_MATRIX * NORMAL).y);
}
void fragment() {
	// Original architectural section marking; same world phase at each join.
	float phase = (world_position.x + hatch_slope * world_position.z) / hatch_period;
	float distance_to_mark = abs(fract(phase + 0.5) - 0.5);
	float aa = max(fwidth(phase), 0.001);
	float line = 1.0 - smoothstep(0.07 - aa * 0.5, 0.07 + aa * 0.5, distance_to_mark);
	float visibility = 1.0 - smoothstep(0.25, 0.65, aa);
	ALBEDO = mix(edge_color.rgb, mix(section_color.rgb, mark_color.rgb, line * visibility * 0.7), top_face);
}
