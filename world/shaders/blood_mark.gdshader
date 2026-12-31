shader_type spatial;
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
// A stain on the ground or a wall, one of 16 in the sheet (tools/make_gore_textures.py). Born wet and red, it dries dark.
// Pulled slightly toward the eye so it never flickers. INSTANCE_CUSTOM: which one, born, seconds it spreads or runs, strength.
uniform sampler2D sheet : filter_linear_mipmap_anisotropic;
uniform float now = 0.0;
uniform float shade = 1.0;
uniform float dries = 70.0;
varying flat vec4 info;
varying float age;
void vertex() {
	info = INSTANCE_CUSTOM;
	age = now - info.y;
	float k = info.x < 11.5 && info.z > 0.0 ? sqrt(clamp(age / info.z, 0.002, 1.0)) : mix(0.55, 1.0, clamp(age * 9.0, 0.0, 1.0));
	vec3 v = age < 0.0 ? vec3(0.0) / 0.0 : VERTEX * k;
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(v, 1.0);
	POSITION.z *= 1.0006;
}
void fragment() {
	vec2 uv = clamp(UV, 0.01, 0.99);
	vec2 cell = vec2(mod(info.x, 4.0), floor(info.x / 4.0 + 0.01));
	vec4 c = textureGrad(sheet, (cell + uv) * 0.25, dFdx(UV) * 0.25, dFdy(UV) * 0.25);
	float a = c.a;
	if (info.x > 11.5) a *= 1.0 - smoothstep(0.0, 0.05, uv.y - 0.36 - 0.64 * sqrt(clamp(age / max(info.z, 0.01), 0.0, 1.0)));  // still running down
	float dry = clamp(age / dries, 0.0, 1.0);
	vec2 n = (c.gb * 2.0 - 1.0) * mix(1.0, 0.35, dry);
	NORMAL = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * sqrt(max(0.05, 1.0 - dot(n, n))));
	ALBEDO = mix(mix(vec3(0.14, 0.005, 0.004) * shade, vec3(0.036, 0.0015, 0.001), smoothstep(0.05, 0.75, c.r)), vec3(0.038, 0.007, 0.004), dry * 0.8);
	ROUGHNESS = mix(0.24, 0.70, dry);
	SPECULAR = 0.2;
	ALPHA = a * info.w * mix(0.98, 0.90, dry);
}
