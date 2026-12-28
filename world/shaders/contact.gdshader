shader_type spatial;
// Soft dark patch under vehicles, so they sit on the ground even beyond the reach of the sun shadow.
render_mode unshaded, blend_mul, depth_draw_never, fog_disabled, shadows_disabled;
void fragment() {
	vec2 q = abs(UV * 2.0 - 1.0);
	float d = 1.0 - smoothstep(0.35, 1.0, length(max(q - vec2(0.45, 0.62), vec2(0.0)) / vec2(0.55, 0.38)));
	ALBEDO = vec3(1.0) - vec3(0.62, 0.60, 0.56) * d;
}
