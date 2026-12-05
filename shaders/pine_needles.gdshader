shader_type spatial;
render_mode cull_disabled;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
	float height_weight = clamp((VERTEX.y - 4.0) / 12.0, 0.0, 1.0);
	float gust = sin(TIME * 1.1 + VERTEX.x * 0.7 + VERTEX.z * 0.5) * 0.035 * height_weight;
	VERTEX.x += gust;
	VERTEX.z += cos(TIME * 0.9 + VERTEX.z * 0.6) * 0.02 * height_weight;
}

void fragment() {
	vec3 cell = floor(local_position * vec3(8.0, 5.0, 8.0));
	float variation = fract(sin(dot(cell, vec3(17.13, 41.7, 9.2))) * 15731.743);
	ALBEDO = COLOR.rgb * mix(0.91, 1.06, variation);
	ROUGHNESS = 1.0;
}
