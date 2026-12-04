shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_disabled;

uniform sampler2D ground_albedo : source_color, repeat_enable;
uniform sampler2D ground_normal : repeat_enable;
uniform sampler2D ground_roughness : repeat_enable;
uniform sampler2D sand_albedo : source_color, repeat_enable;
uniform sampler2D sand_normal : repeat_enable;
uniform sampler2D sand_roughness : repeat_enable;
uniform float texture_tiling = 15.0;
uniform float normal_strength : hint_range(0.0, 1.0) = 0.58;

void fragment() {
    vec2 tiled_uv = UV * texture_tiling;
    float beach_mask = smoothstep(0.08, 0.88, COLOR.a);
    vec3 soil_color = texture(ground_albedo, tiled_uv).rgb * COLOR.rgb;
    vec3 beach_color = texture(sand_albedo, tiled_uv).rgb * vec3(1.05, 0.99, 0.88);
    ALBEDO = mix(soil_color, beach_color, beach_mask);
    vec3 soil_normal = texture(ground_normal, tiled_uv).rgb;
    vec3 beach_normal = texture(sand_normal, tiled_uv).rgb;
    NORMAL_MAP = mix(soil_normal, beach_normal, beach_mask);
    NORMAL_MAP_DEPTH = normal_strength;
    ROUGHNESS = mix(texture(ground_roughness, tiled_uv).r, texture(sand_roughness, tiled_uv).r, beach_mask);
    METALLIC = 0.0;
}
