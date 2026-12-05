shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

void vertex() {
    float phase = INSTANCE_CUSTOM.r * 6.28318;
    float height_mask = clamp(VERTEX.y, 0.0, 1.0);
    float broad_gust = sin(TIME * 0.42 + phase * 0.31) * 0.035;
    float fine_sway = sin(TIME * 1.35 + phase + VERTEX.x * 2.4) * 0.055;
    float cross_sway = cos(TIME * 0.91 + phase * 0.73 + VERTEX.z * 2.0) * 0.018;
    VERTEX.x += (broad_gust + fine_sway) * height_mask;
    VERTEX.z += cross_sway * height_mask;
}

void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = 1.0;
    METALLIC = 0.0;
}
