extends Node3D
## Custom low-poly survivor built from articulated mesh parts for Android Compatibility renderer.
## The character is approximately 1.82 m tall and keeps a two-handed weapon pose in third person.

var phase: float = 0.0
var gait_speed: float = 0.0
var attack_pose: float = 0.0
var aim_blend: float = 0.0
var fire_timer: float = 0.0
var reload_timer: float = 0.0
var reload_duration: float = 2.15
var reload_blend: float = 0.0
var crouch_blend: float = 0.0
var sprint_blend: float = 0.0
var idle_breath_phase: float = 0.0
var movement_sway: float = 0.0
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_knee: Node3D
var right_knee: Node3D
var left_foot: Node3D
var right_foot: Node3D
var torso: Node3D
var head: Node3D
var root_visual: Node3D
var weapon_root: Node3D
var current_weapon: String = "rifle"
var cloth_material: StandardMaterial3D
var dark_cloth_material: StandardMaterial3D
var glove_material: StandardMaterial3D

func configure(_unused_flag: bool = false, _unused_kind: String = "survivor") -> void:
    for child in get_children():
        child.queue_free()
    _build_model()
    set_weapon_model(current_weapon)

func _build_model() -> void:
    root_visual = Node3D.new()
    root_visual.name = "CustomSurvivor"
    add_child(root_visual)
    # Match the 1.80 m CharacterBody capsule while keeping natural adult proportions.
    root_visual.scale = Vector3(1.0, 0.90, 1.0)

    var skin := _material(Color(0.49, 0.34, 0.25), 0.94)
    cloth_material = _material(Color(0.19, 0.24, 0.20), 0.98)
    dark_cloth_material = _material(Color(0.095, 0.12, 0.105), 0.99)
    glove_material = _material(Color(0.075, 0.085, 0.075), 1.0)
    var pants := _material(Color(0.16, 0.19, 0.16), 0.99)
    var boot := _material(Color(0.075, 0.065, 0.052), 0.91)
    var webbing := _material(Color(0.12, 0.145, 0.115), 0.96)
    var metal := _material(Color(0.19, 0.21, 0.19), 0.68)
    metal.metallic = 0.38
    var eye := _material(Color(0.045, 0.035, 0.025), 0.72)
    var hair := _material(Color(0.075, 0.055, 0.04), 0.98)

    # Hip, knee and ankle pivots keep the lower legs and boots articulated.
    left_leg = Node3D.new()
    left_leg.name = "LeftHip"
    left_leg.position = Vector3(-0.19, 0.91, 0.015)
    root_visual.add_child(left_leg)
    _capsule(left_leg, Vector3(0, -0.22, 0), Vector3(0.145, 0.43, 0.14), pants)
    _box(left_leg, Vector3(0, -0.40, -0.105), Vector3(0.22, 0.20, 0.045), webbing, Vector3.ZERO)
    left_knee = Node3D.new()
    left_knee.name = "LeftKnee"
    left_knee.position = Vector3(0, -0.43, 0)
    left_leg.add_child(left_knee)
    _capsule(left_knee, Vector3(0, -0.12, -0.015), Vector3(0.105, 0.32, 0.11), dark_cloth_material)
    left_foot = Node3D.new()
    left_foot.name = "LeftAnkle"
    left_foot.position = Vector3(0, -0.35, 0)
    left_knee.add_child(left_foot)
    _box(left_foot, Vector3(0, -0.08, -0.09), Vector3(0.23, 0.15, 0.34), boot, Vector3.ZERO)
    _box(left_foot, Vector3(0, -0.16, -0.11), Vector3(0.24, 0.035, 0.35), metal, Vector3.ZERO)

    right_leg = Node3D.new()
    right_leg.name = "RightHip"
    right_leg.position = Vector3(0.19, 0.91, 0.015)
    root_visual.add_child(right_leg)
    _capsule(right_leg, Vector3(0, -0.22, 0), Vector3(0.145, 0.43, 0.14), pants)
    _box(right_leg, Vector3(0, -0.40, -0.105), Vector3(0.22, 0.20, 0.045), webbing, Vector3.ZERO)
    right_knee = Node3D.new()
    right_knee.name = "RightKnee"
    right_knee.position = Vector3(0, -0.43, 0)
    right_leg.add_child(right_knee)
    _capsule(right_knee, Vector3(0, -0.12, -0.015), Vector3(0.105, 0.32, 0.11), dark_cloth_material)
    right_foot = Node3D.new()
    right_foot.name = "RightAnkle"
    right_foot.position = Vector3(0, -0.35, 0)
    right_knee.add_child(right_foot)
    _box(right_foot, Vector3(0, -0.08, -0.09), Vector3(0.23, 0.15, 0.34), boot, Vector3.ZERO)
    _box(right_foot, Vector3(0, -0.16, -0.11), Vector3(0.24, 0.035, 0.35), metal, Vector3.ZERO)

    # Jacket torso: waist, chest, collar, hem and visible seams.
    torso = Node3D.new()
    torso.name = "JacketTorso"
    torso.position = Vector3(0, 1.13, 0)
    root_visual.add_child(torso)
    _capsule(torso, Vector3(0, 0.02, 0), Vector3(0.31, 0.72, 0.225), cloth_material)
    _capsule(torso, Vector3(0, 0.23, 0), Vector3(0.355, 0.43, 0.235), cloth_material)
    _box(torso, Vector3(0, -0.31, -0.01), Vector3(0.54, 0.12, 0.40), dark_cloth_material, Vector3.ZERO)
    _capsule(torso, Vector3(0, 0.47, 0), Vector3(0.12, 0.14, 0.12), dark_cloth_material)
    _box(torso, Vector3(0, 0.16, -0.231), Vector3(0.025, 0.46, 0.018), dark_cloth_material, Vector3.ZERO)
    # Shoulder seams and elbow reinforcement.
    _sphere(torso, Vector3(-0.34, 0.34, 0), Vector3(0.16, 0.16, 0.17), cloth_material)
    _sphere(torso, Vector3(0.34, 0.34, 0), Vector3(0.16, 0.16, 0.17), cloth_material)

    # Tactical vest with separate plates, webbing, radio and utility pouches.
    _box(torso, Vector3(0, 0.12, -0.247), Vector3(0.49, 0.48, 0.105), webbing, Vector3.ZERO)
    _box(torso, Vector3(0, 0.14, -0.307), Vector3(0.30, 0.32, 0.025), dark_cloth_material, Vector3.ZERO)
    for pouch_x: float in [-0.19, -0.065, 0.065, 0.19]:
        _box(torso, Vector3(pouch_x, -0.11, -0.325), Vector3(0.105, 0.14, 0.075), dark_cloth_material, Vector3.ZERO)
        _box(torso, Vector3(pouch_x, -0.035, -0.366), Vector3(0.075, 0.018, 0.012), metal, Vector3.ZERO)
    _box(torso, Vector3(-0.27, 0.20, -0.19), Vector3(0.10, 0.22, 0.09), webbing, Vector3(0, 0, -0.12))
    _box(torso, Vector3(0.27, 0.20, -0.19), Vector3(0.10, 0.22, 0.09), webbing, Vector3(0, 0, 0.12))
    _box(torso, Vector3(-0.30, 0.36, -0.20), Vector3(0.08, 0.11, 0.055), dark_cloth_material, Vector3.ZERO)
    _box(torso, Vector3(0.30, 0.36, -0.20), Vector3(0.08, 0.11, 0.055), dark_cloth_material, Vector3.ZERO)
    # Backpack, shoulder straps and rolled sleeping mat.
    _box(root_visual, Vector3(0, 1.24, 0.265), Vector3(0.43, 0.59, 0.23), dark_cloth_material, Vector3.ZERO)
    _box(root_visual, Vector3(0, 1.32, 0.39), Vector3(0.34, 0.28, 0.12), webbing, Vector3.ZERO)
    _capsule(root_visual, Vector3(0, 1.59, 0.34), Vector3(0.22, 0.095, 0.10), cloth_material)
    _box(torso, Vector3(-0.20, 0.12, -0.29), Vector3(0.055, 0.52, 0.045), dark_cloth_material, Vector3(0, 0, -0.25))
    _box(torso, Vector3(0.20, 0.12, -0.29), Vector3(0.055, 0.52, 0.045), dark_cloth_material, Vector3(0, 0, 0.25))

    # Human head with jaw, ears, nose, eyes, eyebrows and short hair.
    head = Node3D.new()
    head.name = "HumanHead"
    head.position = Vector3(0, 1.76, 0)
    root_visual.add_child(head)
    _sphere(head, Vector3(0, 0.015, 0), Vector3(0.185, 0.235, 0.17), skin)
    _sphere(head, Vector3(0, -0.105, -0.075), Vector3(0.135, 0.105, 0.12), skin)
    _sphere(head, Vector3(0, -0.015, -0.154), Vector3(0.025, 0.035, 0.026), skin)
    _sphere(head, Vector3(-0.19, 0.005, 0), Vector3(0.035, 0.07, 0.045), skin)
    _sphere(head, Vector3(0.19, 0.005, 0), Vector3(0.035, 0.07, 0.045), skin)
    for eye_x: float in [-0.072, 0.072]:
        _sphere(head, Vector3(eye_x, 0.035, -0.155), Vector3(0.025, 0.018, 0.012), eye)
        _box(head, Vector3(eye_x, 0.069, -0.15), Vector3(0.052, 0.012, 0.018), hair, Vector3(0, 0, -0.04 if eye_x < 0.0 else 0.04))
    _box(head, Vector3(0, -0.075, -0.177), Vector3(0.095, 0.012, 0.014), hair, Vector3.ZERO)
    # Close-fitting field cap with a short brim.
    _sphere(head, Vector3(0, 0.17, 0.01), Vector3(0.19, 0.075, 0.18), dark_cloth_material)
    _box(head, Vector3(0, 0.145, -0.17), Vector3(0.20, 0.025, 0.12), dark_cloth_material, Vector3.ZERO)
    _box(head, Vector3(0, 0.18, -0.185), Vector3(0.055, 0.035, 0.018), webbing, Vector3.ZERO)

    # Arms are built as separate upper/forearm segments and placed around the weapon grip.
    left_arm = Node3D.new()
    left_arm.name = "LeftArm"
    left_arm.position = Vector3(-0.405, 1.47, 0.0)
    root_visual.add_child(left_arm)
    right_arm = Node3D.new()
    right_arm.name = "RightArm"
    right_arm.position = Vector3(0.405, 1.47, 0.0)
    root_visual.add_child(right_arm)
    _build_arms_for_weapon(cloth_material, dark_cloth_material, skin, glove_material)

