shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Every gun's surface: its own colours, then years of use on top. Bare metal where edges rub, fine scratches,
// oil and dirt in the corners, desert dust on what faces up. How much of each: look/ in data/box_guns.cfg.
// UV2 (only on models from tools/gun_parts.py): x = how much of an edge this is, y = how open to the light.
uniform vec4 tint : source_color = vec4(1.0);
uniform sampler2D colour_map : source_color, hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D bump_map : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float bump_depth = 0.0;
uniform float rough = 0.5;
uniform float metal = 0.8;
uniform bool painted = false;  // colours on the corners count
uniform bool measured = false;  // UV2 is there
uniform int kind = 0;  // 0 metal, 1 wood, 2 plastic, 3 leather, 4 paint over metal, 5 glowing
uniform vec3 glow = vec3(0.0);
uniform float dirt = 0.5;
uniform float wear = 0.5;
uniform float scratches = 0.5;
uniform float dust = 0.3;
uniform float rusting = 1.0;
uniform float zoom = 1.0;  // below 1 for things larger than a gun
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;  // tools/make_gun_grime.py: smudges, scratches, chips, pits
uniform sampler2D rust : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 at;
varying vec3 facing;
void vertex() {
	at = VERTEX * zoom;
	facing = NORMAL;
}
vec4 cover(float scale, vec3 w) {
	return texture(grime, at.zy * scale) * w.x + texture(grime, at.xz * scale + 0.37) * w.y + texture(grime, at.xy * scale + 0.71) * w.z;
}
void fragment() {
	vec3 w = pow(abs(facing), vec3(6.0));
	w /= w.x + w.y + w.z;
	vec4 c = texture(colour_map, UV) * tint;
	if (painted) c.rgb *= COLOR.rgb;
	vec3 orm = texture(orm_map, UV).rgb;
	float r = rough * orm.g;
	float m = metal * orm.b;
	float edge = measured ? UV2.x : 0.0;
	float open = measured ? UV2.y : orm.r;
	vec4 g = cover(2.9, w);  // one picture over 34 cm
	vec4 h = cover(9.7, w);  // and the same again, small
	float smudge = g.r * 0.65 + h.r * 0.35;
	float chip = g.b * 0.55 + h.b * 0.45;
	float line = max(g.g, h.g * 0.8) * scratches;
	vec3 col = c.rgb;
	if (kind == 1) {  // oiled walnut: darker, with a long grain, dents, and black where hands have been
		float grey = dot(col, vec3(0.33));
		col = mix(vec3(grey), col, 0.72) * vec3(0.56, 0.47, 0.40);
		float grain = texture(grime, vec2(at.x * 0.9 + at.z * 0.2, (at.y + at.z * 0.6) * 11.0 + g.r * 0.02)).r;
		col *= mix(0.55, 1.35, grain) * mix(0.85, 1.1, h.a);
		r = mix(0.38, 0.66, smudge);
		col = mix(col, col * 0.30, dirt * smoothstep(0.55, 0.95, g.r) * 0.8);
		col = mix(col, col * 1.7 + vec3(0.020, 0.012, 0.006), clamp(line * 0.5 + wear * smoothstep(0.93, 0.99, chip), 0.0, 0.8));
		m = 0.0;
	} else if (kind == 3) {
		col *= mix(0.30, 0.62, smudge) * vec3(1.0, 0.84, 0.68);
		r = mix(0.55, 0.8, h.r);
		m = 0.0;
	}
	// bare metal: along the edges first, then chips
	float bare = smoothstep(0.93, 1.05, edge * mix(0.55, 0.95, wear) + chip * 0.42 + (h.a - 0.5) * 0.10);
	if (kind == 4) bare = max(bare, smoothstep(0.0, 0.035, chip + (h.a - 0.5) * 0.08 - mix(1.0, 0.70, wear)));
	if (kind == 2) bare *= 0.4;
	if (kind == 0 || kind == 4) {
		float worn = clamp(bare + line * (kind == 4 ? 0.45 : 0.60), 0.0, 1.0);
		vec3 steel = vec3(0.33, 0.32, 0.305) * mix(0.75, 1.1, h.a);
		col *= mix(1.12, 0.78, smudge);
		// a brown bloom creeps out from the chips and the corners
		float near_chip = kind == 4 ? smoothstep(-0.10, 0.02, chip - mix(1.0, 0.70, wear)) : 0.0;
		float bloom = clamp(near_chip * 0.75 + smoothstep(0.62, 1.0, g.b * 0.5 + h.r * 0.5) * 0.45 + smoothstep(0.75, 0.3, open) * 0.4, 0.0, 1.0) * dirt * rusting;
		vec3 brown = texture(rust, at.xy * 5.0 + at.z * 3.0).rgb * vec3(0.50, 0.31, 0.21);
		col = mix(col, brown, bloom * 0.6);
		m = mix(m, 0.15, bloom * 0.6);
		r = mix(r * mix(0.80, 1.35, smudge), 0.85, bloom * 0.7);
		col = mix(col, steel, worn * (kind == 4 ? 0.9 : 0.7));
		r = mix(r, 0.33, worn * 0.8);
		m = mix(m, 0.95, worn);
	} else if (kind == 2) {
		col = mix(col, col * 1.9 + 0.014, clamp(bare * 0.7 + line * 0.35, 0.0, 1.0));  // plastic goes grey and shiny where it rubs
		r = mix(r * mix(0.85, 1.15, smudge), 0.45, bare);
	}
	// oil and dirt: thick in the corners, a thin film elsewhere
	float mud = clamp((smoothstep(0.92, 0.30, open) * 0.95 + smoothstep(0.50, 1.0, smudge) * 0.50) * dirt * mix(0.8, 1.15, h.a), 0.0, 0.92) * (1.0 - bare * 0.6);
	col = mix(col, mix(vec3(0.014, 0.011, 0.008), vec3(0.050, 0.035, 0.022), h.r), mud);
	r = mix(r, mix(0.55, 0.92, h.r), mud * 0.85);
	m = mix(m, 0.0, mud * 0.9);
	// and the desert on top of what faces up
	float up = smoothstep(-0.1, 0.95, facing.y) * 0.8 + 0.2;
	float sand = clamp(dust * up * (smoothstep(0.35, 1.0, g.b * 0.4 + h.r * 0.6) * 0.75 + smoothstep(0.9, 0.4, open) * 0.5) * mix(0.55, 1.1, h.a), 0.0, 0.7) * (1.0 - bare * 0.7);
	col = mix(col, vec3(0.235, 0.175, 0.112), sand);
	r = mix(r, 0.95, sand);
	m = mix(m, 0.0, sand);
	ALBEDO = col;
	ROUGHNESS = clamp(r, 0.10, 1.0);
	METALLIC = m;
	SPECULAR = 0.45;
	AO = mix(1.0, open, 0.8);
	AO_LIGHT_AFFECT = 0.35;
	NORMAL_MAP = texture(bump_map, UV).xyz;
	NORMAL_MAP_DEPTH = bump_depth;
	EMISSION = glow * (1.0 - clamp(mud * 1.2 + sand + smoothstep(0.45, 0.95, smudge) * dirt * 0.85, 0.0, 0.93));
}
