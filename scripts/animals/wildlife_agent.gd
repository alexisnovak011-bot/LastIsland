extends CharacterBody3D
class_name WildlifeAgent

const ScaleStandards = preload("res://scripts/world/model_scale_standards.gd")
const ANIMAL_DETAIL_SHADER = preload("res://shaders/animal_surface_detail.gdshader")

signal died(species_id: String, world_position: Vector3)
enum State { WANDER, FLEE, REST }

const WILDLIFE_MODELS: Dictionary = {
    "deer": "res://assets/models/3dvalley/wildlife_deer.glb",
    "boar": "res://assets/models/3dvalley/wildlife_boar.glb",
    "fox": "res://assets/models/3dvalley/wildlife_fox.glb",
    "wolf": "res://assets/models/3dvalley/wildlife_wolf.glb",
    "dog": "res://assets/models/wildlife/corgi.glb",
    "duck": "res://assets/models/wildlife/duck.glb",
    "bat": "res://assets/models/wildlife/bat.glb"
}

@export var species := "deer"
@export var move_speed := 3.5
@export var flee_speed := 6.0
@export var detection_range := 17.0
@export var acceleration := 10.0
@export var turn_speed := 7.0

var state := State.WANDER
var target: Node3D
var wander_target := Vector3.ZERO
var state_timer := 0.0
var health := 70.0
var gait_clock := 0.0
var _model_instance: Node3D
var _animation_player: AnimationPlayer
var _skeleton: Skeleton3D
var _bone_base_rotations: Dictionary = {}
var _idle_clip := ""
var _walk_clip := ""
var _run_clip := ""
var _procedural_visual: Node3D
var _body_visual: Node3D
var _head_visual: Node3D
var _leg_pivots: Array[Node3D] = []

func _ready() -> void:
    up_direction = Vector3.UP
    floor_snap_length = 0.28
    floor_max_angle = deg_to_rad(48.0)
    safe_margin = 0.025
    _build_placeholder_model()
    _choose_wander_target()

func _physics_process(delta: float) -> void:
    state_timer -= delta
    var desired_velocity := Vector3.ZERO
    var player_near := is_instance_valid(target) and global_position.distance_to(target.global_position) < detection_range

    if player_near:
        state = State.FLEE
        state_timer = 2.8
        var away := global_position - target.global_position
        away.y = 0.0
        if away.length_squared() < 0.01:
            away = Vector3.FORWARD
        wander_target = global_position + away.normalized() * 22.0
    elif state == State.FLEE and state_timer > 0.0:
        pass
    elif state_timer <= 0.0 and state != State.REST:
        if randf() < 0.24:
            state = State.REST
            state_timer = randf_range(1.2, 3.8)
        else:
            state = State.WANDER
            _choose_wander_target()
    elif state == State.REST and state_timer <= 0.0:
        state = State.WANDER
        _choose_wander_target()

    if state == State.FLEE:
        var flee_direction := wander_target - global_position
        flee_direction.y = 0.0
        if flee_direction.length_squared() > 0.04:
            desired_velocity = flee_direction.normalized() * flee_speed
    elif state == State.WANDER:
        var to_target := wander_target - global_position
        to_target.y = 0.0
        if to_target.length() < 1.8:
            state = State.REST
            state_timer = randf_range(0.8, 2.4)
        elif to_target.length_squared() > 0.04:
            desired_velocity = to_target.normalized() * move_speed

    var horizontal := Vector3(velocity.x, 0.0, velocity.z)
    horizontal = horizontal.move_toward(desired_velocity, acceleration * delta)
    velocity.x = horizontal.x
    velocity.z = horizontal.z

    if not is_on_floor():
        velocity.y -= 22.0 * delta
    else:
        velocity.y = -0.35

    move_and_slide()

    var actual_speed := Vector2(velocity.x, velocity.z).length()
    if actual_speed > 0.12:
        var travel_direction := Vector3(velocity.x, 0.0, velocity.z).normalized()
        var target_yaw := atan2(travel_direction.x, travel_direction.z)
        rotation.y = lerp_angle(rotation.y, target_yaw, minf(turn_speed * delta, 1.0))
    _update_locomotion(delta, actual_speed)

func _choose_wander_target() -> void:
    var angle := randf_range(0.0, TAU)
    var distance := randf_range(5.0, 17.0)
    wander_target = global_position + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
    state_timer = randf_range(3.0, 7.0)

func _body_dimensions() -> Vector2:
    match species:
        "deer": return Vector2(0.34, 1.45)
        "boar": return Vector2(0.30, 0.95)
        "fox": return Vector2(0.24, 0.58)
        "wolf": return Vector2(0.31, 0.78)
        "dog": return Vector2(0.20, 0.48)
        "duck": return Vector2(0.16, 0.38)
        "bat": return Vector2(0.12, 0.30)
        _: return Vector2(0.30, 1.0)

