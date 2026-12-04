shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

void vertex() {
    float phase = INSTANCE_CUSTOM.r * 6.28318;
    float sway = sin(TIME * 1.35 + phase + VERTEX.x * 2.4) * 0.075;
    VERTEX.x += sway * VERTEX.y;
}

void fragment() {
    ALBEDO = COLOR.rgb;
    ROUGHNESS = 1.0;
    METALLIC = 0.0;
}
