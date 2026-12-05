extends Node3D

const CharacterVisualScript = preload("res://scripts/character_visual.gd")

var target_position: Vector3 = Vector3.ZERO
var target_yaw: float = 0.0
var display_name: String = "Выживший"
var survivor_visual: Node3D
var previous_position: Vector3 = Vector3.ZERO

func _ready() -> void:
    survivor_visual = Node3D.new()
    survivor_visual.name = "ReplicatedSurvivorVisual"
    survivor_visual.set_script(CharacterVisualScript)
    add_child(survivor_visual)
    survivor_visual.call("configure", false, "survivor")
    target_position = global_position
    previous_position = global_position

func apply_state(new_position: Vector3, new_yaw: float) -> void:
    target_position = new_position
    target_yaw = new_yaw

func _physics_process(delta: float) -> void:
    var old_position: Vector3 = global_position
    global_position = global_position.lerp(target_position, minf(1.0, delta * 12.0))
    rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, delta * 12.0))
    var horizontal_speed: float = Vector2(global_position.x - old_position.x, global_position.z - old_position.z).length() / maxf(delta, 0.001)
    if is_instance_valid(survivor_visual):
        survivor_visual.call("animate", delta, horizontal_speed, horizontal_speed > 0.18, false, false, false, horizontal_speed > 6.0, false)
    previous_position = global_position
