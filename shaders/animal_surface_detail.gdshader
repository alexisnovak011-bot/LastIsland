shader_type spatial;

uniform vec4 base_color : source_color = vec4(1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_albedo_texture = false;
uniform sampler2D normal_texture : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool has_normal_texture = false;
uniform float normal_scale : hint_range(0.0, 2.0) = 1.0;
uniform sampler2D roughness_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_roughness_texture = false;
uniform sampler2D metallic_texture : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform bool has_metallic_texture = false;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.55;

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
	float n000 = hash31(i);
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));
	float x00 = mix(n000, n100, f.x);
	float x10 = mix(n010, n110, f.x);
	float x01 = mix(n001, n101, f.x);
	float x11 = mix(n011, n111, f.x);
	return mix(mix(x00, x10, f.y), mix(x01, x11, f.y), f.z);
}

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	vec4 texel = vec4(1.0);
	if (has_albedo_texture) {
		texel = texture(albedo_texture, UV);
	}
	float broad = noise3(local_position * vec3(5.0, 12.0, 5.0));
	float fine = noise3(local_position * vec3(38.0, 24.0, 38.0));
	float fur_lines = 0.5 + 0.5 * sin(UV.y * 310.0 + UV.x * 23.0 + fine * 5.0);
	float detail = mix(0.90, 1.08, broad) * mix(0.96, 1.04, fine);
	detail *= mix(0.985, 1.015, fur_lines);
	detail = mix(1.0, detail, detail_strength);
	ALBEDO = base_color.rgb * texel.rgb * detail;
	if (has_normal_texture) {
		NORMAL_MAP = texture(normal_texture, UV).rgb;
		NORMAL_MAP_DEPTH = normal_scale;
	}
	ROUGHNESS = roughness_value * (has_roughness_texture ? texture(roughness_texture, UV).r : 1.0);
	METALLIC = metallic_value * (has_metallic_texture ? texture(metallic_texture, UV).r : 1.0);
	ALPHA = base_color.a * texel.a;
}
