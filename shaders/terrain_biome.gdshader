shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// 12 samplers total (6 albedo + 6 normal), within common mobile GPU limits.
uniform sampler2D coast_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_normal : hint_normal, filter_linear_mipmap, repeat_enable;

varying float biome_value;

void vertex() {
    biome_value = COLOR.r * 5.0;
}

void fragment() {
    vec2 terrain_uv = UV * 15.0;
    float blend_value = 0.0;
    float roughness_a = 0.92;
    float roughness_b = 0.92;
    vec3 color_a;
    vec3 color_b;
    vec3 normal_a;
    vec3 normal_b;

    if (biome_value < 1.0) {
        blend_value = smoothstep(0.12, 0.88, biome_value);
        color_a = texture(coast_texture, terrain_uv).rgb;
        color_b = texture(forest_texture, terrain_uv).rgb;
        normal_a = texture(coast_normal, terrain_uv).rgb;
        normal_b = texture(forest_normal, terrain_uv).rgb;
        roughness_a = 0.86;
        roughness_b = 0.96;
    } else if (biome_value < 2.0) {
        blend_value = smoothstep(1.12, 1.88, biome_value);
        color_a = texture(forest_texture, terrain_uv).rgb;
        color_b = texture(meadow_texture, terrain_uv).rgb;
        normal_a = texture(forest_normal, terrain_uv).rgb;
        normal_b = texture(meadow_normal, terrain_uv).rgb;
        roughness_a = 0.96;
        roughness_b = 0.94;
    } else if (biome_value < 3.0) {
        blend_value = smoothstep(2.12, 2.88, biome_value);
        color_a = texture(meadow_texture, terrain_uv).rgb;
        color_b = texture(highlands_texture, terrain_uv).rgb;
        normal_a = texture(meadow_normal, terrain_uv).rgb;
        normal_b = texture(highlands_normal, terrain_uv).rgb;
        roughness_a = 0.94;
        roughness_b = 0.90;
    } else if (biome_value < 4.0) {
        blend_value = smoothstep(3.12, 3.88, biome_value);
        color_a = texture(highlands_texture, terrain_uv).rgb;
        color_b = texture(swamp_texture, terrain_uv).rgb;
        normal_a = texture(highlands_normal, terrain_uv).rgb;
        normal_b = texture(swamp_normal, terrain_uv).rgb;
        roughness_a = 0.90;
        roughness_b = 0.82;
    } else {
        blend_value = smoothstep(4.12, 4.88, biome_value);
        color_a = texture(swamp_texture, terrain_uv).rgb;
        color_b = texture(industrial_texture, terrain_uv).rgb;
        normal_a = texture(swamp_normal, terrain_uv).rgb;
        normal_b = texture(industrial_normal, terrain_uv).rgb;
        roughness_a = 0.82;
        roughness_b = 0.95;
    }

    ALBEDO = mix(color_a, color_b, blend_value);
    vec3 blended_normal = normalize(mix(normal_a * 2.0 - 1.0, normal_b * 2.0 - 1.0, blend_value));
    NORMAL_MAP = blended_normal * 0.5 + 0.5;
    NORMAL_MAP_DEPTH = 0.65;
    AO = 1.0;
    ROUGHNESS = mix(roughness_a, roughness_b, blend_value);
    METALLIC = 0.0;
}
