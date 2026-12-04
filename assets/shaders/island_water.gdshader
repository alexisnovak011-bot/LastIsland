shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 deep_color : source_color = vec4(0.018, 0.105, 0.145, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.055, 0.285, 0.315, 1.0);
uniform float wave_scale = 0.055;
uniform float wave_speed = 0.72;

void vertex() {
    float a = VERTEX.x * 0.075 + TIME * wave_speed;
    float b = VERTEX.z * 0.095 - TIME * wave_speed * 0.73;
    VERTEX.y += sin(a) * wave_scale + cos(b) * wave_scale * 0.62;
    NORMAL = normalize(vec3(-cos(a) * wave_scale * 0.075, 1.0, sin(b) * wave_scale * 0.095 * 0.62));
}

void fragment() {
    float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
    float ripple = 0.5 + 0.5 * sin(UV.x * 95.0 + UV.y * 57.0 + TIME * 0.6);
    vec3 water = mix(deep_color.rgb, shallow_color.rgb, clamp(fresnel * 0.72 + ripple * 0.08, 0.0, 1.0));
    ALBEDO = water;
    ROUGHNESS = 0.24;
    METALLIC = 0.16;
    SPECULAR = 0.72;
}
