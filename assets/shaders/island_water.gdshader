shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;

uniform vec4 deep_color : source_color = vec4(0.018, 0.105, 0.145, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.055, 0.285, 0.315, 1.0);
uniform float wave_scale = 0.045;
uniform float wave_speed = 0.62;

void vertex() {
    float a = VERTEX.x * 0.075 + TIME * wave_speed;
    float b = VERTEX.z * 0.095 - TIME * wave_speed * 0.73;
    float c = (VERTEX.x + VERTEX.z) * 0.12 + TIME * wave_speed * 0.42;
    VERTEX.y += sin(a) * wave_scale;
    VERTEX.y += cos(b) * wave_scale * 0.52;
    VERTEX.y += sin(c) * wave_scale * 0.18;
    NORMAL = normalize(vec3(
        -cos(a) * wave_scale * 0.075 - cos(c) * wave_scale * 0.0216,
        1.0,
        sin(b) * wave_scale * 0.095 * 0.52 - cos(c) * wave_scale * 0.0216
    ));
}

void fragment() {
    float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
    float fresnel = pow(1.0 - facing, 3.2);
    float ripple_a = 0.5 + 0.5 * sin(UV.x * 95.0 + UV.y * 57.0 + TIME * 0.6);
    float ripple_b = 0.5 + 0.5 * sin(UV.x * 41.0 - UV.y * 73.0 - TIME * 0.38);
    float ripple = ripple_a * 0.65 + ripple_b * 0.35;
    float long_wave = 0.5 + 0.5 * sin(UV.x * 17.0 + UV.y * 23.0 + TIME * 0.16);
    float foam_fleck = smoothstep(0.91, 0.985, ripple * 0.72 + long_wave * 0.28);
    vec3 water_color = mix(deep_color.rgb, shallow_color.rgb, clamp(fresnel * 0.72 + ripple * 0.065, 0.0, 1.0));
    // Sparse pale flecks suggest broken highlights and tiny foam patches without
    // expensive screen-space effects or extra texture samplers.
    water_color = mix(water_color, vec3(0.48, 0.62, 0.61), foam_fleck * 0.16);
    water_color *= 0.97 + long_wave * 0.045;
    ALBEDO = water_color;
    ROUGHNESS = mix(0.27, 0.48, foam_fleck);
    METALLIC = 0.035;
    SPECULAR = 0.54;
}
