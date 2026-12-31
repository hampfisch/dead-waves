shader_type sky;
// Scanned noon sky, bleached, with a dusty horizon. Away from noon the painted sun is taken out and a real one moves,
// with a red dusk, stars and a moon. These numbers are global on purpose: changing a global does not make Godot
// render the sky's reflections again, which would stutter.
uniform sampler2D panorama : filter_linear, repeat_enable, source_color, hint_default_black;
uniform float turn = 0.0;
uniform vec3 haze : source_color = vec3(0.86, 0.80, 0.70);
uniform float haze_energy = 1.0;
uniform float energy = 1.0;
global uniform vec3 sun_way;
global uniform vec3 moon_way;
global uniform float daylight;
global uniform float dusk;
global uniform float off_noon;
float hash(vec3 p) { p = fract(p * 0.3183099 + vec3(0.1, 0.2, 0.3)); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
vec3 stars(vec3 d) {
	vec3 q = d * 170.0;
	vec3 cell = floor(q);
	float h = hash(cell);
	float near = length(fract(q) - 0.5);
	float point = smoothstep(0.42, 0.0, near) * step(0.982, h);
	return mix(vec3(0.7, 0.8, 1.0), vec3(1.0, 0.85, 0.65), hash(cell + 7.0)) * point * pow(hash(cell + 3.0), 3.0) * 2.2;
}
void sky() {
	vec3 d = EYEDIR;
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5 + turn, acos(clamp(max(d.y, 0.004), -1.0, 1.0)) / PI);
	vec3 scan = textureLod(panorama, uv, 0.0).rgb;
	vec3 c = min(scan, vec3(24.0)) * energy;
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(c, vec3(l) * vec3(1.02, 1.0, 0.96), 0.30);
	float up = max(d.y, 0.0);
	float h = exp(-up * 9.0);
	vec3 noon = mix(c, haze * haze_energy, h * 0.92);
	if (AT_CUBEMAP_PASS) {
		COLOR = noon;
	} else {
		// the same sky without the painted sun
		vec3 plain = mix(vec3(0.62, 0.86, 1.30), vec3(0.22, 0.42, 0.95), smoothstep(0.0, 0.8, up));
		float facing = max(dot(d, sun_way), 0.0);
		float side = clamp(0.5 + 0.5 * dot(normalize(d.xz + 1e-5), normalize(sun_way.xz + 1e-5)), 0.0, 1.0);  // a hair below 0 would draw a white beam
		vec3 far = haze * haze_energy;
		vec3 low = mix(vec3(0.42, 0.20, 0.26), vec3(1.75, 0.62, 0.16), pow(side, 2.5));  // the dusk's band along the horizon
		vec3 day_sky = mix(plain, far, h * 0.92);
		vec3 dusk_sky = mix(vec3(0.10, 0.13, 0.30), low, exp(-up * mix(9.0, 4.2, side)));
		vec3 night = mix(vec3(0.0035, 0.006, 0.016), vec3(0.013, 0.020, 0.040), exp(-up * 5.0));
		vec3 s = mix(night, day_sky, daylight);
		s = mix(s, dusk_sky, dusk * 0.9);
		float shown = smoothstep(-0.02, 0.01, sun_way.y);
		vec3 warm = mix(vec3(1.0, 0.95, 0.85), vec3(1.0, 0.42, 0.12), dusk);
		s += warm * (pow(facing, 900.0) * 2.5 + pow(facing, 40.0) * 0.35 + smoothstep(0.99988, 0.99994, facing) * 24.0) * shown;
		float dark = (1.0 - daylight) * (1.0 - daylight);
		s += stars(d) * dark * smoothstep(0.02, 0.35, d.y);
		float m = dot(d, moon_way);
		vec3 across = normalize(cross(moon_way, vec3(0.0, 1.0, 0.0)));
		vec2 face = vec2(dot(d, across), dot(d, cross(across, moon_way))) / 0.021;
		float disc = smoothstep(1.0, 0.93, length(face));
		float seas = 0.72 + 0.28 * textureLod(panorama, face * 0.03 + 0.2, 0.0).b * 1.0 + 0.16 * sin(face.x * 5.0 + sin(face.y * 4.0) * 1.7);
		float edge = smoothstep(-0.75, 0.35, face.x + 0.55);
		s += (vec3(0.95, 0.97, 1.0) * disc * seas * edge * 1.9 + vec3(0.30, 0.38, 0.55) * pow(max(m, 0.0), 500.0) * 0.35) * dark * step(0.0, m);
		COLOR = mix(noon, s, off_noon);
	}
}
