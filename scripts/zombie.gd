extends CharacterBody3D

const AcidSpitScript = preload("res://scripts/acid_spit.gd")
const GROAN_STREAM: AudioStream = preload("res://assets/audio/infected_groan.wav")
const CharacterVisualScript = preload("res://scripts/character_visual.gd")
const ScaleStandards = preload("res://scripts/world/model_scale_standards.gd")

const ZOMBIE_MODELS: Array[String] = [
    "res://assets/models/zombies/zombie-walker.glb",
    "res://assets/models/zombies/zombie-woman.glb",
    "res://assets/models/zombies/zombie-runner.glb",
    "res://assets/models/zombies/zombie-crawler.glb",
    "res://assets/models/zombies/zombie-brute.glb",
    "res://assets/models/zombies/zombie-worker.glb",
    "res://assets/models/zombies/zombie-nurse.glb",
    "res://assets/models/zombies/zombie-soldier.glb",
    "res://assets/models/zombies/zombie-office-worker.glb",
    "res://assets/models/zombies/zombie-rotten.glb",
    "res://assets/models/zombies/zombie-bloated.glb",
    "res://assets/models/zombies/zombie-prisoner.glb"
]

var world
var target
@export var peaceful_mode: bool = true
var health: float = 80.0
var attack_cooldown: float = 0.0
var gravity: float = 9.8
var move_speed: float = 2.25
var attack_damage: float = 8.0
var archetype: String = "runner"
var spit_cooldown: float = 2.8
var groan_clock: float = 4.0
var attack_count: int = 0
var has_screamed: bool = false
var groan_audio: AudioStreamPlayer3D
var character_visual: Node3D
var animation_player: AnimationPlayer
var body_collision: CollisionShape3D
var model_loaded: bool = false
var is_crawler_model: bool = false
var dead: bool = false
var attack_pose_active: bool = false
var one_shot_animation: String = ""
var home_position: Vector3 = Vector3.ZERO
var last_known_player_position: Vector3 = Vector3.ZERO
var alerted: bool = false
var lose_target_timer: float = 0.0
var patrol_clock: float = 0.0
var patrol_direction: Vector3 = Vector3.ZERO
var detection_radius: float = 19.0
var vision_check_clock: float = 0.0
var has_line_of_sight: bool = false
var cached_steering: Vector3 = Vector3.ZERO
var steering_clock: float = 0.0

func _set_mobile_visibility_range(root_node: Node, max_distance: float) -> void:
    # Keep nearby zombie meshes visible and cull distant imported model meshes.
    if root_node is GeometryInstance3D:
        var geometry: GeometryInstance3D = root_node as GeometryInstance3D
        geometry.visibility_range_end = max_distance
        geometry.visibility_range_end_margin = 4.0
    for child: Node in root_node.get_children():
        _set_mobile_visibility_range(child, max_distance)


func setup(world_node: Node, player_node: CharacterBody3D, kind: String = "runner") -> void:
    world = world_node
    target = player_node
    archetype = kind
    home_position = global_position
    last_known_player_position = home_position
    match archetype:
        "walker":
            health = 100.0
            move_speed = 2.15
            attack_damage = 9.0
        "runner":
            health = 80.0
            move_speed = 3.8
            attack_damage = 7.0
        "brute":
            health = 240.0
            move_speed = 1.25
            attack_damage = 20.0
        "toxic":
            health = 110.0
            move_speed = 1.8
            attack_damage = 10.0
        "ravager":
            health = 160.0
            move_speed = 1.65
            attack_damage = 14.0
        "crawler":
            health = 65.0
            move_speed = 1.45
            attack_damage = 11.0
            detection_radius = 12.0

    var col: CollisionShape3D = CollisionShape3D.new()
    var capsule: CapsuleShape3D = CapsuleShape3D.new()
    capsule.radius = 0.34
    capsule.height = 1.8
    col.shape = capsule
    col.position.y = 0.9
    body_collision = col
    add_child(col)

    _create_character_visual()

    groan_audio = AudioStreamPlayer3D.new()
    groan_audio.stream = GROAN_STREAM
    groan_audio.volume_db = -13.0
    groan_audio.max_distance = 18.0
    groan_audio.unit_size = 5.0
    add_child(groan_audio)

