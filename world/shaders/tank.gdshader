shader_type spatial;
// Olive paint worn to steel at the edges, rubber, canvas, wood, sand settling on top and caking the lower half.
// UV2: x = (material number + 0.9 x worn edge) / 8 (see KIND in tools/make_tank.py), y = baked occlusion.
uniform sampler2D steel_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 dust_range = vec4(0.8, 0.1, 0.3, 1.7);  // dust at the bottom, at the top, and the two heights
uniform float settles = 1.0;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
varying vec3 at;
varying float edge;
varying flat int kind;
void vertex() {
	at = VERTEX;
	kind = int(floor(UV2.x * 8.0 + 0.02));
	edge = clamp((UV2.x * 8.0 - float(kind)) / 0.9, 0.0, 1.0);
}
void fragment() {
	vec4 t = texture(steel_ah, UV / 1.3);
	vec4 n = texture(steel_nra, UV / 1.3);
	vec4 fine = texture(steel_ah, UV.yx * 2.1);
	float big = texture(sand_ah, UV.yx / 3.7).a;
	float grey = dot(t.rgb, vec3(0.33));
	float speck = dot(fine.rgb, vec3(0.33));
	vec3 col;
	float rough = 0.78;
	float metal = 0.0;
	float bump = 0.35;
	// streaks that run down the sides
	float streak = texture(sand_ah, vec2(UV.x * 1.9, UV.y * 0.07)).a;
	vec3 olive = vec3(0.092, 0.084, 0.043) * mix(0.72, 1.30, clamp(grey * 1.3 + (big - 0.5) * 0.6, 0.0, 1.0));
	olive = mix(olive, olive * vec3(1.35, 1.25, 1.15), smoothstep(0.45, 0.75, streak) * 0.5);
	vec3 bare = mix(vec3(0.13, 0.12, 0.11), vec3(0.12, 0.07, 0.042), smoothstep(0.35, 0.65, speck + big * 0.4 - 0.1));
	float chip = smoothstep(0.30, 0.52, edge * (0.45 + 1.1 * speck) + (big - 0.5) * 0.35);
	if (kind == 1) { col = mix(vec3(0.075, 0.07, 0.066), bare, 0.45 + 0.4 * speck); rough = 0.5; metal = 0.35; chip = 0.0; }
	else if (kind == 2) { col = vec3(0.026) * mix(0.7, 1.4, grey); rough = 0.9; chip = 0.0; bump = 0.2; }
	else if (kind == 3) { col = mix(vec3(0.52, 0.50, 0.44), olive, smoothstep(0.44, 0.60, speck * 0.6 + big * 0.55)); rough = 0.7; chip = 0.0; }
	else if (kind == 4) { col = vec3(0.20, 0.165, 0.095) * mix(0.75, 1.25, grey) * (0.92 + 0.08 * sin(UV.x * 1400.0) * sin(UV.y * 1400.0)); rough = 0.95; chip = 0.0; bump = 0.15; }
	else if (kind == 5) { col = vec3(0.17, 0.115, 0.065) * mix(0.7, 1.2, texture(sand_ah, vec2(UV.x * 0.4, UV.y * 5.0)).a); rough = 0.8; chip = 0.0; }
	else if (kind == 6) { col = vec3(0.012); rough = 0.35; chip = 0.0; bump = 0.0; }
	else { col = olive; }
	col = mix(col, bare, chip);
	rough = mix(rough, 0.45, chip);
	metal = mix(metal, 0.3, chip);
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float low = mix(dust_range.x, dust_range.y, smoothstep(dust_range.z, dust_range.w, at.y));
	float hollow = 1.0 - UV2.y;
	float cake = clamp(low * smoothstep(0.30, 0.75, big * 0.7 + hollow * 0.45 + speck * 0.25), 0.0, 1.0) * 0.8;
	cake = max(cake, settles * smoothstep(0.55, 0.98, up.y) * smoothstep(0.30, 0.8, big * 0.65 + hollow * 0.7) * 0.75);
	if (kind == 6) { cake *= 0.25; }
	vec3 sand = texture(sand_ah, UV / 0.9).rgb * sand_tint;
	ALBEDO = mix(col, sand * 0.85, cake);
	NORMAL_MAP = vec3(mix(vec2(0.5), n.xy, 1.0 - cake * 0.6), 1.0);
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = mix(rough, 0.95, cake);
	METALLIC = metal * (1.0 - cake);
	SPECULAR = 0.3;
	AO = mix(0.25, 1.0, UV2.y);
	AO_LIGHT_AFFECT = 0.3;
}
