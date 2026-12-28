shader_type canvas_item;
// Soft dark rim; the shadow slides a little as the eye moves behind the glass.
uniform float aspect = 1.6;
uniform vec2 shift = vec2(0.0);
void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float d = length(p);
	float tube = smoothstep(0.466, 0.470, d);
	float shade = smoothstep(0.38, 0.475, length(p + clamp(shift, vec2(-0.06), vec2(0.06)))) * 0.85;
	COLOR = vec4(0.0, 0.0, 0.0, max(tube, shade * shade));
}
