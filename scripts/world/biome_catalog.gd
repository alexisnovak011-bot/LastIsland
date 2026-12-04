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

# The island is divided into large walkable regions. The outer ring is coast;
# the five inland sectors guarantee that every biome can be reached on foot.
static func biome_at(x: float, z: float, _height: float, distance_to_center: float) -> String:
    if distance_to_center > 820.0:
        return "coast"
    if distance_to_center < 145.0:
        return "meadow"
    var angle := fposmod(atan2(z, x) + TAU, TAU)
    var sector := int(floor(angle / (TAU / 5.0))) % 5
    match sector:
        0:
            return "forest"
        1:
            return "meadow"
        2:
            return "highlands"
        3:
            return "swamp"
        _:
            return "industrial"
