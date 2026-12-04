shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D coast_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_texture : source_color, filter_linear_mipmap, repeat_enable;

varying float biome_value;
varying float season_value;

void vertex() {
    biome_value = COLOR.r * 5.0;
    season_value = COLOR.g * 3.0;
}

vec3 sample_biome(float biome, vec2 uv) {
    if (biome < 0.5) {
        return texture(coast_texture, uv).rgb;
    } else if (biome < 1.5) {
        return texture(forest_texture, uv).rgb;
    } else if (biome < 2.5) {
        return texture(meadow_texture, uv).rgb;
    } else if (biome < 3.5) {
        return texture(highlands_texture, uv).rgb;
    } else if (biome < 4.5) {
        return texture(swamp_texture, uv).rgb;
    }
    return texture(industrial_texture, uv).rgb;
}

void fragment() {
    vec2 terrain_uv = UV * 15.0;
    // Blend only around the five biome borders. This removes hard pixel-like
    // transitions while keeping the six source materials and mobile sampler cost.
    float nearest_border = floor(biome_value) + 0.5;
    float blend = smoothstep(nearest_border - 0.22, nearest_border + 0.22, biome_value);
    float lower_biome = floor(biome_value);
    float upper_biome = min(lower_biome + 1.0, 5.0);
    vec3 lower_color = sample_biome(lower_biome, terrain_uv);
    vec3 upper_color = sample_biome(upper_biome, terrain_uv);
    vec3 terrain_color = mix(lower_color, upper_color, blend);

    vec3 seasonal_tint = vec3(1.0);
    if (season_value < 0.5) {
        float snow_noise = fract(sin(dot(floor(terrain_uv * 0.65), vec2(127.1, 311.7))) * 43758.5453);
        float snow_cover = 0.58 + snow_noise * 0.24;
        terrain_color = mix(terrain_color, vec3(0.79, 0.85, 0.91), snow_cover);
        seasonal_tint = vec3(0.94, 0.98, 1.08);
    } else if (season_value < 1.5) {
        seasonal_tint = vec3(0.94, 1.08, 0.88);
    } else if (season_value < 2.5) {
        seasonal_tint = vec3(1.02, 1.06, 0.90);
    } else {
        seasonal_tint = vec3(1.12, 0.88, 0.68);
    }
    ALBEDO = terrain_color * seasonal_tint;
    ROUGHNESS = 0.96;
    METALLIC = 0.0;
}
