shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform;
// Flying liquid, played from pictures (tools/make_gore_textures.py). The instance's matrix is not a pose but a flight:
// first column = the way it flies times its size, second = drift, third = (born, seconds it lasts, mirrored), last = where it began.
uniform sampler2D jet_a : filter_linear_mipmap;
uniform sampler2D jet_b : filter_linear_mipmap;
uniform sampler2D burst : filter_linear_mipmap;
uniform float now = 0.0;
uniform float shade = 1.0;
varying flat vec3 which;  // picture, frame, share of the next frame
varying vec2 place;
void vertex() {
	vec3 along = MODEL_MATRIX[0].xyz, when = MODEL_MATRIX[2].xyz;
	float age = now - when.x, k = age / max(when.y, 0.001);
	float size = length(along);
	vec3 at = MODEL_MATRIX[3].xyz + MODEL_MATRIX[1].xyz * age - vec3(0.0, 3.6 * age * age, 0.0);
	vec3 x = along / max(size, 0.0001), eye = normalize(CAMERA_POSITION_WORLD - at), y;
	float kind = INSTANCE_CUSTOM.x;
	if (kind > 1.5) {  // seen end on: flat towards the eye, turned by chance
		vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), eye)), u = cross(eye, r);
		float a = INSTANCE_CUSTOM.y;
		x = r * cos(a) + u * sin(a);
	}
	y = normalize(cross(eye, x) + vec3(0.00001));
	vec2 q = VERTEX.xy + (kind > 1.5 ? vec2(0.0) : vec2(0.47, 0.0));
	vec3 p = at + (x * q.x + y * q.y * when.z) * size;
	if (k < 0.0 || k >= 1.0) p = vec3(0.0) / 0.0;
	VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	TANGENT = mat3(VIEW_MATRIX) * x;
	BINORMAL = mat3(VIEW_MATRIX) * y * when.z;
	NORMAL = mat3(VIEW_MATRIX) * eye;
	float f = clamp(k, 0.0, 0.999) * 31.0;
	which = vec3(kind, floor(f), fract(f));
	place = UV;
}
vec4 frame(float f, vec2 uv, vec2 dx, vec2 dy) {
	vec2 at = (vec2(mod(f, 8.0), floor(f / 8.0)) + clamp(uv, 0.01, 0.99)) / vec2(8.0, 4.0);
	return which.x < 0.5 ? textureGrad(jet_a, at, dx, dy) : (which.x < 1.5 ? textureGrad(jet_b, at, dx, dy) : textureGrad(burst, at, dx, dy));
}
void fragment() {
	vec2 dx = dFdx(place) / vec2(8.0, 4.0), dy = dFdy(place) / vec2(8.0, 4.0);
	vec4 c = mix(frame(which.y, place, dx, dy), frame(min(which.y + 1.0, 31.0), place, dx, dy), which.z);
	if (c.a < 0.03) discard;
	vec2 n = c.gb * 2.0 - 1.0;
	NORMAL = normalize(TANGENT * n.x + BINORMAL * n.y + NORMAL * sqrt(max(0.05, 1.0 - dot(n, n))));
	ALBEDO = mix(vec3(0.20, 0.006, 0.005) * shade, vec3(0.045, 0.0015, 0.001), smoothstep(0.1, 0.9, c.r));  // thin blood lets light through
	ROUGHNESS = 0.28;
	SPECULAR = 0.25;
	ALPHA = c.a;
}
