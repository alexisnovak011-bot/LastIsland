shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Mobile terrain path: one albedo sample per pixel, no six normal-map samples.
uniform sampler2D coast_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_texture : source_color, filter_linear_mipmap, repeat_enable;

varying float biome_value;

void vertex() {
    biome_value = COLOR.r * 5.0;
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
    ALBEDO = terrain_color;
    ROUGHNESS = 0.96;
    METALLIC = 0.0;
}
