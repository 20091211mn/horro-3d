shader_type spatial;
// Wet, dead skin. Mapped with the rest-pose position so it sticks to the skinned mesh.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform float tiling = 2.3;

varying vec3 rest_pos;
varying vec3 rest_nrm;
varying vec3 occl;

void vertex() {
	rest_pos = CUSTOM0.xyz;
	rest_nrm = CUSTOM1.xyz;
	occl = COLOR.rgb;
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(normalize(rest_nrm)), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 base = tri(albedo_tex, rest_pos * tiling, w).rgb;
	vec3 fine = tri(albedo_tex, rest_pos * tiling * 3.7 + 0.31, w).rgb;
	float lum = dot(fine, vec3(0.33)) + dot(base, vec3(0.33)) * 0.6;
	// bump from screen-space derivatives of the detail height
	vec3 dpx = dFdx(VERTEX);
	vec3 dpy = dFdy(VERTEX);
	vec3 r1 = cross(dpy, NORMAL);
	vec3 r2 = cross(NORMAL, dpx);
	float det = dot(dpx, r1);
	vec3 grad = sign(det) * (dFdx(lum) * r1 + dFdy(lum) * r2);
	NORMAL = normalize(abs(det) * NORMAL - grad * 0.012);
	ALBEDO = base * (0.65 + fine * 1.1) * occl * 0.9;
	vec3 rp = rest_pos * tiling;
	float rg = texture(rough_tex, rp.zy).r * w.x + texture(rough_tex, rp.xz).r * w.y + texture(rough_tex, rp.xy).r * w.z;
	ROUGHNESS = clamp(rg * 0.9, 0.18, 1.0);
	SPECULAR = 0.42 * occl.r;
	AO = occl.r;
	AO_LIGHT_AFFECT = 0.35;
	RIM = 0.15;
	RIM_TINT = 0.7;
}
