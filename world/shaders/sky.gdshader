shader_type sky;
// Scanned noon sky, bleached, with a dusty horizon.
uniform sampler2D panorama : filter_linear, repeat_enable, source_color, hint_default_black;
uniform float turn = 0.0;
uniform vec3 haze : source_color = vec3(0.86, 0.80, 0.70);
uniform float haze_energy = 1.0;
uniform float energy = 1.0;
void sky() {
	vec3 d = EYEDIR;
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5 + turn, acos(clamp(max(d.y, 0.004), -1.0, 1.0)) / PI);
	vec3 c = min(textureLod(panorama, uv, 0.0).rgb, vec3(24.0)) * energy;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(l) * vec3(1.02, 1.0, 0.96), 0.30);
	float h = exp(-max(d.y, 0.0) * 9.0);
	COLOR = mix(c, haze * haze_energy, h * 0.92);
}
