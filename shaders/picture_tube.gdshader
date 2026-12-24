shader_type canvas_item;
// Darkens the picture below it like the tube of an old monitor.

uniform vec2 size = vec2(1152.0, 648.0);
uniform float corner = 36.0;

void fragment() {
	vec2 place = UV * size;
	vec2 inner = abs(place - size * 0.5) - (size * 0.5 - corner);
	float outside = length(max(inner, vec2(0.0))) - corner;
	float shape = 1.0 - smoothstep(-1.0, 0.5, outside);
	float line = 0.5 + 0.5 * cos(place.y * TAU / 3.0);
	vec2 away = UV * 2.0 - 1.0;
	float edge = smoothstep(0.8, 1.5, length(away)) * 0.25 + smoothstep(-12.0, 0.0, outside) * 0.3;
	COLOR = vec4(0.0, 0.0, 0.0, (0.05 * line + edge) * shape);
}
