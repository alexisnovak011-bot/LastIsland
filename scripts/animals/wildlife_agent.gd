extends CharacterBody3D
class_name WildlifeAgent

const ScaleStandards = preload("res://scripts/world/model_scale_standards.gd")

signal died(species_id: String, world_position: Vector3)
enum State { WANDER, FLEE, REST }

const WILDLIFE_MODELS: Dictionary = {
    "dog": "res://assets/models/wildlife/corgi.glb",
    "duck": "res://assets/models/wildlife/duck.glb",
    "bat": "res://assets/models/wildlife/bat.glb"
}

@export var species := "deer"
@export var move_speed := 3.5
@export var flee_speed := 6.0
@export var detection_range := 17.0
var state := State.WANDER
var target: Node3D
var wander_target := Vector3.ZERO
var state_timer := 0.0
var health := 70.0

func _ready() -> void:
    _build_placeholder_model()
    _choose_wander_target()

func _physics_process(delta: float) -> void:
    state_timer -= delta
    if is_instance_valid(target) and global_position.distance_to(target.global_position) < detection_range:
        state = State.FLEE
        state_timer = 3.0
        var away := (global_position - target.global_position).normalized()
        velocity.x = away.x * flee_speed
        velocity.z = away.z * flee_speed
    elif state == State.FLEE and state_timer > 0.0:
        pass
    else:
        state = State.WANDER
        if global_position.distance_to(wander_target) < 2.0 or state_timer <= 0.0:
            _choose_wander_target()
        var direction := (wander_target - global_position).normalized()
        velocity.x = direction.x * move_speed
        velocity.z = direction.z * move_speed
    if not is_on_floor():
        velocity.y -= 22.0 * delta
    else:
        velocity.y = 0.0
    move_and_slide()

func _choose_wander_target() -> void:
    var rng := RandomNumberGenerator.new()
    rng.randomize()
    wander_target = global_position + Vector3(rng.randf_range(-18, 18), 0, rng.randf_range(-18, 18))
    state_timer = rng.randf_range(3.0,8.0)

func _body_dimensions() -> Vector2:
    match species:
        "deer": return Vector2(0.34, 1.45)
        "boar": return Vector2(0.30, 0.95)
        "dog": return Vector2(0.20, 0.48)
        "duck": return Vector2(0.16, 0.38)
        "bat": return Vector2(0.12, 0.30)
        _: return Vector2(0.30, 1.0)

func _build_placeholder_model() -> void:
    var model_path := str(WILDLIFE_MODELS.get(species, ""))
    if not model_path.is_empty():
        var packed_model := load(model_path) as PackedScene
        if packed_model != null:
            var model_instance := packed_model.instantiate() as Node3D
            if model_instance != null:
                model_instance.name = "WildlifeModel_" + species
                model_instance.rotation.y = PI
                add_child(model_instance)
                ScaleStandards.fit_height(model_instance, _body_dimensions().y)
                _add_wildlife_collision()
                return

    # Quadruped silhouette fallback for deer and boar, kept in metre scale.
    var dimensions := _body_dimensions()
    var body := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.30 if species == "deer" else 0.27
    mesh.height = 1.15 if species == "deer" else 0.88
    body.mesh = mesh
    body.rotation.x = PI * 0.5
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.42, 0.29, 0.17) if species == "deer" else Color(0.55, 0.52, 0.42)
    mat.roughness = 0.95
    body.material_override = mat
    body.position.y = dimensions.y * 0.52
    add_child(body)
    for leg_x in [-0.19, 0.19]:
        for leg_z in [-0.34, 0.34]:
            var leg := MeshInstance3D.new()
            var leg_mesh := CylinderMesh.new()
            leg_mesh.top_radius = 0.055
            leg_mesh.bottom_radius = 0.075
            leg_mesh.height = 0.48 if species == "deer" else 0.34
            leg.mesh = leg_mesh
            leg.material_override = mat
            leg.position = Vector3(leg_x, leg_mesh.height * 0.5, leg_z)
            add_child(leg)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.22 if species == "deer" else 0.18
    head_mesh.height = 0.40 if species == "deer" else 0.32
    head.mesh = head_mesh
    head.material_override = mat
    head.position = Vector3(0.0, dimensions.y * 0.72, 0.48 if species == "deer" else 0.38)
    add_child(head)
    _add_wildlife_collision()

func _add_wildlife_collision() -> void:
    var dimensions := _body_dimensions()
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = dimensions.x
    capsule.height = maxf(dimensions.y, dimensions.x * 2.0)
    shape.shape = capsule
    shape.position.y = dimensions.y * 0.5
    add_child(shape)

func _find_animation_player(node: Node) -> AnimationPlayer:
    if node is AnimationPlayer:
        return node as AnimationPlayer
    for child in node.get_children():
        var found := _find_animation_player(child)
        if found != null:
            return found
    return null

func take_damage(amount: float) -> void:
    health -= amount
    if health <= 0.0:
        died.emit(species, global_position)
        queue_free()
