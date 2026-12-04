extends Node3D

var target_position: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var display_name: String = "Выживший"

func _ready() -> void:
    var body := MeshInstance3D.new()
    var capsule := CapsuleMesh.new()
    capsule.radius = 0.38
    capsule.height = 1.72
    body.mesh = capsule
    var material := StandardMaterial3D.new()
    material.albedo_color = Color(0.20, 0.42, 0.34)
    material.roughness = 0.9
    body.material_override = material
    body.position.y = 0.88
    add_child(body)
    var head := MeshInstance3D.new()
    var head_mesh := SphereMesh.new()
    head_mesh.radius = 0.22
    head_mesh.height = 0.44
    head.mesh = head_mesh
    head.position.y = 1.82
    head.material_override = material
    add_child(head)
    target_position = global_position

func apply_state(new_position: Vector3, new_yaw: float) -> void:
    target_position = new_position
    target_yaw = new_yaw

func _physics_process(delta: float) -> void:
    global_position = global_position.lerp(target_position, minf(1.0, delta * 12.0))
    rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 12.0))
