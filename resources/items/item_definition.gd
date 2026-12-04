extends Resource
class_name ItemDefinition
## Data-only item definition. Runtime inventory instances will be introduced
## with the inventory iteration; these resources describe immutable item data.

@export var item_id: StringName = &""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export_enum("resource", "consumable", "tool", "weapon", "ammo", "building", "quest") var category: String = "resource"
@export var max_stack: int = 100
@export var weight_kg: float = 0.0
@export var icon: Texture2D
@export var world_scene: PackedScene

func is_valid_definition() -> bool:
    return not String(item_id).is_empty() and not display_name.strip_edges().is_empty() and max_stack >= 1 and weight_kg >= 0.0
