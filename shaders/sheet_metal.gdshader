shader_type spatial;
// Painted sheet metal with chips, rust and dirt: car wrecks, containers, fence and crane.
// The pictures are laid on the surface from three sides. tools/yard/metalwork.py says what the vertices tell.
render_mode cull_disabled;

uniform vec3 paint : source_color = vec3(1.0);
// How much more paint has come off, and which part of the pattern this thing shows.
uniform float age = 0.0;
uniform vec3 shift = vec3(0.0);
uniform sampler2D rust : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;

// The pictures show 2 x 2 metres.
const float SCALE = 0.5;
const vec3 DUST = vec3(0.5, 0.45, 0.38);

varying vec3 place;
varying vec3 side;
varying float upward;
varying mat3 to_view;
varying float years;

void vertex() {
	place = (VERTEX + shift + INSTANCE_CUSTOM.xyz * 2.0) * SCALE + vec3(UV.x, UV.y, UV.x);
	side = NORMAL;
	upward = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	to_view = mat3(MODELVIEW_MATRIX);
	years = age + INSTANCE_CUSTOM.w;
}

void fragment() {
	vec3 look = normalize(side);
	vec3 share = pow(abs(look), vec3(5.0));
	share /= share.x + share.y + share.z;
	vec2 from_side = vec2(place.z, -place.y), from_front = vec2(place.x, -place.y), from_above = place.xz;
	vec3 worn = texture(wear, from_side).rgb * share.x + texture(wear, from_above).rgb * share.y + texture(wear, from_front).rgb * share.z;
	vec3 old = texture(rust, from_side).rgb * share.x + texture(rust, from_above).rgb * share.y + texture(rust, from_front).rgb * share.z;

	// 0 is paint, 1 bare steel, 2 plastic and rubber, 3 glass.
	int kind = int((1.0 - UV2.y) * 4.0 + 0.5);
	float off = UV2.x + years - worn.r;
	float soft = max(fwidth(off), 0.012);
	float rusty = kind < 2 ? smoothstep(-soft, soft, off) : 0.0;
	float stain = kind < 2 ? smoothstep(-0.16, 0.0, off) * (0.3 + 0.7 * worn.g) : 0.0;

	vec3 colour = COLOR.rgb * (kind == 0 ? paint : vec3(1.0));
	colour *= 0.82 + 0.26 * worn.g;
	if (kind < 2) {
		colour = mix(colour, vec3(0.66), worn.b * 0.45);
		colour = mix(colour, colour * vec3(0.86, 0.6, 0.42), stain * 0.75);
		colour = mix(colour, old, rusty);
	}
	float dusty = smoothstep(0.3, 1.0, upward) * (0.12 + 0.4 * worn.g) + (kind == 3 ? 0.1 + 0.16 * worn.g : 0.0);
	colour = mix(colour, DUST, dusty * (1.0 - 0.6 * rusty));

	float light = kind == 3 ? 1.0 : COLOR.a;
	ALBEDO = colour * mix(0.55, 1.0, light);
	AO = light;
	AO_LIGHT_AFFECT = 0.25;
	float shine = kind == 0 ? 0.4 : (kind == 1 ? 0.48 : (kind == 2 ? 0.8 : 0.08));
	ROUGHNESS = mix(shine + 0.2 * worn.g * float(kind != 3), 0.95, max(rusty, dusty * 0.5));
	METALLIC = kind == 1 ? 0.55 * (1.0 - rusty) : 0.0;
	SPECULAR = mix(0.5, 0.2, rusty);

	vec2 bump_side = texture(bumps, from_side).rg * 2.0 - 1.0, bump_front = texture(bumps, from_front).rg * 2.0 - 1.0, bump_above = texture(bumps, from_above).rg * 2.0 - 1.0;
	vec3 bump = vec3(0.0, bump_side.y, bump_side.x) * share.x + vec3(bump_front.x, bump_front.y, 0.0) * share.z + vec3(bump_above.x, 0.0, -bump_above.y) * share.y;
	vec3 bent = normalize(to_view * normalize(look + bump * (0.12 + 0.75 * rusty)));
	NORMAL = FRONT_FACING ? bent : -bent;
}
