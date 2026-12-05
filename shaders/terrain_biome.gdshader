shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D coast_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.48;

uniform float detail_strength : hint_range(0.0, 1.0) = 0.8;
uniform float weather_wetness : hint_range(0.0, 1.0) = 0.0;

varying float biome_value;
varying float season_value;
varying vec3 world_normal;

float hash_noise(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float value_noise(vec2 p) {
    vec2 cell = floor(p);
    vec2 local = fract(p);
    local = local * local * (3.0 - 2.0 * local);
    float a = hash_noise(cell);
    float b = hash_noise(cell + vec2(1.0, 0.0));
    float c = hash_noise(cell + vec2(0.0, 1.0));
    float d = hash_noise(cell + vec2(1.0, 1.0));
    return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

void vertex() {
    biome_value = COLOR.r * 5.0;
    season_value = COLOR.g * 3.0;
    world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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

vec3 sample_biome_normal(float biome, vec2 uv) {
    if (biome < 0.5) {
        return texture(coast_normal, uv).rgb;
    } else if (biome < 1.5) {
        return texture(forest_normal, uv).rgb;
    } else if (biome < 2.5) {
        return texture(meadow_normal, uv).rgb;
    } else if (biome < 3.5) {
        return texture(highlands_normal, uv).rgb;
    } else if (biome < 4.5) {
        return texture(swamp_normal, uv).rgb;
    }
    return texture(industrial_normal, uv).rgb;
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
    vec3 lower_normal = sample_biome_normal(lower_biome, terrain_uv);
    vec3 upper_normal = sample_biome_normal(upper_biome, terrain_uv);
    vec3 terrain_normal = normalize(mix(lower_normal, upper_normal, blend) * 2.0 - 1.0);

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
    // Two inexpensive procedural noise scales break up the flat, repeated look
    // without adding texture samplers or changing the terrain mesh/collision.
    float broad_detail = value_noise(UV * 26.0);
    float fine_detail = value_noise(UV * 180.0);
    float micro_detail = value_noise(UV * 420.0);
    float surface_variation = (broad_detail - 0.5) * 0.13
        + (fine_detail - 0.5) * 0.055
        + (micro_detail - 0.5) * 0.025;
    terrain_color *= 1.0 + surface_variation * detail_strength;

    // Gently darken steep faces and expose a muted mineral tone on cliffs.
    float slope = 1.0 - clamp(world_normal.y, 0.0, 1.0);
    float slope_mask = smoothstep(0.24, 0.82, slope);
    vec3 stone_tint = vec3(0.43, 0.44, 0.40);
    terrain_color = mix(terrain_color, terrain_color * stone_tint, slope_mask * 0.20);

    // Natural ground breakup: grass tufts, bare soil and small mineral patches.
    float patch_noise = value_noise(UV * 58.0 + vec2(13.7, 4.2));
    float fine_grain = value_noise(UV * 310.0 + vec2(7.1, 19.3));
    float forest_weight = 1.0 - smoothstep(0.55, 1.45, abs(biome_value - 1.0));
    float meadow_weight = 1.0 - smoothstep(0.55, 1.45, abs(biome_value - 2.0));
    float highland_weight = 1.0 - smoothstep(0.55, 1.45, abs(biome_value - 3.0));
    float swamp_weight = 1.0 - smoothstep(0.55, 1.45, abs(biome_value - 4.0));
    float green_mottling = (patch_noise - 0.5) * (forest_weight * 0.10 + meadow_weight * 0.14);
    float exposed_soil = smoothstep(0.57, 0.78, patch_noise) * (forest_weight + meadow_weight) * 0.10;
    vec3 soil_tint = vec3(0.72, 0.62, 0.46);
    terrain_color *= 1.0 + green_mottling - exposed_soil;
    terrain_color = mix(terrain_color, terrain_color * soil_tint, exposed_soil * 0.55);
    terrain_color = mix(terrain_color, terrain_color * vec3(0.78, 0.80, 0.78), slope_mask * highland_weight * 0.12);
    terrain_color *= 1.0 + (fine_grain - 0.5) * 0.045;

    // Damp swamp soil catches a restrained highlight; rain adds a subtle film
    // to exposed ground without turning every biome into a mirror.
    float ground_roughness = mix(0.97, 0.70, swamp_weight);
    ground_roughness -= (broad_detail - 0.5) * 0.10;
    ground_roughness += slope_mask * 0.08;
    float snow_mask = 1.0 - smoothstep(0.10, 0.65, season_value);
    float exposed_wetness = weather_wetness * (1.0 - slope_mask * 0.72) * snow_mask;
    terrain_color *= 1.0 - exposed_wetness * 0.105;
    ground_roughness = mix(ground_roughness, 0.43, exposed_wetness * 0.72);

    ALBEDO = terrain_color * seasonal_tint;
    NORMAL_MAP = normalize(mix(vec3(0.0, 0.0, 1.0), terrain_normal, normal_strength)) * 0.5 + 0.5;
    NORMAL_MAP_DEPTH = normal_strength;
    ROUGHNESS = clamp(ground_roughness, 0.62, 1.0);
    SPECULAR = mix(0.12, 0.32, swamp_weight) + exposed_wetness * 0.24;
    METALLIC = 0.0;
}
