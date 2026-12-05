extends CharacterBody3D
## Lightweight local wildlife/hostile agent. Server authority is a later multiplayer milestone.

var agent_kind: String = "zombie"
var target_player: Node3D
var health: float = 100.0
var move_speed: float = 2.2
var attack_damage: float = 7.0
var attack_cooldown: float = 0.0
var wander_clock: float = 0.0
var wander_direction: Vector3 = Vector3.ZERO
var investigation_position: Vector3 = Vector3.ZERO
var investigation_timer: float = 0.0
var gravity_strength: float = 22.0
var _visual_root: Node3D

func configure(kind: String, player_ref: Node3D) -> void:
    agent_kind = "animal" if kind == "animal" else "zombie"
    target_player = player_ref
    move_speed = 3.8 if agent_kind == "animal" else 2.25
    attack_damage = 0.0 if agent_kind == "animal" else 7.0
    health = 55.0 if agent_kind == "animal" else 100.0

func hear_noise(noise_position: Vector3, noise_radius: float) -> void:
    if agent_kind != "zombie" or noise_radius <= 0.0:
        return
    var distance_to_noise := global_position.distance_to(noise_position)
    if distance_to_noise > noise_radius:
        return
    # Stronger/louder events carry farther and hold attention longer.
    investigation_position = noise_position
    investigation_timer = maxf(investigation_timer, clampf(noise_radius / 7.0, 2.0, 8.0))

func _ready() -> void:
    name = "Wildlife" if agent_kind == "animal" else "Infected"
    collision_layer = 1
    collision_mask = 1
    floor_snap_length = 0.35
    safe_margin = 0.02
    var collision := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.28 if agent_kind == "animal" else 0.32
    capsule.height = 1.15 if agent_kind == "animal" else 1.72
    collision.shape = capsule
    collision.position.y = capsule.height * 0.5
    add_child(collision)
    _build_visual()
    add_to_group("wildlife_agents" if agent_kind == "animal" else "hostile_agents")

func _build_visual() -> void:
    _visual_root = Node3D.new()
    _visual_root.name = "AgentVisual"
    add_child(_visual_root)
    var body_material := StandardMaterial3D.new()
    body_material.roughness = 0.94
    var dark_material := StandardMaterial3D.new()
    dark_material.roughness = 1.0
    var skin_material := StandardMaterial3D.new()
    skin_material.roughness = 0.98

    if agent_kind == "animal":
        body_material.albedo_color = Color(0.34, 0.22, 0.13)
        dark_material.albedo_color = Color(0.12, 0.095, 0.07)
        skin_material.albedo_color = Color(0.48, 0.34, 0.22)
        _add_capsule(_visual_root, Vector3(0, 0.78, 0), 0.25, 1.25, body_material, Vector3(0, 0, PI * 0.5))
        _add_capsule(_visual_root, Vector3(0.34, 1.02, 0), 0.13, 0.58, body_material, Vector3(0, 0, -0.55))
        _add_sphere(_visual_root, Vector3(0.55, 1.30, 0), 0.17, skin_material)
        _add_sphere(_visual_root, Vector3(0.70, 1.34, -0.09), 0.045, dark_material)
        _add_sphere(_visual_root, Vector3(0.70, 1.34, 0.09), 0.045, dark_material)
        for side in [-1.0, 1.0]:
            for forward in [-1.0, 1.0]:
                _add_capsule(_visual_root, Vector3(side * 0.16, 0.36, forward * 0.31), 0.065, 0.62, dark_material)
        _add_sphere(_visual_root, Vector3(-0.66, 0.88, 0), 0.09, body_material)
    else:
        body_material.albedo_color = Color(0.23, 0.29, 0.22)
        dark_material.albedo_color = Color(0.105, 0.12, 0.10)
        skin_material.albedo_color = Color(0.36, 0.39, 0.31)
        _add_capsule(_visual_root, Vector3(0, 1.08, 0), 0.30, 1.18, body_material)
        _add_sphere(_visual_root, Vector3(0, 1.83, -0.02), 0.20, skin_material)
        _add_capsule(_visual_root, Vector3(-0.39, 1.02, 0), 0.095, 0.72, dark_material, Vector3(0, 0, -0.18))
        _add_capsule(_visual_root, Vector3(0.39, 1.02, 0), 0.095, 0.72, dark_material, Vector3(0, 0, 0.18))
        _add_capsule(_visual_root, Vector3(-0.17, 0.43, 0), 0.12, 0.78, dark_material)
        _add_capsule(_visual_root, Vector3(0.17, 0.43, 0), 0.12, 0.78, dark_material)

func _add_capsule(parent: Node3D, at: Vector3, radius: float, height: float, material: Material, rotation_value: Vector3 = Vector3.ZERO) -> void:
    var mesh_instance := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = radius
    mesh.height = height
    mesh_instance.mesh = mesh
    mesh_instance.material_override = material
    mesh_instance.position = at
    mesh_instance.rotation = rotation_value
    parent.add_child(mesh_instance)

func _add_sphere(parent: Node3D, at: Vector3, radius: float, material: Material) -> void:
    var mesh_instance := MeshInstance3D.new()
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh_instance.mesh = mesh
    mesh_instance.material_override = material
    mesh_instance.position = at
    parent.add_child(mesh_instance)

