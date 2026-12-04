extends RefCounted
class_name BiomeCatalog

const BIOMES := {
    "coast": {"name":"Побережье", "temperature": 7.0, "color":Color(0.72,0.66,0.48), "resource":"stone"},
    "forest": {"name":"Лес", "temperature": 13.0, "color":Color(0.20,0.36,0.19), "resource":"wood"},
    "meadow": {"name":"Луга", "temperature": 15.0, "color":Color(0.42,0.52,0.25), "resource":"berries"},
    "highlands": {"name":"Нагорье", "temperature": 3.0, "color":Color(0.40,0.42,0.39), "resource":"stone"},
    "swamp": {"name":"Болота", "temperature": 17.0, "color":Color(0.25,0.34,0.25), "resource":"water"},
    "industrial": {"name":"Промзона", "temperature": 10.0, "color":Color(0.37,0.37,0.34), "resource":"scrap"}
}

const SEASONS := ["winter", "spring", "summer", "autumn"]
const SEASON_NAMES := {
    "winter": "Зима",
    "spring": "Весна",
    "summer": "Лето",
    "autumn": "Осень"
}

# Unequal island sectors: winter 20%, spring 25%, summer 30%, autumn 25%.
# The angular divisions create four large connected regions from the centre to shore.
static func season_at(x: float, z: float) -> String:
    var angle := fposmod(atan2(z, x) + PI, TAU)
    var share := angle / TAU
    if share < 0.20:
        return "winter"
    if share < 0.45:
        return "spring"
    if share < 0.75:
        return "summer"
    return "autumn"

# Terrain types are independent from seasonal regions, so each season can contain
# forests, meadows and local special areas instead of becoming one uniform biome.
static func biome_at(x: float, z: float, _height: float, distance_to_center: float) -> String:
    if distance_to_center > 390.0:
        return "coast"

    # A broad rocky highland in the winter region.
    var highland := Vector2((x + 190.0) / 135.0, (z + 150.0) / 145.0)
    if highland.length() < 1.0:
        return "highlands"

    # Wetlands in the autumn region.
    var wetland := Vector2((x + 190.0) / 145.0, (z - 150.0) / 125.0)
    if wetland.length() < 1.0:
        return "swamp"

    # Abandoned industrial district in the summer region.
    var industrial := Vector2((x - 180.0) / 135.0, (z - 100.0) / 120.0)
    if industrial.length() < 1.0:
        return "industrial"

    # Large forest belts alternate with open meadows, using deterministic low-frequency waves.
    var forest_field := sin(x * 0.009 + z * 0.004) + cos(z * 0.010 - x * 0.003)
    if distance_to_center > 75.0 and forest_field > 0.18:
        return "forest"
    return "meadow"
