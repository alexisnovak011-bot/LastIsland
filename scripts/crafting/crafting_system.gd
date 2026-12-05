extends Node
class_name CraftingSystem

signal recipe_completed(recipe_id: String, output_id: String, amount: int)

const RECIPES := {
    "cloth_bandage":{"cost":{"cloth":2,"herbs":1},"output":"bandage","amount":1,"time":4.0,"tier":0},
    "stone_axe":{"cost":{"wood":3,"stone":2},"output":"stone_axe","amount":1,"time":5.0,"tier":0},
    "campfire":{"cost":{"wood":8,"stone":4},"output":"campfire","amount":1,"time":7.0,"tier":0},
    "reinforced_wall":{"cost":{"wood":8,"stone":4,"scrap":3},"output":"reinforced_wall","amount":1,"time":12.0,"tier":1},
    "ammo_bundle":{"cost":{"scrap":2},"output":"rifle_ammo","amount":30,"time":6.0,"tier":1},
    "warm_jacket":{"cost":{"scrap":3,"cloth":5},"output":"warm_jacket","amount":1,"time":10.0,"tier":0}
}
var queue: Array[Dictionary] = []
var active_time := 0.0

func enqueue(recipe_id: String, inventory: Node, workbench_tier: int = 0) -> bool:
    if not RECIPES.has(recipe_id):
        return false
    var recipe: Dictionary = RECIPES[recipe_id]
    if int(recipe["tier"]) > workbench_tier or not bool(inventory.call("consume_cost", recipe["cost"])):
        return false
    queue.append({"recipe":recipe_id, "remaining":float(recipe["time"]), "output_remaining":int(recipe["amount"])})
    return true

func tick(delta: float, inventory: Node) -> void:
    if queue.is_empty():
        return
    queue[0]["remaining"] = float(queue[0]["remaining"]) - delta
    if float(queue[0]["remaining"]) <= 0.0:
        var recipe: Dictionary = RECIPES[str(queue[0]["recipe"])]
        var output_remaining := int(queue[0].get("output_remaining", recipe["amount"]))
        var accepted := int(inventory.call("add_item", str(recipe["output"]), output_remaining))
        output_remaining -= accepted
        queue[0]["output_remaining"] = output_remaining
        if output_remaining > 0:
            queue[0]["remaining"] = 0.5
            return
        recipe_completed.emit(str(queue[0]["recipe"]), str(recipe["output"]), int(recipe["amount"]))
        queue.pop_front()

func serialize() -> Dictionary:
    return {"queue":queue.duplicate(true)}

func restore(data: Dictionary) -> void:
    queue.clear()
    var saved_queue: Variant = data.get("queue", [])
    if saved_queue is Array:
        for entry in saved_queue:
            if entry is Dictionary and RECIPES.has(str(entry.get("recipe", ""))):
                var recipe_id := str(entry["recipe"])
                var recipe: Dictionary = RECIPES[recipe_id]
                queue.append({"recipe":recipe_id, "remaining":maxf(0.0, float(entry.get("remaining", 0.0))), "output_remaining":maxi(0, int(entry.get("output_remaining", recipe["amount"])))})