func _create_character_visual() -> void:
    character_visual = Node3D.new()
    character_visual.name = "ZombieVisual"
    add_child(character_visual)

    # Cycle through the full licensed pack so later waves use every variation.
    var variant_index: int = 0
    if world != null:
        variant_index = int(world.get("zombie_spawn_serial")) % ZOMBIE_MODELS.size()
        world.set("zombie_spawn_serial", int(world.get("zombie_spawn_serial")) + 1)
    var model_path: String = ZOMBIE_MODELS[variant_index]
    is_crawler_model = model_path.ends_with("zombie-crawler.glb")
    if is_crawler_model:
        var crawler_capsule: CapsuleShape3D = CapsuleShape3D.new()
        crawler_capsule.radius = 0.28
        crawler_capsule.height = 0.72
        body_collision.shape = crawler_capsule
        body_collision.position.y = 0.36
    elif model_path.ends_with("zombie-brute.glb"):
        var brute_capsule: CapsuleShape3D = CapsuleShape3D.new()
        brute_capsule.radius = 0.40
        brute_capsule.height = 2.05
        body_collision.shape = brute_capsule
        body_collision.position.y = 1.025
    var packed_model: PackedScene = load(model_path) as PackedScene
    if packed_model != null:
        var model_instance: Node3D = packed_model.instantiate() as Node3D
        if model_instance != null:
            character_visual.add_child(model_instance)
            var target_model_height := 1.80
            if is_crawler_model:
                target_model_height = 0.68
            elif model_path.ends_with("zombie-brute.glb"):
                target_model_height = 2.05
            ScaleStandards.fit_height(model_instance, target_model_height)
            _set_mobile_visibility_range(model_instance, 55.0)
            # Pack models face +Z; CharacterBody3D faces -Z.
            model_instance.rotation.y = PI
            animation_player = _find_animation_player(model_instance)
            model_loaded = animation_player != null and animation_player.get_animation_list().size() > 0
            if model_loaded:
                animation_player.animation_finished.connect(_on_animation_finished)
                _play_animation("Idle")
            else:
                model_instance.queue_free()

    if not model_loaded:
        # Keep the pre-existing procedural implementation as a safe fallback.
        character_visual.set_script(CharacterVisualScript)
        character_visual.call("configure", true, archetype)
        if archetype == "brute":
            character_visual.scale = Vector3(1.16, 1.12, 1.16)
        elif archetype == "runner":
            character_visual.scale = Vector3(0.94, 1.0, 0.94)

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found: AnimationPlayer = _find_animation_player(child)
        if found != null:
            return found
    return null

func _has_animation(animation_name: String) -> bool:
    return animation_player != null and animation_player.has_animation(animation_name)

func _play_animation(animation_name: String, custom_blend: float = 0.16, one_shot: bool = false) -> void:
    if not _has_animation(animation_name):
        return
    var clip: Animation = animation_player.get_animation(animation_name)
    clip.loop_mode = Animation.LOOP_NONE if one_shot else Animation.LOOP_LINEAR
    if animation_player.current_animation == animation_name and animation_player.is_playing():
        if one_shot:
            one_shot_animation = animation_name
        return
    animation_player.play(animation_name, custom_blend)
    one_shot_animation = animation_name if one_shot else ""

func _on_animation_finished(animation_name: StringName) -> void:
    if one_shot_animation == String(animation_name):
        one_shot_animation = ""
        if String(animation_name) == "Death":
            queue_free()

func _physics_process(delta: float) -> void:
    if dead or not is_instance_valid(target) or world == null or world.game_over:
        return
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    spit_cooldown = maxf(0.0, spit_cooldown - delta)
    groan_clock -= delta
    if groan_clock <= 0.0 and not groan_audio.playing:
        groan_audio.pitch_scale = randf_range(0.88, 1.12)
        groan_audio.play()
        groan_clock = randf_range(9.0, 17.0)

    var target_node: Node3D = target as Node3D
    var to_player: Vector3 = target_node.global_position - global_position
    to_player.y = 0.0
    var distance: float = to_player.length()
    var started_attack: bool = false
    vision_check_clock -= delta
    if vision_check_clock <= 0.0:
        vision_check_clock = 0.22
        has_line_of_sight = not peaceful_mode and distance <= detection_radius and _can_see_player(target_node)
    if has_line_of_sight:
        alerted = true
        lose_target_timer = 6.5
        last_known_player_position = target_node.global_position
    elif alerted:
        lose_target_timer = maxf(0.0, lose_target_timer - delta)
        if lose_target_timer <= 0.0:
            alerted = false

    if model_loaded and not peaceful_mode and alerted and not has_screamed and distance <= 8.0 and _has_animation("Scream"):
        _play_animation("Scream", 0.1, true)
        has_screamed = true

    var movement_target: Vector3 = home_position
    if alerted:
        movement_target = target_node.global_position if distance <= detection_radius else last_known_player_position
    else:
        patrol_clock -= delta
        if patrol_clock <= 0.0:
            patrol_clock = randf_range(2.5, 5.5)
            var angle: float = randf_range(0.0, TAU)
            patrol_direction = Vector3(cos(angle), 0.0, sin(angle))
        movement_target = home_position + patrol_direction * 2.8

    var to_goal: Vector3 = movement_target - global_position
    to_goal.y = 0.0
    var goal_distance: float = to_goal.length()
    var should_attack: bool = not peaceful_mode and alerted and distance <= 1.55
    if not peaceful_mode and archetype == "toxic" and alerted and distance <= 10.0 and distance > 2.8:
        velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
        if spit_cooldown <= 0.0:
            var projectile: Node3D = Node3D.new()
            projectile.set_script(AcidSpitScript)
            world.add_child(projectile)
            projectile.setup(global_position + Vector3.UP * 1.2, target_node)
            spit_cooldown = 3.0
    elif should_attack:
        velocity.x = move_toward(velocity.x, 0.0, 8.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 8.0 * delta)
        if attack_cooldown <= 0.0:
            target.take_damage(attack_damage)
            attack_cooldown = 1.25 if archetype != "brute" else 1.8
            started_attack = true
    elif goal_distance > 0.55:
        var dir: Vector3 = to_goal.normalized()
        steering_clock -= delta
        if steering_clock <= 0.0:
            steering_clock = 0.18
            cached_steering = _avoid_obstacles(dir)
        dir = cached_steering if cached_steering.length() > 0.1 else dir
        velocity.x = dir.x * move_speed
        velocity.z = dir.z * move_speed
        if dir.length() > 0.1:
            look_at(global_position + dir, Vector3.UP)
    else:
        velocity.x = move_toward(velocity.x, 0.0, 7.0 * delta)
        velocity.z = move_toward(velocity.z, 0.0, 7.0 * delta)

    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        velocity.y = -0.1
    move_and_slide()

    var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
    if model_loaded:
        if started_attack:
            attack_count += 1
            var use_bite: bool = _has_animation("Bite") and (is_crawler_model or attack_count % 3 == 0)
            var attack_clip: String = "Bite" if use_bite else "Attack"
            if not _has_animation(attack_clip):
                attack_clip = "Attack"
            _play_animation(attack_clip, 0.08, true)
        elif one_shot_animation == "":
            _update_locomotion_animation(horizontal_speed, distance)
    elif is_instance_valid(character_visual) and character_visual.has_method("animate"):
        character_visual.call("animate", delta, horizontal_speed, horizontal_speed > 0.25 and is_on_floor(), not peaceful_mode and distance <= 1.45 and attack_cooldown > 0.8)