func _build_arms_for_weapon(cloth: StandardMaterial3D, dark: StandardMaterial3D, _skin: StandardMaterial3D, gloves: StandardMaterial3D) -> void:
    # Arms rotate from the shoulder joints, not from the character's feet.
    _segment(left_arm, Vector3.ZERO, Vector3(0.075, -0.25, -0.13), 0.105, cloth)
    _segment(left_arm, Vector3(0.075, -0.25, -0.13), Vector3(0.32, -0.17, -0.66), 0.082, cloth)
    _sphere(left_arm, Vector3(0.32, -0.17, -0.66), Vector3(0.075, 0.065, 0.085), gloves)
    _box(left_arm, Vector3(0, 0, 0), Vector3(0.20, 0.22, 0.20), dark, Vector3(0, 0, -0.18))
    for finger_index in range(4):
        var left_finger_x: float = 0.285 + float(finger_index) * 0.018
        _segment(left_arm, Vector3(left_finger_x, -0.20, -0.65), Vector3(left_finger_x + 0.008, -0.225, -0.70), 0.014, gloves)
    _segment(right_arm, Vector3.ZERO, Vector3(-0.085, -0.27, -0.12), 0.105, cloth)
    _segment(right_arm, Vector3(-0.085, -0.27, -0.12), Vector3(-0.29, -0.25, -0.36), 0.082, cloth)
    _sphere(right_arm, Vector3(-0.29, -0.25, -0.36), Vector3(0.075, 0.065, 0.085), gloves)
    _box(right_arm, Vector3(0, 0, 0), Vector3(0.20, 0.22, 0.20), dark, Vector3(0, 0, 0.18))
    for finger_index in range(4):
        var right_finger_x: float = -0.32 + float(finger_index) * 0.018
        _segment(right_arm, Vector3(right_finger_x, -0.28, -0.34), Vector3(right_finger_x, -0.31, -0.38), 0.014, gloves)

