extends Node3D

const AMBIENT_WIND: AudioStream = preload("res://assets/audio/ambient_wind.wav")
const RAIN_LOOP: AudioStream = preload("res://assets/audio/rain_loop.wav")
const SAND_WIND: AudioStream = preload("res://assets/audio/sand_wind.wav")
const THUNDER: AudioStream = preload("res://assets/audio/thunder.wav")

var world: Node3D
var weather_clock: float = 0.0
var weather_duration: float = 240.0
var weather_index: int = 0
var weather_names: Array[String] = ["Ясно", "Дождь", "Песчаная мгла", "Густой туман", "Гроза"]
var ambience: AudioStreamPlayer
var weather_audio: AudioStreamPlayer
var thunder_player: AudioStreamPlayer
var rain_particles: GPUParticles3D
var dust_particles: GPUParticles3D
var rain_process_material: ParticleProcessMaterial
var dust_process_material: ParticleProcessMaterial
var lightning: OmniLight3D
var post_layer: CanvasLayer
var weather_label: Label
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var lightning_clock: float = 0.0
var lightning_flash: float = 0.0
var weather_cloudiness: float = 0.0
var weather_cloudiness_target: float = 0.0
var target_fog_density: float = 0.0019
var target_fog_color: Color = Color(0.43, 0.48, 0.49)
var target_contrast: float = 1.08
var ambience_target_db: float = -21.0
var weather_audio_target_db: float = -60.0
var particle_scale: float = 1.0
var cloud_multimesh_instance: MultiMeshInstance3D
var cloud_material: StandardMaterial3D
var puddle_root: Node3D
var puddles: Array[MeshInstance3D] = []
var puddle_material: ShaderMaterial
var puddle_rng: RandomNumberGenerator = RandomNumberGenerator.new()
var puddle_recenter_clock: float = 0.0
var puddle_wetness: float = 0.0
var puddle_target: float = 0.0
var cloud_drift_clock: float = 0.0
var terrain_wetness_clock: float = 0.0

func setup(world_node: Node3D) -> void:
    world = world_node
    rng.randomize()
    particle_scale = 0.55 if OS.has_feature("mobile") else 1.0
    _create_audio()
    _create_weather_particles()
    _create_clouds()
    _create_puddles()
    _create_lightning()
    _create_post_fx()
    _apply_weather(0)

func _process(delta: float) -> void:
    weather_clock += delta
    if weather_clock >= weather_duration:
        weather_clock = 0.0
        var weighted_weather: Array[int] = [0, 0, 0, 1, 1, 2, 3, 4]
        var next_weather: int = weighted_weather[rng.randi_range(0, weighted_weather.size() - 1)]
        if next_weather == weather_index:
            next_weather = (next_weather + 1) % weather_names.size()
        _apply_weather(next_weather)
        weather_duration = rng.randf_range(210.0, 390.0)
    var blend: float = 1.0 - exp(-delta * 0.24)
    weather_cloudiness = lerpf(weather_cloudiness, weather_cloudiness_target, blend)
    if is_instance_valid(cloud_material):
        cloud_material.albedo_color = Color(0.72, 0.76, 0.79, 0.045 + weather_cloudiness * 0.50)
    cloud_drift_clock += delta
    if is_instance_valid(rain_process_material):
        rain_process_material.direction = Vector3(-0.08 + sin(cloud_drift_clock * 0.17) * 0.20, -1.0, cos(cloud_drift_clock * 0.13) * 0.14)
    if is_instance_valid(dust_process_material):
        dust_process_material.direction = Vector3(1.0, 0.06, 0.2 + sin(cloud_drift_clock * 0.08) * 0.35)
    if is_instance_valid(cloud_multimesh_instance):
        cloud_multimesh_instance.position = Vector3(
            sin(cloud_drift_clock * 0.012) * 5.0,
            sin(cloud_drift_clock * 0.006) * 0.7,
            cos(cloud_drift_clock * 0.009) * 4.0
        )
    if puddle_target > puddle_wetness:
        puddle_wetness = move_toward(puddle_wetness, puddle_target, delta * 0.34)
    else:
        puddle_wetness = maxf(0.0, puddle_wetness - delta * 0.010)
    if is_instance_valid(puddle_material):
        puddle_material.set_shader_parameter("wetness", puddle_wetness)
    terrain_wetness_clock -= delta
    if terrain_wetness_clock <= 0.0 and is_instance_valid(world):
        terrain_wetness_clock = 0.35
        var terrain_streamer: Node = world.get_node_or_null("IslandChunkStreamer")
        if terrain_streamer != null and terrain_streamer.has_method("set_weather_wetness"):
            terrain_streamer.call("set_weather_wetness", puddle_wetness)
    for puddle in puddles:
        if is_instance_valid(puddle):
            puddle.visible = puddle_wetness > 0.008
    _update_puddle_positions(delta)
    if is_instance_valid(world):
        var env_node: WorldEnvironment = world.get_node_or_null("WorldEnvironment") as WorldEnvironment
        if env_node != null and env_node.environment != null:
            var environment: Environment = env_node.environment
            environment.fog_density = lerpf(environment.fog_density, target_fog_density, blend)
            environment.fog_light_color = environment.fog_light_color.lerp(target_fog_color, blend)
            environment.adjustment_contrast = lerpf(environment.adjustment_contrast, target_contrast, blend)
    ambience.volume_db = lerpf(ambience.volume_db, ambience_target_db, blend)
    weather_audio.volume_db = lerpf(weather_audio.volume_db, weather_audio_target_db, blend)
    if weather_index == 4:
        lightning_clock -= delta
        if lightning_clock <= 0.0:
            lightning_clock = rng.randf_range(12.0, 28.0)
            if rng.randf() > 0.35:
                _flash_lightning()
    if lightning_flash > 0.0:
        lightning_flash = maxf(0.0, lightning_flash - delta)
        if lightning_flash > 0.22:
            lightning.light_energy = 6.5
        elif lightning_flash > 0.12:
            lightning.light_energy = 0.0
        elif lightning_flash > 0.055:
            lightning.light_energy = 3.8
        else:
            lightning.light_energy = 0.0
    if is_instance_valid(weather_label):
        weather_label.text = weather_names[weather_index].to_upper()

