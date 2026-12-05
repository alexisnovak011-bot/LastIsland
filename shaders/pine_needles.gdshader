shader_type spatial;
render_mode cull_disabled;

uniform sampler2D foliage_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D foliage_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;

varying vec3 local_position;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float noise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash31(i), hash31(i + vec3(1.0, 0.0, 0.0)), f.x);
	float b = mix(hash31(i + vec3(0.0, 1.0, 0.0)), hash31(i + vec3(1.0, 1.0, 0.0)), f.x);
	float c = mix(hash31(i + vec3(0.0, 0.0, 1.0)), hash31(i + vec3(1.0, 0.0, 1.0)), f.x);
	float d = mix(hash31(i + vec3(0.0, 1.0, 1.0)), hash31(i + vec3(1.0, 1.0, 1.0)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

void vertex() {
	local_position = VERTEX;
	float height_weight = clamp((VERTEX.y - 4.0) / 12.0, 0.0, 1.0);
	float gust = sin(TIME * 1.1 + VERTEX.x * 0.7 + VERTEX.z * 0.5) * 0.035 * height_weight;
	VERTEX.x += gust;
	VERTEX.z += cos(TIME * 0.9 + VERTEX.z * 0.6) * 0.02 * height_weight;
}

void fragment() {
	vec3 p = local_position;
	vec2 leaf_uv = UV * vec2(2.0, 1.4);
	vec3 tex_color = texture(foliage_albedo, leaf_uv).rgb;
	float broad = noise3(p * vec3(3.0, 4.0, 3.0));
	float fine = noise3(p * vec3(32.0, 24.0, 32.0));
	float needle_ridges = 0.5 + 0.5 * sin((p.x + p.z) * 48.0 + p.y * 17.0);
	float flecks = hash31(floor(p * vec3(92.0, 68.0, 92.0)));
	float variation = mix(0.78, 1.12, broad);
	variation *= mix(0.88, 1.10, fine);
	variation *= mix(0.93, 1.08, needle_ridges);
	variation *= mix(0.94, 1.07, flecks);
	ALBEDO = mix(tex_color, COLOR.rgb, 0.72) * variation;
	SPECULAR = 0.12;
	NORMAL_MAP = texture(foliage_normal, leaf_uv).rgb;
	NORMAL_MAP_DEPTH = 0.22;
	ROUGHNESS = texture(foliage_roughness, leaf_uv).r;
}