func set_aiming(enabled: bool) -> void:
    aim_blend = 1.0 if enabled else 0.0

func play_fire_animation() -> void:
    fire_timer = 0.19

func play_reload_animation(weapon_name: String = "") -> void:
    reload_duration = 2.8 if weapon_name == "shotgun" else (1.45 if weapon_name == "pistol" else 2.15)
    reload_timer = reload_duration


func set_weapon_model(weapon_name: String) -> void:
    current_weapon = weapon_name
    if is_instance_valid(weapon_root):
        weapon_root.queue_free()
        weapon_root = null
    if not is_instance_valid(root_visual):
        return
    weapon_root = Node3D.new()
    weapon_root.name = "ThirdPersonWeapon_" + weapon_name
    root_visual.add_child(weapon_root)
    var receiver := _material(Color(0.12, 0.14, 0.13), 0.72)
    receiver.metallic = 0.48
    var polymer := _material(Color(0.075, 0.085, 0.07), 0.93)
    var steel := _material(Color(0.20, 0.22, 0.20), 0.56)
    steel.metallic = 0.68
    if weapon_name == "pistol":
        _box(weapon_root, Vector3(0.015, 1.36, -0.36), Vector3(0.075, 0.12, 0.23), receiver, Vector3.ZERO)
        _box(weapon_root, Vector3(0.015, 1.285, -0.31), Vector3(0.065, 0.15, 0.09), polymer, Vector3(-0.18, 0, 0))
        _cylinder(weapon_root, Vector3(0.015, 1.36, -0.51), 0.018, 0.20, steel, PI * 0.5)
    else:
        var shotgun := weapon_name == "shotgun"
        _box(weapon_root, Vector3(0, 1.29, -0.42), Vector3(0.12, 0.12, 0.42 if not shotgun else 0.48), receiver, Vector3.ZERO)
        _box(weapon_root, Vector3(0, 1.285, -0.12), Vector3(0.105, 0.105, 0.28), polymer, Vector3.ZERO)
        _box(weapon_root, Vector3(0.105, 1.17, -0.36), Vector3(0.075, 0.20, 0.12), polymer, Vector3(0.08, 0, 0))
        _cylinder(weapon_root, Vector3(0, 1.31, -0.79 if not shotgun else -0.86), 0.022 if not shotgun else 0.027, 0.54 if not shotgun else 0.65, steel, PI * 0.5)
        _box(weapon_root, Vector3(0, 1.40, -0.57), Vector3(0.075, 0.035, 0.11), polymer, Vector3.ZERO)
        _box(weapon_root, Vector3(0, 1.39, -0.81), Vector3(0.045, 0.07, 0.035), steel, Vector3.ZERO)
        _box(weapon_root, Vector3(0, 1.16, -0.52), Vector3(0.08, 0.14, 0.12), polymer, Vector3.ZERO)
        # Foregrip and sling details.
        _box(weapon_root, Vector3(0, 1.23, -0.66), Vector3(0.075, 0.12, 0.09), polymer, Vector3.ZERO)
    weapon_root.position = Vector3.ZERO

