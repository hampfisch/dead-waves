shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
// Soft lit dust sprite for particles.
uniform sampler2D puff : filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.80, 0.68, 0.52);
uniform float fade_near = 0.0;
uniform float opacity = 1.0;
varying float near_fade;
void vertex() {
	mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x, c = cos(a), s = sin(a);
	m = m * mat4(vec4(c, -s, 0, 0), vec4(s, c, 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	float sc = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * m * mat4(vec4(sc, 0, 0, 0), vec4(0, sc, 0, 0), vec4(0, 0, sc, 0), vec4(0, 0, 0, 1));
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
	NORMAL = vec3(0.0, 1.0, 0.0);
	float d = length((MODELVIEW_MATRIX * vec4(0, 0, 0, 1)).xyz);
	near_fade = fade_near > 0.0 ? smoothstep(fade_near * 0.6, fade_near * 1.4, d) : smoothstep(0.3, 1.5, d);
}
void fragment() {
	ALBEDO = tint * COLOR.rgb;
	ALPHA = texture(puff, UV).r * COLOR.a * near_fade * opacity;
}
