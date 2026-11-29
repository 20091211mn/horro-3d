shader_type canvas_item;
// Film look: lens aberration, vignette, grain and a "danger" pulse.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float danger : hint_range(0.0, 1.0) = 0.0;
uniform float grain = 0.045;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = uv - 0.5;
	float r2 = dot(c, c);
	uv += vec2(sin(TIME * 31.0 + uv.y * 90.0), 0.0) * 0.0012 * danger * danger;
	vec2 off = c * r2 * (0.008 + 0.03 * danger);
	vec3 col;
	col.r = texture(screen_tex, uv - off).r;
	col.g = texture(screen_tex, uv).g;
	col.b = texture(screen_tex, uv + off).b;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), 0.14 + 0.4 * danger);
	float beat = 0.5 + 0.5 * sin(TIME * 7.5);
	float vig = smoothstep(0.82 - 0.22 * danger - 0.05 * beat * danger, 0.22, length(c * vec2(1.0, 0.92)));
	col *= mix(0.22, 1.0, vig);
	col = mix(col, vec3(0.22, 0.0, 0.0), (1.0 - vig) * danger * (0.35 + 0.25 * beat));
	float n = hash(uv * vec2(1280.0, 720.0) + fract(TIME) * 97.0) - 0.5;
	col += n * grain * (1.0 - lum * 0.6);
	COLOR = vec4(col, 1.0);
}