func animate(delta: float, horizontal_speed: float, moving: bool, attacking: bool = false, aiming: bool = false, reloading: bool = false, sprinting: bool = false, crouching: bool = false) -> void:
    phase += delta * (10.2 if sprinting else (8.2 if moving else 1.8))
    idle_breath_phase += delta * 1.65
    gait_speed = move_toward(gait_speed, 1.0 if moving else 0.0, delta * 4.5)
    aim_blend = move_toward(aim_blend, 1.0 if aiming else 0.0, delta * 7.0)
    crouch_blend = move_toward(crouch_blend, 1.0 if crouching else 0.0, delta * 5.0)
    sprint_blend = move_toward(sprint_blend, 1.0 if sprinting else 0.0, delta * 5.0)
    fire_timer = maxf(0.0, fire_timer - delta)
    reload_timer = maxf(0.0, reload_timer - delta)
    var reload_progress: float = 1.0 - reload_timer / maxf(0.01, reload_duration)
    var reload_active: bool = reload_timer > 0.0 or reloading
    var reload_target: float = 1.0 if reload_active else 0.0
    reload_blend = move_toward(reload_blend, reload_target, delta * (5.0 if reload_active else 3.0))
    attack_pose = move_toward(attack_pose, 1.0 if attacking else 0.0, delta * 9.0)

    var walk_swing: float = sin(phase) * (0.39 if not sprinting else 0.48) * gait_speed
    var idle_breath: float = sin(idle_breath_phase) * (1.0 - gait_speed) * (1.0 - crouch_blend)
    var stride_bounce: float = absf(sin(phase * 2.0)) * gait_speed
    movement_sway = move_toward(movement_sway, 1.0 if sprinting else 0.0, delta * 3.2)

    var crouch_leg_fold: float = crouch_blend * 0.34
    var left_stride: float = walk_swing * (1.0 - crouch_blend * 0.38)
    var right_stride: float = -walk_swing * (1.0 - crouch_blend * 0.38)
    left_leg.rotation.x = left_stride
    right_leg.rotation.x = right_stride
    left_leg.rotation.z = -0.035 * crouch_blend
    right_leg.rotation.z = 0.035 * crouch_blend

    # Knees flex during the recovery part of each stride and more strongly when sprinting.
    var knee_flex: float = 0.28 + movement_sway * 0.22
    left_knee.rotation.x = maxf(0.0, sin(phase + PI * 0.5)) * gait_speed * knee_flex + crouch_leg_fold
    right_knee.rotation.x = maxf(0.0, sin(phase - PI * 0.5)) * gait_speed * knee_flex + crouch_leg_fold
    left_foot.rotation.x = -left_knee.rotation.x * 0.30 - left_stride * 0.22
    right_foot.rotation.x = -right_knee.rotation.x * 0.30 - right_stride * 0.22

    # The upper body counter-rotates against the hips for a less mechanical gait.
    torso.rotation.z = sin(phase) * 0.022 * gait_speed
    torso.rotation.x = aim_blend * 0.055 + crouch_blend * 0.13 + movement_sway * 0.075
    torso.position.y = 1.13 + idle_breath * 0.009 + stride_bounce * (0.012 + movement_sway * 0.012)
    head.rotation.x = sin(phase * 0.5) * 0.016 * gait_speed - aim_blend * 0.025 + idle_breath * 0.012
    head.rotation.y = sin(idle_breath_phase * 0.42) * 0.018 * (1.0 - gait_speed) + sin(phase * 0.5) * 0.012 * gait_speed
    root_visual.position.y = stride_bounce * (0.018 if not sprinting else 0.029) * (1.0 - crouch_blend * 0.5)

    # Weapon remains shouldered while walking; sprint lowers the muzzle slightly.
    var reload_curve: float = sin(clampf(reload_progress, 0.0, 1.0) * PI)
    var fire_kick: float = 1.0 if fire_timer > 0.0 else 0.0
    var walk_bob: float = sin(phase * 2.0) * 0.008 * gait_speed
    if is_instance_valid(weapon_root):
        var target_weapon_position := Vector3(0.0, aim_blend * 0.025 - sprint_blend * 0.055, sprint_blend * 0.12)
        target_weapon_position += Vector3(0.0, -reload_blend * (0.11 + reload_curve * 0.035), reload_blend * 0.16)
        weapon_root.position = target_weapon_position + Vector3(0.0, walk_bob, fire_kick * 0.025)
        weapon_root.rotation = Vector3(
            -aim_blend * 0.025 - sprint_blend * 0.16 - reload_blend * (0.22 + reload_curve * 0.12) - fire_kick * 0.13,
            0.0,
            sprint_blend * 0.10
        )
    # Shoulder pivots create a visible transition into aiming and reload handling.
    left_arm.rotation.x = -aim_blend * 0.045 - sprint_blend * 0.34 - reload_blend * (0.16 + reload_curve * 0.08) + walk_swing * 0.025 + sin(phase * 2.0) * 0.012 * gait_speed
    left_arm.rotation.z = aim_blend * 0.025 + sprint_blend * 0.16
    right_arm.rotation.x = -aim_blend * 0.055 - sprint_blend * 0.22 + reload_blend * (0.48 + reload_curve * 0.30) + fire_kick * 0.10 - sin(phase * 2.0) * 0.009 * gait_speed
    right_arm.rotation.z = -aim_blend * 0.035 - sprint_blend * 0.12 - reload_blend * 0.12

