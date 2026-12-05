extends CharacterBody3D

const CharacterVisualScript = preload("res://scripts/character_visual.gd")
const ScaleStandards = preload("res://scripts/world/model_scale_standards.gd")
const SURVIVOR_MODEL_PATH: String = "res://assets/models/player/survivor_soldier.glb"

var world
var camera_pivot: Node3D
var camera: Camera3D
var camera_arm: SpringArm3D
var aiming: bool = false
var look_sensitivity: float = 0.0040
var aim_look_sensitivity: float = 0.0024
var invert_look_y: bool = false
var health: float = 100.0
var hunger: float = 100.0
var thirst: float = 100.0
var stamina: float = 100.0
var has_axe: bool = false
var speed: float = 5.2
var sprint_speed: float = 8.0
var crouch_speed: float = 2.2
var gravity: float = 9.8
var yaw: float = 0.0
var pitch: float = -0.12
var hud_ref: Control
var footstep_clock: float = 0.0
var footstep_interval: float = 0.42
var character_visual: Node3D
var first_person_rig: Node3D
var first_person_weapon: Node3D
var first_person_weapon_mount: Node3D
var body_collision: CollisionShape3D
var body_capsule: CapsuleShape3D
var player_animation_player: AnimationPlayer
var player_model_loaded: bool = false
var player_one_shot: String = ""
var last_on_floor: bool = true
var was_crouching: bool = false
var death_animation_started: bool = false
var weapon_recoil: float = 0.0
var camera_bob_time: float = 0.0
var gyro_enabled: bool = false
var gyro_sensitivity: float = 1.0
var _ground_debug_clock: float = 0.0
var developer_flight: bool = false
var _saved_collision_layer: int = 1
var _saved_collision_mask: int = 1

func setup(world_node: Node) -> void:
    world = world_node
    _saved_collision_layer = collision_layer
    _saved_collision_mask = collision_mask
    # Keep the CharacterBody grounded reliably on generated trimesh terrain.
    up_direction = Vector3.UP
    floor_snap_length = 0.55
    floor_max_angle = deg_to_rad(55.0)
    # A large separation margin can snag a capsule on adjacent concave terrain
    # triangles and chunk seams. Keep it close to Godot's stable small-margin range.
    safe_margin = 0.01
    # Let the survivor slide along wall-like terrain facets instead of freezing
    # horizontal movement whenever a floor contact and wall contact coincide.
    floor_block_on_wall = false
    body_collision = CollisionShape3D.new()
    body_capsule = CapsuleShape3D.new()
    body_capsule.radius = 0.34
    body_capsule.height = 1.8
    body_collision.shape = body_capsule
    body_collision.position.y = 0.9
    add_child(body_collision)

    character_visual = Node3D.new()
    character_visual.name = "SurvivorVisual"
    add_child(character_visual)
    _create_survivor_model()

    camera_pivot = Node3D.new()
    camera_pivot.position.y = 1.55
    add_child(camera_pivot)
    camera_arm = SpringArm3D.new()
    camera_arm.name = "ThirdPersonCameraArm"
    camera_arm.spring_length = 4.6
    camera_arm.margin = 0.22
    camera_arm.collision_mask = 1
    camera_arm.position = Vector3(0.48, 0.0, 0.0)
    camera_pivot.add_child(camera_arm)
    camera = Camera3D.new()
    camera.name = "GameplayCamera"
    camera.current = true
    camera.fov = 76.0
    camera.position = Vector3(0, 0, 0.12)
    camera_arm.add_child(camera)

    first_person_rig = Node3D.new()
    first_person_rig.name = "FirstPersonArms"
    camera.add_child(first_person_rig)
    _build_first_person_arms()
    first_person_rig.visible = false
    add_to_group("player")

