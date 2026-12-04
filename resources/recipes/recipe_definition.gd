extends Resource
class_name RecipeDefinition
## Data-only recipe definition. Crafting execution and queues arrive later.

@export var recipe_id: StringName = &""
@export var display_name: String = ""
@export var ingredients: Dictionary = {}
@export var output_item_id: StringName = &""
@export_range(1, 999, 1) var output_amount: int = 1
@export_range(0.0, 3600.0, 0.1) var craft_duration_seconds: float = 0.0
@export_range(0, 2, 1) var required_workbench_tier: int = 0

func is_valid_definition() -> bool:
    if String(recipe_id).is_empty() or String(output_item_id).is_empty() or output_amount < 1:
        return false
    for ingredient_id: Variant in ingredients.keys():
        if String(ingredient_id).is_empty() or int(ingredients[ingredient_id]) < 1:
            return false
    return true
