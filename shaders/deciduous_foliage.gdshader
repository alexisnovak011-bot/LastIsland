shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

varying vec3 local_position;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 cell = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash31(cell);
	float b = hash31(cell + vec3(1.0, 0.0, 0.0));
	float c = hash31(cell + vec3(0.0, 1.0, 0.0));
	float d = hash31(cell + vec3(1.0, 1.0, 0.0));
	float e = hash31(cell + vec3(0.0, 0.0, 1.0));
	float f1 = hash31(cell + vec3(1.0, 0.0, 1.0));
	float g = hash31(cell + vec3(0.0, 1.0, 1.0));
	float h = hash31(cell + vec3(1.0, 1.0, 1.0));
	float lower = mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
	float upper = mix(mix(e, f1, f.x), mix(g, h, f.x), f.y);
	return mix(lower, upper, f.z);
}

void vertex() {
	local_position = VERTEX;
	float height_weight = clamp((VERTEX.y - 5.0) / 8.0, 0.0, 1.0);
	float sway = sin(TIME * 0.85 + VERTEX.x * 0.34 + VERTEX.z * 0.29);
	VERTEX.x += sway * 0.025 * height_weight;
	VERTEX.z += cos(TIME * 0.72 + VERTEX.z * 0.31 - VERTEX.x * 0.18) * 0.018 * height_weight;
}

void fragment() {
	float broad = noise3(local_position * 2.8);
	float fine = noise3(local_position * 17.0);
	float fleck = hash31(floor(local_position * 42.0));
	float variation = mix(0.82, 1.12, broad);
	variation *= mix(0.92, 1.08, fine);
	variation *= mix(0.96, 1.04, fleck);
	ALBEDO = COLOR.rgb * variation;
	ROUGHNESS = 0.96;
	SPECULAR = 0.08;
	METALLIC = 0.0;
}
