shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
// Air torn open by a bullet: it bends what is behind it like a thin glass rod, and boils a little as it closes again.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float strength = 1.0;
void fragment() {
	float x = UV.x;
	float round_ = max(1.0 - x * x, 0.0);
	vec2 across = vec2(dFdx(x), dFdy(x));
	float wide = 1.0 / max(length(across), 1e-4);  // half its width in pixels
	across *= wide;
	float boil = 0.75 + 0.35 * sin(UV.y * 1.9 - TIME * 17.0) + 0.25 * sin(UV.y * 4.7 + TIME * 29.0);
	float bend = x * round_ * boil * COLOR.a * strength;
	vec2 off = across * bend * clamp(wide, 6.0, 26.0) * 2.4 / VIEWPORT_SIZE;
	vec3 c = textureLod(screen, SCREEN_UV - off, 0.0).rgb;
	// light gathered in the middle and lost at the edges, one side brighter, as photographs of bullet wakes show
	float light = 0.42 * exp(-x * x * 9.0) - 0.30 * exp(-pow((abs(x) - 0.62) / 0.22, 2.0)) + 0.10 * x * round_;
	c *= 1.0 + light * COLOR.a * strength * boil;
	ALBEDO = c;
	ALPHA = smoothstep(0.0, 0.25, round_) * smoothstep(0.0, 0.06, COLOR.a);
}
