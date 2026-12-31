shader_type spatial;
render_mode cull_back, skip_vertex_transform;
// Bits of flesh and bone on a true parabola, with one small hop, then they lie still.
// Matrix: velocity | (born, seconds in the air, size) | turning (axis times speed) | start.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform float now = 0.0;
varying vec3 meat;
varying vec3 place;
void vertex() {
	vec3 v0 = MODEL_MATRIX[0].xyz, w = MODEL_MATRIX[1].xyz, spin = MODEL_MATRIX[2].xyz;
	float t = now - w.x, fly = min(t, w.y), hop = w.y * 0.24, late = clamp(t - w.y, 0.0, hop);
	vec3 at = MODEL_MATRIX[3].xyz + v0 * fly - vec3(0.0, 4.9 * fly * fly, 0.0) + vec3(v0.x * 0.35 * late, 4.9 * late * (hop - late), v0.z * 0.35 * late);
	float speed = length(spin), a = speed * (fly + late * 0.5), c = cos(a), s = sin(a);
	vec3 k = spin / max(speed, 0.001);
	place = VERTEX;
	vec3 p = VERTEX * w.z, n = NORMAL;
	p = p * c + cross(k, p) * s + k * dot(k, p) * (1.0 - c);
	n = n * c + cross(k, n) * s + k * dot(k, n) * (1.0 - c);
	if (t < 0.0 || w.z <= 0.0) p = vec3(0.0) / 0.0;
	VERTEX = (VIEW_MATRIX * vec4(at + p, 1.0)).xyz;
	NORMAL = normalize(mat3(VIEW_MATRIX) * n);
	meat = pow(COLOR.rgb, vec3(2.2));
}
void fragment() {
	ALBEDO = meat * 0.75 * mix(0.4, 1.5, texture(grain, place.xy * 7.0 + place.zz * 4.0).r);
	ROUGHNESS = 0.42;  // smoother, and a flat face flashes white in the sun
	SPECULAR = 0.35;
}
