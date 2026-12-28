shader_type spatial;
// Burnt vehicles. Vertex colour: r = paint left, g = soot, a = baked occlusion. Instance colour: the old paint.
uniform sampler2D steel_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap, repeat_enable;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
varying vec3 mask;
varying vec3 old_paint;
varying vec3 wpos;
void vertex() {
	mask = vec3(pow(COLOR.rg, vec2(2.2)), COLOR.a);  // the importer hands colours over display-encoded
	old_paint = INSTANCE_CUSTOM.rgb;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec4 t = texture(steel_ah, UV / 1.7);
	vec4 n = texture(steel_nra, UV / 1.7);
	float big = texture(sand_ah, UV.yx / 5.3).a;
	float grey = dot(t.rgb, vec3(0.33));
	float bare = smoothstep(0.12, 0.42, t.r - t.b);  // where the scan shows rust
	vec3 rust = mix(vec3(0.17, 0.085, 0.05), vec3(0.34, 0.17, 0.085), clamp(grey * 1.5 + big - 0.6, 0.0, 1.0));
	float paint = smoothstep(0.56, 0.68, mask.r + (big - 0.5) * 0.9 + (grey - 0.35) * 0.35 - bare * 0.4);
	vec3 col = mix(rust, old_paint * mix(0.35, 1.15, clamp(grey * 1.6, 0.0, 1.0)), paint);
	col = mix(col, vec3(0.035, 0.03, 0.027), clamp(mask.g * 1.1 - 0.1, 0.0, 0.92));
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec4 s = texture(sand_ah, wpos.xz / 2.6);
	float sand = smoothstep(0.72, 0.98, up.y) * smoothstep(0.35, 0.75, big * 0.6 + s.a * 0.5) * 0.85;
	ALBEDO = mix(col, s.rgb * sand_tint * 0.95, FRONT_FACING ? sand : 0.0);
	NORMAL_MAP = vec3(mix(n.xy, vec2(0.5), sand), 1.0);
	NORMAL_MAP_DEPTH = 0.7;
	ROUGHNESS = mix(mix(0.9, 0.5, paint), 0.95, sand);
	SPECULAR = 0.35;
	AO = mask.b;
	AO_LIGHT_AFFECT = 0.35;
}
