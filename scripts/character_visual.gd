extends Node3D
## Procedural character asset kit. Separate mesh pieces and pivot groups allow low-cost
## procedural locomotion on the Compatibility renderer without a Skeleton3D dependency.

var infected: bool = false
var archetype: String = "runner"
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

func configure(is_infected: bool, kind: String = "runner") -> void:
    infected = is_infected
    archetype = kind
    _build_model()

func _build_model() -> void:
    root_visual = Node3D.new()
    root_visual.name = "CharacterModel"
    add_child(root_visual)
    var skin_color: Color = Color(0.39, 0.43, 0.31) if infected else Color(0.48, 0.37, 0.27)
    var cloth_color: Color = Color(0.24, 0.27, 0.21) if infected else Color(0.20, 0.25, 0.23)
    var dark_cloth: Color = Color(0.13, 0.15, 0.12) if infected else Color(0.12, 0.15, 0.15)
    var scale_body: Vector3 = Vector3.ONE
    if infected and archetype == "brute":
        scale_body = Vector3(1.24, 1.12, 1.18)
        skin_color = Color(0.31, 0.29, 0.24)
        cloth_color = Color(0.19, 0.17, 0.14)
    elif infected and archetype == "toxic":
        skin_color = Color(0.49, 0.58, 0.25)
        cloth_color = Color(0.25, 0.29, 0.17)
    elif infected and archetype == "ravager":
        skin_color = Color(0.43, 0.28, 0.23)
        cloth_color = Color(0.28, 0.18, 0.15)

    var skin: StandardMaterial3D = _material(skin_color, "ground" if infected else "wood")
    var cloth: StandardMaterial3D = _material(cloth_color, "concrete" if infected else "wood")
    var dark: StandardMaterial3D = _material(dark_cloth, "rust")
    var metal: StandardMaterial3D = StandardMaterial3D.new()
    metal.albedo_color = Color(0.22, 0.23, 0.21)
    metal.metallic = 0.62
    metal.roughness = 0.58
    var wound: StandardMaterial3D = StandardMaterial3D.new()
    wound.albedo_color = Color(0.105, 0.018, 0.014)
    wound.roughness = 0.94
    var eye: StandardMaterial3D = StandardMaterial3D.new()
    eye.albedo_color = Color(0.82, 0.13, 0.055) if infected else Color(0.12, 0.085, 0.06)
    eye.emission_enabled = infected and archetype == "toxic"
    eye.emission = Color(0.35, 0.06, 0.015)
    eye.emission_energy_multiplier = 0.55

    torso = Node3D.new()
    torso.position.y = 1.02
    torso.scale = scale_body
    root_visual.add_child(torso)
    _capsule(torso, Vector3(0, 0.20, 0), Vector3(0.39, 0.52, 0.25), cloth)
    _capsule(torso, Vector3(0, -0.22, 0), Vector3(0.31, 0.30, 0.22), dark)
    _box(torso, Vector3(0, -0.03, -0.245), Vector3(0.47, 0.13, 0.035), dark, Vector3.ZERO)
    # Collar, layered shoulder pads and torn cloth strips add a readable silhouette.
    _sphere(torso, Vector3(0, 0.49, 0), Vector3(0.19, 0.16, 0.18), dark)
    _sphere(torso, Vector3(-0.39, 0.34, 0), Vector3(0.18, 0.22, 0.20), dark)
    _sphere(torso, Vector3(0.39, 0.34, 0), Vector3(0.18, 0.22, 0.20), cloth)
    _box(torso, Vector3(-0.18, -0.12, -0.265), Vector3(0.16, 0.24, 0.035), cloth, Vector3(0, 0, -0.08))
    _box(torso, Vector3(0.16, -0.17, -0.26), Vector3(0.12, 0.19, 0.04), dark, Vector3(0, 0, 0.12))
    # Chest straps and utility pouches.
    _box(torso, Vector3(-0.17, 0.19, -0.267), Vector3(0.055, 0.58, 0.035), dark, Vector3(0, 0, -0.28))
    _box(torso, Vector3(0.19, -0.02, -0.27), Vector3(0.055, 0.42, 0.035), dark, Vector3(0, 0, 0.25))
    for pouch_x: float in [-0.22, 0.0, 0.22]:
        _box(torso, Vector3(pouch_x, -0.18, -0.31), Vector3(0.13, 0.14, 0.09), dark, Vector3.ZERO)

    head = Node3D.new()
    head.position = Vector3(0, 1.76, 0)
    root_visual.add_child(head)
    _sphere(head, Vector3(0, 0.02, 0), Vector3(0.22, 0.28, 0.21), skin)
    _sphere(head, Vector3(0, -0.14, -0.105), Vector3(0.16, 0.10, 0.13), skin)
    _box(head, Vector3(0, -0.16, -0.205), Vector3(0.16, 0.045, 0.035), wound, Vector3.ZERO)
    for eye_x: float in [-0.09, 0.09]:
        _sphere(head, Vector3(eye_x, 0.055, -0.188), Vector3(0.035, 0.025, 0.018), eye)
    _sphere(head, Vector3(0, -0.015, -0.205), Vector3(0.035, 0.025, 0.018), wound)
    # Hair / torn scalp ridge.
    _sphere(head, Vector3(0, 0.22, 0.015), Vector3(0.20, 0.075, 0.19), dark)
    if infected:
        _sphere(head, Vector3(-0.15, 0.12, -0.04), Vector3(0.055, 0.09, 0.07), wound)
        _box(head, Vector3(0.10, -0.03, -0.19), Vector3(0.06, 0.12, 0.025), wound, Vector3(0, 0, -0.3))

    left_arm = _make_limb(root_visual, Vector3(-0.43, 1.34, 0), true, cloth, skin, dark)
    right_arm = _make_limb(root_visual, Vector3(0.43, 1.34, 0), false, cloth, skin, dark)
    left_leg = _make_leg(root_visual, Vector3(-0.19, 0.68, 0), cloth, dark, metal)
    right_leg = _make_leg(root_visual, Vector3(0.19, 0.68, 0), cloth, dark, metal)

    if infected:
        # Asymmetric wounds, exposed-looking dark patches and ragged cloth.
        _box(torso, Vector3(-0.24, 0.26, -0.29), Vector3(0.14, 0.18, 0.025), wound, Vector3(0, 0, -0.2))
        _box(torso, Vector3(0.26, -0.24, -0.22), Vector3(0.12, 0.25, 0.025), wound, Vector3(0, 0, 0.25))
        if archetype == "brute":
            _capsule(torso, Vector3(0, 0.38, 0.05), Vector3(0.48, 0.26, 0.31), cloth)
        elif archetype == "toxic":
            for bubble_index: int in range(5):
                var bx: float = -0.25 + float(bubble_index) * 0.12
                _sphere(torso, Vector3(bx, 0.30 + sin(float(bubble_index)) * 0.12, -0.28), Vector3(0.045, 0.05, 0.035), eye)
        elif archetype == "ravager":
            _box(torso, Vector3(0.0, 0.12, -0.31), Vector3(0.34, 0.045, 0.035), wound, Vector3(0, 0, -0.35))
    else:
        # Survivor field pack, rolled bedroll, shoulder straps and belt hardware.
        _box(root_visual, Vector3(0, 1.08, 0.29), Vector3(0.46, 0.58, 0.25), dark, Vector3.ZERO)
        _capsule(root_visual, Vector3(0, 1.43, 0.31), Vector3(0.25, 0.11, 0.12), cloth)
        _box(root_visual, Vector3(-0.25, 1.14, 0.04), Vector3(0.055, 0.65, 0.05), dark, Vector3(0, 0, -0.2))
        _box(root_visual, Vector3(0.25, 1.14, 0.04), Vector3(0.055, 0.65, 0.05), dark, Vector3(0, 0, 0.2))
        _box(torso, Vector3(0.30, -0.18, -0.22), Vector3(0.15, 0.19, 0.10), dark, Vector3.ZERO)

