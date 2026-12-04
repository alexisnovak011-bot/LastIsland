extends Node
## Session-level state only. The active world remains the source of truth for
## legacy gameplay values until each system is migrated in later iterations.

const SAVE_SCHEMA_VERSION: int = 1

var world_seed: int = 8262026
var world_time_seconds: float = 0.0
var current_season_id: StringName = &"spring"
var active_save_slot: String = "autosave"
var session_started: bool = false
var world_instance_id: int = 0
var last_death_position: Vector3 = Vector3.ZERO
var has_last_death_position: bool = false

func begin_session(seed_value: int, world_node: Node) -> void:
    world_seed = seed_value
    world_time_seconds = 0.0
    session_started = true
    world_instance_id = world_node.get_instance_id() if is_instance_valid(world_node) else 0
    EventBus.world_started.emit(world_seed)

func set_world_time(value: float) -> void:
    var next_value := maxf(0.0, value)
    var crossed_second := floori(next_value) != floori(world_time_seconds)
    world_time_seconds = next_value
    if crossed_second:
        EventBus.world_clock_changed.emit(world_time_seconds)
