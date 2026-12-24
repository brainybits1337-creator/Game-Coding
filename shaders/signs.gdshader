shader_type spatial;
// Writing on containers and signs. It comes off in the same places as paint does.
render_mode cull_back;

uniform sampler2D signs : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
uniform float age = 0.12;

varying vec3 place;

void vertex() {
	place = VERTEX * 0.5;
}

void fragment() {
	vec4 letters = texture(signs, UV);
	vec3 worn = texture(wear, vec2(place.x + place.z, -place.y)).rgb;
	ALBEDO = letters.rgb * (0.78 + 0.26 * worn.g);
	ALPHA = letters.a * smoothstep(0.0, 0.03, worn.r - age);
	ROUGHNESS = 0.6;
	SPECULAR = 0.3;
}
