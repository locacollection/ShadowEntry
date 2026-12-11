shader_type spatial;
render_mode unshaded, cull_disabled;
uniform vec4 section_color : source_color = vec4(0.35, 0.37, 0.37, 1.0);
uniform vec4 mark_color : source_color = vec4(0.64, 0.63, 0.58, 1.0);
varying vec3 world_position;
void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// Original architectural section marking; same world phase at each join.
	float phase = (world_position.x + 0.62 * world_position.z) / 0.09;
	float distance_to_mark = abs(fract(phase + 0.5) - 0.5);
	float aa = max(fwidth(phase), 0.001);
	float line = 1.0 - smoothstep(0.07 - aa * 0.5, 0.07 + aa * 0.5, distance_to_mark);
	float visibility = 1.0 - smoothstep(0.25, 0.65, aa);
	ALBEDO = mix(section_color.rgb, mark_color.rgb, line * visibility * 0.7);
}