func hear_noise(noise_position: Vector3, noise_radius: float) -> void:
    if peaceful_mode or dead or global_position.distance_to(noise_position) > noise_radius:
        return
    alerted = true
    lose_target_timer = 8.0
    last_known_player_position = noise_position

func _can_see_player(player_node: Node3D) -> bool:
    var origin: Vector3 = global_position + Vector3.UP * 1.15
    var destination: Vector3 = player_node.global_position + Vector3.UP * 1.0
    var query := PhysicsRayQueryParameters3D.create(origin, destination)
    query.exclude = [get_rid()]
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    return hit.is_empty() or hit.get("collider") == player_node

func _avoid_obstacles(desired: Vector3) -> Vector3:
    var origin: Vector3 = global_position + Vector3.UP * 0.9
    var query := PhysicsRayQueryParameters3D.create(origin, origin + desired * 1.6)
    query.exclude = [get_rid()]
    var hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
    if hit.is_empty():
        return desired
    var side: Vector3 = Vector3(-desired.z, 0.0, desired.x)
    var left_query := PhysicsRayQueryParameters3D.create(origin, origin + (desired + side * 0.8).normalized() * 1.8)
    left_query.exclude = [get_rid()]
    var right_query := PhysicsRayQueryParameters3D.create(origin, origin + (desired - side * 0.8).normalized() * 1.8)
    right_query.exclude = [get_rid()]
    var left_blocked: bool = not get_world_3d().direct_space_state.intersect_ray(left_query).is_empty()
    var right_blocked: bool = not get_world_3d().direct_space_state.intersect_ray(right_query).is_empty()
    if left_blocked and not right_blocked:
        return (desired - side * 0.9).normalized()
    if right_blocked and not left_blocked:
        return (desired + side * 0.9).normalized()
    return (desired + side * (1.0 if randf() > 0.5 else -1.0)).normalized()

func _update_locomotion_animation(horizontal_speed: float, distance: float) -> void:
    if animation_player == null:
        return
    if distance <= 1.45:
        _play_animation("Idle")
    elif horizontal_speed < 0.25:
        _play_animation("Idle")
    elif horizontal_speed > 2.8 and _has_animation("Run"):
        _play_animation("Run")
    elif is_crawler_model and _has_animation("Crawl"):
        _play_animation("Crawl")
    elif _has_animation("Walk"):
        _play_animation("Walk")
    elif _has_animation("Crawl"):
        _play_animation("Crawl")
    else:
        _play_animation("Idle")

func take_damage(amount: float) -> void:
    if dead:
        return
    health -= amount
    if health <= 0.0:
        dead = true
        if world and world.hud:
            world.hud.toast("Заражённый уничтожен")
        if world:
            world.zombies.erase(self)
        set_physics_process(false)
        if groan_audio != null:
            groan_audio.stop()
        if model_loaded and _has_animation("Death"):
            _play_animation("Death", 0.08, true)
            var death_timer: Timer = Timer.new()
            death_timer.one_shot = true
            death_timer.wait_time = maxf(4.0, animation_player.current_animation_length + 0.25)
            add_child(death_timer)
            death_timer.timeout.connect(queue_free)
            death_timer.start()
        else:
            queue_free()
    else:
        if model_loaded and _has_animation("Hit"):
            _play_animation("Hit", 0.06, true)