func _create_audio() -> void:
    ambience = AudioStreamPlayer.new()
    ambience.stream = AMBIENT_WIND
    ambience.volume_db = -60.0
    ambience_target_db = -20.0
    ambience.bus = "Ambience"
    add_child(ambience)
    ambience.finished.connect(_restart_ambience)
    ambience.play()
    weather_audio = AudioStreamPlayer.new()
    weather_audio.bus = "Ambience"
    weather_audio.volume_db = -60.0
    weather_audio.finished.connect(_restart_weather_audio)
    add_child(weather_audio)
    thunder_player = AudioStreamPlayer.new()
    thunder_player.bus = "Ambience"
    thunder_player.stream = THUNDER
    thunder_player.volume_db = -8.0
    add_child(thunder_player)

func _restart_ambience() -> void:
    if is_instance_valid(ambience):
        ambience.play()

func _restart_weather_audio() -> void:
    if is_instance_valid(weather_audio) and weather_audio.stream != null:
        weather_audio.play()

func _create_weather_particles() -> void:
    rain_particles = GPUParticles3D.new()
    rain_particles.name = "RainParticles"
    rain_particles.amount = int(150.0 * particle_scale)
    rain_particles.lifetime = 1.25
    rain_particles.visibility_aabb = AABB(Vector3(-24, -10, -24), Vector3(48, 30, 48))
    var rain_process: ParticleProcessMaterial = ParticleProcessMaterial.new()
    rain_process_material = rain_process
    rain_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    rain_process.emission_box_extents = Vector3(18, 8, 18)
    rain_process.direction = Vector3(-0.08, -1.0, 0.02)
    rain_process.spread = 4.0
    rain_process.initial_velocity_min = 17.0
    rain_process.initial_velocity_max = 23.0
    rain_process.gravity = Vector3(0, -4.0, 0)
    rain_process.scale_min = 0.025
    rain_process.scale_max = 0.045
    rain_process.color = Color(0.68, 0.75, 0.82, 0.48)
    rain_particles.process_material = rain_process
    var rain_mesh: SphereMesh = SphereMesh.new()
    rain_mesh.radius = 0.012
    rain_mesh.height = 0.20
    var rain_material: StandardMaterial3D = StandardMaterial3D.new()
    rain_material.albedo_color = Color(0.56, 0.68, 0.8, 0.48)
    rain_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    rain_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    rain_mesh.material = rain_material
    rain_particles.draw_pass_1 = rain_mesh
    rain_particles.position = Vector3(0, 7, 0)
    rain_particles.emitting = false
    add_child(rain_particles)

    dust_particles = GPUParticles3D.new()
    dust_particles.name = "WindblownDust"
    dust_particles.amount = int(32.0 * particle_scale)
    dust_particles.lifetime = 4.5
    dust_particles.visibility_aabb = AABB(Vector3(-35, -8, -35), Vector3(70, 24, 70))
    var dust_process: ParticleProcessMaterial = ParticleProcessMaterial.new()
    dust_process_material = dust_process
    dust_process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
    dust_process.emission_box_extents = Vector3(24, 8, 24)
    dust_process.direction = Vector3(1.0, 0.06, 0.2)
    dust_process.spread = 24.0
    dust_process.initial_velocity_min = 0.6
    dust_process.initial_velocity_max = 2.2
    dust_process.gravity = Vector3(0, -0.05, 0)
    dust_process.scale_min = 0.025
    dust_process.scale_max = 0.11
    dust_process.color = Color(0.57, 0.48, 0.35, 0.35)
    dust_particles.process_material = dust_process
    var dust_mesh: SphereMesh = SphereMesh.new()
    dust_mesh.radius = 0.07
    dust_mesh.height = 0.14
    var dust_material: StandardMaterial3D = StandardMaterial3D.new()
    dust_material.albedo_color = Color(0.58, 0.48, 0.34, 0.3)
    dust_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    dust_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    dust_mesh.material = dust_material
    dust_particles.draw_pass_1 = dust_mesh
    dust_particles.position.y = 1.4
    dust_particles.emitting = true
    add_child(dust_particles)