func _create_survivor_model() -> void:
    var packed_model: PackedScene = load(SURVIVOR_MODEL_PATH) as PackedScene
    if packed_model != null:
        var model_instance: Node3D = packed_model.instantiate() as Node3D
        if model_instance != null:
            model_instance.name = "AnimatedSurvivor"
            model_instance.rotation.y = PI
            character_visual.add_child(model_instance)
            # Standard adult survivor height: 1.80 metres.
            ScaleStandards.fit_height(model_instance, 1.80)
            _add_survivor_equipment(model_instance)
            player_animation_player = _find_animation_player(model_instance)
            player_model_loaded = player_animation_player != null and player_animation_player.get_animation_list().size() > 0
            if player_model_loaded:
                player_animation_player.animation_finished.connect(_on_player_animation_finished)
                _play_player_clip("Idle", true)
            else:
                model_instance.queue_free()

    if not player_model_loaded:
        character_visual.set_script(CharacterVisualScript)
        character_visual.call("configure", false, "survivor")

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found: AnimationPlayer = _find_animation_player(child)
        if found != null:
            return found
    return null

func _find_survivor_skeleton(node: Node) -> Skeleton3D:
    if node is Skeleton3D:
        return node as Skeleton3D
    for child in node.get_children():
        var found := _find_survivor_skeleton(child)
        if found != null:
            return found
    return null

func _add_survivor_equipment(model_instance: Node3D) -> void:
    var skeleton := _find_survivor_skeleton(model_instance)
    if skeleton == null:
        return
    var inverse_scale := 1.0 / maxf(model_instance.scale.x, 0.001)

    # A compact field vest gives the survivor a clearer, more grounded silhouette.
    if skeleton.find_bone("Torso") >= 0:
        var torso_attachment := BoneAttachment3D.new()
        torso_attachment.bone_name = "Torso"
        skeleton.add_child(torso_attachment)
        var vest := MeshInstance3D.new()
        var vest_mesh := BoxMesh.new()
        vest_mesh.size = Vector3(0.52, 0.58, 0.22) * inverse_scale
        vest.mesh = vest_mesh
        var vest_material := StandardMaterial3D.new()
        vest_material.albedo_color = Color(0.105, 0.145, 0.105)
        vest_material.roughness = 0.96
        vest.material_override = vest_material
        vest.position = Vector3(0.0, 0.02, 0.105) * inverse_scale
        torso_attachment.add_child(vest)
        for pouch_index in range(3):
            var pouch := MeshInstance3D.new()
            var pouch_mesh := BoxMesh.new()
            pouch_mesh.size = Vector3(0.105, 0.13, 0.075) * inverse_scale
            pouch.mesh = pouch_mesh
            pouch.material_override = vest_material
            pouch.position = Vector3((-0.13 + float(pouch_index) * 0.13) * inverse_scale, -0.13 * inverse_scale, 0.225 * inverse_scale)
            torso_attachment.add_child(pouch)

    # The source survivor has forearm bones but no clearly modelled palms.
    # Add small gloves to the animated wrist bones so the hands move with the arms.
    var glove_material := StandardMaterial3D.new()
    glove_material.albedo_color = Color(0.075, 0.085, 0.075)
    glove_material.roughness = 1.0
    for side: String in ["L", "R"]:
        var bone_name: String = "LowerArm." + side
        if skeleton.find_bone(bone_name) < 0:
            continue
        var hand_attachment := BoneAttachment3D.new()
        hand_attachment.bone_name = bone_name
        skeleton.add_child(hand_attachment)
        var palm := MeshInstance3D.new()
        var palm_mesh := SphereMesh.new()
        palm_mesh.radius = 0.105 * inverse_scale
        palm_mesh.height = 0.17 * inverse_scale
        palm.mesh = palm_mesh
        palm.material_override = glove_material
        palm.position = Vector3(0.0, -0.025, 0.12) * inverse_scale
        hand_attachment.add_child(palm)
        for finger_index in range(4):
            var finger := MeshInstance3D.new()
            var finger_mesh := CapsuleMesh.new()
            finger_mesh.radius = 0.022 * inverse_scale
            finger_mesh.height = 0.105 * inverse_scale
            finger.mesh = finger_mesh
            finger.material_override = glove_material
            finger.rotation.x = PI * 0.5
            finger.position = Vector3((-0.055 + float(finger_index) * 0.037) * inverse_scale, -0.065 * inverse_scale, 0.205 * inverse_scale)
            hand_attachment.add_child(finger)

