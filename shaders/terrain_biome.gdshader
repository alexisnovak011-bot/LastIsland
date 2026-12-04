shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Six terrain albedo maps are shared by all streamed chunks.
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

void fragment() {
    vec2 terrain_uv = UV * 15.0;
    vec3 terrain_color;
    if (biome_value < 0.5) {
        terrain_color = texture(coast_texture, terrain_uv).rgb;
    } else if (biome_value < 1.5) {
        terrain_color = texture(forest_texture, terrain_uv).rgb;
    } else if (biome_value < 2.5) {
        terrain_color = texture(meadow_texture, terrain_uv).rgb;
    } else if (biome_value < 3.5) {
        terrain_color = texture(highlands_texture, terrain_uv).rgb;
    } else if (biome_value < 4.5) {
        terrain_color = texture(swamp_texture, terrain_uv).rgb;
    } else {
        terrain_color = texture(industrial_texture, terrain_uv).rgb;
    }

    // Seasonal appearance is encoded per vertex; no extra texture samplers.
    vec3 seasonal_tint = vec3(1.0);
    if (season_value < 0.5) {
        float snow_noise = fract(sin(dot(floor(terrain_uv * 0.65), vec2(127.1, 311.7))) * 43758.5453);
        float snow_cover = 0.58 + snow_noise * 0.24;
        terrain_color = mix(terrain_color, vec3(0.79, 0.85, 0.91), snow_cover);
        seasonal_tint = vec3(0.94, 0.98, 1.08); // winter snow
    } else if (season_value < 1.5) {
        seasonal_tint = vec3(0.94, 1.08, 0.88); // spring
    } else if (season_value < 2.5) {
        seasonal_tint = vec3(1.02, 1.06, 0.90); // summer
    } else {
        seasonal_tint = vec3(1.12, 0.88, 0.68); // autumn
    }
    ALBEDO = terrain_color * seasonal_tint;
    ROUGHNESS = 0.96;
    METALLIC = 0.0;
}
