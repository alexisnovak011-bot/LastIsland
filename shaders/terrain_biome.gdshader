shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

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
    vec3 ground_color;

    if (biome_value < 1.0) {
        float blend_value = smoothstep(0.12, 0.88, biome_value);
        vec3 coast_color = texture(coast_texture, terrain_uv).rgb;
        vec3 forest_color = texture(forest_texture, terrain_uv).rgb;
        ground_color = mix(coast_color, forest_color, blend_value);
    } else if (biome_value < 2.0) {
        float blend_value = smoothstep(1.12, 1.88, biome_value);
        vec3 forest_color = texture(forest_texture, terrain_uv).rgb;
        vec3 meadow_color = texture(meadow_texture, terrain_uv).rgb * vec3(0.78, 1.0, 0.72);
        ground_color = mix(forest_color, meadow_color, blend_value);
    } else if (biome_value < 3.0) {
        float blend_value = smoothstep(2.12, 2.88, biome_value);
        vec3 meadow_color = texture(meadow_texture, terrain_uv).rgb * vec3(0.78, 1.0, 0.72);
        vec3 highlands_color = texture(highlands_texture, terrain_uv).rgb;
        ground_color = mix(meadow_color, highlands_color, blend_value);
    } else if (biome_value < 4.0) {
        float blend_value = smoothstep(3.12, 3.88, biome_value);
        vec3 highlands_color = texture(highlands_texture, terrain_uv).rgb;
        vec3 swamp_color = texture(swamp_texture, terrain_uv).rgb * vec3(0.55, 0.72, 0.48);
        ground_color = mix(highlands_color, swamp_color, blend_value);
    } else {
        float blend_value = smoothstep(4.12, 4.88, biome_value);
        vec3 swamp_color = texture(swamp_texture, terrain_uv).rgb * vec3(0.55, 0.72, 0.48);
        vec3 industrial_color = texture(industrial_texture, terrain_uv).rgb;
        ground_color = mix(swamp_color, industrial_color, blend_value);
    }

    ALBEDO = ground_color;
    ROUGHNESS = 0.96;
}
