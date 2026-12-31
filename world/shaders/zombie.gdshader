shader_type spatial;
render_mode cull_back;
// Missing parts are folded away in the vertex stage, so a zombie stays one draw call however hurt it is.
// UV2.x holds the part number, UV2.y marks torn flesh. Both are written by tools/cut_zombie.py.
// `paint` is one sheet per person (tools/make_people.py): body left, head top right, hair and gear bottom right.
// Its alpha is a cut-out for hair and gloss everywhere else.
// Wounds are given in the place where the body was modelled (CUSTOM0, added by ZombieRig): middle and radius. Negative radius = torn wide open.
instance uniform int gone = 0;
instance uniform vec3 tint = vec3(1.0);
instance uniform vec4 wound_a = vec4(0.0);
instance uniform vec4 wound_b = vec4(0.0);
instance uniform vec4 wound_c = vec4(0.0);
instance uniform vec4 wound_d = vec4(0.0);
instance uniform float soaked = 0.0;  // metres the blood has run down so far
uniform sampler2D paint : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying float flesh;
varying vec3 meat;
varying vec3 place;
varying vec3 home;
float bowl(vec3 p, vec4 w) {
	float r = abs(w.w);
	return r > 0.0 ? smoothstep(1.0, 0.25, distance(p, w.xyz) / r) * r * (w.w < 0.0 ? 0.75 : 0.45) : 0.0;
}
void vertex() {
	int part = int(UV2.x * 16.0);
	if (((gone >> part) & 1) == 1) VERTEX = vec3(0.0) / 0.0;
	flesh = step(0.5, UV2.y);
	meat = pow(COLOR.rgb, vec3(2.2));  // the importer hands these over display-encoded
	place = VERTEX;
	home = CUSTOM0.xyz;
	if (wound_a.w != 0.0 && !IN_SHADOW_PASS) VERTEX -= NORMAL * min(0.09, bowl(home, wound_a) + bowl(home, wound_b) + bowl(home, wound_c) + bowl(home, wound_d));
}
// x: raw flesh, y: torn rim, z: blood in the cloth
void look(vec4 w, float rough, float fine, inout vec3 seen) {
	float r = abs(w.w);
	if (r == 0.0) return;
	vec3 d = home - w.xyz;
	if (dot(d.xz, d.xz) > r * r * 9.0) return;
	float q = length(d) / r + (rough - 0.5) * 0.75 + (fine - 0.5) * 0.3;
	seen.x = max(seen.x, 1.0 - smoothstep(0.62, 0.72, q));
	seen.y = max(seen.y, 1.0 - smoothstep(0.80, 0.98, q));
	float wide = length(d.xz) / r + (rough - 0.5) * 0.9, down = -d.y;
	float run = (1.0 - smoothstep(0.55, 1.15, wide)) * step(0.0, down) * (1.0 - smoothstep(0.75, 1.0, (down - 0.10 * fine) / max(soaked * (0.45 + 1.1 * rough), 0.001)));
	seen.z = max(seen.z, max(1.0 - smoothstep(1.1, 2.1, q), run));
}
void fragment() {
	if (flesh > 0.5) {
		float g = texture(grain, place.xy * 9.0 + place.zz * 5.0).r;
		ALBEDO = meat * mix(0.45, 1.5, g);
		ROUGHNESS = 0.2;
		SPECULAR = 0.6;
	} else {
		vec4 c = texture(paint, UV);
		float loose = step(0.6667, UV.x) * step(0.5, UV.y);
		if (loose > 0.5 && c.a < 0.42) discard;
		float gloss = mix(c.a, 0.12, loose);
		ALBEDO = c.rgb * tint;
		NORMAL_MAP = texture(relief, UV).rgb;
		ROUGHNESS = 1.0 - gloss * 0.85;
		SPECULAR = 0.25 + gloss * 0.35;
		if (wound_a.w != 0.0) {
			float rough = texture(grain, home.xy * 2.6 + home.zz * 1.9).r, fine = texture(grain, home.zy * 11.0 + home.xx * 7.0).r;
			vec3 seen = vec3(0.0);
			look(wound_a, rough, fine, seen);
			look(wound_b, rough, fine, seen);
			look(wound_c, rough, fine, seen);
			look(wound_d, rough, fine, seen);
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.30, 0.045, 0.04) + vec3(0.045, 0.001, 0.001), seen.z * 0.95);
			ROUGHNESS = mix(ROUGHNESS, 0.22, seen.z * 0.85);
			ALBEDO = mix(ALBEDO, vec3(0.20, 0.02, 0.015) * mix(0.5, 1.5, fine), seen.y);
			vec3 inside = mix(vec3(0.030, 0.002, 0.002), vec3(0.15, 0.012, 0.009), smoothstep(0.3, 0.75, fine));
			inside = mix(inside, vec3(0.52, 0.42, 0.29), smoothstep(0.66, 0.74, rough) * step(0.5, fine) * 0.85);  // splinters of bone
			ALBEDO = mix(ALBEDO, inside, seen.x);
			ROUGHNESS = mix(ROUGHNESS, 0.14, seen.y);
			SPECULAR = mix(SPECULAR, 0.6, seen.z);
		}
	}
}
