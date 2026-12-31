shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// The desert beyond the edge, bare foothills and the mountains round it. Nobody can get there.
uniform sampler2D rock_ah : source_color, filter_linear_mipmap;
uniform sampler2D rock_nra : filter_linear_mipmap;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
global uniform float daylight;
global uniform float dusk;
varying vec3 wpos;
varying vec3 wn;
void vertex() { wpos = VERTEX; wn = NORMAL; }
void fragment() {
	vec3 up = normalize(wn);
	// gullies and ledges finer than the mesh. Every layer is turned another way, so no two repeats line up into stripes
	vec2 p = wpos.xz + vec2(wpos.y * 0.55, wpos.y * -0.7);
	vec2 p1 = mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * p;
	vec2 p2 = mat2(vec2(0.33, 0.94), vec2(-0.94, 0.33)) * p;
	float wobble = texture(rock_ah, p2 / 2900.0).a;
	vec3 a = texture(rock_nra, p1 / 830.0 + wobble * 0.35).xyz;
	vec3 b = texture(rock_nra, p2 / 1710.0).xyz;
	vec3 c = texture(rock_nra, p2 / 290.0 + wobble).xyz;
	vec2 d = (a.xy - 0.5) * 1.5 + (b.xy - 0.5) * 1.5 + (c.xy - 0.5) * 0.7;
	float coarse = texture(rock_ah, p1 / 1370.0).a;
	float layer = texture(rock_ah, vec2(wobble * 0.7, (wpos.y + wobble * 130.0) / 430.0)).a;  // beds of darker and paler stone
	vec3 stone = mix(vec3(0.20, 0.145, 0.11), vec3(0.43, 0.325, 0.235), layer) * mix(0.68, 1.2, coarse) * mix(0.8, 1.15, texture(rock_ah, p1 / 370.0 + wobble).a);
	float broad = textureLod(sand_ah, wpos.zx / 97.0, 1.0).a;
	vec3 sand = texture(sand_ah, wpos.zx / 13.7).rgb * sand_tint * mix(0.8, 1.12, broad);
	float steep = smoothstep(0.95, 0.80, up.y + (coarse - 0.5) * 0.12 - (layer - 0.5) * 0.05);
	float far = smoothstep(560.0, 1500.0, length(wpos.xz));
	float rock = steep * far;
	ALBEDO = mix(sand, stone, rock);
	vec3 n = normalize(up + vec3(d.x, 0.0, d.y) * 0.75 * rock);
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ROUGHNESS = 1.0;
	// the level's own haze up close, so the join with the desert cannot be seen; clearer and bluer towards the mountains
	float d_ = length(VERTEX);
	float thick = 0.00045 * min(d_, 900.0) + 0.000115 * max(d_ - 900.0, 0.0);
	float away = smoothstep(700.0, 3500.0, d_);
	vec3 dust = mix(vec3(0.0009, 0.0014, 0.0027) * 0.9, vec3(0.92, 0.785, 0.58), daylight);
	vec3 blue = mix(vec3(0.0012, 0.0022, 0.0048), vec3(0.40, 0.47, 0.60), daylight);
	vec3 red = mix(vec3(0.60, 0.13, 0.045), vec3(0.42, 0.12, 0.10), away) * (0.35 + 0.65 * daylight);
	FOG = vec4(mix(mix(dust, blue, away), red, dusk * 0.62), 1.0 - exp(-thick));
}
