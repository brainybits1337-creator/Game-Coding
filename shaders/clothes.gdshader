shader_type spatial;
// Clothes, shoes and gloves. The alpha of the texture says where the colour of the vertices counts.
render_mode cull_disabled;

uniform sampler2D colours : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D folds : hint_normal, filter_linear_mipmap_anisotropic;

// Medium grey stands for the chosen colour itself.
const float GREY = 0.5;

void fragment() {
	vec4 cloth = texture(colours, UV);
	vec3 tint = COLOR.rgb / GREY;
	ALBEDO = cloth.rgb * mix(vec3(1.0), tint, clamp((cloth.a - 0.15) / 0.85, 0.0, 1.0));
	NORMAL_MAP = texture(folds, UV).rgb;
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = 0.88;
	SPECULAR = 0.25;
}
