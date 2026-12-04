extends CharacterBody3D
class_name WildlifeAgent

signal died(species_id: String, world_position: Vector3)
enum State { WANDER, FLEE, REST }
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

const WILDLIFE_MODELS: Dictionary = {
    "dog": "res://assets/models/wildlife/corgi.glb",
    "duck": "res://assets/models/wildlife/duck.glb",
    "bat": "res://assets/models/wildlife/bat.glb"
}

func _build_placeholder_model() -> void:
    var model_path := str(WILDLIFE_MODELS.get(species, ""))
    if not model_path.is_empty():
        var packed_model := load(model_path) as PackedScene
        if packed_model != null:
            var model_instance := packed_model.instantiate() as Node3D
            if model_instance != null:
                model_instance.name = "WildlifeModel_" + species
                model_instance.rotation.y = PI
                match species:
                    "dog":
                        model_instance.scale = Vector3.ONE * 0.005
                    "duck":
                        model_instance.scale = Vector3.ONE * 0.0035
                    "bat":
                        model_instance.scale = Vector3.ONE * 0.004
                add_child(model_instance)
                var animation_player := _find_animation_player(model_instance)
                if animation_player != null:
                    var clips := animation_player.get_animation_list()
                    if not clips.is_empty():
                        animation_player.play(String(clips[0]))
                _add_wildlife_collision()
                return

    # Keep the existing lightweight fallback for deer and boar.
    var body := MeshInstance3D.new()
    var mesh := CapsuleMesh.new()
    mesh.radius = 0.42
    mesh.height = 1.5
    body.mesh = mesh
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color(0.42, 0.29, 0.17) if species == "deer" else Color(0.55, 0.52, 0.42)
    body.material_override = mat
    body.position.y = 0.9
    add_child(body)
    _add_wildlife_collision()

func _add_wildlife_collision() -> void:
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = 0.42
    capsule.height = 1.5
    shape.shape = capsule
    shape.position.y = 0.9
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
