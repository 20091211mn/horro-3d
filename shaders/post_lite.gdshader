shader_type canvas_item;
// Cheap overlay for weak GPUs: vignette and danger pulse without reading the screen back.
uniform float danger : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 c = UV - 0.5;
	float vig = smoothstep(0.30, 0.78 - 0.2 * danger, length(c));
	float beat = 0.5 + 0.5 * sin(TIME * 7.5);
	vec3 tint = vec3(0.22, 0.0, 0.0) * danger * (0.5 + 0.5 * beat);
	COLOR = vec4(tint, vig * (0.7 + 0.2 * danger));
}