func _has_player_animation(animation_name: String) -> bool:
    return player_animation_player != null and player_animation_player.has_animation(animation_name)

func _play_player_clip(animation_name: String, looping: bool, blend: float = 0.12) -> bool:
    if not _has_player_animation(animation_name):
        return false
    var clip: Animation = player_animation_player.get_animation(animation_name)
    clip.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE
    if player_animation_player.current_animation == animation_name and player_animation_player.is_playing():
        return true
    player_animation_player.play(animation_name, blend)
    player_one_shot = "" if looping else animation_name
    return true

func _on_player_animation_finished(animation_name: StringName) -> void:
    if player_one_shot == String(animation_name):
        player_one_shot = ""

func _update_player_animation(horizontal_speed: float, moving_fast: bool, crouching: bool) -> void:
    if not player_model_loaded or player_one_shot != "":
        return
    if not is_on_floor():
        if not _play_player_clip("Jump_Idle", true, 0.16):
            _play_player_clip("Jump", true, 0.16)
        return
    if crouching:
        if not _play_player_clip("Duck", true, 0.18):
            _play_player_clip("Idle", true, 0.18)
        return

    # Select locomotion from measured body speed, not just the sprint button.
    # This prevents the run cycle playing while the character is still accelerating.
    if horizontal_speed > 0.45:
        var sprint_animation_ready := moving_fast and horizontal_speed >= 4.8
        if sprint_animation_ready:
            if not _play_player_clip("Run_Gun", true, 0.18):
                _play_player_clip("Run", true, 0.18)
        elif horizontal_speed >= 5.8 and _has_player_animation("Run"):
            _play_player_clip("Run", true, 0.18)
        elif not _play_player_clip("Walk", true, 0.18):
            _play_player_clip("Run", true, 0.18)
        return
    _play_player_clip("Idle", true, 0.20)

# Find a clear capsule position before restoring physics after noclip.
# The clearance capsule is slightly smaller than the real player collider so
# touching the ground does not count as being trapped inside it.
func _find_safe_position_after_flight() -> Variant:
    var world_3d := get_world_3d()
    if world_3d == null:
        return null
    var space_state := world_3d.direct_space_state
    var clearance_capsule := CapsuleShape3D.new()
    clearance_capsule.radius = 0.29
    clearance_capsule.height = 1.72

    var offsets: Array[Vector3] = [Vector3.ZERO]
    # First try lifting the survivor out of terrain or an overlapping prop.
    for step in range(1, 21):
        offsets.append(Vector3.UP * (0.25 * float(step)))
    # If the player is embedded in a wall/building, also search nearby ground
    # positions in expanding rings, with a small upward clearance.
    for ring_distance in [0.65, 1.15, 1.75, 2.4]:
        for direction_index in range(8):
            var angle := TAU * float(direction_index) / 8.0
            var horizontal_offset := Vector3(cos(angle), 0.0, sin(angle)) * ring_distance
            offsets.append(horizontal_offset + Vector3.UP * 0.35)
            offsets.append(horizontal_offset + Vector3.UP * 0.85)
            offsets.append(horizontal_offset + Vector3.UP * 1.4)

    var query := PhysicsShapeQueryParameters3D.new()
    query.shape = clearance_capsule
    query.collision_mask = _saved_collision_mask
    query.collide_with_bodies = true
    query.collide_with_areas = false
    query.exclude = [get_rid()]
    query.margin = 0.015

    for offset in offsets:
        var candidate := global_position + offset
        query.transform = Transform3D(global_basis, candidate + Vector3.UP * 0.9)
        if space_state.intersect_shape(query, 1).is_empty():
            return candidate
    return null

