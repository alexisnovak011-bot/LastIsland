shader_type spatial;

varying vec3 local_position;

void vertex() {
	local_position = VERTEX;
}

void fragment() {
	float grain_wave = sin(local_position.x * 42.0 + local_position.z * 37.0 + sin(local_position.y * 3.0) * 1.6);
	float grooves = smoothstep(0.62, 0.96, grain_wave);
	vec3 cell = floor(local_position * vec3(26.0, 5.0, 26.0));
	float fleck = fract(sin(dot(cell, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	float variation = mix(0.78, 1.10, grooves) * mix(0.92, 1.05, fleck);
	ALBEDO = COLOR.rgb * variation;
	ROUGHNESS = 0.97;
}
