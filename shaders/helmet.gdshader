shader_type spatial;
// The colour of a helmet can be chosen. Only the yellow parts of the texture take it on.

uniform sampler2D colours : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D surface : filter_linear_mipmap;
uniform vec3 tint : source_color = vec3(0.95, 0.7, 0.1);

// The yellow of the texture has this much red.
const float BRIGHT = 0.88;

void fragment() {
	vec3 colour = texture(colours, UV).rgb;
	float yellow = smoothstep(0.1, 0.3, min(colour.r, colour.g) - colour.b);
	ALBEDO = mix(colour, tint * colour.r / BRIGHT, yellow) * COLOR.rgb;
	NORMAL_MAP = texture(bumps, UV).rgb;
	vec3 shine = texture(surface, UV).rgb;
	ROUGHNESS = shine.g;
	METALLIC = shine.b * 0.8;
}
