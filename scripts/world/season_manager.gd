extends Node
class_name SeasonManager

signal season_changed(season_id: String, ambient_temperature: float)
const SEASONS := ["spring", "summer", "autumn", "winter"]
const BASE_TEMPERATURE := {"spring":12.0,"summer":23.0,"autumn":8.0,"winter":-8.0}
var season_id := "spring"
var ambient_temperature := 12.0
var day_index := 0

# The island has fixed geographic seasons. Time advances survival/day counters,
# while the player's current region determines local season and temperature.
func update_region(world_seconds: float, region_season: String, biome_temperature: float = 0.0) -> void:
    var new_day := floori(world_seconds / 3600.0)
    var next_season := region_season if BASE_TEMPERATURE.has(region_season) else "spring"
    var next_temp := float(BASE_TEMPERATURE[next_season]) + biome_temperature
    day_index = new_day
    if next_season != season_id or absf(next_temp - ambient_temperature) > 0.1:
        season_id = next_season
        ambient_temperature = next_temp
        season_changed.emit(season_id, ambient_temperature)

# Kept for compatibility with any systems that still advance a global calendar.
func update_time(world_seconds: float, biome_temperature: float = 0.0) -> void:
    var new_day := floori(world_seconds / 3600.0)
    var index := posmod(floori(float(new_day) / 7.0), 4)
    update_region(world_seconds, str(SEASONS[index]), biome_temperature)
