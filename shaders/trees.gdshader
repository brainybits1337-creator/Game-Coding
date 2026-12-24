shader_type spatial;
// Pictures of trees that turn to the viewer. INSTANCE_CUSTOM is the place on the sheet, a negative width shows it mirrored.
// Their edges are soft, so the nearest trees have to come last.
render_mode world_vertex_coords, blend_mix, depth_draw_never, cull_disabled, diffuse_lambert_wrap, specular_disabled, shadows_disabled;

uniform sampler2D leaves : source_color, filter_linear_mipmap;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap;

varying float mirror;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	vec3 ahead = CAMERA_POSITION_WORLD - root;
	ahead = normalize(vec3(ahead.x, 0.0, ahead.z));
	vec3 right = vec3(ahead.z, 0.0, -ahead.x);
	VERTEX = root + right * (UV.x - 0.5) * length(MODEL_MATRIX[0].xyz) + vec3(0.0, (1.0 - UV.y) * length(MODEL_MATRIX[1].xyz), 0.0);
	NORMAL = ahead;
	TANGENT = right;
	BINORMAL = vec3(0.0, 1.0, 0.0);
	mirror = sign(INSTANCE_CUSTOM.z);
	UV = INSTANCE_CUSTOM.xy + vec2(mirror > 0.0 ? UV.x : 1.0 - UV.x, UV.y) * abs(INSTANCE_CUSTOM.zw);
}

void fragment() {
	vec4 leaf = texture(leaves, UV);
	vec3 way = texture(bumps, UV).rgb;
	way.x = mirror > 0.0 ? way.x : 1.0 - way.x;
	ALBEDO = leaf.rgb * COLOR.rgb * 1.5;
	ALPHA = leaf.a;
	NORMAL_MAP = way;
	BACKLIGHT = leaf.rgb * 0.5;
	ROUGHNESS = 1.0;
}