func _build_placeholder_model() -> void:
    var model_path := str(WILDLIFE_MODELS.get(species, ""))
    if not model_path.is_empty() and ResourceLoader.exists(model_path):
        var packed_model := load(model_path) as PackedScene
        if packed_model != null:
            _model_instance = packed_model.instantiate() as Node3D
            if _model_instance != null:
                _model_instance.name = "WildlifeModel_" + species
                _model_instance.rotation.y = PI
                add_child(_model_instance)
                _apply_animal_surface_detail(_model_instance)
                # Imported 3D Valley wildlife dimensions are known from the asset manifest.
                # Avoid measuring animated/skeletal AABBs at runtime: some rigs report a
                # tiny bind-pose bound, which creates an enormous scale multiplier.
                var source_heights: Dictionary = {
                    "deer": 1.652,
                    "boar": 1.373,
                    "fox": 0.476,
                    "wolf": 0.761
                }
                if source_heights.has(species):
                    var source_height: float = float(source_heights[species])
                    var target_height: float = _body_dimensions().y
                    var safe_scale: float = clampf(target_height / source_height, 0.35, 1.8)
                    # Keep the GLB root scale authored by the asset exporter.
                    # Replace only the previous dangerous bounds-based multiplier.
                    _model_instance.scale *= Vector3.ONE * safe_scale
                else:
                    ScaleStandards.fit_height(_model_instance, _body_dimensions().y)
                _animation_player = _find_animation_player(_model_instance)
                _skeleton = _find_skeleton(_model_instance)
                _cache_animation_clips()
                _cache_skeleton_pose()
                _add_wildlife_collision()
                return

    _build_animated_fallback()


func _apply_animal_surface_detail(root: Node) -> void:
    if root is MeshInstance3D:
        var mesh_instance := root as MeshInstance3D
        if mesh_instance.mesh != null:
            for surface_index in range(mesh_instance.mesh.get_surface_count()):
                var source_material: Material = mesh_instance.get_active_material(surface_index)
                if source_material is ShaderMaterial:
                    continue
                var base_material := source_material as BaseMaterial3D
                var base_color: Color = base_material.albedo_color if base_material != null else Color.WHITE
                var source_texture: Texture2D = base_material.albedo_texture if base_material != null else null
                var surface_roughness: float = base_material.roughness if base_material != null else 0.88
                var detail_material := ShaderMaterial.new()
                detail_material.shader = ANIMAL_DETAIL_SHADER
                detail_material.set_shader_parameter("base_color", base_color)
                detail_material.set_shader_parameter("albedo_texture", source_texture)
                detail_material.set_shader_parameter("has_albedo_texture", source_texture != null)
                var normal_map: Texture2D = base_material.normal_texture if base_material != null and base_material.normal_enabled else null
                var roughness_map: Texture2D = base_material.roughness_texture if base_material != null else null
                var metallic_map: Texture2D = base_material.metallic_texture if base_material != null else null
                var normal_depth: float = base_material.normal_scale if base_material != null else 1.0
                var metallic_value: float = base_material.metallic if base_material != null else 0.0
                detail_material.set_shader_parameter("normal_texture", normal_map)
                detail_material.set_shader_parameter("has_normal_texture", normal_map != null)
                detail_material.set_shader_parameter("normal_scale", normal_depth)
                detail_material.set_shader_parameter("roughness_texture", roughness_map)
                detail_material.set_shader_parameter("has_roughness_texture", roughness_map != null)
                detail_material.set_shader_parameter("metallic_texture", metallic_map)
                detail_material.set_shader_parameter("has_metallic_texture", metallic_map != null)
                detail_material.set_shader_parameter("metallic_value", metallic_value)
                detail_material.set_shader_parameter("roughness_value", surface_roughness)
                detail_material.set_shader_parameter("detail_strength", 0.82)
                mesh_instance.set_surface_override_material(surface_index, detail_material)
    for child: Node in root.get_children():
        _apply_animal_surface_detail(child)

func _build_animated_fallback() -> void:
    var dimensions := _body_dimensions()
    _procedural_visual = Node3D.new()
    _procedural_visual.name = "ProceduralQuadruped"
    add_child(_procedural_visual)

    var material := StandardMaterial3D.new()
    match species:
        "deer": material.albedo_color = Color(0.39, 0.27, 0.16)
        "fox": material.albedo_color = Color(0.58, 0.25, 0.10)
        "wolf": material.albedo_color = Color(0.35, 0.36, 0.34)
        _: material.albedo_color = Color(0.43, 0.40, 0.33)
    material.roughness = 0.94

    _body_visual = Node3D.new()
    _body_visual.position.y = dimensions.y * 0.54
    _procedural_visual.add_child(_body_visual)

    var body := MeshInstance3D.new()
    var body_mesh := CapsuleMesh.new()
    body_mesh.radius = 0.30 if species == "deer" else 0.27
    body_mesh.height = 1.15 if species == "deer" else 0.88
    body.mesh = body_mesh
    body.rotation.x = PI * 0.5
    body.material_override = material
    _body_visual.add_child(body)

    var leg_length := 0.52 if species == "deer" else (0.44 if species == "fox" or species == "wolf" else 0.36)
    var leg_radius := 0.055 if species == "deer" or species == "fox" or species == "wolf" else 0.075
    for front_back in [-1.0, 1.0]:
        for left_right in [-1.0, 1.0]:
            var hip := Node3D.new()
            hip.position = Vector3(left_right * 0.19, -dimensions.y * 0.26, front_back * 0.34)
            _body_visual.add_child(hip)
            var leg := MeshInstance3D.new()
            var leg_mesh := CapsuleMesh.new()
            leg_mesh.radius = leg_radius
            leg_mesh.height = leg_length
            leg.mesh = leg_mesh
            leg.material_override = material
            leg.position.y = -leg_length * 0.43
            hip.add_child(leg)
            _leg_pivots.append(hip)

    _head_visual = Node3D.new()
    _head_visual.position = Vector3(0.0, dimensions.y * 0.24, 0.43 if species == "deer" else 0.36)
    _body_visual.add_child(_head_visual)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.20 if species == "deer" else 0.17
    head_mesh.height = 0.36 if species == "deer" else 0.30
    head.mesh = head_mesh
    head.material_override = material
    _head_visual.add_child(head)

    _add_wildlife_collision()

