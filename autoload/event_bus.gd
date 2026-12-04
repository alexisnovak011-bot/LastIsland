extends Node
## Central signal hub. Systems publish events without holding direct references
## to HUD, world presentation, or other gameplay systems.

@warning_ignore("unused_signal")
signal world_started(world_seed: int)
@warning_ignore("unused_signal")
signal resource_gathered(resource_id: String, amount: int, world_position: Vector3)
@warning_ignore("unused_signal")
signal recipe_crafted(recipe_id: String, output_id: String, amount: int)
@warning_ignore("unused_signal")
signal building_placed(piece_type: String, world_position: Vector3)
@warning_ignore("unused_signal")
signal player_stats_changed(stats: Dictionary)
@warning_ignore("unused_signal")
signal world_clock_changed(day_time_seconds: float)
@warning_ignore("unused_signal")
signal season_changed(previous_season: StringName, current_season: StringName, blend: float)
@warning_ignore("unused_signal")
signal command_executed(command_id: StringName, accepted: bool)
@warning_ignore("unused_signal")
signal save_completed(slot_id: String, success: bool)
@warning_ignore("unused_signal")
signal load_completed(slot_id: String, success: bool)
