extends RefCounted
class_name BiomeCatalog

const BIOMES := {
    "coast": {"name":"Побережье", "temperature": 7.0, "color":Color(0.72,0.66,0.48), "resource":"stone"},
    "forest": {"name":"Лес", "temperature": 13.0, "color":Color(0.20,0.36,0.19), "resource":"wood"},
    "meadow": {"name":"Луга", "temperature": 15.0, "color":Color(0.42,0.52,0.25), "resource":"berries"},
    "drylands": {"name":"Сухие равнины", "temperature": 18.0, "color":Color(0.53,0.49,0.34), "resource":"stone"},
    "highlands": {"name":"Горные районы", "temperature": 3.0, "color":Color(0.40,0.42,0.39), "resource":"stone"},
    "swamp": {"name":"Болота", "temperature": 17.0, "color":Color(0.25,0.34,0.25), "resource":"water"},
    "industrial": {"name":"Промзона", "temperature": 10.0, "color":Color(0.37,0.37,0.34), "resource":"scrap"}
}

static func biome_at(x: float, z: float, height: float, distance_to_center: float) -> String:
    if height < 1.0:
        return "coast"
    if height > 34.0:
        return "highlands"
    if absf(x - 180.0) < 115.0 and absf(z + 120.0) < 125.0:
        return "industrial"

    var wetland: Vector2 = Vector2((x + 315.0) / 155.0, (z - 335.0) / 125.0)
    if wetland.length() < 1.0 and height < 15.0:
        return "swamp"

    var forest_noise: float = sin(x * 0.008 + z * 0.004) + cos(z * 0.009 - x * 0.003)
    forest_noise += sin(x * 0.016 - z * 0.011) * 0.25
    if x < -85.0 and forest_noise > -0.05 and height < 34.0:
        return "forest"
    if x > 145.0:
        return "drylands"
    return "meadow"
