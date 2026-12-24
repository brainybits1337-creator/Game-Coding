shader_type spatial;
// The ground around the heap: gravel, earth where vehicles drive, puddles, and grass further out.
render_mode world_vertex_coords;

uniform sampler2D gravel : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D gravel_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D earth_bumps : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D lawn : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;

// The pictures show 2 x 2 metres.
const float SCALE = 0.5;
// The second copy of a picture lies differently, so that nobody sees that it repeats.
const mat2 TURN = mat2(vec2(0.819, 0.574), vec2(-0.574, 0.819));

varying vec3 spot;
varying float level;

void vertex() {
	spot = VERTEX;
	level = NORMAL.y;
	TANGENT = level > 0.5 ? vec3(1.0, 0.0, 0.0) : normalize(vec3(abs(NORMAL.z), 0.0, abs(NORMAL.x)));
	BINORMAL = level > 0.5 ? vec3(0.0, 0.0, -1.0) : vec3(0.0, 1.0, 0.0);
}

// How much wheels have pressed down a place next to the middle of a lane, and in y the ridges of the tyres.
vec2 track(vec2 p, vec2 centre, float radius) {
	vec2 away = p - centre;
	float beside = abs(length(away) - radius);
	float wheel = smoothstep(0.24, 0.13, abs(beside - 0.82));
	float along = atan(away.y, away.x) * radius;
	float ridge = smoothstep(0.1, 0.5, abs(fract(along * 6.5 + abs(beside - 0.82) * 3.5) - 0.5) * 2.0);
	return vec2(wheel, wheel * (ridge - 0.5));
}

void fragment() {
	vec2 flat_ = level > 0.5 ? spot.xz : vec2(spot.x + spot.z, -spot.y);
	vec2 a = flat_ * SCALE, b = TURN * flat_ * SCALE * 0.83 + 0.37;
	vec3 broad = texture(noise, flat_ / 41.0).rgb;
	vec3 fine = texture(noise, flat_ / 9.0 + 0.4).rgb;
	float other = smoothstep(0.42, 0.58, fine.r);

	vec4 stones = mix(texture(gravel, a), texture(gravel, b), other);
	vec4 soil = mix(texture(earth, a), texture(earth, b), other);
	vec2 stones_way = mix(texture(gravel_bumps, a).rg * 2.0 - 1.0, (texture(gravel_bumps, b).rg * 2.0 - 1.0) * TURN, other);
	vec2 soil_way = mix(texture(earth_bumps, a).rg * 2.0 - 1.0, (texture(earth_bumps, b).rg * 2.0 - 1.0) * TURN, other);

	// Where lorries drive: from the road to the heap, to the containers and in a bow around the hut.
	vec2 press = track(spot.xz, vec2(34.0, 26.0), 29.6);
	press = max(press, track(spot.xz, vec2(-2.0, 41.0), 26.4));
	press = max(press, track(spot.xz, vec2(-31.0, 25.0), 27.4));
	press *= step(12.9, spot.z) * smoothstep(0.25, 0.5, fine.g + 0.2);

	// Earth shows in patches, in the tracks, and it fills the gaps between the stones first.
	float bare = smoothstep(0.62, 0.8, broad.r) * 0.75 + press.x * 0.8 + smoothstep(0.75, 0.95, fine.g) * 0.4;
	bare = level > 0.5 ? smoothstep(-0.18, 0.18, bare - 0.12 - (stones.a - 0.2) * 0.85) : 1.0;
	vec3 colour = mix(stones.rgb * 1.3, soil.rgb * vec3(1.1, 1.14, 1.18), bare);
	vec2 way = mix(stones_way, soil_way + vec2(press.y) * 0.5, bare);
	// Oil and rust from years of work close to the heap.
	float near = smoothstep(17.0, 12.0, max(abs(spot.x), abs(spot.z)));
	colour *= mix(vec3(1.0), vec3(0.74, 0.66, 0.58), near * smoothstep(0.35, 0.75, fine.b * 0.5 + broad.g * 0.5) * 0.8);
	colour *= 0.86 + 0.28 * broad.b;
	colour *= 1.0 - 0.16 * press.x;

	// Rain stays in the hollows.
	float hollow = smoothstep(0.7, 0.86, broad.g) * smoothstep(0.42, 0.8, fine.r) * (level > 0.5 ? 1.0 : 0.0);
	hollow = max(hollow, smoothstep(0.72, 0.86, fine.g) * press.x);
	// Dry where the worker of the main menu stands.
	hollow *= smoothstep(1.2, 2.4, distance(spot.xz, vec2(-4.5, 13.7)));
	float wet = smoothstep(0.1, 0.4, hollow), water = smoothstep(0.52, 0.66, hollow - (stones.a - 0.2) * 0.25 * (1.0 - bare));
	colour *= 1.0 - 0.42 * wet;
	colour = mix(colour, vec3(0.16, 0.14, 0.11), water * 0.65);

	// Nobody drives on the meadow outside.
	float out_there = (length(spot.xz * vec2(1.0, 0.94)) - 27.5) / 7.0 + (broad.r - 0.5) * 1.5 + (fine.b - 0.5) * 0.5;
	vec4 blades = texture(lawn, a * 0.9);
	float green = smoothstep(-0.12, 0.12, out_there - 0.45 + (blades.a - 0.6) * 0.5) * (level > 0.5 ? 1.0 : 0.0);
	vec3 meadow = blades.rgb * mix(vec3(1.5, 1.42, 1.1), vec3(1.9, 1.62, 1.12), smoothstep(0.3, 0.8, broad.g)) * (0.8 + 0.4 * broad.b);
	colour = mix(colour, meadow, green);

	ALBEDO = colour;
	NORMAL_MAP = vec3(way * mix(1.0, 0.25, max(green, water)) * (1.0 - water) * 0.5 + 0.5, 1.0);
	NORMAL_MAP_DEPTH = 1.0;
	ROUGHNESS = mix(mix(0.95, 0.55, wet), 0.04, water);
	SPECULAR = mix(0.25, 0.6, water);
}
