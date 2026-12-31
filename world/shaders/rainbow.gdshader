shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;
// The ray gun's round side windows: a ring of small bulbs behind glass, with the rainbow turning round it.
// The middle of the drum is where tools/make_ray_gun.py puts it.
uniform vec2 middle = vec2(-0.066, 0.052);
uniform float turns_per_second = 0.42;
uniform float bulbs = 26.0;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;  // years of dirt on the glass
varying vec3 at;
void vertex() { at = VERTEX; }
void fragment() {
	vec2 p = at.xy - middle;
	float a = atan(p.y, p.x) / TAU;
	float r = length(p);
	float hue = fract(a - TIME * turns_per_second);
	vec3 c = clamp(abs(mod(hue * 6.0 + vec3(0.0, 4.0, 2.0), 6.0) - 3.0) - 1.0, 0.0, 1.0);
	c = mix(c, c * c * (3.0 - 2.0 * c), 0.6);
	vec2 cell = vec2((fract(a * bulbs) - 0.5) * TAU * r / bulbs, r - 0.0425);
	float bulb = smoothstep(0.0062, 0.0008, length(cell));
	float chase = 0.55 + 0.45 * pow(0.5 + 0.5 * cos((a * 3.0 - TIME * 1.3) * TAU), 3.0);  // three brighter lights run round it
	float rim = 1.0 - max(dot(NORMAL, VIEW), 0.0);
	ALBEDO = c * (0.30 + 2.3 * bulb * chase) + vec3(0.9) * bulb * bulb * chase * 0.5 + vec3(0.25, 0.3, 0.35) * pow(rim, 4.0);
	vec4 g = texture(grime, at.xy * 7.0);
	float film = clamp(smoothstep(0.30, 0.95, g.r) * 0.75 + g.g * 0.4 + smoothstep(0.0365, 0.0345, r) * 0.6 + smoothstep(0.0490, 0.0515, r) * 0.6, 0.0, 0.9);
	ALBEDO = mix(ALBEDO * 0.8, vec3(0.045, 0.030, 0.018), film);
}
