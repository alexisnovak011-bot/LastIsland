shader_type spatial;

uniform sampler2D bark_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D bark_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;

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
}

void fragment() {
	vec3 p = local_position;
	vec2 bark_uv = UV * vec2(1.0, 3.2);
	vec3 tex_color = texture(bark_albedo, bark_uv).rgb;
	float broad_grain = noise3(p * vec3(5.0, 2.0, 5.0));
	float fine_grain = noise3(p * vec3(34.0, 7.0, 34.0));
	float vertical_ridges = 0.5 + 0.5 * sin(p.y * 19.0 + sin(p.x * 8.0 + p.z * 7.0) * 1.8);
	float grooves = smoothstep(0.35, 0.88, vertical_ridges);
	float flecks = noise3(p * vec3(76.0, 18.0, 76.0));
	float variation = mix(0.72, 1.08, grooves);
	variation *= mix(0.84, 1.13, fine_grain);
	variation *= mix(0.92, 1.08, broad_grain);
	variation *= mix(0.94, 1.06, flecks);
	ALBEDO = mix(tex_color, COLOR.rgb, 0.42) * variation;
	NORMAL_MAP = texture(bark_normal, bark_uv).rgb;
	NORMAL_MAP_DEPTH = 0.34;
	ROUGHNESS = texture(bark_roughness, bark_uv).r;
	SPECULAR = 0.18;
}
