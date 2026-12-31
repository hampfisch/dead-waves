shader_type canvas_item;
// Looking through a scope: the round picture in the middle stays sharp, the tube is a thin metal ring round it, and
// everything outside is only out of focus, the way it is for a real eye close to the glass. The lens catches the light.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float aspect = 1.6;
uniform vec2 shift = vec2(0.0);
uniform vec2 sun = vec2(0.3, -0.5);  // where the light comes from in the picture, y down
uniform float glare = 0.0;           // 1 = looking straight towards it
uniform float light = 1.0;           // 1 day, 0 night
uniform vec3 light_colour = vec3(1.0, 0.93, 0.82);
const float INNER = 0.4655;
const float OUTER = 0.4920;
vec3 soft(vec2 uv) {
	vec3 c = textureLod(screen, uv, 5.0).rgb * 2.0;
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854 + 0.3;
		c += textureLod(screen, uv + vec2(cos(a) / aspect, sin(a)) * (i % 2 == 0 ? 0.030 : 0.058), 5.0).rgb;
	}
	return c * 0.1;
}
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float d = length(p);
	vec2 n = p / max(d, 0.001);
	vec2 s = normalize(sun + 1e-4);
	float side = dot(n, s);
	if (d > INNER) {
		// the 3D picture ends at the ring (ui/scope.gd masks the rest to save time), so the blur is folded back from inside it
		float back = 0.375 - (d - OUTER) * 0.42;
		vec3 far = soft(0.5 + n * back / vec2(aspect, 1.0)) * 0.94;
		far *= 1.0 - 0.45 * smoothstep(0.545, OUTER, d);  // the tube's own soft shadow
		// the ring: turned metal, bright towards the light, with a dark inner lip
		float across = (d - INNER) / (OUTER - INNER);
		float bevel = mix(-0.7, 1.0, smoothstep(0.15, 0.85, across));
		float shine = pow(max(side * bevel, 0.0), 5.0) + 0.45 * pow(max(-side * bevel, 0.0), 9.0);
		float grain = 1.0 + 0.08 * sin(d * 5200.0);
		vec3 metal = vec3(0.020, 0.021, 0.024) + (far * 0.18 + light_colour * shine * 0.42 * (0.2 + 0.8 * light)) * grain;
		metal *= smoothstep(0.0, 0.10, across);
		COLOR = vec4(mix(metal, far, smoothstep(OUTER - 0.0015, OUTER + 0.0015, d)), 1.0);
	} else {
		// inside: a dark rim that slides as the eye moves, and coated glass
		float shade = smoothstep(0.385, 0.468, length(p + clamp(shift, vec2(-0.06), vec2(0.06)))) * 0.9;
		shade *= shade;
		vec2 q = p + shift * 1.4;
		// two thin crescents, one blue-violet, one green, as lens coatings show
		float a = smoothstep(0.036, 0.0, abs(length(q + s * 0.055) - 0.462)) * smoothstep(0.25, 0.95, side);
		float b = smoothstep(0.022, 0.0, abs(length(q - s * 0.050) - 0.455)) * smoothstep(0.45, 1.0, -side);
		vec3 glass = vec3(0.34, 0.42, 0.95) * a * 0.42 + vec3(0.25, 0.85, 0.52) * b * 0.30;
		// ghosts of the sun strung across the glass when looking its way
		for (int i = 0; i < 4; i++) {
			float k = float(i);
			vec2 g = s * (0.31 - k * 0.19) - shift * (1.0 + k);
			float r = 0.018 + 0.017 * k;
			float disc = smoothstep(r, r * 0.80, length(q - g)) * (0.35 + 0.65 * smoothstep(r * 0.55, r, length(q - g)));
			glass += mix(vec3(0.95, 0.55, 0.25), vec3(0.30, 0.75, 0.95), k / 3.0) * disc * 0.16 * glare;
		}
		glass += light_colour * 0.16 * glare * smoothstep(0.62, 0.0, length(p - s * 0.42));
		glass *= 0.22 + 0.78 * light;
		COLOR = vec4(textureLod(screen, SCREEN_UV, 0.0).rgb * (1.0 - shade) + glass * (1.0 - shade * 0.7), 1.0);
	}
}
