extends Node3D
## Custom low-poly survivor built from articulated mesh parts for Android Compatibility renderer.
## The character is approximately 1.82 m tall and keeps a two-handed weapon pose in third person.

var phase: float = 0.0
var gait_speed: float = 0.0
var attack_pose: float = 0.0
var left_arm: Node3D
var right_arm: Node3D
var left_leg: Node3D
var right_leg: Node3D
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

    # Boots, trousers and articulated knees.
    left_leg = Node3D.new()
    left_leg.name = "LeftLeg"
    left_leg.position = Vector3(-0.19, 0.91, 0.015)
    root_visual.add_child(left_leg)
    _capsule(left_leg, Vector3(0, -0.22, 0), Vector3(0.145, 0.43, 0.14), pants)
    _capsule(left_leg, Vector3(0, -0.55, -0.015), Vector3(0.105, 0.32, 0.11), dark_cloth_material)
    _box(left_leg, Vector3(0, -0.40, -0.105), Vector3(0.22, 0.20, 0.045), webbing, Vector3.ZERO)
    _box(left_leg, Vector3(0, -0.78, -0.09), Vector3(0.23, 0.15, 0.34), boot, Vector3.ZERO)
    _box(left_leg, Vector3(0, -0.86, -0.11), Vector3(0.24, 0.035, 0.35), metal, Vector3.ZERO)

    right_leg = Node3D.new()
    right_leg.name = "RightLeg"
    right_leg.position = Vector3(0.19, 0.91, 0.015)
    root_visual.add_child(right_leg)
    _capsule(right_leg, Vector3(0, -0.22, 0), Vector3(0.145, 0.43, 0.14), pants)
    _capsule(right_leg, Vector3(0, -0.55, -0.015), Vector3(0.105, 0.32, 0.11), dark_cloth_material)
    _box(right_leg, Vector3(0, -0.40, -0.105), Vector3(0.22, 0.20, 0.045), webbing, Vector3.ZERO)
    _box(right_leg, Vector3(0, -0.78, -0.09), Vector3(0.23, 0.15, 0.34), boot, Vector3.ZERO)
    _box(right_leg, Vector3(0, -0.86, -0.11), Vector3(0.24, 0.035, 0.35), metal, Vector3.ZERO)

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
    root_visual.add_child(left_arm)
    right_arm = Node3D.new()
    right_arm.name = "RightArm"
    root_visual.add_child(right_arm)
    _build_arms_for_weapon(cloth_material, dark_cloth_material, skin, glove_material)

func _build_arms_for_weapon(cloth: StandardMaterial3D, dark: StandardMaterial3D, skin: StandardMaterial3D, gloves: StandardMaterial3D) -> void:
    # Left hand wraps around the front handguard; right hand closes around the pistol grip.
    _segment(left_arm, Vector3(-0.405, 1.47, 0.0), Vector3(-0.33, 1.22, -0.13), 0.105, cloth)
    _segment(left_arm, Vector3(-0.33, 1.22, -0.13), Vector3(-0.085, 1.30, -0.66), 0.082, cloth)
    _sphere(left_arm, Vector3(-0.085, 1.30, -0.66), Vector3(0.075, 0.065, 0.085), gloves)
    _box(left_arm, Vector3(-0.405, 1.47, 0.0), Vector3(0.20, 0.22, 0.20), dark, Vector3(0, 0, -0.18))
    for finger_index in range(4):
        var finger_x := -0.12 + float(finger_index) * 0.018
        _segment(left_arm, Vector3(finger_x, 1.27, -0.65), Vector3(finger_x + 0.008, 1.245, -0.70), 0.014, gloves)
    _segment(right_arm, Vector3(0.405, 1.47, 0.0), Vector3(0.32, 1.20, -0.12), 0.105, cloth)
    _segment(right_arm, Vector3(0.32, 1.20, -0.12), Vector3(0.115, 1.22, -0.36), 0.082, cloth)
    _sphere(right_arm, Vector3(0.115, 1.22, -0.36), Vector3(0.075, 0.065, 0.085), gloves)
    _box(right_arm, Vector3(0.405, 1.47, 0.0), Vector3(0.20, 0.22, 0.20), dark, Vector3(0, 0, 0.18))
    for finger_index in range(4):
        var finger_x := 0.085 + float(finger_index) * 0.018
        _segment(right_arm, Vector3(finger_x, 1.19, -0.34), Vector3(finger_x, 1.16, -0.38), 0.014, gloves)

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

func animate(delta: float, horizontal_speed: float, moving: bool, attacking: bool = false) -> void:
    phase += delta * (8.5 if moving else 2.0)
    gait_speed = move_toward(gait_speed, 1.0 if moving else 0.0, delta * 4.5)
    var swing: float = sin(phase) * 0.42 * gait_speed
    left_leg.rotation.x = swing
    right_leg.rotation.x = -swing
    torso.rotation.z = sin(phase) * 0.012 * gait_speed
    head.rotation.x = sin(phase * 0.5) * 0.012
    root_visual.position.y = absf(sin(phase * 2.0)) * 0.025 * gait_speed
    attack_pose = move_toward(attack_pose, 1.0 if attacking else 0.0, delta * 7.0)
    # Arms remain wrapped around the weapon; only a restrained recoil is added.
    if is_instance_valid(weapon_root):
        weapon_root.rotation.x = -attack_pose * 0.045
        weapon_root.position.y = attack_pose * 0.012 + sin(phase) * 0.008 * gait_speed
    else:
        left_arm.rotation.x = swing * 0.5
        right_arm.rotation.x = -swing * 0.5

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
