extends Node
## Keeps a small, distance-limited population around the local player for mobile.

const AgentScript = preload("res://scripts/world/life_agent.gd")
const BiomeCatalogScript = preload("res://scripts/world/biome_catalog.gd")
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
    # Try several deterministic-in-scope candidates so an unlucky point on a
    # steep slope, coast or building does not silently waste a whole spawn cycle.
    for attempt in range(6):
        var angle := randf_range(0.0, TAU)
        var candidate_radius := radius + randf_range(-4.0, 4.0)
        var x := player.global_position.x + cos(angle) * candidate_radius
        var z := player.global_position.z + sin(angle) * candidate_radius
        var horizontal_distance := Vector2(x, z).length()
        if horizontal_distance > 465.0 or Vector2(x - player.global_position.x, z - player.global_position.z).length() < 20.0:
            continue
        var ground_y := float(terrain_streamer.call("height_at", x, z))
        var slope_x := absf(float(terrain_streamer.call("height_at", x + 2.0, z)) - float(terrain_streamer.call("height_at", x - 2.0, z))) / 4.0
        var slope_z := absf(float(terrain_streamer.call("height_at", x, z + 2.0)) - float(terrain_streamer.call("height_at", x, z - 2.0))) / 4.0
        if Vector2(slope_x, slope_z).length() > 0.62:
            continue
        var biome := BiomeCatalogScript.biome_at(x, z, ground_y, horizontal_distance)
        if biome == "coast":
            continue
        var ray_start := Vector3(x, ground_y + 3.0, z)
        var ray_end := Vector3(x, ground_y - 2.0, z)
        var ground_query := PhysicsRayQueryParameters3D.create(ray_start, ray_end)
        ground_query.collision_mask = 1
        ground_query.exclude = [player.get_rid()]
        var ground_hit: Dictionary = world.get_world_3d().direct_space_state.intersect_ray(ground_query)
        if ground_hit.is_empty() or float(ground_hit.get("normal", Vector3.UP).y) < 0.72:
            continue
        if absf(float(ground_hit["position"].y) - ground_y) > 1.8:
            continue
        var agent := CharacterBody3D.new()
        agent.set_script(AgentScript)
        agent.call("configure", kind, player)
        agent.global_position = Vector3(x, ground_y + 1.05, z)
        world.add_child(agent)
        return

func _remove_distant_agents() -> void:
    for group_name in ["hostile_agents", "wildlife_agents"]:
        for node in get_tree().get_nodes_in_group(group_name):
            if not is_instance_valid(node):
                continue
            if node.global_position.distance_to(player.global_position) > 105.0:
                node.queue_free()
