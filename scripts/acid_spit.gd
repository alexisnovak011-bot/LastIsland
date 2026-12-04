extends Node3D

var target: Node3D
var direction: Vector3 = Vector3.FORWARD
var speed: float = 8.5
var damage: float = 9.0
var lifetime: float = 2.5
var elapsed: float = 0.0

func setup(start_position: Vector3, target_node: Node3D) -> void:
    global_position = start_position
    target = target_node
    if is_instance_valid(target):
        direction = (target.global_position + Vector3.UP * 0.8 - global_position).normalized()
    var visual: MeshInstance3D = MeshInstance3D.new()
    var sphere: SphereMesh = SphereMesh.new()
    sphere.radius = 0.16
    sphere.height = 0.32
    visual.mesh = sphere
    var material: StandardMaterial3D = StandardMaterial3D.new()
    material.albedo_color = Color(0.68, 0.88, 0.18)
    material.emission_enabled = true
    material.emission = Color(0.28, 0.42, 0.04)
    visual.material_override = material
    add_child(visual)

func _process(delta: float) -> void:
    elapsed += delta
    global_position += direction * speed * delta
    if is_instance_valid(target) and global_position.distance_to(target.global_position + Vector3.UP * 0.8) < 0.55:
        target.call("take_damage", damage)
        queue_free()
        return
    if elapsed >= lifetime:
        queue_free()
