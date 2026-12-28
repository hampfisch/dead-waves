shader_type spatial;
// Old highway: faded paint, sand drifting in from the edges. UV.x across in metres, UV.y along in metres.
uniform sampler2D asphalt_ah : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D asphalt_nra : filter_linear_mipmap_anisotropic;
uniform sampler2D sand_ah : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 sand_tint = vec3(0.86, 0.72, 0.53);
varying vec3 wpos;
void vertex() { wpos = VERTEX; }
void fragment() {
	vec4 a = texture(asphalt_ah, UV / 3.0);
	vec4 n = texture(asphalt_nra, UV / 3.0);
	vec4 s = texture(sand_ah, wpos.xz / 2.6);
	float broad = texture(sand_ah, wpos.xz / 31.0).a;
	float fine = texture(sand_ah, wpos.zx / 6.1).a;
	vec3 col = mix(vec3(dot(a.rgb, vec3(0.33))), a.rgb, 0.4) * mix(0.42, 0.66, broad);
	float aa = fwidth(UV.x) + 0.004;
	float dash = step(fract(UV.y / 12.0), 0.33);
	float centre = (1.0 - smoothstep(0.06, 0.06 + aa, abs(UV.x))) * dash;
	float edge = 1.0 - smoothstep(0.06, 0.06 + aa, abs(abs(UV.x) - 3.25));
	float worn = smoothstep(0.35, 0.7, a.a * 0.6 + fine * 0.6);
	col = mix(col, vec3(0.62, 0.52, 0.24), centre * worn * 0.75);
	col = mix(col, vec3(0.62, 0.6, 0.55), edge * worn * 0.7);
	float drift = smoothstep(2.5, 4.0, abs(UV.x) + (broad - 0.5) * 3.4 + (fine - 0.5) * 1.2);
	drift = max(drift, smoothstep(0.72, 0.9, broad * 0.75 + fine * 0.35) * 0.8);
	drift = smoothstep(0.2, 0.6, drift + (0.5 - a.a) * 0.35);
	// drifted sand is a hole in the asphalt that shows the real ground, so the edge matches it exactly
	if (drift > 0.55 + (fine - 0.5) * 0.3) discard;
	ALBEDO = mix(col, s.rgb * sand_tint, drift * 0.8);
	NORMAL_MAP = vec3(mix(n.xy, vec2(0.5), drift), 1.0);
	ROUGHNESS = mix(clamp(n.z, 0.55, 1.0), 0.95, drift);
	SPECULAR = 0.35;
}
