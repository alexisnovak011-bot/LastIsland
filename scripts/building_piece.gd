extends StaticBody3D

var max_health: float = 250.0
var health: float = 250.0
var rust_rate: float = 0.018
var visual_mesh: MeshInstance3D
var base_color: Color = Color(0.42, 0.29, 0.18)

func setup() -> void:
    for child in get_children():
        if child is MeshInstance3D:
            visual_mesh = child
            break
    if visual_mesh and visual_mesh.material_override is StandardMaterial3D:
        var material_copy: StandardMaterial3D = (visual_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
        visual_mesh.material_override = material_copy
        base_color = material_copy.albedo_color

func _process(delta: float) -> void:
    if health <= 0.0:
        queue_free()
        return
    health = maxf(0.0, health - rust_rate * delta)
    _update_appearance()

func take_damage(amount: float) -> void:
    health = maxf(0.0, health - amount)
    _update_appearance()

func repair(amount: float) -> void:
    health = minf(max_health, health + amount)
    _update_appearance()

func _update_appearance() -> void:
    if visual_mesh == null:
        return
    var wear: float = 1.0 - health / max_health
    var material: StandardMaterial3D = visual_mesh.material_override as StandardMaterial3D
    if material:
        material.albedo_color = base_color.lerp(Color(0.20, 0.16, 0.12), wear * 0.65)
        material.roughness = 0.92

func set_health(value: float) -> void:
    health = clampf(value, 0.0, max_health)
    _update_appearance()
