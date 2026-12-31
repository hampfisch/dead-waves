shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The glass of the MG 42's ring sight. As in a real one the ring seems to float far away: it stays on the line of the
// barrel wherever the eye is, and only shows while you look through the glass. It marks the gun's line, not where a bullet lands.
uniform vec3 colour = vec3(1.0, 0.10, 0.04);
varying vec3 along;
void vertex() {
	along = normalize((MODELVIEW_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);  // the gun points along its own +x
}
void fragment() {
	vec3 look = normalize(VERTEX);
	float off = length(look - normalize(along)) * 1000.0;  // mils off the line
	float px = max(fwidth(off), 0.001);
	float dot_ = 1.0 - smoothstep(1.7 - px * 0.5, 1.7 + px, off);
	float ring = 1.0 - smoothstep(0.8, 0.8 + px * 1.3, abs(off - 19.0));
	vec2 d = (look - normalize(along)).xy;
	float tick = (1.0 - smoothstep(0.7, 0.7 + px * 1.3, min(abs(d.x), abs(d.y)) * 1000.0)) * step(19.0, off) * step(off, 25.0);
	float glow = exp(-abs(off - 19.0) * 0.45) * 0.10 + exp(-off * 0.5) * 0.25;
	float edge = pow(1.0 - abs(dot(NORMAL, VIEW)), 3.0);
	ALBEDO = colour * (max(max(dot_, ring), tick) * 1.6 + glow) + vec3(0.03, 0.05, 0.09) * (0.25 + edge);
}