func _create_clouds() -> void:
    # One MultiMesh keeps the cloud field to a single draw call on mobile.
    var cloud_mesh: SphereMesh = SphereMesh.new()
    cloud_mesh.radius = 1.0
    cloud_mesh.height = 2.0
    cloud_mesh.radial_segments = 12
    cloud_mesh.rings = 6
    cloud_material = StandardMaterial3D.new()
    cloud_material.albedo_color = Color(0.72, 0.76, 0.79, 0.085)
    cloud_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    cloud_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
    cloud_material.roughness = 1.0
    cloud_material.cull_mode = BaseMaterial3D.CULL_DISABLED
    cloud_mesh.material = cloud_material
    var cloud_multimesh: MultiMesh = MultiMesh.new()
    cloud_multimesh.transform_format = MultiMesh.TRANSFORM_3D
    cloud_multimesh.mesh = cloud_mesh
    cloud_multimesh.instance_count = 36
    var cloud_rng: RandomNumberGenerator = RandomNumberGenerator.new()
    cloud_rng.randomize()
    var instance_index: int = 0
    for cluster_index in range(12):
        var center_x: float = cloud_rng.randf_range(-92.0, 92.0)
        var center_z: float = cloud_rng.randf_range(-92.0, 92.0)
        var center_y: float = cloud_rng.randf_range(43.0, 57.0)
        for lobe_index in range(3):
            var cloud_position := Vector3(
                center_x + cloud_rng.randf_range(-8.0, 8.0),
                center_y + cloud_rng.randf_range(-1.5, 1.5),
                center_z + cloud_rng.randf_range(-7.0, 7.0)
            )
            var cloud_scale := Vector3(
                cloud_rng.randf_range(7.0, 13.0),
                cloud_rng.randf_range(2.2, 3.8),
                cloud_rng.randf_range(5.5, 9.0)
            )
            cloud_multimesh.set_instance_transform(
                instance_index,
                Transform3D(Basis.from_scale(cloud_scale), cloud_position)
            )
            instance_index += 1
    cloud_multimesh_instance = MultiMeshInstance3D.new()
    cloud_multimesh_instance.name = "LowCostWeatherClouds"
    cloud_multimesh_instance.multimesh = cloud_multimesh
    cloud_multimesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(cloud_multimesh_instance)


