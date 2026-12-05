extends CharacterBody3D
## Lightweight drivable vehicle controller for the existing SUV and ambulance assets.

var world: Node
var driver: CharacterBody3D
var fuel: float = 100.0
var engine_health: float = 100.0
var max_speed: float = 13.0
var reverse_speed: float = 4.0
var acceleration: float = 7.5
var steering_rate: float = 1.15
var gravity_strength: float = 22.0
var _driver_collision_layer: int = 1
var _driver_collision_mask: int = 1
var _impact_cooldown: float = 0.0

func configure(world_node: Node) -> void:
    world = world_node

func _ready() -> void:
    collision_layer = 1
    collision_mask = 1
    floor_snap_length = 0.45
    floor_max_angle = deg_to_rad(48.0)
    safe_margin = 0.04
    add_to_group("drivable_vehicles")

func interact_with_player(player: CharacterBody3D) -> void:
    if not is_instance_valid(player):
        return
    if driver == player:
        _exit_vehicle()
        return
    if is_instance_valid(driver):
        if is_instance_valid(world) and is_instance_valid(world.hud):
            world.hud.toast("Машина уже занята")
        return
    if player.global_position.distance_to(global_position) > 4.2:
        return
    driver = player
    _driver_collision_layer = int(player.get("collision_layer"))
    _driver_collision_mask = int(player.get("collision_mask"))
    player.reparent(self, true)
    player.position = Vector3(0.0, 1.25, 0.0)
    player.rotation.y = 0.0
    player.set("vehicle_mode", true)
    player.set("collision_layer", 0)
    player.set("collision_mask", 0)
    var visual: Variant = player.get("character_visual")
    if visual is Node3D:
        visual.visible = false
    var first_person: Variant = player.get("first_person_rig")
    if first_person is Node3D:
        first_person.visible = false
    if is_instance_valid(world) and is_instance_valid(world.hud):
        world.hud.toast("Вы за рулём · ВЗЯТЬ чтобы выйти")

func _exit_vehicle() -> void:
    if not is_instance_valid(driver):
        driver = null
        return
    var exiting_player: CharacterBody3D = driver
    var safe_exit: Variant = _find_safe_exit_position(exiting_player)
    if safe_exit == null:
        if is_instance_valid(world) and is_instance_valid(world.hud):
            world.hud.toast("Нет безопасного места для выхода")
        return

    driver = null
    exiting_player.reparent(world, true)
    exiting_player.global_position = safe_exit
    exiting_player.rotation.y = global_rotation.y
    exiting_player.velocity = Vector3.ZERO
    exiting_player.set("vehicle_mode", false)
    exiting_player.set("collision_layer", _driver_collision_layer)
    exiting_player.set("collision_mask", _driver_collision_mask)
    var visual: Variant = exiting_player.get("character_visual")
    if visual is Node3D:
        visual.visible = true
    var first_person: Variant = exiting_player.get("first_person_rig")
    if first_person is Node3D:
        first_person.visible = true
    if is_instance_valid(world) and is_instance_valid(world.hud):
        world.hud.toast("Вы вышли из машины")

func _find_safe_exit_position(exiting_player: CharacterBody3D) -> Variant:
    if not is_instance_valid(world) or not is_instance_valid(world.chunk_streamer):
        return null
    var collision_node := exiting_player.get("body_collision") as CollisionShape3D
    if not is_instance_valid(collision_node) or collision_node.shape == null:
        return null

    var side := global_transform.basis.x.normalized()
    var forward := -global_transform.basis.z.normalized()
    var candidates: Array[Vector3] = [
        global_position + side * 2.2,
        global_position - side * 2.2,
        global_position + forward * 2.8,
        global_position - forward * 2.8
    ]
    var space := get_world_3d().direct_space_state
    for candidate in candidates:
        candidate.y = float(world.chunk_streamer.call("height_at", candidate.x, candidate.z)) + 0.06
        var query := PhysicsShapeQueryParameters3D.new()
        query.shape = collision_node.shape
        query.transform = Transform3D(Basis.IDENTITY, candidate + collision_node.position)
        query.collision_mask = _driver_collision_mask
        query.collide_with_bodies = true
        query.collide_with_areas = false
        query.exclude = [get_rid(), exiting_player.get_rid()]
        if space.intersect_shape(query, 8).is_empty():
            return candidate
    return null

