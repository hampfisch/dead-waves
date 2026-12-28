shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
void vertex() { POSITION = vec4(VERTEX.x * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, VERTEX.y, 0.9999, 1.0); }
void fragment() { ALBEDO = vec3(0.0); }