func _cache_animation_clips() -> void:
    if not is_instance_valid(_animation_player):
        return
    for clip_name in _animation_player.get_animation_list():
        var normalized := String(clip_name).to_lower().replace("-", "_").replace(" ", "_")
        if _idle_clip.is_empty() and normalized.contains("idle"):
            _idle_clip = String(clip_name)
        if _walk_clip.is_empty() and (normalized.contains("walk") or normalized.contains("move")):
            _walk_clip = String(clip_name)
        if _run_clip.is_empty() and (normalized.contains("run") or normalized.contains("gallop")):
            _run_clip = String(clip_name)

func _update_locomotion(delta: float, horizontal_speed: float) -> void:
    var moving := horizontal_speed > 0.18
    gait_clock += delta * (8.5 if state == State.FLEE else 5.2) * (0.5 + horizontal_speed / maxf(move_speed, 0.1))
    if is_instance_valid(_animation_player):
        var desired_clip := _idle_clip
        if moving:
            desired_clip = _run_clip if state == State.FLEE and not _run_clip.is_empty() else _walk_clip
            if desired_clip.is_empty():
                desired_clip = _run_clip
        if not desired_clip.is_empty() and _animation_player.current_animation != desired_clip:
            _animation_player.play(desired_clip, 0.18)
        if not desired_clip.is_empty():
            _animation_player.speed_scale = clampf(horizontal_speed / maxf(move_speed, 0.1), 0.75, 1.65) if moving else 1.0
    if is_instance_valid(_skeleton) and (not moving or (_walk_clip.is_empty() and _run_clip.is_empty())):
        _animate_skeleton_fallback(moving)
    if is_instance_valid(_procedural_visual):
        var stride := sin(gait_clock)
        var bob := absf(cos(gait_clock * 2.0)) * (0.035 if moving else 0.008)
        _procedural_visual.position.y = bob
        for index in range(_leg_pivots.size()):
            var phase_offset := 0.0 if index in [0, 3] else PI
            _leg_pivots[index].rotation.x = sin(gait_clock + phase_offset) * (0.48 if moving else 0.035)
        if is_instance_valid(_head_visual):
            _head_visual.rotation.x = sin(gait_clock * 0.5) * (0.035 if moving else 0.018)
        if is_instance_valid(_body_visual):
            _body_visual.rotation.z = stride * 0.018 if moving else 0.0

func _add_wildlife_collision() -> void:
    var dimensions := _body_dimensions()
    var shape := CollisionShape3D.new()
    var capsule := CapsuleShape3D.new()
    capsule.radius = dimensions.x
    capsule.height = maxf(dimensions.y * 0.78, dimensions.x * 2.0)
    shape.shape = capsule
    shape.position.y = dimensions.y * 0.48
    add_child(shape)

func _find_skeleton(node: Node) -> Skeleton3D:
    if node is Skeleton3D:
        return node as Skeleton3D
    for child in node.get_children():
        var found := _find_skeleton(child)
        if found != null:
            return found
    return null

func _cache_skeleton_pose() -> void:
    _bone_base_rotations.clear()
    if not is_instance_valid(_skeleton):
        return
    for bone_index in range(_skeleton.get_bone_count()):
        _bone_base_rotations[bone_index] = _skeleton.get_bone_pose_rotation(bone_index)

func _animate_skeleton_fallback(moving: bool) -> void:
    if not is_instance_valid(_skeleton):
        return
    for bone_index in range(_skeleton.get_bone_count()):
        var bone_name := String(_skeleton.get_bone_name(bone_index)).to_lower()
        if not (bone_name.contains("leg") or bone_name.contains("thigh") or bone_name.contains("paw") or bone_name.contains("hoof") or bone_name.contains("ankle")):
            continue
        if not _bone_base_rotations.has(bone_index):
            continue
        var side_phase := PI if bone_index % 2 == 1 else 0.0
        var amplitude := 0.20 if moving else 0.0
        var swing := sin(gait_clock + side_phase) * amplitude
        var base_rotation: Quaternion = _bone_base_rotations[bone_index]
        _skeleton.set_bone_pose_rotation(bone_index, base_rotation * Quaternion(Vector3.RIGHT, swing))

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