func _physics_process(delta: float) -> void:
    attack_cooldown = maxf(0.0, attack_cooldown - delta)
    wander_clock -= delta
    investigation_timer = maxf(0.0, investigation_timer - delta)
    var move_direction := Vector3.ZERO

    if is_instance_valid(target_player):
        var to_player: Vector3 = target_player.global_position - global_position
        to_player.y = 0.0
        var distance_to_player: float = to_player.length()
        if agent_kind == "zombie" and distance_to_player <= 30.0:
            var eye_origin := global_position + Vector3.UP * 1.25
            var target_point := target_player.global_position + Vector3.UP * 0.95
            var sight_query := PhysicsRayQueryParameters3D.create(eye_origin, target_point)
            sight_query.collision_mask = collision_mask
            sight_query.exclude = [get_rid()]
            var sight_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(sight_query)
            var can_see_player := sight_hit.is_empty() or sight_hit.get("collider") == target_player
            if can_see_player:
                investigation_timer = 0.0
                if distance_to_player > 1.55:
                    move_direction = to_player.normalized()
                elif attack_cooldown <= 0.0 and target_player.has_method("take_damage"):
                    target_player.call("take_damage", attack_damage)
                    var world_ref: Variant = target_player.get("world")
                    if world_ref is Node and is_instance_valid(world_ref):
                        var survival_ref: Variant = world_ref.get("survival_system")
                        if survival_ref is Node and is_instance_valid(survival_ref):
                            survival_ref.call("apply_bleeding", 12.0, 0.22)
                    attack_cooldown = 1.25
            elif investigation_timer > 0.0:
                var to_noise := investigation_position - global_position
                to_noise.y = 0.0
                if to_noise.length() > 1.8:
                    move_direction = to_noise.normalized()
                else:
                    investigation_timer = 0.0
        elif agent_kind == "animal" and distance_to_player <= 13.0:
            move_direction = -to_player.normalized()

    # Sound investigation is independent of visual chase range. A gunshot can
    # attract an infected agent from farther away than its direct sight radius.
    if agent_kind == "zombie" and move_direction.length_squared() < 0.001 and investigation_timer > 0.0:
        var noise_offset := investigation_position - global_position
        noise_offset.y = 0.0
        if noise_offset.length() > 1.8:
            move_direction = noise_offset.normalized()
        else:
            investigation_timer = 0.0

    # Short forward probe prevents agents from endlessly pushing into walls,
    # trees and building corners. Side probes choose the clearer escape direction.
    if move_direction.length_squared() > 0.001:
        var travel_direction := move_direction.normalized()
        var probe_origin := global_position + Vector3.UP * 0.85
        var probe_end := probe_origin + travel_direction * 1.65
        var forward_query := PhysicsRayQueryParameters3D.create(probe_origin, probe_end)
        forward_query.collision_mask = collision_mask
        forward_query.exclude = [get_rid()]
        var forward_hit: Dictionary = get_world_3d().direct_space_state.intersect_ray(forward_query)
        if not forward_hit.is_empty() and forward_hit.get("collider") != target_player:
            var left_direction := Vector3(-travel_direction.z, 0.0, travel_direction.x)
            var right_direction := -left_direction
            var left_query := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin + (travel_direction + left_direction * 0.9).normalized() * 1.8)
            var right_query := PhysicsRayQueryParameters3D.create(probe_origin, probe_origin + (travel_direction + right_direction * 0.9).normalized() * 1.8)
            left_query.collision_mask = collision_mask
            right_query.collision_mask = collision_mask
            left_query.exclude = [get_rid()]
            right_query.exclude = [get_rid()]
            var left_clear := get_world_3d().direct_space_state.intersect_ray(left_query).is_empty()
            var right_clear := get_world_3d().direct_space_state.intersect_ray(right_query).is_empty()
            if left_clear and not right_clear:
                move_direction = (travel_direction + left_direction * 0.9).normalized()
            elif right_clear and not left_clear:
                move_direction = (travel_direction + right_direction * 0.9).normalized()
            elif left_clear and right_clear:
                move_direction = (travel_direction + (left_direction if randf() < 0.5 else right_direction) * 0.75).normalized()
            else:
                move_direction = Vector3.ZERO
                wander_clock = 0.0

    if move_direction.length_squared() < 0.001 and wander_clock <= 0.0:
        wander_clock = randf_range(2.5, 5.5)
        var angle := randf_range(0.0, TAU)
        wander_direction = Vector3(cos(angle), 0.0, sin(angle))
    if move_direction.length_squared() < 0.001 and (agent_kind == "animal" or not is_instance_valid(target_player)):
        move_direction = wander_direction * 0.28
    if move_direction.length_squared() > 0.001:
        var facing := atan2(-move_direction.x, -move_direction.z)
        rotation.y = lerp_angle(rotation.y, facing, minf(1.0, delta * 5.0))

    var desired_velocity := move_direction.normalized() * move_speed
    velocity.x = move_toward(velocity.x, desired_velocity.x, delta * 5.0)
    velocity.z = move_toward(velocity.z, desired_velocity.z, delta * 5.0)
    if is_on_floor():
        velocity.y = -0.35
    else:
        velocity.y -= gravity_strength * delta
    move_and_slide()

func take_damage(amount: float) -> void:
    if amount <= 0.0 or health <= 0.0:
        return
    health = maxf(0.0, health - amount)
    if health <= 0.0:
        queue_free()