func _create_puddles() -> void:
    # Small pooled ground patches: no physics bodies and no real-time reflections.
    puddle_root = Node3D.new()
    puddle_root.name = "RainPuddlePool"
    world.add_child(puddle_root)
    var puddle_mesh: PlaneMesh = PlaneMesh.new()
    puddle_mesh.size = Vector2(1.0, 1.0)
    var puddle_shader: Shader = Shader.new()
    puddle_shader.code = """
shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
void fragment() {
    vec2 p = (UV - vec2(0.5)) * 2.0;
    float radial = length(p * vec2(1.0, 0.78));
    float edge = 1.0 - smoothstep(0.68, 1.0, radial);
    float breakup = 0.90 + 0.10 * sin(UV.x * 31.0 + sin(UV.y * 19.0));
    ALBEDO = vec3(0.075, 0.105, 0.12);
    METALLIC = 0.12;
    ROUGHNESS = 0.22;
    SPECULAR = 0.72;
    ALPHA = edge * breakup * wetness * 0.66;
}
"""
    puddle_material = ShaderMaterial.new()
    puddle_material.shader = puddle_shader
    puddle_material.set_shader_parameter("wetness", 0.0)
    puddle_mesh.material = puddle_material
    puddle_rng.randomize()
    for puddle_index in range(14):
        var puddle: MeshInstance3D = MeshInstance3D.new()
        puddle.name = "RainPuddle_%02d" % puddle_index
        puddle.mesh = puddle_mesh
        puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        puddle.visible = false
        puddle_root.add_child(puddle)
        puddles.append(puddle)


func _update_puddle_positions(delta: float) -> void:
    puddle_recenter_clock -= delta
    if puddle_recenter_clock > 0.0 or not is_instance_valid(world):
        return
    puddle_recenter_clock = 2.5
    var player_node: Variant = world.get("player")
    if not is_instance_valid(player_node):
        return
    var streamer: Node = world.get_node_or_null("IslandChunkStreamer")
    if streamer == null or not streamer.has_method("height_at"):
        return
    var player_position: Vector3 = player_node.global_position
    for puddle in puddles:
        if not is_instance_valid(puddle):
            continue
        var too_far: bool = not bool(puddle.get_meta("placed", false))
        if not too_far:
            too_far = puddle.global_position.distance_to(player_position) > 48.0
        if not too_far:
            continue
        var found_flat_spot: bool = false
        for attempt in range(7):
            var angle: float = puddle_rng.randf_range(0.0, TAU)
            var radius: float = puddle_rng.randf_range(9.0, 36.0)
            var x: float = player_position.x + cos(angle) * radius
            var z: float = player_position.z + sin(angle) * radius
            var ground_y: float = float(streamer.call("height_at", x, z))
            var north_y: float = float(streamer.call("height_at", x, z - 1.8))
            var south_y: float = float(streamer.call("height_at", x, z + 1.8))
            var east_y: float = float(streamer.call("height_at", x + 1.8, z))
            var west_y: float = float(streamer.call("height_at", x - 1.8, z))
            var local_relief: float = maxf(
                maxf(absf(north_y - ground_y), absf(south_y - ground_y)),
                maxf(absf(east_y - ground_y), absf(west_y - ground_y))
            )
            if local_relief > 0.42:
                continue
            puddle.global_position = Vector3(x, ground_y + 0.045, z)
            puddle.scale = Vector3(
                puddle_rng.randf_range(2.2, 5.2),
                1.0,
                puddle_rng.randf_range(1.3, 3.6)
            )
            puddle.rotation.y = puddle_rng.randf_range(0.0, TAU)
            puddle.set_meta("placed", true)
            found_flat_spot = true
            break
        if not found_flat_spot and not bool(puddle.get_meta("placed", false)):
            puddle.visible = false


func _create_lightning() -> void:
    lightning = OmniLight3D.new()
    lightning.name = "StormFlash"
    lightning.light_color = Color(0.72, 0.82, 1.0)
    lightning.light_energy = 0.0
    lightning.omni_range = 105.0
    lightning.position = Vector3(0, 34, 0)
    lightning.shadow_enabled = false
    add_child(lightning)

func _create_post_fx() -> void:
    post_layer = CanvasLayer.new()
    post_layer.layer = 8
    add_child(post_layer)
    var overlay: ColorRect = ColorRect.new()
    overlay.name = "CinematicGrade"
    overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    var shader: Shader = Shader.new()
    shader.code = """
shader_type canvas_item;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.09;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
void fragment() {
    vec2 centered = SCREEN_UV * 2.0 - 1.0;
    float vignette = smoothstep(1.42, 0.24, length(centered));
    vec3 color = texture(screen_texture, SCREEN_UV).rgb;
    color *= mix(1.0 - vignette_strength, 1.0, vignette);
    COLOR = vec4(color, 1.0);
}
"""
    var material: ShaderMaterial = ShaderMaterial.new()
    material.shader = shader
    overlay.material = material
    post_layer.add_child(overlay)
    weather_label = Label.new()
    weather_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
    weather_label.position = Vector2(-190, 22)
    weather_label.custom_minimum_size = Vector2(170, 22)
    weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
    weather_label.add_theme_font_size_override("font_size", 13)
    weather_label.add_theme_color_override("font_color", Color(0.82, 0.79, 0.7, 0.8))
    post_layer.add_child(weather_label)