func _make_limb(parent: Node3D, pivot_pos: Vector3, mirrored: bool, cloth: StandardMaterial3D, skin: StandardMaterial3D, dark: StandardMaterial3D) -> Node3D:
    var pivot: Node3D = Node3D.new()
    pivot.position = pivot_pos
    parent.add_child(pivot)
    var direction: float = -1.0 if mirrored else 1.0
    _capsule(pivot, Vector3(0, -0.19, 0), Vector3(0.145, 0.27, 0.145), cloth)
    _capsule(pivot, Vector3(0, -0.49, -0.005), Vector3(0.105, 0.23, 0.105), skin)
    _sphere(pivot, Vector3(0, -0.66, -0.055), Vector3(0.105, 0.075, 0.13), dark)
    _box(pivot, Vector3(direction * 0.10, -0.25, -0.11), Vector3(0.07, 0.20, 0.035), dark, Vector3(0, 0, direction * 0.16))
    return pivot

func _make_leg(parent: Node3D, pivot_pos: Vector3, cloth: StandardMaterial3D, dark: StandardMaterial3D, metal: StandardMaterial3D) -> Node3D:
    var pivot: Node3D = Node3D.new()
    pivot.position = pivot_pos
    parent.add_child(pivot)
    _capsule(pivot, Vector3(0, -0.20, 0), Vector3(0.16, 0.30, 0.17), cloth)
    _capsule(pivot, Vector3(0, -0.52, -0.015), Vector3(0.115, 0.25, 0.12), dark)
    _box(pivot, Vector3(0, -0.72, -0.075), Vector3(0.23, 0.13, 0.34), metal if not infected else dark, Vector3.ZERO)
    _box(pivot, Vector3(0, -0.62, -0.13), Vector3(0.24, 0.045, 0.08), dark, Vector3.ZERO)
    return pivot

