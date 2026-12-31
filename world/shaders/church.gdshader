shader_type spatial;
// White clapboard peeling off grey wood, trim, plaster, planks, slates, glass, rust. Shot full of small holes.
// UV2: x = material number / 8 (first line of materials in tools/make_church.py), y = baked light.
render_mode diffuse_burley;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_ah : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D plaster_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float indoor_light = 0.9;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
uniform vec3 white = vec3(0.69, 0.67, 0.62);
uniform float holes = 1.0;  // how shot up it is
global uniform float indoor_eyes;
global uniform float daylight;
varying flat int kind;
varying vec3 at;
const float BOARD = 0.16;
void vertex() {
	kind = int(floor(UV2.x * 8.0 + 0.02));
	at = VERTEX;
}
vec3 dice(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xxy + q.yzz) * q.zyx);
}
// x: the dark hole, y: bare splintered wood round it
vec2 shots(vec2 p, float cell, float small, float big, float share, float px) {
	if (px > big * 3.0 || share <= 0.0) return vec2(0.0);  // too far off to see
	vec3 d = dice(floor(p / cell));
	vec3 e = dice(floor(p / cell) + 71.3);
	float r = mix(small, big, e.x * e.x);
	vec2 o = (fract(p / cell) - 0.5) * cell - (d.xy - 0.5) * (cell - big * 5.0);
	float turn = atan(o.y, o.x);
	float ragged = 1.0 + 0.16 * sin(turn * 7.0 + e.y * 40.0) + 0.14 * sin(turn * 12.0 + e.z * 40.0);
	float l = length(o);
	float on = step(d.z, share) * smoothstep(big * 3.0, big, px);
	return on * vec2(smoothstep(r + px * 0.5, r - px * 0.5, l), smoothstep(r * 1.6 * ragged + px, r * 1.15 * ragged - px, length(o * vec2(0.55, 1.0))));
}
void fragment() {
	float big = texture(sand_ah, UV / 6.3).a;
	float mid = texture(rock_ah, UV.yx / 3.1).a;
	float fine = dot(texture(asphalt_ah, UV / 1.4).rgb, vec3(0.33));
	float high = fract((at.y + 0.02) / 4.8) * 4.8;
	float px = length(fwidth(UV)) * 0.7;
	float grain = texture(sand_ah, vec2(UV.x * 0.35, UV.y * 7.0)).a;
	vec3 grey_wood = mix(vec3(0.17, 0.155, 0.135), vec3(0.36, 0.33, 0.29), grain);
	vec3 fresh = mix(vec3(0.24, 0.185, 0.125), vec3(0.42, 0.335, 0.235), grain);
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float upright = smoothstep(0.7, 0.3, abs(up.y));
	vec3 col = grey_wood;
	vec2 lumps = vec2(0.5);
	float rough = 0.85;
	float bump = 0.4;
	bool own = false;
	vec3 glow = vec3(0.0);
	if (kind == 0 || kind == 1) {
		vec4 p = texture(plaster_ah, UV / 3.3);
		float wide = texture(plaster_ah, UV.yx / 11.7 + 0.31).a;
		float row = floor(at.y / BOARD);
		float f = fract(at.y / BOARD);
		float seen = kind == 0 ? smoothstep(BOARD * 0.55, BOARD * 0.12, fwidth(at.y)) : 0.0;
		float board = dice(vec2(row, floor(UV.x / 3.7 + dice(vec2(row, 3.0)).x))).x;
		vec3 paint = white * mix(0.90, 1.05, wide) * mix(1.0, mix(0.93, 1.04, board), seen);
		// rain has run down and left dirt; more of it low down and under the eaves
		float run = texture(rock_ah, vec2(UV.x / 1.3, UV.y / 23.0)).a;
		paint *= mix(vec3(1.0), vec3(0.70, 0.62, 0.52), 0.55 * upright * smoothstep(0.45, 0.80, run) + 0.35 * smoothstep(2.0, 0.0, at.y + big));
		float limit = kind == 0 ? 0.915 : 0.935;
		float peel = smoothstep(limit, limit + 0.03, p.a + (wide - 0.5) * 0.55 + (board - 0.5) * 0.10 * seen + 0.10 * (f < 0.3 ? seen : 0.0) + 0.10 * smoothstep(1.4, 0.0, at.y));
		col = mix(paint, grey_wood * 1.1, peel);
		// each board overlaps the next: a thin shadow below its edge, light on the edge itself
		col *= mix(1.0 - 0.055 * (kind == 0 ? 1.0 : 0.0), mix(0.45, 1.0, smoothstep(1.0, 0.86, f)) * mix(1.05, 1.0, smoothstep(0.0, 0.12, f)), seen);
		vec2 s = vec2(0.0);
		if (kind == 0) {
		s = max(shots(UV + vec2(0.0, 3.0), 0.37, 0.010, 0.022, holes * smoothstep(0.38, 0.75, big) * 0.55, px),
				shots(UV + vec2(5.3, 1.7), 1.45, 0.030, 0.075, holes * 0.30, px));
		s = max(s, shots(UV + vec2(1.1, 7.0), 0.21, 0.008, 0.015, holes * smoothstep(0.60, 0.80, mid) * 0.5, px));
		col = mix(mix(col, fresh, s.y), vec3(0.012), s.x);
		}
		lumps = mix(texture(plaster_nra, UV / 3.3).xy, vec2(0.5), 0.4);
		own = true;
		bump = 0.5;
		rough = mix(0.62, 0.9, max(peel, s.y));
	} else if (kind == 2) {  // plaster on laths
		vec4 p = texture(plaster_ah, UV / 4.0);
		float wide = texture(plaster_ah, UV.yx / 13.7 + 0.31).a;
		float gone = smoothstep(0.90, 0.915, p.a + (wide - 0.5) * 0.55 + (big - 0.5) * 0.2);
		vec3 paint = vec3(0.60, 0.57, 0.49) * mix(0.72, 1.05, wide) * mix(vec3(0.80), vec3(1.08), dot(p.rgb, vec3(0.75)));
		paint *= mix(vec3(1.0), vec3(0.62, 0.52, 0.40), smoothstep(0.55, 0.85, texture(rock_ah, vec2(UV.x / 1.9, UV.y / 17.0)).a) * 0.7 * upright);
		float lath = smoothstep(0.0, 0.12, abs(fract(UV.y / 0.055) - 0.5) - 0.02);
		float near = smoothstep(0.03, 0.01, px);
		col = mix(paint, grey_wood * mix(0.75, mix(0.25, 1.1, lath), near), gone);
		vec2 s = max(shots(UV, 0.43, 0.012, 0.026, holes * smoothstep(0.40, 0.75, big) * 0.6, px), shots(UV + 4.4, 1.7, 0.035, 0.085, holes * 0.25, px));
		col = mix(mix(col, vec3(0.62, 0.60, 0.55), s.y), vec3(0.015), s.x);
		lumps = texture(plaster_nra, UV / 4.0).xy;
		own = true;
		bump = 0.7;
		rough = 0.92;
	} else if (kind == 3) {  // floor boards
		float w = 0.14;
		float n = floor(UV.x / w);
		float g = texture(sand_ah, vec2(UV.x * 7.0 + n * 0.37, UV.y * 0.4 + n * 0.21)).a;
		float gap = smoothstep(0.5, 0.46, abs(fract(UV.x / w) - 0.5));
		col = mix(vec3(0.17, 0.135, 0.10), vec3(0.29, 0.235, 0.175), g) * mix(0.75, 1.15, dice(vec2(n, floor(UV.y / 2.6 + dice(vec2(n, 1.0)).x))).x);
		col *= mix(1.0, mix(0.3, 1.0, gap), smoothstep(0.06, 0.02, px));
		rough = 0.75;
		bump = 0.15;
	} else if (kind == 4) {  // slates
		vec2 q = vec2(at.z / 0.30, length(vec2(at.x, at.y)) / 0.22);
		q = vec2(at.z / 0.30, (abs(at.x) * 1.077) / 0.22);
		float row = floor(q.y);
		q.x += 0.5 * mod(row, 2.0);
		vec3 d = dice(vec2(floor(q.x), row));
		vec2 f = fract(q);
		float edge = min(smoothstep(0.0, 0.05, f.x) * smoothstep(1.0, 0.95, f.x), smoothstep(1.0, 0.86, f.y));
		col = mix(vec3(0.075, 0.075, 0.078), vec3(0.165, 0.155, 0.145), d.x * 0.7 + fine * 0.4);
		col = mix(col, grey_wood * 0.6, step(0.955, d.y));  // slates that slid off
		col *= mix(1.0, mix(0.35, 1.0, edge), smoothstep(0.12, 0.03, px));
		rough = 0.7;
	} else if (kind == 5) {
		col = mix(vec3(0.030, 0.040, 0.042), vec3(0.24, 0.21, 0.165), smoothstep(0.35, 0.8, big * 0.6 + fine * 0.6));
		rough = mix(0.06, 0.6, smoothstep(0.4, 0.8, big * 0.6 + fine * 0.6));
		bump = 0.02;
	} else if (kind == 6) {
		col = mix(grey_wood, fresh, 0.55);
		bump = 0.2;
	} else if (kind == 7) {
		col = mix(vec3(0.17, 0.155, 0.135), vec3(0.34, 0.31, 0.27), clamp(fine + mid * 0.5 - 0.2, 0.0, 1.0));
	} else if (kind == 8) {
		col = texture(brick_ah, UV / vec2(1.92, 1.8)).rgb * mix(0.7, 1.1, fine + 0.2);
		lumps = texture(brick_nra, UV / vec2(1.92, 1.8)).xy;
		own = true;
		bump = 0.9;
	} else if (kind == 9) {
		float r = dot(texture(steel_ah, UV / 1.1).rgb, vec3(0.33));
		col = mix(vec3(0.022, 0.022, 0.021), vec3(0.10, 0.052, 0.028), smoothstep(0.35, 0.7, r + mid * 0.3));
		rough = 0.6;
	} else if (kind == 11) {  // marble laid in diamonds, as in the photo; the border and the middle aisle darker and lighter in turn
		vec2 q = at.xz;
		float vein = texture(plaster_ah, q / 2.7).a * 0.6 + texture(rock_ah, q.yx / 1.9).a * 0.4;
		vec3 pale = mix(vec3(0.36, 0.345, 0.315), vec3(0.62, 0.60, 0.56), smoothstep(0.25, 0.75, vein));
		vec3 grey = mix(vec3(0.13, 0.13, 0.13), vec3(0.27, 0.265, 0.26), smoothstep(0.2, 0.8, vein));
		float x = abs(q.x);
		bool aisle = x < 0.78;
		bool sides = x > 7.0 && q.y > -9.6;
		bool altar = q.y < -7.75;
		float size = aisle ? 0.78 : 0.62;
		vec2 d = vec2(aisle ? q.x : q.x - 7.0, q.y) / size;
		vec2 w = vec2(d.x + d.y, d.x - d.y);  // turned by 45 degrees
		float dark = mod(floor(w.x) + floor(w.y), 2.0);
		vec2 g = abs(fract(w) - 0.5);
		float seam = smoothstep(0.5, 0.485, max(g.x, g.y));
		vec2 t = fract(q / 0.9);
		if (aisle || sides || altar) {
			col = mix(pale, grey, dark);
		} else {
			col = pale * mix(0.88, 1.0, dice(floor(q / 0.9)).x);
			seam = smoothstep(0.0, 0.012, min(t.x, t.y));
		}
		if (x > 0.78 && x < 1.0 && !altar) col = grey * 0.8;
		vec2 m = vec2(q.x / 0.95, (q.y + 8.75) / 0.62);  // the gold oval before the altar
		if (max(abs(m.x), abs(m.y)) < 1.0) {
			float o = length(m);
			col = mix(vec3(0.045, 0.042, 0.040), vec3(0.36, 0.25, 0.08), smoothstep(0.86, 0.84, o) * step(0.18, fract(o * 5.0 + 0.12 * sin(atan(m.y, m.x) * 12.0))));
		}
		col *= mix(1.0, mix(0.45, 1.0, seam), smoothstep(0.03, 0.006, px));
		float crack = smoothstep(0.018, 0.0, abs(texture(sand_ah, q / 5.3).a - 0.52)) * smoothstep(0.45, 0.7, mid);
		col *= 1.0 - 0.6 * crack;
		col = mix(col, vec3(0.20, 0.165, 0.12), 0.55 * smoothstep(0.35, 0.8, big * 0.6 + fine * 0.5));  // years of dust
		rough = mix(0.32, 0.85, smoothstep(0.35, 0.7, big * 0.6 + fine * 0.5));
		bump = 0.05;
	} else if (kind == 12) {  // dark pews: long grain, worn edges
		float g = texture(sand_ah, vec2(UV.x * 0.22, UV.y * 4.5)).a * 0.7 + texture(sand_ah, vec2(UV.x * 1.3, UV.y * 13.0)).a * 0.3;
		col = mix(vec3(0.045, 0.021, 0.011), vec3(0.155, 0.075, 0.036), g);
		col = mix(col, vec3(0.19, 0.155, 0.115), 0.5 * smoothstep(0.55, 0.85, mid * 0.5 + big * 0.5));
		rough = mix(0.42, 0.8, smoothstep(0.4, 0.8, mid));
		bump = 0.12;
	} else if (kind == 13 || kind == 14) {  // the painted vault, and the night sky behind the altar
		vec4 p = texture(plaster_ah, UV / 4.0);
		float wide = texture(plaster_ah, UV.yx / 13.7 + 0.31).a;
		float gone = smoothstep(0.88, 0.90, p.a + (wide - 0.5) * 0.6 + (big - 0.5) * 0.2);
		vec3 paint = vec3(0.30, 0.43, 0.50) * mix(0.75, 1.08, wide);
		if (kind == 14) {
			paint = mix(vec3(0.012, 0.035, 0.16), vec3(0.028, 0.075, 0.27), wide);
			vec2 c = floor(UV / 0.36);
			vec3 d = dice(c);
			vec2 o = (fract(UV / 0.36) - 0.5) - (d.xy - 0.5) * 0.45;
			float a = atan(o.y, o.x);
			float star = length(o) * (1.0 + 0.55 * cos(a * 8.0)) ;
			paint = mix(paint, vec3(0.75, 0.55, 0.17), smoothstep(0.13, 0.10, star) * step(0.25, d.z));
		}
		paint = mix(paint, vec3(0.34, 0.27, 0.19), 0.45 * smoothstep(0.5, 0.85, mid * 0.5 + p.a * 0.5));  // water stains
		float lath = smoothstep(0.0, 0.12, abs(fract((UV.x + UV.y * 0.02) / 0.055) - 0.5) - 0.02);
		col = mix(paint, mix(vec3(0.42, 0.39, 0.33), grey_wood * mix(0.3, 1.0, lath), smoothstep(0.93, 0.95, p.a + (wide - 0.5) * 0.6)), gone);
		lumps = texture(plaster_nra, UV / 4.0).xy;
		own = true;
		bump = 0.5;
	} else if (kind == 15) {  // the gold wall: small tiles, a cross in every fourth
		vec2 q = UV / 0.155;
		vec3 d = dice(floor(q));
		vec2 f = abs(fract(q) - 0.5);
		float seam = smoothstep(0.5, 0.45, max(f.x, f.y));
		float cross_ = step(min(f.x, f.y), 0.09) * step(max(f.x, f.y), 0.33) * step(0.5, mod(floor(q.x) + floor(q.y), 2.0));
		col = mix(vec3(0.42, 0.29, 0.075), vec3(0.62, 0.44, 0.13), d.x);
		col = mix(col, vec3(0.16, 0.085, 0.03), cross_ * 0.8);
		col *= mix(0.45, 1.0, seam);
		col = mix(col, vec3(0.34, 0.31, 0.26), step(0.90, d.y * 0.6 + big * 0.55));  // tiles that fell off
		rough = 0.42;
		bump = 0.1;
	} else if (kind == 16) {  // stained glass, bright from inside
		vec2 q = UV / vec2(0.115, 0.15);
		vec2 c = floor(q);
		vec2 f = fract(q);
		float near = 9.0;
		float second = 9.0;
		vec3 id = vec3(0.0);
		for (int y = -1; y <= 1; y++) {
			for (int x = -1; x <= 1; x++) {
				vec3 d = dice(c + vec2(float(x), float(y)));
				float l = length(vec2(float(x), float(y)) + d.xy - f);
				if (l < near) { second = near; near = l; id = d; } else if (l < second) { second = l; }
			}
		}
		float lead = smoothstep(0.03, 0.09, second - near);
		float h = id.z * 5.0;
		vec3 hue = h < 1.3 ? vec3(0.05, 0.13, 0.62) : h < 2.2 ? vec3(0.62, 0.05, 0.035) : h < 3.1 ? vec3(0.78, 0.50, 0.07) : h < 3.8 ? vec3(0.06, 0.36, 0.14) : vec3(0.72, 0.68, 0.55);
		hue *= mix(0.55, 1.15, id.x);
		col = mix(vec3(0.010), hue * 0.35, lead);
		glow = hue * lead * mix(0.45, 1.0, smoothstep(0.8, 0.3, big)) * daylight * smoothstep(0.35, 0.9, indoor_eyes) * 1.3;
		rough = 0.15;
		bump = 0.05;
	} else if (kind == 17) {  // gilded metal
		col = mix(vec3(0.60, 0.40, 0.10), vec3(0.15, 0.09, 0.035), smoothstep(0.42, 0.75, mid * 0.6 + fine * 0.5));
		rough = 0.36;
	} else if (kind == 18) {  // frosted panes and candle wax
		col = vec3(0.62, 0.52, 0.36) * mix(0.55, 1.0, big);
		rough = 0.5;
	} else {
		col = vec3(0.02) + 0.03 * fine;
	}
	vec4 s = texture(sand_ah, at.xz / 2.6);
	float sand = smoothstep(0.7, 0.97, up.y) * smoothstep(0.50, 0.85, big * 0.75 + s.a * 0.35 + UV2.y * 0.2);
	sand = max(sand * (kind == 4 ? 0.35 : kind == 11 ? 0.45 : kind == 12 || kind == 1 ? 0.5 : 0.85), kind == 0 || kind == 1 || kind == 7 ? 0.5 * smoothstep(0.9, 0.0, at.y + big * 0.7) : 0.0);
	ALBEDO = mix(col, s.rgb * sand_tint, sand);
	NORMAL_MAP = vec3(mix(own ? lumps : texture(rock_nra, UV / 1.9).xy, vec2(0.5), sand * 0.8), 1.0);
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = rough;
	SPECULAR = kind == 5 ? 0.5 : 0.25;
	AO = clamp(0.10 + UV2.y * 1.05, 0.0, 1.0);
	float inner = kind == 0 ? 0.0 : smoothstep(0.95, 0.5, UV2.y);
	AO *= mix(1.0, mix(0.3, 1.0, indoor_eyes), inner);
	AO_LIGHT_AFFECT = mix(0.25, 0.45, inner * (1.0 - indoor_eyes));
	EMISSION = ALBEDO * vec3(0.62, 0.47, 0.32) * indoor_light * indoor_eyes * (0.02 + 0.98 * daylight * daylight) * inner * (0.25 + UV2.y) + glow;
}
