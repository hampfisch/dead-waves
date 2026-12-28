shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, fog_disabled, shadows_disabled;
// Heat shimmer: bends the picture slightly where the ground is far away.
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D noise : repeat_enable, filter_linear;
uniform float strength = 1.0;
uniform vec2 drift = vec2(0.0);
void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 1.0, 1.0); }
void fragment() {
	float z = texture(depth, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, z, 1.0);
	float dist = min(length(v.xyz / v.w), 1500.0);
	vec3 dir = (INV_VIEW_MATRIX * vec4(normalize(v.xyz / v.w), 0.0)).xyz;
	float amount = smoothstep(90.0, 480.0, dist) * smoothstep(0.10, 0.0, dir.y);
	vec2 ang = vec2(atan(dir.x, -dir.z), dir.y) * vec2(60.0, 130.0) + drift;
	vec2 n = texture(noise, ang * 0.35 + vec2(0.0, -TIME * 0.33)).rg - 0.5;
	n += (texture(noise, ang * 1.3 + vec2(0.3, -TIME * 0.7)).rg - 0.5) * 0.5;
	// constant angle (about 0.12 mil), so it grows with zoom like real mirage
	vec2 off = n * vec2(0.00016, 0.00030) * amount * strength * vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	ALBEDO = texture(screen, SCREEN_UV + off).rgb;
}
