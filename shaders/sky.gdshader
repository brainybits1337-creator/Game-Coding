shader_type sky;
// Blue sky with clouds. Their picture goes once around, its rows lie closer together near the horizon
// (tools/yard/make_sky.py).

uniform sampler2D clouds : source_color, repeat_enable, filter_linear;
uniform vec3 zenith : source_color = vec3(0.24, 0.48, 0.83);
uniform vec3 horizon : source_color = vec3(0.78, 0.86, 0.92);
uniform vec3 ground : source_color = vec3(0.35, 0.42, 0.3);
uniform vec3 sun = vec3(0.371, 0.813, -0.448);

void sky() {
	float up = EYEDIR.y;
	vec3 colour = mix(zenith, horizon, pow(1.0 - max(up, 0.0), 4.0));
	float near = max(dot(EYEDIR, normalize(sun)), 0.0);
	colour += vec3(1.0, 0.93, 0.78) * (0.16 * pow(near, 24.0) + 0.3 * pow(near, 220.0) + 2.0 * smoothstep(0.99945, 0.9997, near));
	vec2 place = vec2(atan(EYEDIR.x, EYEDIR.z) / TAU, 1.0 - sqrt(max(up, 0.0)));
	vec4 cloud = texture(clouds, vec2(place.x, clamp(place.y, 0.001, 0.999)));
	colour = mix(colour, cloud.rgb * 1.24, cloud.a);
	COLOR = mix(colour, mix(horizon * 0.92, ground, smoothstep(0.0, 0.35, -up)), step(up, 0.0));
}
