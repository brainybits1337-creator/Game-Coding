shader_type spatial;
// Hair: many cards with single strands on them. The soft edges are added by hair_edges.gdshader.
render_mode cull_disabled, diffuse_lambert_wrap;

uniform sampler2D strands : source_color, filter_linear_mipmap_anisotropic;

const float GREY = 0.5;

void fragment() {
	vec4 strand = texture(strands, UV);
	ALBEDO = strand.rgb * COLOR.rgb / GREY;
	ALPHA = strand.a;
	ALPHA_SCISSOR_THRESHOLD = 0.6;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
}
