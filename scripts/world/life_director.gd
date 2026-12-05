extends Node
## Keeps a small, distance-limited population around the local player for mobile.

const AgentScript = preload("res://scripts/world/life_agent.gd")
var world: Node3D
var player: CharacterBody3D
var terrain_streamer: Node
var spawn_clock: float = 3.0
var max_zombies: int = 2
var max_animals: int = 3
var spawn_radius_min: float = 24.0
var spawn_radius_max: float = 42.0

func setup(world_node: Node3D, player_node: CharacterBody3D, streamer: Node) -> void:
    world = world_node
    player = player_node
    terrain_streamer = streamer

func _process(delta: float) -> void:
    if not is_instance_valid(player) or not is_instance_valid(world) or not is_instance_valid(terrain_streamer):
        return
    spawn_clock -= delta
    _remove_distant_agents()
    if spawn_clock > 0.0:
        return
    spawn_clock = 7.0
    var zombies := get_tree().get_nodes_in_group("hostile_agents").size()
    var animals := get_tree().get_nodes_in_group("wildlife_agents").size()
    if zombies < max_zombies:
        _spawn_agent("zombie", randf_range(spawn_radius_min, spawn_radius_max))
    elif animals < max_animals:
        _spawn_agent("animal", randf_range(spawn_radius_max, spawn_radius_max + 16.0))

func _spawn_agent(kind: String, radius: float) -> void:
    var angle := randf_range(0.0, TAU)
    var x := player.global_position.x + cos(angle) * radius
    var z := player.global_position.z + sin(angle) * radius
    if Vector2(x, z).length() > 470.0:
        return
    var ground_y := float(terrain_streamer.call("height_at", x, z))
    var agent := CharacterBody3D.new()
    agent.set_script(AgentScript)
    agent.call("configure", kind, player)
    agent.global_position = Vector3(x, ground_y + 1.05, z)
    world.add_child(agent)

func _remove_distant_agents() -> void:
    for group_name in ["hostile_agents", "wildlife_agents"]:
        for node in get_tree().get_nodes_in_group(group_name):
            if not is_instance_valid(node):
                continue
            if node.global_position.distance_to(player.global_position) > 105.0:
                node.queue_free()