func _apply_weather(index: int) -> void:
    weather_index = index
    puddle_target = 1.0 if weather_index == 1 or weather_index == 4 else 0.0
    if is_instance_valid(world) and world.has_method("set_weather_state"):
        world.call("set_weather_state", weather_index)
    if not is_instance_valid(world):
        return
    var env_node: WorldEnvironment = world.get_node_or_null("WorldEnvironment") as WorldEnvironment
    if env_node == null or env_node.environment == null:
        return
    var environment: Environment = env_node.environment
    match weather_index:
        0:
            rain_particles.emitting = false
            dust_particles.emitting = false
            weather_audio_target_db = -60.0
            ambience_target_db = -20.0
            target_fog_density = 0.00145
            target_fog_color = Color(0.43, 0.48, 0.49)
            target_contrast = 1.06
            weather_cloudiness_target = 0.08
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(1.0, 0.96, 0.88), 1.0)
        1:
            rain_particles.emitting = true
            rain_particles.amount = int(145.0 * particle_scale)
            dust_particles.emitting = false
            weather_audio.stream = RAIN_LOOP
            weather_audio_target_db = -16.0
            weather_audio.play()
            ambience_target_db = -25.0
            target_fog_density = 0.0030
            target_fog_color = Color(0.39, 0.45, 0.50)
            target_contrast = 1.04
            weather_cloudiness_target = 0.68
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.76, 0.82, 0.90), 0.82)
        2:
            rain_particles.emitting = false
            dust_particles.emitting = true
            weather_audio.stream = SAND_WIND
            weather_audio_target_db = -14.0
            weather_audio.play()
            ambience_target_db = -27.0
            target_fog_density = 0.0068
            target_fog_color = Color(0.60, 0.49, 0.38)
            target_contrast = 1.02
            weather_cloudiness_target = 0.42
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.88, 0.76, 0.60), 0.76)
        3:
            rain_particles.emitting = false
            dust_particles.emitting = false
            weather_audio_target_db = -60.0
            ambience_target_db = -23.0
            target_fog_density = 0.0092
            target_fog_color = Color(0.57, 0.63, 0.66)
            target_contrast = 1.01
            weather_cloudiness_target = 0.56
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.82, 0.87, 0.92), 0.80)
        4:
            rain_particles.emitting = true
            rain_particles.amount = int(220.0 * particle_scale)
            dust_particles.emitting = false
            weather_audio.stream = RAIN_LOOP
            weather_audio_target_db = -11.5
            weather_audio.play()
            ambience_target_db = -29.0
            target_fog_density = 0.0058
            target_fog_color = Color(0.35, 0.42, 0.51)
            target_contrast = 1.03
            weather_cloudiness_target = 0.92
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.68, 0.76, 0.88), 0.68)

func _flash_lightning() -> void:
    lightning_flash = 0.34
    lightning.position = Vector3(
        rng.randf_range(-48.0, 48.0),
        rng.randf_range(28.0, 42.0),
        rng.randf_range(-48.0, 48.0)
    )
    lightning_flash = rng.randf_range(0.30, 0.42)
    lightning.light_energy = 6.5
    thunder_player.stop()
    thunder_player.play()

func play_step(position: Vector3, surface: String = "grass") -> void:
    var stream_path: String = "res://assets/audio/footstep_grass.wav"
    if surface == "concrete":
        stream_path = "res://assets/audio/footstep_concrete.wav"
    elif surface == "sand":
        stream_path = "res://assets/audio/footstep_sand.wav"
    elif surface == "metal":
        stream_path = "res://assets/audio/footstep_metal.wav"
    var step: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
    step.stream = load(stream_path) as AudioStream
    step.bus = "SFX"
    step.volume_db = -8.0
    step.pitch_scale = rng.randf_range(0.91, 1.08)
    step.max_distance = 22.0
    step.global_position = position
    add_child(step)
    step.finished.connect(step.queue_free)
    step.play()

func play_world_sound(stream: AudioStream, position: Vector3, volume_db: float = -6.0) -> void:
    var sound: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
    sound.stream = stream
    sound.bus = "SFX"
    sound.global_position = position
    sound.volume_db = volume_db
    sound.max_distance = 32.0
    add_child(sound)
    sound.finished.connect(sound.queue_free)
    sound.play()