func _physics_process(delta: float) -> void:
    _impact_cooldown = maxf(0.0, _impact_cooldown - delta)
    var velocity_before_move := velocity
    var throttle := 0.0
    var steering := 0.0
    if is_instance_valid(driver):
        var input_vector := Vector2(
            Input.get_action_strength("move_right") - Input.get_action_strength("move_left"),
            Input.get_action_strength("move_back") - Input.get_action_strength("move_forward")
        )
        if is_instance_valid(world) and is_instance_valid(world.hud):
            input_vector += world.hud.joystick_vector
            if world.hud.interact_just_pressed or Input.is_action_just_pressed("interact"):
                world.hud.interact_just_pressed = false
                _exit_vehicle()
                return
        input_vector = input_vector.limit_length()
        throttle = -input_vector.y
        steering = input_vector.x
        if fuel > 0.0 and engine_health > 0.0:
            fuel = maxf(0.0, fuel - (0.0025 + absf(throttle) * 0.012) * delta)
            var direction := -global_transform.basis.z
            var damage_factor := lerpf(0.55, 1.0, engine_health / 100.0)
            var target_speed := throttle * (max_speed if throttle >= 0.0 else reverse_speed) * damage_factor
            var horizontal_velocity := Vector3(velocity.x, 0.0, velocity.z)
            var wet_grip := 0.78 if is_instance_valid(world) and bool(world.get("weather_is_raining")) else 1.0
            var drive_acceleration := acceleration * wet_grip
            if absf(throttle) > 0.05:
                horizontal_velocity = horizontal_velocity.move_toward(direction * target_speed, drive_acceleration * delta)
            else:
                horizontal_velocity = horizontal_velocity.move_toward(Vector3.ZERO, acceleration * 0.42 * delta)
            velocity.x = horizontal_velocity.x
            velocity.z = horizontal_velocity.z
            if absf(steering) > 0.05:
                var speed_factor := clampf(horizontal_velocity.length() / 2.5, 0.0, 1.0)
                var steering_grip := wet_grip * clampf(engine_health / 100.0, 0.45, 1.0)
                rotation.y -= steering * steering_rate * steering_grip * delta * signf(throttle if absf(throttle) > 0.05 else 1.0) * speed_factor
        else:
            velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
            velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)
    else:
        velocity.x = move_toward(velocity.x, 0.0, acceleration * delta)
        velocity.z = move_toward(velocity.z, 0.0, acceleration * delta)

    if is_on_floor():
        var floor_normal := get_floor_normal()
        var gravity_along_slope := Vector3.DOWN - floor_normal * Vector3.DOWN.dot(floor_normal)
        velocity += gravity_along_slope * gravity_strength * delta * 0.32
        velocity.y = minf(velocity.y, -0.3)
    else:
        velocity.y -= gravity_strength * delta
    move_and_slide()

    # Low-speed contact is harmless; hard impacts damage the engine and can
    # injure the driver. Cooldown avoids applying damage on every contact frame.
    if _impact_cooldown <= 0.0 and get_slide_collision_count() > 0:
        for collision_index in range(get_slide_collision_count()):
            var collision := get_slide_collision(collision_index)
            var impact_speed := -velocity_before_move.dot(collision.get_normal())
            if impact_speed >= 5.5:
                var impact_damage := (impact_speed - 4.5) * 1.15
                take_damage(impact_damage)
                if is_instance_valid(driver) and driver.has_method("take_damage"):
                    driver.call("take_damage", impact_damage * 0.35)
                _impact_cooldown = 0.65
                break

func take_damage(amount: float) -> void:
    if amount <= 0.0:
        return
    engine_health = maxf(0.0, engine_health - amount)

func repair(amount: float) -> void:
    if amount > 0.0:
        engine_health = minf(100.0, engine_health + amount)

func refuel(amount: float) -> void:
    if amount > 0.0:
        fuel = minf(100.0, fuel + amount)

func serialize_state() -> Dictionary:
    return {"position":[global_position.x, global_position.y, global_position.z], "rotation_y":rotation.y, "fuel":fuel, "engine_health":engine_health}

func restore_state(data: Dictionary) -> void:
    var position_data: Variant = data.get("position", [])
    if position_data is Array and position_data.size() >= 3:
        var saved_x := float(position_data[0])
        var saved_y := float(position_data[1])
        var saved_z := float(position_data[2])
        if is_finite(saved_x) and is_finite(saved_y) and is_finite(saved_z) and absf(saved_x) <= 480.0 and absf(saved_z) <= 480.0 and saved_y >= -12.0 and saved_y <= 120.0:
            global_position = Vector3(saved_x, saved_y, saved_z)
    var saved_yaw := float(data.get("rotation_y", rotation.y))
    if is_finite(saved_yaw):
        rotation.y = wrapf(saved_yaw, -PI, PI)
    var saved_fuel := float(data.get("fuel", 100.0))
    var saved_engine_health := float(data.get("engine_health", 100.0))
    fuel = clampf(saved_fuel, 0.0, 100.0) if is_finite(saved_fuel) else 100.0
    engine_health = clampf(saved_engine_health, 0.0, 100.0) if is_finite(saved_engine_health) else 100.0
