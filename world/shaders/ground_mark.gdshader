shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// Marks lying on the sand: scorched patches (custom y = 0) and the pressed bars of a tank track (custom y = 1).
uniform sampler2D puff : filter_linear_mipmap;
varying flat vec2 info;
void vertex() {
	vec3 v = VERTEX;
	info = INSTANCE_CUSTOM.xy;
	if (info.y < -0.5) {  // a scorch laid over the dune, see Blast._lie
		v.y += (INSTANCE_CUSTOM.x - 1.0) * v.x * v.x + INSTANCE_CUSTOM.z * v.z * v.z + INSTANCE_CUSTOM.w * v.x * v.z;
		info.x = 1.0;
	}
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(v, 1.0);
	POSITION.z *= 1.0005;
}
void fragment() {
	if (info.y < 0.5) {
		float a = texture(puff, UV).r;
		ALBEDO = mix(vec3(0.10, 0.075, 0.05), vec3(0.018, 0.015, 0.013), smoothstep(0.35, 0.95, a));
		ALPHA = smoothstep(0.0, 0.45, a) * 0.92 * info.x;
	} else {
		float across = abs(UV.x - 0.5) * 2.0;
		float bars = smoothstep(0.25, 0.55, abs(fract(UV.y * 5.0 + across * 0.35) - 0.5) * 2.0);
		float side = 1.0 - smoothstep(0.86, 1.0, across);
		ALBEDO = vec3(0.17, 0.125, 0.08);
		ALPHA = side * mix(0.16, 0.50, bars) * info.x;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
}
