shader_type spatial;
// Tufts of grass: two crossed pictures. INSTANCE_CUSTOM.x says which of the four plants it is.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap;

void vertex() {
	UV.x = (UV.x + floor(INSTANCE_CUSTOM.x * 4.0)) / 4.0;
	NORMAL = normalize(NORMAL * 0.25 + vec3(0.0, 1.0, 0.0));
	// The tips move in the wind.
	vec3 root = MODEL_MATRIX[3].xyz;
	VERTEX.x += sin(TIME * 1.7 + root.x * 0.9 + root.z * 0.6) * 0.035 * VERTEX.y * VERTEX.y;
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALBEDO = leaf.rgb * COLOR.rgb * 1.5;
	// Far away the thin blades would vanish.
	ALPHA = clamp((leaf.a - 0.42) / max(fwidth(leaf.a), 0.05) + 0.5, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + NORMAL * 0.2);
	BACKLIGHT = leaf.rgb * 0.45;
	ROUGHNESS = 1.0;
}