func set_developer_flight(enabled: bool) -> void:
    if developer_flight == enabled:
        return
    if not enabled:
        var safe_position: Variant = _find_safe_position_after_flight()
        if safe_position == null:
            print("[DEV_FLIGHT] Cannot exit: no clear player position found. Move into open space and toggle again.")
            return
        global_position = safe_position
    developer_flight = enabled
    velocity = Vector3.ZERO
    if is_instance_valid(body_collision):
        body_collision.disabled = enabled
    collision_layer = 0 if enabled else _saved_collision_layer
    collision_mask = 0 if enabled else _saved_collision_mask
    if not enabled:
        # Let gravity settle the survivor onto the terrain on the next physics tick.
        velocity.y = -0.5
        floor_snap_length = 0.45
    print("[DEV_FLIGHT] ", "enabled" if enabled else "disabled", " position=", global_position)

func _physics_process(delta: float) -> void:
    if world.game_over or death_animation_started:
        return
    if developer_flight:
        var flight_input := Vector2.ZERO
        flight_input.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
        flight_input.y = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
        if world.hud:
            flight_input += world.hud.joystick_vector
        flight_input = flight_input.limit_length()
        rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 15.0))
        camera_pivot.rotation.x = lerp_angle(camera_pivot.rotation.x, pitch, minf(1.0, delta * 13.0))
        var flight_basis := Basis(Vector3.UP, yaw)
        var horizontal := (flight_basis * Vector3(flight_input.x, 0.0, flight_input.y)).normalized()
        var vertical := 0.0
        if Input.is_key_pressed(KEY_E) or (world.hud and world.hud.flight_up_pressed):
            vertical += 1.0
        if Input.is_key_pressed(KEY_Q) or (world.hud and world.hud.flight_down_pressed):
            vertical -= 1.0
        var flight_speed := 22.0 if Input.is_key_pressed(KEY_SHIFT) else 12.0
        var flight_direction := (horizontal + Vector3.UP * vertical).normalized()
        global_position += flight_direction * flight_speed * delta
        velocity = flight_direction * flight_speed
        return

    var input_dir: Vector2 = Vector2.ZERO
    input_dir.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
    input_dir.y = Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
    if world.hud:
        input_dir += world.hud.joystick_vector
    input_dir = input_dir.limit_length()

    var crouching: bool = Input.is_key_pressed(KEY_C) or (world.hud != null and world.hud.crouch_pressed)
    var moving_fast: bool = Input.is_key_pressed(KEY_SHIFT) or (world.hud != null and world.hud.sprint_pressed)
    if crouching or stamina <= 1.0 or input_dir.length() < 0.1:
        moving_fast = false
    if moving_fast:
        stamina = maxf(0.0, stamina - delta * 15.0)
    else:
        stamina = minf(100.0, stamina + delta * (9.0 if input_dir.length() > 0.1 else 15.0))
    var move_speed: float = crouch_speed if crouching else (sprint_speed if moving_fast else speed)

    if crouching != was_crouching:
        body_capsule.height = 1.25 if crouching else 1.8
        body_collision.position.y = 0.625 if crouching else 0.9
        camera_pivot.position.y = 1.12 if crouching else 1.55
        was_crouching = crouching

    # Smooth body and camera response while keeping movement aligned to the intended heading.
    rotation.y = lerp_angle(rotation.y, yaw, minf(1.0, delta * 15.0))
    camera_pivot.rotation.x = lerp_angle(camera_pivot.rotation.x, pitch, minf(1.0, delta * 13.0))
    var target_fov: float = 48.0 if aiming and first_person_rig.visible else (60.0 if aiming else (72.0 if first_person_rig.visible else 76.0))
    camera.fov = lerpf(camera.fov, target_fov, minf(1.0, delta * 9.0))
    var target_arm_length: float = 0.0 if first_person_rig.visible else (2.65 if aiming else 4.6)
    var target_arm_offset: float = 0.0 if first_person_rig.visible else (0.30 if aiming else 0.48)
    camera_arm.spring_length = lerpf(camera_arm.spring_length, target_arm_length, minf(1.0, delta * 9.0))
    camera_arm.position.x = lerpf(camera_arm.position.x, target_arm_offset, minf(1.0, delta * 9.0))
    var basis: Basis = Basis(Vector3.UP, yaw)
    var dir: Vector3 = (basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
    if not is_on_floor():
        velocity.y -= gravity * delta
    else:
        velocity.y = -0.2
    var acceleration: float = 18.0 if input_dir.length() > 0.05 else 22.0
    velocity.x = move_toward(velocity.x, dir.x * move_speed, acceleration * delta)
    velocity.z = move_toward(velocity.z, dir.z * move_speed, acceleration * delta)

    var jump_pressed: bool = Input.is_action_just_pressed("jump") or (world.hud and world.hud.jump_just_pressed)
    if jump_pressed and is_on_floor() and not crouching:
        velocity.y = 5.2
        _play_player_clip("Jump", false, 0.06)

    move_and_slide()
    # Re-apply floor snapping after movement so small terrain seams do not leave
    # the player hovering just above the generated ground collision.
    if not is_on_floor() and velocity.y <= 0.0:
        apply_floor_snap()
    _ground_debug_clock += delta
    if _ground_debug_clock >= 1.0:
        _ground_debug_clock = 0.0
        var ground_collider := "none"
        if get_slide_collision_count() > 0:
            var ground_collision := get_slide_collision(0)
            if is_instance_valid(ground_collision.get_collider()):
                ground_collider = str(ground_collision.get_collider().name)
        print("[GROUND_DEBUG] y=", snappedf(global_position.y, 0.01),
            " floor=", is_on_floor(),
            " vy=", snappedf(velocity.y, 0.01),
            " collider=", ground_collider)
    var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
    camera_bob_time += delta * (9.0 if moving_fast else 5.4)
    var bob_strength := 0.012 if is_on_floor() and horizontal_speed > 0.45 else 0.003
    if is_instance_valid(first_person_rig):
        first_person_rig.position = Vector3(sin(camera_bob_time * 0.5) * bob_strength, absf(sin(camera_bob_time)) * bob_strength * 0.7, 0.0)

    if player_model_loaded:
        if last_on_floor and not is_on_floor():
            _play_player_clip("Jump", false, 0.06)
        elif not last_on_floor and is_on_floor() and _has_player_animation("Jump_Land"):
            _play_player_clip("Jump_Land", false, 0.06)
        _update_player_animation(horizontal_speed, moving_fast, crouching)
    elif is_instance_valid(character_visual) and character_visual.has_method("animate"):
        character_visual.call("animate", delta, horizontal_speed, horizontal_speed > 0.45 and is_on_floor(), false)
    last_on_floor = is_on_floor()

    if is_on_floor() and horizontal_speed > 1.0:
        footstep_clock -= delta
        footstep_interval = 0.31 if moving_fast else (0.58 if crouching else 0.46)
        if footstep_clock <= 0.0:
            var surface: String = "grass"
            if absf(global_position.z - 11.0) < 2.2 and absf(global_position.x) < 19.0:
                surface = "concrete"
            elif world.av_director != null and int(world.av_director.get("weather_index")) == 2:
                surface = "sand"
            if world.av_director != null:
                world.av_director.call("play_step", global_position, surface)
            if world.has_method("notify_noise"):
                world.notify_noise(global_position, 6.0 if moving_fast else (1.8 if crouching else 3.2))
            footstep_clock = footstep_interval
    else:
        footstep_clock = minf(footstep_clock, 0.12)

    if world.hud:
        world.hud.jump_just_pressed = false
        if world.hud.reload_just_pressed:
            world.reload_weapon()
            world.hud.reload_just_pressed = false
        if world.hud.switch_weapon_just_pressed:
            world.switch_weapon()
            world.hud.switch_weapon_just_pressed = false
    if Input.is_action_just_pressed("reload"):
        world.reload_weapon()
    if Input.is_action_just_pressed("switch_weapon"):
        world.switch_weapon()
    if Input.is_action_just_pressed("interact") or (world.hud and world.hud.interact_just_pressed):
        world.gather_nearest()
        if world.hud:
            world.hud.interact_just_pressed = false
    if Input.is_action_just_pressed("attack") or (world.hud and world.hud.attack_just_pressed):
        world.attack()
        if world.hud:
            world.hud.attack_just_pressed = false
    if Input.is_key_pressed(KEY_F) or (world.hud and (world.hud.weapon_pressed or world.hud.weapon_just_pressed)):
        world.fire_weapon()
        if world.hud:
            world.hud.weapon_just_pressed = false
    if Input.is_action_just_pressed("toggle_camera") or (world.hud and world.hud.camera_just_pressed):
        toggle_camera()
        if world.hud:
            world.hud.camera_just_pressed = false
    if Input.is_action_just_pressed("ui_cancel"):
        world.save_game()

func _process(delta: float) -> void:
    if gyro_enabled and OS.has_feature("mobile") and not world.game_over:
        var gyro_rate: Vector3 = Input.get_gyroscope()
        if gyro_rate.length() > 0.015:
            yaw -= gyro_rate.y * gyro_sensitivity * delta
            pitch = clampf(pitch + gyro_rate.x * gyro_sensitivity * delta, -0.9, 0.55)
    weapon_recoil = move_toward(weapon_recoil, 0.0, delta * 2.8)
    if is_instance_valid(first_person_rig) and first_person_rig.visible:
        var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
        camera_bob_time += delta * (10.0 if horizontal_speed > 3.0 else 6.0)
        var bob_strength: float = 0.012 if horizontal_speed > 0.5 else 0.002
        first_person_rig.position = Vector3(sin(camera_bob_time) * bob_strength, absf(cos(camera_bob_time)) * bob_strength, weapon_recoil * 0.025)

func apply_recoil() -> void:
    weapon_recoil = minf(1.0, weapon_recoil + (0.28 if aiming else 0.18))
    pitch = clampf(pitch - (0.012 if aiming else 0.018), -0.9, 0.55)

func look_drag(delta_pixels: Vector2) -> void:
    var sensitivity: float = aim_look_sensitivity if aiming else look_sensitivity
    var vertical_direction: float = 1.0 if invert_look_y else -1.0
    yaw -= delta_pixels.x * sensitivity
    pitch = clampf(pitch + delta_pixels.y * sensitivity * vertical_direction, -0.9, 0.55)

func configure_look(normal_sensitivity: float, scoped_sensitivity: float, invert_y: bool) -> void:
    look_sensitivity = clampf(normal_sensitivity, 0.001, 0.012)
    aim_look_sensitivity = clampf(scoped_sensitivity, 0.0008, 0.008)
    invert_look_y = invert_y

func configure_gyro(enabled: bool, sensitivity: float) -> void:
    gyro_enabled = enabled
    gyro_sensitivity = clampf(sensitivity, 0.2, 3.0)

func toggle_camera() -> void:
    var entering_first_person: bool = not first_person_rig.visible
    if entering_first_person:
        camera_arm.spring_length = 0.0
        camera_arm.position.x = 0.0
        camera_pivot.position.y = 1.12 if was_crouching else 1.62
        character_visual.visible = false
        first_person_rig.visible = true
        aiming = false
        if is_instance_valid(world.hud) and world.hud.has_method("reset_aim"):
            world.hud.reset_aim()
    else:
        camera_arm.spring_length = 4.6
        camera_arm.position.x = 0.48
        camera_pivot.position.y = 1.12 if was_crouching else 1.55
        character_visual.visible = true
        first_person_rig.visible = false
    if is_instance_valid(world.hud) and world.hud.has_method("set_camera_mode"):
        world.hud.set_camera_mode(entering_first_person)

func set_aiming(enabled: bool) -> void:
    aiming = enabled

func play_melee_attack() -> void:
    if player_model_loaded:
        _play_player_clip("Punch", false, 0.06)
    elif is_instance_valid(character_visual) and character_visual.has_method("animate"):
        character_visual.call("animate", 0.016, 0.0, false, true)

func play_weapon_action() -> void:
    if not player_model_loaded:
        return
    var horizontal_speed: float = Vector2(velocity.x, velocity.z).length()
    if horizontal_speed > 3.0 and _has_player_animation("Run_Shoot"):
        _play_player_clip("Run_Shoot", false, 0.05)
    elif horizontal_speed > 0.45 and _has_player_animation("Walk_Shoot"):
        _play_player_clip("Walk_Shoot", false, 0.05)
    elif not _play_player_clip("Idle_Shoot", false, 0.05):
        _play_player_clip("Punch", false, 0.05)

func play_reload_animation() -> void:
    if not player_model_loaded:
        return
    if _has_player_animation("Reload"):
        _play_player_clip("Reload", false, 0.08)
    elif _has_player_animation("Reload_Rifle"):
        _play_player_clip("Reload_Rifle", false, 0.08)
    elif _has_player_animation("Reload_Pistol"):
        _play_player_clip("Reload_Pistol", false, 0.08)

func take_damage(amount: float) -> void:
    health = maxf(0.0, health - amount)
    if health <= 0.0:
        if player_model_loaded and _has_player_animation("Death"):
            death_animation_started = true
            _play_player_clip("Death", false, 0.08)
        return
    if player_model_loaded and _has_player_animation("HitReact"):
        _play_player_clip("HitReact", false, 0.05)

func heal(amount: float) -> void:
    health = minf(100.0, health + amount)

func _build_first_person_arms() -> void:
    # First-person arms are built as two articulated-looking segments per side.
    # The weapon is mounted at the dominant hand instead of floating independently.
    var sleeve_material := StandardMaterial3D.new()
    sleeve_material.albedo_color = Color(0.16, 0.20, 0.18)
    sleeve_material.roughness = 0.96
    var cuff_material := StandardMaterial3D.new()
    cuff_material.albedo_color = Color(0.075, 0.09, 0.08)
    cuff_material.roughness = 1.0
    var glove_material := StandardMaterial3D.new()
    glove_material.albedo_color = Color(0.12, 0.105, 0.085)
    glove_material.roughness = 0.94

    for side: float in [-1.0, 1.0]:
        var hand_x := 0.245 if side > 0.0 else -0.02
        var forearm_x := 0.27 if side > 0.0 else 0.08
        var arm_root := Node3D.new()
        arm_root.name = "LeftArm" if side < 0.0 else "RightArm"
        first_person_rig.add_child(arm_root)

        var upper := MeshInstance3D.new()
        var upper_mesh := CapsuleMesh.new()
        upper_mesh.radius = 0.105
        upper_mesh.height = 0.42
        upper.mesh = upper_mesh
        upper.material_override = sleeve_material
        upper.position = Vector3(side * 0.37, -0.255, -0.31)
        upper.rotation.z = side * -0.52
        arm_root.add_child(upper)

        var forearm := MeshInstance3D.new()
        var forearm_mesh := CapsuleMesh.new()
        forearm_mesh.radius = 0.082
        forearm_mesh.height = 0.38
        forearm.mesh = forearm_mesh
        forearm.material_override = sleeve_material
        forearm.position = Vector3(forearm_x, -0.31, -0.53)
        forearm.rotation.z = side * 0.36
        arm_root.add_child(forearm)

        var cuff := MeshInstance3D.new()
        var cuff_mesh := CylinderMesh.new()
        cuff_mesh.top_radius = 0.086
        cuff_mesh.bottom_radius = 0.086
        cuff_mesh.height = 0.075
        cuff.mesh = cuff_mesh
        cuff.material_override = cuff_material
        cuff.position = Vector3(hand_x, -0.30, -0.665)
        cuff.rotation.x = PI * 0.5
        arm_root.add_child(cuff)

        var palm := MeshInstance3D.new()
        var palm_mesh := BoxMesh.new()
        palm_mesh.size = Vector3(0.14, 0.085, 0.18)
        palm.mesh = palm_mesh
        palm.material_override = glove_material
        palm.position = Vector3(hand_x, -0.285, -0.705)
        arm_root.add_child(palm)

        for finger_index in range(4):
            var finger := MeshInstance3D.new()
            var finger_mesh := CapsuleMesh.new()
            finger_mesh.radius = 0.018
            finger_mesh.height = 0.095
            finger.mesh = finger_mesh
            finger.material_override = glove_material
            finger.rotation.x = PI * 0.5
            finger.position = Vector3(hand_x + (float(finger_index) - 1.5) * 0.032, -0.325, -0.79)
            arm_root.add_child(finger)

    first_person_weapon_mount = Node3D.new()
    first_person_weapon_mount.name = "RightHandWeaponGrip"
    first_person_weapon_mount.position = Vector3(0.245, -0.29, -0.66)
    first_person_rig.add_child(first_person_weapon_mount)
    set_weapon_model("rifle")

func set_weapon_model(weapon_name: String) -> void:
    if is_instance_valid(first_person_weapon):
        first_person_weapon.queue_free()
        first_person_weapon = null
    if not is_instance_valid(first_person_weapon_mount):
        return

    if weapon_name == "shotgun":
        var shotgun_root := Node3D.new()
        shotgun_root.name = "ProceduralShotgun"
        var metal := StandardMaterial3D.new()
        metal.albedo_color = Color(0.12, 0.14, 0.14)
        metal.metallic = 0.52
        metal.roughness = 0.62
        var stock := MeshInstance3D.new()
        var stock_mesh := BoxMesh.new()
        stock_mesh.size = Vector3(0.13, 0.13, 0.68)
        stock.mesh = stock_mesh
        stock.material_override = metal
        stock.position = Vector3(-0.08, 0.015, 0.12)
        shotgun_root.add_child(stock)
        var barrel := MeshInstance3D.new()
        var barrel_mesh := CylinderMesh.new()
        barrel_mesh.top_radius = 0.035
        barrel_mesh.bottom_radius = 0.035
        barrel_mesh.height = 0.78
        barrel.mesh = barrel_mesh
        barrel.rotation.x = PI * 0.5
        barrel.position = Vector3(-0.08, 0.075, -0.30)
        barrel.material_override = metal
        shotgun_root.add_child(barrel)
        var foregrip := MeshInstance3D.new()
        var foregrip_mesh := BoxMesh.new()
        foregrip_mesh.size = Vector3(0.10, 0.12, 0.22)
        foregrip.mesh = foregrip_mesh
        foregrip.position = Vector3(-0.08, -0.015, -0.16)
        foregrip.material_override = metal
        shotgun_root.add_child(foregrip)
        first_person_weapon_mount.add_child(shotgun_root)
        first_person_weapon = shotgun_root
        return

    var model_path := "res://assets/models/weapons/assault_rifle.glb"
    if weapon_name == "pistol":
        model_path = "res://assets/models/weapons/pistol.glb"
    var packed_weapon := load(model_path) as PackedScene
    if packed_weapon == null:
        push_warning("First-person weapon model missing: " + model_path)
        return
    var instance := packed_weapon.instantiate() as Node3D
    if instance == null:
        return
    instance.name = "FirstPersonWeapon"
    instance.rotation.y = PI * 0.5
    instance.position = Vector3(-0.08, 0.015, 0.08)
    first_person_weapon_mount.add_child(instance)
    ScaleStandards.fit_longest_dimension(instance, 0.90 if weapon_name == "rifle" else 0.24)
    first_person_weapon = instance
