shader_type spatial;
// Layers above the skin. The alpha of a vertex says how few hairs reach up to its layer.
render_mode cull_disabled, diffuse_lambert_wrap;

uniform sampler2D strands : source_color, repeat_enable, filter_linear_mipmap_anisotropic;

const float GREY = 0.5;

void fragment() {
	vec4 strand = texture(strands, UV);
	ALBEDO = strand.rgb * COLOR.rgb / GREY * mix(0.35, 1.05, COLOR.a);
	ALPHA = strand.a;
	ALPHA_SCISSOR_THRESHOLD = COLOR.a;
	ROUGHNESS = 0.7;
	SPECULAR = 0.25;
}
