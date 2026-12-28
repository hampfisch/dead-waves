shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Sand, gravel and rock scans blended by a baked mask (r gravel, g rock, b road shoulder, a sky occlusion).
uniform sampler2D control : filter_linear, repeat_disable;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D sand_nra : filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_ah : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_nra : filter_linear_mipmap;
uniform sampler2D rock_ah : source_color, filter_linear_mipmap;
uniform sampler2D rock_nra : filter_linear_mipmap;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
uniform vec3 gravel_tint = vec3(1.0, 0.99, 0.93);
uniform vec3 rock_tint = vec3(1.0, 0.93, 0.84);
varying vec3 wpos;
varying vec3 wnormal;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = NORMAL;
}

vec3 unpack(vec2 xy, float strength) {
	vec2 n = (xy * 2.0 - 1.0) * strength;
	return vec3(n, sqrt(max(0.05, 1.0 - dot(n, n))));
}

void fragment() {
	float dist = length(VERTEX);
	vec4 mask = texture(control, (wpos.xz + 512.5) / 1024.0);
	vec2 uv = wpos.xz;
	vec2 dx = dFdx(uv), dy = dFdy(uv);
	float px = max(length(dx), length(dy)); // metres per pixel: fades detail correctly in the scope too

	// broad colour variation so nothing tiles at distance
	float macro = textureLod(sand_ah, uv.yx / 97.0, 1.0).a;

	vec4 sa = texture(sand_ah, uv / 2.6);
	vec4 sn = texture(sand_nra, uv / 2.6);
	vec4 sa2 = texture(sand_ah, uv.yx / 13.7);
	vec3 albedo = mix(sa.rgb, sa2.rgb, 0.45) * sand_tint * mix(0.8, 1.12, macro);
	vec3 n = unpack(sn.xy, 1.3);
	float rough = 0.92;
	float height = sa.a * 0.5;

	// wind ripples in open sand
	float ripple_fade = (1.0 - smoothstep(0.012, 0.045, px)) * (1.0 - mask.r) * (1.0 - mask.b);
	if (ripple_fade > 0.01) {
		float bend = (sa2.a - 0.5) * 2.4 + macro * 5.0;
		float phase = dot(uv, vec2(0.83, 0.55)) * 46.0 + bend * 4.0;
		float w = cos(phase) * 0.5 + cos(phase * 2.0 + 0.8) * 0.16;
		n.xy += vec2(0.83, 0.55) * w * 0.30 * ripple_fade * smoothstep(0.25, 0.6, macro);
		albedo *= 1.0 + sin(phase) * 0.035 * ripple_fade;
	}

	float g_w = max(mask.r, mask.b * 0.8);
	if (g_w > 0.02) {
		vec4 ga = textureGrad(gravel_ah, uv / 2.1, dx / 2.1, dy / 2.1);
		vec4 gn = textureGrad(gravel_nra, uv / 2.1, dx / 2.1, dy / 2.1);
		float k = smoothstep(-0.42, 0.42, g_w * 1.3 - 0.42 + (ga.a - height) * 0.5);
		vec3 gc = mix(ga.rgb, vec3(dot(ga.rgb, vec3(0.33))) * vec3(1.08, 0.99, 0.84), 0.6) * gravel_tint * mix(0.85, 1.15, macro);
		albedo = mix(albedo, gc, k);
		n = mix(n, unpack(gn.xy, 1.5), k);
		rough = mix(rough, gn.z, k);
	}
	if (mask.g > 0.02) {
		vec2 ruv = abs(wnormal.x) > abs(wnormal.z) ? wpos.zy : wpos.xy;
		ruv = mix(uv, ruv, step(wnormal.y, 0.78)) / 5.0;
		vec2 rdx = dx / 5.0, rdy = dy / 5.0;
		vec4 ra = textureGrad(rock_ah, ruv, rdx, rdy);
		vec4 rn = textureGrad(rock_nra, ruv, rdx, rdy);
		vec4 rb = textureGrad(rock_ah, ruv.yx / 5.3 + 0.21, rdx / 5.3, rdy / 5.3);
		ra = vec4(ra.rgb * mix(0.7, 1.3, rb.a), mix(ra.a, rb.a, 0.6));
		float k = smoothstep(-0.12, 0.12, mask.g - 0.5 + (ra.a - 0.5) * 0.7);
		albedo = mix(albedo, ra.rgb * rock_tint, k);
		n = mix(n, unpack(rn.xy, 1.2), k);
		rough = mix(rough, rn.z, k);
	}
	vec3 up = normalize(wnormal);
	vec3 t = normalize(vec3(up.y, -up.x, 0.0));
	vec3 b = cross(t, up);
	vec3 wn = normalize(t * n.x + b * -n.y + up * n.z);
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	ALBEDO = albedo * mix(0.72, 1.0, mask.a);
	ROUGHNESS = clamp(rough, 0.6, 1.0);
	AO = mask.a;
}
