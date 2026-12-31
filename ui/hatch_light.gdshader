shader_type canvas_item;
render_mode blend_mix;
// Inside the tank, eye at the sight: the lids above are being lifted. Light comes in from the top, and somebody is in it.
uniform float open = 0.0;
uniform float body = 0.0;
uniform float day = 1.0;

void fragment() {
	vec2 p = UV - vec2(0.5, 0.0);
	float gap = 0.03 + open * 0.42;
	float shaft = smoothstep(gap + p.y * 0.55, gap * 0.35, abs(p.x)) * smoothstep(0.75 * sqrt(open) + 0.05, 0.0, p.y);
	float sway = 0.03 * sin(TIME * 7.0) + 0.02 * sin(TIME * 11.3);
	float lump = length((p - vec2(sway, body * 0.42 - 0.24)) * vec2(1.5, 1.0));           // head and shoulders, coming down
	float arms = min(abs(p.x - sway - 0.17), abs(p.x - sway + 0.19)) + max(0.0, p.y - body * 0.62) * 2.0;
	float dark = max(smoothstep(0.30, 0.24, lump), smoothstep(0.050, 0.032, arms)) * smoothstep(0.05, 0.4, open);
	vec3 light = mix(vec3(0.35, 0.45, 0.7) * 0.5, vec3(1.0, 0.93, 0.78), day);
	COLOR = vec4(mix(light, vec3(0.015, 0.01, 0.01), dark), max(shaft * 0.85 * (1.0 - dark), dark * 0.96 * smoothstep(0.0, 0.3, open)));
}
