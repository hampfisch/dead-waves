shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// The sleeves of the player's field shirt (tools/make_hands.py). UV: around the arm, metres along it. UV2: how loose the cloth is, how open the fold.
// `sway` is where wind and movement push the cloth, in the sleeve's own space; loose cloth follows it and flutters.
uniform vec3 cloth : source_color = vec3(0.40, 0.335, 0.235);
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 sway = vec3(0.0);
uniform float flutter = 0.0;
uniform float far_ring = 0.377;
uniform float clock = 0.0;
varying float open_;
varying float loose;
float ripple(vec3 p, float t) {
	return sin(p.x * 46.0 - t * 11.0 + p.y * 21.0) * 0.55 + sin(p.x * 83.0 - t * 17.3 + p.z * 37.0) * 0.3 + sin(p.x * 23.0 - t * 6.1) * 0.5;
}
void vertex() {
	loose = UV2.x;
	UV.y = 1.0 - UV.y;  // the file format turned it over
	// the last ring is drawn out to the shoulder, so the cut end is never seen
	if (UV.y > far_ring) {
		VERTEX.x -= 0.62;
		VERTEX.yz *= 1.25;
		UV.y += 0.62;
	}
	open_ = UV2.y;
	vec3 out_ = normalize(vec3(0.0, VERTEX.yz));
	float push = dot(sway, out_);  // the windward side is pressed to the arm, the lee side bellies out
	float r = ripple(VERTEX, clock);
	VERTEX += (sway * 0.55 + out_ * push * 0.75) * loose + out_ * r * flutter * loose;
	// tilt the light with the ripple
	float slope = (cos(VERTEX.x * 46.0 - clock * 11.0 + VERTEX.y * 21.0) * 25.0 + cos(VERTEX.x * 23.0 - clock * 6.1) * 11.0) * flutter * loose;
	NORMAL = normalize(NORMAL - vec3(slope, 0.0, 0.0));
}
void fragment() {
	vec2 uv = vec2(UV.x * 0.26, UV.y);  // metres on the cloth
	// ripstop: a fine twill with a stronger thread every 6 mm
	float far = clamp(fwidth(uv.y) * 900.0, 0.0, 1.0);
	float twill = sin((uv.x + uv.y) * 6283.0 / 0.9) * 0.5 + 0.5;
	vec2 grid = abs(fract(uv / 0.0062) - 0.5);
	float rip = smoothstep(0.44, 0.49, max(grid.x, grid.y)) * (1.0 - clamp(fwidth(uv.y) * 260.0, 0.0, 1.0));
	vec4 g = texture(grime, uv * 5.0);
	vec4 g2 = texture(grime, uv * 1.7 + 0.31);
	vec3 c = cloth * mix(0.86 + twill * 0.2, 0.96, far) * (1.0 + rip * 0.10);
	c *= mix(0.55, 1.08, smoothstep(0.05, 0.62, open_));  // folds are darker, ridges bleached
	c = mix(c, c * 1.18 + 0.015, smoothstep(0.62, 0.95, open_) * 0.5);
	// two rows of stitches at the hem and where the cuff joins
	float along = UV.y;
	float hem = smoothstep(0.0011, 0.0003, min(min(abs(along - 0.0445), abs(along - 0.0722)), abs(along - 0.0745)));
	float thread = smoothstep(0.30, 0.42, abs(fract(uv.x / 0.0032) - 0.5)) * hem * (1.0 - far);
	c = mix(c, c * 0.62, hem * 0.5);
	c = mix(c, cloth * 1.35, thread * 0.7);
	// sweat and dust, oil at the cuff
	float cuff = smoothstep(0.085, 0.035, along);
	c = mix(c, vec3(0.055, 0.042, 0.030), clamp(smoothstep(0.35, 0.95, g2.r) * 0.16 + cuff * (0.14 + g.r * 0.30), 0.0, 0.6));
	c = mix(c, vec3(0.50, 0.38, 0.25), g2.a * 0.12);
	ALBEDO = FRONT_FACING ? c : c * 0.25;
	ROUGHNESS = 0.93;
	SPECULAR = 0.18;
	AO = mix(0.35, 1.0, smoothstep(0.0, 0.55, open_));
	AO_LIGHT_AFFECT = 0.3;
	BACKLIGHT = c * 0.12;
	NORMAL_MAP = vec3(0.5 + (twill - 0.5) * 0.16 * (1.0 - far) + rip * 0.06, 0.5 + (twill - 0.5) * 0.16 * (1.0 - far) + thread * 0.2, 1.0);
}
