shader_type spatial;
// Skin, cloth, leather and hair of the survivor. COLOR.a says which is which:
// 0.1 skin, 0.35 jacket (tinted per player), 0.6 trousers, 0.85 leather, 1.0 hair.
render_mode blend_mix, cull_back;

uniform vec3 tint : source_color = vec3(0.3, 0.27, 0.2);
uniform float fill = 0.0;      // faint self light so the first-person hand reads in the dark
varying vec3 rest;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}
float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	rest = CUSTOM0.xyz;
}

void fragment() {
	float code = COLOR.a;
	vec3 c = COLOR.rgb;
	float rough = 0.6;
	float spec = 0.35;
	float broad = noise(rest * 38.0);
	float fine = noise(rest * 420.0);
	if (code < 0.22) {            // skin: pores and blotches
		c *= 0.88 + 0.16 * noise(rest * 140.0) + 0.08 * fine;
		rough = 0.52 + 0.16 * fine;
		spec = 0.3;
	} else if (code < 0.72) {     // woven cloth with stains
		if (code < 0.47) {
			c = tint * (c.r * 2.0);
		}
		float weave = 0.5 + 0.5 * sin(rest.x * 2100.0 + rest.z * 1500.0) * sin(rest.y * 2100.0);
		c *= 0.82 + 0.12 * weave + 0.14 * fine;
		c *= 0.86 + 0.28 * smoothstep(0.2, 0.8, broad * 0.6 + noise(rest * 11.0) * 0.4);
		rough = 0.92;
		spec = 0.12;
	} else if (code < 0.93) {     // scuffed leather
		c *= 0.8 + 0.4 * noise(rest * 260.0);
		rough = 0.42 + 0.35 * broad;
	} else {                      // hair strands
		float strand = noise(vec3(rest.x * 900.0, rest.y * 170.0, rest.z * 900.0));
		c *= 0.45 + 1.1 * strand;
		rough = 0.92;
		spec = 0.06;
	}
	// vertex colours are authored in sRGB
	ALBEDO = pow(clamp(c, 0.0, 1.0), vec3(1.7));
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = ALBEDO * fill;
}
