shader_type spatial;
// The trail that shows the way to the roof (tools/make_blood_trail.py). Drawn just above the floor, pulled a hair toward the eye.
render_mode blend_mix, depth_draw_never, shadows_disabled, cull_disabled;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;  // alpha: rock height
uniform vec3 fresh = vec3(0.013, 0.0030, 0.0024);
uniform vec3 dried = vec3(0.014, 0.0048, 0.0034);
uniform float strength = 0.30;  // user, 28 Dec 2026: just barely visible
uniform float indoor_light = 0.9;
global uniform float indoor_eyes;
global uniform float daylight;
void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	POSITION.z *= 1.0004;
}
void fragment() {
	float kind = UV2.x;
	float a;
	float wet;
	if (kind < 0.2) {  // the drag: long streaks, thinner toward the edges, with breaks
		float x = UV.x - 5.0;
		float wander = texture(grain, vec2(0.37, UV.y * 0.11)).a - 0.5;
		float streak = smoothstep(0.30, 0.70, texture(grain, vec2(UV.x * 2.3 + wander * 0.3, UV.y * 0.045)).a);
		float fine = smoothstep(0.30, 0.70, texture(grain, vec2(UV.x * 7.0 + wander * 0.5, UV.y * 0.16 + 0.4)).a);
		float patch_ = smoothstep(0.25, 0.75, texture(grain, vec2(UV.x * 0.35 + 0.2, UV.y * 0.23)).a);
		float edge = 1.0 - smoothstep(0.02, 0.31, abs(x + wander * 0.25));
		float body = edge * 0.95 + (streak - 0.5) * 0.75 + (fine - 0.5) * 0.45 + (patch_ - 0.5) * 0.50;
		a = smoothstep(0.38, 0.62, body) * mix(0.55, 1.0, smoothstep(0.5, 0.95, body));
		wet = smoothstep(0.75, 1.25, body);
	} else if (kind < 0.4) {  // pools and drips
		vec2 p = UV;
		float r = length(p) + (texture(grain, p * 0.17 + 0.3).a - 0.5) * 0.75;
		a = 1.0 - smoothstep(0.66, 0.74, r);
		wet = 1.0 - smoothstep(0.3, 0.72, r);
	} else {  // four fingers and a palm dragged along
		float up = UV.x;
		float on = UV.y;
		float bend = (texture(grain, vec2(on * 0.4, 0.6)).a - 0.5) * 0.14;
		float lane = (up + bend) * 4.0;
		float id = floor(lane);
		float start = fract(sin(id * 12.99) * 43758.5) * 0.10;
		float stop = 0.35 + 0.5 * fract(sin(id * 78.2) * 43758.5);
		float finger = 1.0 - smoothstep(0.16, 0.36, abs(fract(lane) - 0.5));
		float g = texture(grain, vec2(up * 0.9, on * 0.55)).a;
		float fade = 1.0 - smoothstep(start, stop, on);
		a = finger * smoothstep(start, start + 0.03, on) * smoothstep(0.62, 0.86, fade * 0.8 + g * 0.55);
		a = max(a, (1.0 - smoothstep(0.05, 0.075, length(vec2((up - 0.5) * 0.13, on - 0.10)) + (g - 0.5) * 0.05)) * 0.9);
		wet = 0.35;
	}
	ALBEDO = mix(dried, fresh, wet);
	ROUGHNESS = mix(0.9, 0.7, wet);
	SPECULAR = 0.08;
	ALPHA = a * strength;
	AO = 0.3 + 0.3 * indoor_eyes;
	AO_LIGHT_AFFECT = 0.2;
	EMISSION = ALBEDO * vec3(0.62, 0.47, 0.32) * indoor_light * indoor_eyes * (0.02 + 0.98 * daylight * daylight) * 1.4;
}