func _material(tint: Color, roughness_value: float) -> StandardMaterial3D:
    var result := StandardMaterial3D.new()
    result.albedo_color = tint
    result.roughness = roughness_value
    result.metallic = 0.015
    result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    return result

func _capsule(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var mesh_data := CapsuleMesh.new()
    mesh_data.radius = dimensions.x
    mesh_data.height = maxf(dimensions.y, dimensions.x * 2.0)
    instance.mesh = mesh_data
    instance.position = pos
    instance.scale = Vector3(1.0, 1.0, maxf(0.1, dimensions.z / maxf(0.01, dimensions.x)))
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _sphere(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.mesh = SphereMesh.new()
    instance.position = pos
    instance.scale = dimensions
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material, angles: Vector3) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var mesh_data := BoxMesh.new()
    mesh_data.size = dimensions
    instance.mesh = mesh_data
    instance.position = pos
    instance.rotation = angles
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _cylinder(parent: Node3D, pos: Vector3, radius: float, length: float, material: Material, rotation_x: float) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var mesh_data := CylinderMesh.new()
    mesh_data.top_radius = radius
    mesh_data.bottom_radius = radius
    mesh_data.height = length
    instance.mesh = mesh_data
    instance.position = pos
    instance.rotation.x = rotation_x
    instance.material_override = material
    parent.add_child(instance)
    return instance

func _segment(parent: Node3D, start: Vector3, finish: Vector3, radius: float, material: Material) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    var mesh_data := CapsuleMesh.new()
    var direction := finish - start
    mesh_data.radius = radius
    mesh_data.height = maxf(direction.length() + radius * 2.0, radius * 2.0)
    instance.mesh = mesh_data
    instance.position = (start + finish) * 0.5
    instance.quaternion = Quaternion(Vector3.UP, direction.normalized())
    instance.material_override = material
    parent.add_child(instance)
    return instance
