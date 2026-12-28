shader_type canvas_item;
// Red creeping in from the screen edges as health drops.
uniform float amount = 0.0;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float d = length(pow(abs(p), vec2(2.4)));
	float a = smoothstep(1.05 - amount * 0.75, 1.45, d) * (0.35 + amount * 0.6);
	COLOR = vec4(0.42, 0.012, 0.008, a);
}
