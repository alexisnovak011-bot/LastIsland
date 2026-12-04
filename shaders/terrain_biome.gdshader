shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

// Seamless CC0 Poly Haven ground materials, packed for mobile use.
uniform sampler2D coast_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D coast_orm : filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D forest_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D meadow_orm : filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D highlands_orm : filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D swamp_orm : filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D industrial_orm : filter_linear_mipmap, repeat_enable;

varying float biome_value;

void vertex() {
    biome_value = COLOR.r * 5.0;
}

void fragment() {
    // About 4.3 m per tile at 15 repeats across a 64 m chunk.
    vec2 terrain_uv = UV * 15.0;
    float blend_value = 0.0;
    vec3 color_a;
    vec3 color_b;
    vec3 normal_a;
    vec3 normal_b;
    // ORM channels: R = ambient occlusion, G = roughness, B = metallic.
    vec3 orm_a = vec3(1.0, 0.95, 0.0);
    vec3 orm_b = vec3(1.0, 0.95, 0.0);

    if (biome_value < 1.0) {
        blend_value = smoothstep(0.12, 0.88, biome_value);
        color_a = texture(coast_texture, terrain_uv).rgb;
        color_b = texture(forest_texture, terrain_uv).rgb;
        normal_a = texture(coast_normal, terrain_uv).rgb;
        normal_b = texture(forest_normal, terrain_uv).rgb;
        orm_a = texture(coast_orm, terrain_uv).rgb;
    } else if (biome_value < 2.0) {
        blend_value = smoothstep(1.12, 1.88, biome_value);
        color_a = texture(forest_texture, terrain_uv).rgb;
        color_b = texture(meadow_texture, terrain_uv).rgb;
        normal_a = texture(forest_normal, terrain_uv).rgb;
        normal_b = texture(meadow_normal, terrain_uv).rgb;
        orm_b = texture(meadow_orm, terrain_uv).rgb;
    } else if (biome_value < 3.0) {
        blend_value = smoothstep(2.12, 2.88, biome_value);
        color_a = texture(meadow_texture, terrain_uv).rgb;
        color_b = texture(highlands_texture, terrain_uv).rgb;
        normal_a = texture(meadow_normal, terrain_uv).rgb;
        normal_b = texture(highlands_normal, terrain_uv).rgb;
        orm_a = texture(meadow_orm, terrain_uv).rgb;
        orm_b = texture(highlands_orm, terrain_uv).rgb;
    } else if (biome_value < 4.0) {
        blend_value = smoothstep(3.12, 3.88, biome_value);
        color_a = texture(highlands_texture, terrain_uv).rgb;
        color_b = texture(swamp_texture, terrain_uv).rgb;
        normal_a = texture(highlands_normal, terrain_uv).rgb;
        normal_b = texture(swamp_normal, terrain_uv).rgb;
        orm_a = texture(highlands_orm, terrain_uv).rgb;
        orm_b = texture(swamp_orm, terrain_uv).rgb;
    } else {
        blend_value = smoothstep(4.12, 4.88, biome_value);
        color_a = texture(swamp_texture, terrain_uv).rgb;
        color_b = texture(industrial_texture, terrain_uv).rgb;
        normal_a = texture(swamp_normal, terrain_uv).rgb;
        normal_b = texture(industrial_normal, terrain_uv).rgb;
        orm_a = texture(swamp_orm, terrain_uv).rgb;
        orm_b = texture(industrial_orm, terrain_uv).rgb;
    }

    ALBEDO = mix(color_a, color_b, blend_value);
    vec3 tangent_normal = normalize(mix(normal_a * 2.0 - 1.0, normal_b * 2.0 - 1.0, blend_value));
    NORMAL_MAP = tangent_normal * 0.5 + 0.5;
    NORMAL_MAP_DEPTH = 0.85;
    vec3 packed_orm = mix(orm_a, orm_b, blend_value);
    AO = packed_orm.r;
    ROUGHNESS = packed_orm.g;
    METALLIC = packed_orm.b;
}
