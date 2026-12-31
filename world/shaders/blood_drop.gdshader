shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// One drop on a true parabola, drawn out along its flight. Matrix: velocity | (born, seconds in the air, radius) | unused | start.
uniform float now = 0.0;
uniform float shade = 1.0;
varying vec3 across;
varying vec3 ahead;
void vertex() {
	vec3 v0 = MODEL_MATRIX[0].xyz, w = MODEL_MATRIX[1].xyz;
	float t = now - w.x;
	vec3 at = MODEL_MATRIX[3].xyz + v0 * t - vec3(0.0, 4.9 * t * t, 0.0), v = v0 - vec3(0.0, 9.8 * t, 0.0);
	float speed = length(v);
	vec3 y = v / max(speed, 0.001), eye = normalize(CAMERA_POSITION_WORLD - at);
	vec3 x = normalize(cross(y, eye) + vec3(0.00001));
	float r = max(w.z, 0.0007 * distance(CAMERA_POSITION_WORLD, at) * 0.6);  // never thinner than the picture can show
	vec3 p = at + x * VERTEX.x * 2.0 * r + y * VERTEX.y * 2.0 * (r + min(speed * 0.008, r * 4.0));
	if (t < 0.0 || t > w.y) p = vec3(0.0) / 0.0;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	NORMAL = mat3(VIEW_MATRIX) * eye;
	across = mat3(VIEW_MATRIX) * x;
	ahead = mat3(VIEW_MATRIX) * y;
}
void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	q.x *= 1.0 + 1.4 * smoothstep(-0.3, 1.0, q.y);  // blunt in front, a tail behind
	float d = dot(q, q);
	if (d > 1.0) discard;
	NORMAL = normalize(across * q.x - ahead * q.y * 0.4 + NORMAL * sqrt(1.0 - d));
	ALBEDO = vec3(0.12, 0.004, 0.003) * shade;
	ROUGHNESS = 0.25;
	SPECULAR = 0.25;
	ALPHA = smoothstep(1.0, 0.7, d);
}
