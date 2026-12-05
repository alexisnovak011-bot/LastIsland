extends Node3D

const AMBIENT_WIND: AudioStream = preload("res://assets/audio/ambient_wind.wav")
const RAIN_LOOP: AudioStream = preload("res://assets/audio/rain_loop.wav")
const SAND_WIND: AudioStream = preload("res://assets/audio/sand_wind.wav")
const THUNDER: AudioStream = preload("res://assets/audio/thunder.wav")

var world: Node3D
var weather_clock: float = 0.0
var weather_duration: float = 105.0
var weather_index: int = 0
var weather_names: Array[String] = ["Ясно", "Дождь", "Песчаная мгла", "Густой туман", "Гроза"]
var ambience: AudioStreamPlayer
var weather_audio: AudioStreamPlayer
var thunder_player: AudioStreamPlayer
var rain_particles: GPUParticles3D
var dust_particles: GPUParticles3D
var lightning: OmniLight3D
var post_layer: CanvasLayer
var weather_label: Label
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var lightning_clock: float = 0.0
var lightning_flash: float = 0.0

func setup(world_node: Node3D) -> void:
    world = world_node
    rng.randomize()
    _create_audio()
    _create_weather_particles()
    _create_lightning()
    _create_post_fx()
    _apply_weather(0)

func _process(delta: float) -> void:
    weather_clock += delta
    if weather_clock >= weather_duration:
        weather_clock = 0.0
        var weighted_weather: Array[int] = [0, 0, 1, 1, 2, 3, 4]
        var next_weather: int = weighted_weather[rng.randi_range(0, weighted_weather.size() - 1)]
        if next_weather == weather_index:
            next_weather = (next_weather + 1) % weather_names.size()
        _apply_weather(next_weather)
        weather_duration = rng.randf_range(105.0, 180.0)
    if weather_index == 4:
        lightning_clock -= delta
        if lightning_clock <= 0.0:
            lightning_clock = rng.randf_range(12.0, 28.0)
            if rng.randf() > 0.35:
                _flash_lightning()
    if lightning_flash > 0.0:
        lightning_flash = maxf(0.0, lightning_flash - delta)
        lightning.light_energy = 0.0 if lightning_flash < 0.06 else 5.5
    if is_instance_valid(weather_label):
        weather_label.text = weather_names[weather_index].to_upper()

func _create_audio() -> void:
    ambience = AudioStreamPlayer.new()
    ambience.stream = AMBIENT_WIND
    ambience.volume_db = -21.0
    ambience.bus = "Ambience"
    add_child(ambience)
    ambience.finished.connect(_restart_ambience)
    ambience.play()
    weather_audio = AudioStreamPlayer.new()
    weather_audio.bus = "Ambience"
    weather_audio.volume_db = -17.0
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
    rain_particles.amount = 120
    rain_particles.lifetime = 1.4
    rain_particles.visibility_aabb = AABB(Vector3(-24, -10, -24), Vector3(48, 30, 48))
    var rain_process: ParticleProcessMaterial = ParticleProcessMaterial.new()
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
    rain_mesh.radius = 0.018
    rain_mesh.height = 0.12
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
    dust_particles.amount = 45
    dust_particles.lifetime = 5.0
    dust_particles.visibility_aabb = AABB(Vector3(-35, -8, -35), Vector3(70, 24, 70))
    var dust_process: ParticleProcessMaterial = ParticleProcessMaterial.new()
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

func _create_lightning() -> void:
    lightning = OmniLight3D.new()
    lightning.name = "StormFlash"
    lightning.light_color = Color(0.72, 0.82, 1.0)
    lightning.light_energy = 0.0
    lightning.omni_range = 85.0
    lightning.position = Vector3(0, 28, 0)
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
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.15;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.009;
uniform float chroma_strength : hint_range(0.0, 0.02) = 0.00055;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 centered = uv * 2.0 - 1.0;
    float vignette = smoothstep(1.35, 0.22, length(centered));
    float grain = fract(sin(dot(FRAGCOORD.xy + TIME * 31.0, vec2(12.9898,78.233))) * 43758.5453);
    vec3 color = texture(screen_texture, uv).rgb;
    color.r = texture(screen_texture, uv + centered * chroma_strength).r;
    color.b = texture(screen_texture, uv - centered * chroma_strength).b;
    color *= mix(1.0 - vignette_strength, 1.0, vignette);
    color += (grain - 0.5) * grain_strength;
    color = mix(color, color * vec3(1.025, 1.0, 0.965), 0.28);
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
            rain_particles.amount = 120
            dust_particles.emitting = false
            weather_audio.stop()
            ambience.volume_db = -21.0
            environment.fog_density = 0.0019
            environment.fog_light_color = Color(0.43, 0.48, 0.49)
            environment.adjustment_contrast = 1.08
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(1.0, 0.94, 0.84), 1.0)
        1:
            rain_particles.emitting = true
            rain_particles.amount = 135
            dust_particles.emitting = false
            weather_audio.stream = RAIN_LOOP
            weather_audio.volume_db = -15.0
            weather_audio.play()
            ambience.volume_db = -25.0
            environment.fog_density = 0.0032
            environment.fog_light_color = Color(0.36, 0.42, 0.47)
            environment.adjustment_contrast = 1.10
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.70, 0.78, 0.88), 0.82)
        2:
            rain_particles.emitting = false
            dust_particles.emitting = true
            weather_audio.stream = SAND_WIND
            weather_audio.volume_db = -12.0
            weather_audio.play()
            ambience.volume_db = -28.0
            environment.fog_density = 0.008
            environment.fog_light_color = Color(0.58, 0.46, 0.34)
            environment.adjustment_contrast = 1.04
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.84, 0.70, 0.52), 0.74)
        3:
            rain_particles.emitting = false
            dust_particles.emitting = false
            weather_audio.stop()
            ambience.volume_db = -24.0
            environment.fog_density = 0.011
            environment.fog_light_color = Color(0.54, 0.60, 0.63)
            environment.adjustment_contrast = 1.02
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.78, 0.84, 0.90), 0.76)
        4:
            rain_particles.emitting = true
            rain_particles.amount = 230
            dust_particles.emitting = false
            weather_audio.stream = RAIN_LOOP
            weather_audio.volume_db = -10.5
            weather_audio.play()
            ambience.volume_db = -29.0
            environment.fog_density = 0.0065
            environment.fog_light_color = Color(0.31, 0.37, 0.45)
            environment.adjustment_contrast = 1.08
            if world.has_method("set_weather_tint"):
                world.call("set_weather_tint", Color(0.58, 0.68, 0.82), 0.66)

func _flash_lightning() -> void:
    lightning_flash = 0.18
    lightning.light_energy = 5.5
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
