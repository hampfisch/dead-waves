shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_lambert_wrap, specular_disabled;
// Billowing smoke that can start as fire: it glows from its folds, cools to soot, thins out from the edges.
uniform sampler2D lumps : filter_linear_mipmap;
uniform vec3 young = vec3(0.02);  // colour when fresh
uniform vec3 old = vec3(0.3);  // and when it has mixed with air and dust
uniform float heat = 0.0;
uniform float cooling = 10.0;
uniform float opacity = 1.0;
uniform vec3 ground = vec3(0.0, -1000.0, 0.0);  // where it began, so that puffs melt into the sand instead of being cut by it
uniform vec3 ground_up = vec3(0.0, 1.0, 0.0);
varying float above;
varying vec3 side;
varying vec3 upward;
varying flat vec3 state;  // phase, picture, near
void vertex() {
	mat4 m = mat4(normalize(INV_VIEW_MATRIX[0]), normalize(INV_VIEW_MATRIX[1]), normalize(INV_VIEW_MATRIX[2]), MODEL_MATRIX[3]);
	float a = INSTANCE_CUSTOM.x, c = cos(a), s = sin(a), size = length(MODEL_MATRIX[0].xyz);
	m = m * mat4(vec4(c, s, 0, 0), vec4(-s, c, 0, 0), vec4(0, 0, 1, 0), vec4(0, 0, 0, 1));
	MODELVIEW_MATRIX = VIEW_MATRIX * m * mat4(vec4(size, 0, 0, 0), vec4(0, size, 0, 0), vec4(0, 0, size, 0), vec4(0, 0, 0, 1));
	MODELVIEW_NORMAL_MATRIX = mat3(VIEW_MATRIX);
	above = dot((INV_VIEW_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - ground, ground_up) / max(size, 0.01);
	side = vec3(c, s, 0.0);
	upward = vec3(-s, c, 0.0);
	float d = length((MODELVIEW_MATRIX * vec4(0, 0, 0, 1)).xyz);
	state = vec3(clamp(INSTANCE_CUSTOM.y, 0.0, 1.0), floor(fract(INSTANCE_CUSTOM.z) * 15.99), smoothstep(size * 0.15, size * 0.7 + 0.4, d));
}
void fragment() {
	vec2 at = (vec2(mod(state.y, 4.0), floor(state.y / 4.0)) + clamp(UV, 0.01, 0.99)) * 0.25;
	vec4 c = textureGrad(lumps, at, dFdx(UV) * 0.25, dFdy(UV) * 0.25);
	vec2 q = UV * 2.0 - 1.0;
	float soft = max(0.0, 1.0 - dot(q, q));  // thick in the middle, nothing at the rim
	float thick = c.a * soft * mix(0.35, 1.45, c.r);
	float gone = state.x * state.x * 0.60;
	float a = smoothstep(gone, gone + 0.95, thick) * COLOR.a * opacity * state.z * smoothstep(-0.02, 0.30, above);
	if (a < 0.004) discard;
	vec2 n = (c.gb * 2.0 - 1.0) * 0.55 + vec2(q.x, -q.y) * 0.12;
	NORMAL = normalize(side * n.x + upward * n.y + vec3(0.0, 0.25, 0.0) + vec3(0.0, 0.0, 1.0) * sqrt(max(0.05, 1.0 - dot(n, n))));
	ALBEDO = mix(young, old, smoothstep(0.0, 0.6, state.x)) * mix(0.45, 1.2, c.r) * mix(0.80, 1.08, smoothstep(-0.9, 0.9, dot(vec2(side.y, upward.y), vec2(q.x, -q.y)))) * mix(0.88, 1.1, fract(state.y * 0.37));
	float hot = heat * exp(-state.x * cooling) * mix(1.0, mix(2.2, 0.06, smoothstep(0.30, 0.62, c.r)), smoothstep(0.015, 0.05, state.x * min(cooling, 26.0) / 26.0));  // fire hides in the folds
	EMISSION = vec3(1.0, 0.40, 0.09) * hot + vec3(0.9, 0.75, 0.55) * max(0.0, hot - 1.6);
	ROUGHNESS = 1.0;
	ALPHA = a;
}
