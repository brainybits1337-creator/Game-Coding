shader_type spatial;
// The transparent rim of hair. Eyebrows and eyelashes only consist of it.
render_mode blend_mix, cull_disabled, depth_draw_never, diffuse_lambert_wrap;

uniform sampler2D strands : source_color, filter_linear_mipmap_anisotropic;

const float GREY = 0.5;

void fragment() {
	vec4 strand = texture(strands, UV);
	ALBEDO = strand.rgb * COLOR.rgb / GREY;
	ALPHA = strand.a;
	ROUGHNESS = 0.6;
	SPECULAR = 0.35;
}
