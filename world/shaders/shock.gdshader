shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// The pressure wave of a shell: a thin bright skin of squeezed air, seen for a tenth of a second.
uniform float strength = 0.0;
void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 5.0);
	ALBEDO = vec3(0.9, 0.95, 1.0) * rim * strength;
}