func animate(delta: float, _horizontal_speed: float, moving: bool, attacking: bool = false) -> void:
    phase += delta * (9.5 if infected else 8.0) * (1.0 if moving else 0.25)
    gait_speed = move_toward(gait_speed, 1.0 if moving else 0.0, delta * 4.5)
    var swing: float = sin(phase) * 0.62 * gait_speed
    left_leg.rotation.x = swing
    right_leg.rotation.x = -swing
    left_arm.rotation.x = -swing * 0.82 - 0.16 * gait_speed
    right_arm.rotation.x = swing * 0.82 - 0.16 * gait_speed
    if infected:
        left_arm.rotation.x -= 0.38
        right_arm.rotation.x -= 0.52
        torso.rotation.z = sin(phase * 0.5) * 0.035 + 0.04
        head.rotation.x = 0.06 + sin(phase * 0.5) * 0.035
    else:
        torso.rotation.z = sin(phase) * 0.018 * gait_speed
        head.rotation.x = 0.0
    var bob: float = absf(sin(phase * 2.0)) * 0.035 * gait_speed
    root_visual.position.y = bob
    attack_pose = move_toward(attack_pose, 1.0 if attacking else 0.0, delta * 7.0)
    right_arm.rotation.x -= attack_pose * 0.9
    right_arm.rotation.z = lerpf(right_arm.rotation.z, -0.45 * attack_pose, delta * 8.0)

func _material(tint: Color, texture_group: String) -> StandardMaterial3D:
    var result: StandardMaterial3D = StandardMaterial3D.new()
    result.albedo_color = tint
    result.roughness = 0.94
    result.metallic = 0.02
    var base_path: String = "res://assets/textures/" + texture_group + "_"
    var albedo: Texture2D = load(base_path + "albedo.png") as Texture2D
    var normal: Texture2D = load(base_path + "normal.png") as Texture2D
    if albedo != null:
        result.albedo_texture = albedo
    if normal != null:
        result.normal_enabled = true
        result.normal_texture = normal
        result.normal_scale = 0.22
    result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
    return result

func _capsule(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
    var mesh_instance: MeshInstance3D = MeshInstance3D.new()
    var mesh_data: CapsuleMesh = CapsuleMesh.new()
    mesh_data.radius = dimensions.x
    mesh_data.height = maxf(dimensions.y, dimensions.x * 2.15)
    mesh_instance.mesh = mesh_data
    mesh_instance.position = pos
    mesh_instance.scale = Vector3(1.0, 1.0, maxf(0.1, dimensions.z / maxf(0.01, dimensions.x)))
    mesh_instance.material_override = material
    parent.add_child(mesh_instance)
    return mesh_instance

func _sphere(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
    var mesh_instance: MeshInstance3D = MeshInstance3D.new()
    mesh_instance.mesh = SphereMesh.new()
    mesh_instance.position = pos
    mesh_instance.scale = dimensions
    mesh_instance.material_override = material
    parent.add_child(mesh_instance)
    return mesh_instance

func _box(parent: Node3D, pos: Vector3, dimensions: Vector3, material: Material, angles: Vector3) -> MeshInstance3D:
    var mesh_instance: MeshInstance3D = MeshInstance3D.new()
    var mesh_data: BoxMesh = BoxMesh.new()
    mesh_data.size = dimensions
    mesh_instance.mesh = mesh_data
    mesh_instance.position = pos
    mesh_instance.rotation = angles
    mesh_instance.material_override = material
    parent.add_child(mesh_instance)
    return mesh_instance
