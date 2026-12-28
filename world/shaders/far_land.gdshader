shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
// Unreachable dunes and mesas beyond the map edge.
uniform sampler2D rock_ah : source_color, filter_linear_mipmap;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
varying vec3 wpos;
varying vec3 wn;
void vertex() { wpos = VERTEX; wn = NORMAL; }
void fragment() {
	float strata = texture(rock_ah, vec2((wpos.x + wpos.z) / 900.0, wpos.y / 130.0)).a;
	vec3 rock = texture(rock_ah, wpos.xz / 210.0).rgb * mix(0.65, 1.1, strata);
	vec3 sand = texture(sand_ah, wpos.xz / 190.0).rgb * sand_tint;
	ALBEDO = mix(sand, rock, smoothstep(0.93, 0.8, normalize(wn).y));
	ROUGHNESS = 1.0;
}
