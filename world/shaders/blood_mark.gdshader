shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Flat stain on the ground. Pulled slightly toward the eye so it never flickers against the sand.
uniform sampler2D puff : filter_linear_mipmap;
varying float strength;
void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= 1.0006;
	strength = INSTANCE_CUSTOM.x;
}
void fragment() {
	float a = texture(puff, UV).r;
	ALBEDO = mix(vec3(0.055, 0.005, 0.003), vec3(0.022, 0.002, 0.0015), smoothstep(0.4, 0.9, a));
	ROUGHNESS = 0.45;
	ALPHA = smoothstep(0.28, 0.5, a) * 0.9 * strength;
}
