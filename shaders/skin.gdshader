shader_type spatial;
render_mode diffuse_lambert_wrap;

uniform sampler2D skin : source_color, filter_linear_mipmap_anisotropic;
uniform vec3 tone : source_color = vec3(1.0);
// Where a full beard, a moustache and a goatee grow.
uniform sampler2D beard : filter_linear_mipmap;
uniform sampler2D strands : repeat_enable, filter_linear_mipmap;
uniform vec3 beard_kind = vec3(0.0);
uniform vec3 beard_tone : source_color = vec3(0.1);

void fragment() {
	vec3 colour = texture(skin, UV).rgb * tone;
	float hair = dot(texture(beard, UV).rgb, beard_kind);
	hair *= smoothstep(0.15, 0.75, texture(strands, UV.yx * vec2(9.0, 5.0)).a) * 0.6 + 0.4;
	ALBEDO = mix(colour, beard_tone * 0.6 + colour * 0.12, clamp(hair, 0.0, 1.0));
	ROUGHNESS = 0.62;
	SPECULAR = 0.35;
}
