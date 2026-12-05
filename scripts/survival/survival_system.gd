extends Node
class_name SurvivalSystem

signal status_changed(data: Dictionary)
var core_temperature := 37.0
var wetness := 0.0
var exposure := 0.0
var calories := 100.0
var insulation := 0.0
var hydration := 100.0
var condition := "normal"
var bleeding_seconds := 0.0
var bleeding_damage_per_second := 0.0
var tick := 0.0

func update_survival(delta: float, world_time: float, season_id: String, biome_id: String, ambient_temperature: float, is_raining: bool, sheltered: bool, player_ref: Node) -> void:
    tick += delta
    if tick < 1.0:
        return
    var step := minf(tick, 5.0)
    tick = maxf(0.0, tick - step)
    if is_instance_valid(player_ref):
        calories = maxf(0.0, float(player_ref.get("hunger")) - 0.018 * step)
        hydration = maxf(0.0, float(player_ref.get("thirst")) - 0.026 * step)
        player_ref.set("hunger", calories)
        player_ref.set("thirst", hydration)
    else:
        calories = maxf(0.0, calories - 0.018 * step)
        hydration = maxf(0.0, hydration - 0.026 * step)
    if is_raining and not sheltered:
        wetness = minf(100.0, wetness + 0.8 * step)
    else:
        wetness = maxf(0.0, wetness - 0.24 * step)
    var effective_temp := ambient_temperature - wetness * 0.045
    if sheltered:
        effective_temp += 4.0
    effective_temp += insulation
    core_temperature = move_toward(core_temperature, 37.0 + (effective_temp - 18.0) * 0.09, 0.012 * step)
    if core_temperature < 35.0 or core_temperature > 39.0:
        exposure += step
    else:
        exposure = maxf(0.0, exposure - step * 0.5)
    condition = "normal"
    if core_temperature < 35.0:
        condition = "hypothermia"
    elif core_temperature > 39.0:
        condition = "overheating"
    elif hydration < 20.0:
        condition = "dehydration"
    elif calories < 20.0:
        condition = "starvation"
    if bleeding_seconds > 0.0:
        var bleed_step: float = minf(step, bleeding_seconds)
        if is_instance_valid(player_ref) and bleeding_damage_per_second > 0.0:
            player_ref.call("take_damage", bleeding_damage_per_second * bleed_step)
        bleeding_seconds = maxf(0.0, bleeding_seconds - bleed_step)
        if bleeding_seconds <= 0.0:
            bleeding_damage_per_second = 0.0

    if is_instance_valid(player_ref):
        if condition in ["hypothermia", "overheating"]:
            player_ref.call("take_damage", 0.12 * step)
    if bleeding_seconds > 0.0 and condition == "normal":
        condition = "bleeding"
    status_changed.emit(get_status())

func get_status() -> Dictionary:
    return {"temperature":core_temperature, "wetness":wetness, "exposure":exposure, "calories":calories, "hydration":hydration, "condition":condition, "insulation":insulation, "bleeding_seconds":bleeding_seconds, "bleeding_damage_per_second":bleeding_damage_per_second}

func apply_bleeding(duration_seconds: float, damage_per_second: float = 0.25) -> void:
    if duration_seconds <= 0.0 or damage_per_second <= 0.0:
        return
    bleeding_seconds = clampf(maxf(bleeding_seconds, duration_seconds), 0.0, 120.0)
    bleeding_damage_per_second = clampf(maxf(bleeding_damage_per_second, damage_per_second), 0.0, 1.5)
    status_changed.emit(get_status())

func stop_bleeding() -> void:
    bleeding_seconds = 0.0
    bleeding_damage_per_second = 0.0
    status_changed.emit(get_status())

func consume_food(calories_value: float, water_value: float = 0.0) -> void:
    calories = clampf(calories + calories_value, 0.0, 100.0)
    hydration = clampf(hydration + water_value, 0.0, 100.0)

func restore(data: Dictionary) -> void:
    core_temperature = clampf(float(data.get("temperature", 37.0)), 25.0, 45.0)
    wetness = clampf(float(data.get("wetness", 0.0)), 0.0, 100.0)
    exposure = clampf(float(data.get("exposure", 0.0)), 0.0, 86400.0)
    calories = clampf(float(data.get("calories", 100.0)), 0.0, 100.0)
    hydration = clampf(float(data.get("hydration", 100.0)), 0.0, 100.0)
    var allowed_conditions := ["normal", "hypothermia", "overheating", "dehydration", "starvation", "bleeding"]
    condition = str(data.get("condition", "normal"))
    if not allowed_conditions.has(condition):
        condition = "normal"
    insulation = clampf(float(data.get("insulation", 0.0)), -10.0, 20.0)
    bleeding_seconds = clampf(float(data.get("bleeding_seconds", 0.0)), 0.0, 120.0)
    bleeding_damage_per_second = clampf(float(data.get("bleeding_damage_per_second", 0.0)), 0.0, 1.5)
    tick = 0.0
    status_changed.emit(get_status())
