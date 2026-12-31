shader_type spatial;
// Old brickwork outside, sooty and stained; painted plaster flaking off bricks inside, rusty bars, wood. Sand lies on floors.
// UV2: x = material number / 8 (first line of materials in tools/make_building.py), y = baked light.
render_mode diffuse_burley;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D steel_ah : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;  // alpha: where it falls off first
uniform sampler2D plaster_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_ah : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D brick_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_nra : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float indoor_light = 0.9;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
global uniform float indoor_eyes;  // 1 for somebody standing inside, less for somebody looking in
global uniform float daylight;
varying flat int kind;
varying vec3 at;
void vertex() {
	kind = int(floor(UV2.x * 8.0 + 0.02));
	if (kind == 1 && VERTEX.y > 10.85) kind = 0;  // the deck's low wall is outdoors
	at = VERTEX;
}
void fragment() {
	float big = texture(sand_ah, UV / 6.3).a;
	float mid = texture(rock_ah, UV.yx / 3.1).a;
	vec4 grit = texture(asphalt_ah, UV / 1.4);
	float fine = dot(grit.rgb, vec3(0.33));
	float high = fract((at.y + 0.02) / 3.6) * 3.6;  // height above this storey's floor
	vec3 concrete = mix(vec3(0.19, 0.178, 0.16), vec3(0.34, 0.32, 0.285), clamp(fine * 1.6 + mid * 0.5 - 0.2, 0.0, 1.0));
	vec3 col = concrete;
	float rough = 0.93;
	float bump = 0.5;
	vec3 lumps = vec3(0.5, 0.5, 1.0);  // the surface's own normal map
	bool own = false;
	if (kind == 0) {  // the outer walls: brick, each course a little different, soot and white salt, what is left of an old coat of paint
		vec2 buv = vec2(UV.x / 1.92, UV.y / 1.8);
		vec4 b = texture(brick_ah, buv);
		vec4 p = texture(plaster_ah, UV / 4.0);
		float wide = texture(plaster_ah, UV.yx / 13.7 + 0.31).a;
		vec3 brick = b.rgb * mix(vec3(0.62, 0.55, 0.52), vec3(1.10, 1.0, 0.94), clamp(wide * 0.7 + fine * 0.6, 0.0, 1.0));
		float run = texture(rock_ah, vec2(UV.x / 1.7, floor((at.y + 0.4) / 3.6) * 0.37 + UV.y / 41.0)).a;
		float below = 3.28 - high;
		float stain = smoothstep(0.42, 0.75, run) * smoothstep(-0.05, 0.05, below) * exp(-max(below, 0.0) * mix(3.0, 0.6, run));
		brick *= 1.0 - 0.60 * stain;
		brick *= mix(1.0, 0.42, smoothstep(12.0, 21.0, at.y) * smoothstep(0.15, 0.6, big + 0.2));  // soot up the chimney
		brick = mix(brick, vec3(0.44, 0.41, 0.37), 0.42 * smoothstep(0.62, 0.86, mid * 0.6 + big * 0.5) * smoothstep(2.4, 0.2, high));  // salt
		float old = smoothstep(0.17, 0.12, p.a + (wide - 0.5) * 0.9 + (big - 0.5) * 0.3);
		brick = mix(brick, vec3(0.42, 0.40, 0.35) * (0.6 + 0.5 * b.a), old * 0.6);
		col = mix(brick, brick * vec3(0.62, 0.56, 0.50), smoothstep(0.9, 0.1, UV2.y));
		lumps = texture(brick_nra, buv).xyz;
		rough = 0.92;
		own = true;
		bump = 1.0;
	} else if (kind == 1) {
		vec4 p = texture(plaster_ah, UV / 4.0);
		float wide = texture(plaster_ah, UV.yx / 13.7 + 0.31).a;  // the same picture much larger, so the tiles do not show
		float up_ = texture(plaster_ah, (UV + vec2(0.008, -0.022)) / 4.0).a;
		float weak = 0.16 * (0.5 - UV2.y) + (wide - 0.5) * 0.55 + (big - 0.5) * 0.25;
		float limit = 0.90;
		float gone = smoothstep(limit, limit + 0.018, p.a + weak);
		float gone_up = smoothstep(limit, limit + 0.018, up_ + weak);
		float deep = smoothstep(limit + 0.06, limit + 0.075, p.a + weak);
		vec3 paint;
		{
			float band = smoothstep(1.28, 1.30, high + (mid - 0.5) * 0.015);
			paint = mix(vec3(0.13, 0.215, 0.185), vec3(0.47, 0.455, 0.39), band) * mix(vec3(0.75), vec3(1.12), dot(p.rgb, vec3(0.75)));
			paint = mix(paint, vec3(0.05, 0.05, 0.045), 0.6 * (1.0 - smoothstep(0.02, 0.05, abs(high - 1.29))));
			paint *= mix(0.72, 1.0, smoothstep(0.0, 0.6, wide));
		}
		vec4 b = texture(brick_ah, vec2(UV.x / 1.92, UV.y / 1.8));
		vec3 bn = texture(brick_nra, vec2(UV.x / 1.92, UV.y / 1.8)).xyz;
		vec3 under = mix(concrete * 1.05, b.rgb * mix(0.75, 1.05, fine + 0.3), deep);
		under *= 1.0 - 0.55 * clamp(gone - gone_up, 0.0, 1.0);  // the shadow of the plaster's broken edge
		paint *= 1.0 + 0.16 * clamp(gone_up - gone, 0.0, 1.0);
		col = mix(paint, under, gone);
		vec4 pn = texture(plaster_nra, UV / 4.0);
		lumps = mix(pn.xyz, vec3(mix(vec2(0.5), bn.xy, deep), bn.z), gone);
		rough = lumps.z;
		own = true;
		bump = 0.7;
	} else if (kind == 9) {
		vec4 b = texture(brick_ah, vec2(UV.x / 1.92, UV.y / 1.8));
		lumps = texture(brick_nra, vec2(UV.x / 1.92, UV.y / 1.8)).xyz;
		col = mix(b.rgb * mix(0.7, 1.1, fine + 0.2), concrete, 0.35 * smoothstep(0.4, 0.7, mid));
		own = true;
		bump = 0.9;
	} else if (kind == 7) {  // what is left of the panes, blind with dust
		col = mix(vec3(0.035, 0.045, 0.045), vec3(0.30, 0.26, 0.20), smoothstep(0.35, 0.8, big * 0.6 + fine * 0.6));
		rough = mix(0.08, 0.6, smoothstep(0.4, 0.8, big * 0.6 + fine * 0.6));
		bump = 0.02;
	} else if (kind == 8) {  // painted sheet metal, bleached and rusting
		float rr = smoothstep(0.50, 0.62, mid * 0.6 + fine * 0.55 + 0.2 * (0.6 - UV2.y));
		col = mix(vec3(0.42, 0.41, 0.37) * mix(0.75, 1.05, big), vec3(0.15, 0.07, 0.038), rr);
		rough = mix(0.55, 0.9, rr);
		bump = 0.15;
	} else if (kind == 2) {
		vec4 p = texture(plaster_ah, UV / 5.1);
		col = concrete * mix(0.7, 1.35, dot(p.rgb, vec3(0.8))) * mix(0.85, 1.05, big);
	} else if (kind == 4) {
		float r = dot(texture(steel_ah, UV / 1.1).rgb, vec3(0.33));
		col = mix(vec3(0.07, 0.036, 0.021), vec3(0.17, 0.085, 0.048), r);
		rough = 0.8;
	} else if (kind == 5) {
		float g = texture(sand_ah, vec2(UV.x * 0.5, UV.y * 6.0)).a;
		col = mix(vec3(0.13, 0.085, 0.05), vec3(0.30, 0.21, 0.13), g);
		bump = 0.2;
	} else if (kind == 10) {  // the parking lot: cracked asphalt with worn stripes. Measures as in tools/make_building.py (LOT)
		vec4 a = texture(asphalt_ah, at.xz / 2.2);
		float worn = texture(sand_ah, at.zx / 5.7).a;
		col = mix(vec3(0.062, 0.060, 0.057), vec3(0.20, 0.19, 0.175), clamp(fine * 0.9 + worn * 0.5 - 0.15, 0.0, 1.0));
		float px = fwidth(at.x) + fwidth(at.z);
		float x = (at.x - 33.5) / 2.7;
		float side = abs(fract(x + 0.5) - 0.5) * 2.7;
		float rows_ = step(at.z, 2.0) * step(-2.9, at.z) + step(6.0, at.z) * step(at.z, 10.9);
		float line = smoothstep(0.055 + px * 0.5, 0.055 - px * 0.5, side) * rows_ * step(-0.05, x) * step(x, 7.05);
		col = mix(col, vec3(0.56, 0.54, 0.47), line * smoothstep(0.72, 0.45, a.a * 0.5 + worn * 0.6));
		float crack = smoothstep(0.016, 0.004, abs(texture(sand_ah, at.xz / 7.3 + 0.2).a - 0.5)) + smoothstep(0.014, 0.004, abs(texture(rock_ah, at.zx / 9.1).a - 0.47));
		col *= 1.0 - 0.75 * clamp(crack, 0.0, 1.0);
		rough = 0.9;
	} else if (kind == 11 || kind == 12) {  // the sign
		col = mix(kind == 11 ? vec3(0.025, 0.09, 0.27) : vec3(0.62, 0.60, 0.54), vec3(0.15, 0.07, 0.038), smoothstep(0.58, 0.70, mid * 0.6 + fine * 0.5));
		rough = 0.5;
		bump = 0.05;
	} else if (kind == 6) {
		col = vec3(0.02);
		rough = 0.6;
	}
	vec3 up = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec4 s = texture(sand_ah, at.xz / 2.6);
	float sand = smoothstep(0.7, 0.95, up.y) * smoothstep(0.45, 0.8, big * 0.75 + s.a * 0.35 + UV2.y * 0.25);
	sand = max(sand * (kind == 10 ? 0.45 * smoothstep(0.35, 0.75, mid * 0.6 + big * 0.5) : 0.9), kind == 0 ? 0.55 * smoothstep(1.1, 0.0, at.y + big * 0.8) : 0.0);  // dust blown up the foot of the walls
	ALBEDO = mix(col, s.rgb * sand_tint, sand);
	vec4 n = texture(rock_nra, UV / 1.9);
	NORMAL_MAP = vec3(mix(own ? lumps.xy : n.xy, vec2(0.5), sand * 0.8), 1.0);
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = rough;
	SPECULAR = kind == 7 ? 0.5 : 0.25;
	AO = clamp(0.10 + UV2.y * 1.05, 0.0, 1.0);
	float inner = smoothstep(0.95, 0.5, UV2.y);
	AO *= mix(1.0, mix(0.3, 1.0, indoor_eyes), inner);
	AO_LIGHT_AFFECT = mix(0.25, 0.45, inner * (1.0 - indoor_eyes));
	// sunlit sand outside throws warm light in through the holes; the sky alone would leave the floors blue
	EMISSION = ALBEDO * vec3(0.62, 0.47, 0.32) * indoor_light * indoor_eyes * (0.02 + 0.98 * daylight * daylight) * inner * (0.25 + UV2.y);
}
