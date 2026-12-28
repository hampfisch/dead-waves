shader_type spatial;
render_mode cull_back;
// Missing parts are folded away in the vertex stage, so a zombie stays one draw call however hurt it is.
// UV2.x holds the part number, UV2.y marks torn flesh. Both are written by tools/cut_zombie.py.
instance uniform int gone = 0;
instance uniform vec3 tint = vec3(1.0);
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
varying float flesh;
varying vec3 paint;
void vertex() {
	int part = int(UV2.x * 16.0);
	if (((gone >> part) & 1) == 1) VERTEX = vec3(0.0) / 0.0;
	flesh = step(0.5, UV2.y);
	paint = pow(COLOR.rgb, vec3(2.2));  // the importer hands these over display-encoded
}
void fragment() {
	float g = texture(grain, UV * 3.0).r;
	ALBEDO = paint * mix(tint * mix(0.72, 1.2, g), vec3(1.0), flesh);
	ROUGHNESS = mix(0.86, 0.28, flesh);
	SPECULAR = mix(0.3, 0.6, flesh);
}
