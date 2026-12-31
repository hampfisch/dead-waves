shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The player's hands. Colours, relief and dirt are baked by tools/make_hands.py; light bleeds red through the edges as it does in skin.
uniform sampler2D albedo_map : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_map : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : filter_linear_mipmap;
uniform vec3 tan_ = vec3(0.70, 0.70, 0.67);
void fragment() {
	vec3 c = texture(albedo_map, UV).rgb * tan_;
	vec3 orm = texture(orm_map, UV).rgb;  // open to the light, roughness, nail
	ALBEDO = c;
	AO = orm.r;
	AO_LIGHT_AFFECT = 0.55;
	ROUGHNESS = orm.g;
	SPECULAR = mix(0.42, 0.6, orm.b);
	NORMAL_MAP = texture(normal_map, UV).rgb;
	NORMAL_MAP_DEPTH = 1.5;
	BACKLIGHT = c * vec3(0.16, 0.045, 0.025) * (1.0 - orm.b * 0.5);
}
