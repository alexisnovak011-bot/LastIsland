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

static func biome_at(x: float, z: float, height: float, distance_to_center: float) -> String:
    if distance_to_center > 820.0:
        return "coast"
    if height > 23.0:
        return "highlands"
    var zone := sin(x * 0.0017) + cos(z * 0.0013)
    if zone > 1.65:
        return "swamp"
    if absf(x - 180.0) < 115.0 and absf(z + 120.0) < 125.0:
        return "industrial"
    if sin(x * 0.004 + z * 0.002) > -0.15:
        return "forest"
    return "meadow"
