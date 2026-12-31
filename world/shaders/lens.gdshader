shader_type spatial;
render_mode specular_schlick_ggx;
// The glass of a rifle scope: black behind, with the coating's violet and green sheen, the sky and the desert mirrored
// in it, and a glint from the sun. The mirror picture is worked out here, so it costs no extra camera.
global uniform vec3 sun_way;
global uniform float daylight;
global uniform float dusk;
void fragment() {
	vec3 n = normalize(NORMAL);
	vec3 seen = reflect(-VIEW, n);
	vec3 way = (INV_VIEW_MATRIX * vec4(seen, 0.0)).xyz;
	float up = way.y;
	vec3 sky = mix(vec3(0.95, 0.92, 0.86), vec3(0.24, 0.46, 0.95), smoothstep(0.0, 0.6, up));
	sky = mix(sky, vec3(1.0, 0.42, 0.18), dusk * 0.7);
	vec3 land = vec3(0.46, 0.34, 0.22) * (0.75 + 0.25 * sin(way.x * 23.0) * sin(way.z * 17.0));
	vec3 mirror = mix(land, sky, smoothstep(-0.03, 0.04, up + 0.02 * sin(atan(way.x, way.z) * 9.0)));
	float edge = 1.0 - max(dot(n, VIEW), 0.0);
	vec3 coat = mix(vec3(0.30, 0.16, 0.95), vec3(0.10, 0.85, 0.42), smoothstep(-0.35, 0.55, up + n.x * 0.5));
	float light = 0.05 + 0.95 * daylight;
	float glint = pow(max(dot(normalize(way), sun_way), 0.0), 350.0) * 9.0 * smoothstep(-0.02, 0.05, sun_way.y);
	ALBEDO = vec3(0.004);
	ROUGHNESS = 0.04;
	SPECULAR = 0.6;
	EMISSION = (mirror * (0.055 + 0.55 * pow(edge, 3.0)) + coat * mirror * (0.16 + 0.25 * edge)) * light + vec3(1.0, 0.92, 0.8) * glint;
}
