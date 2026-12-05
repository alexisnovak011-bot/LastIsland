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
var max_queue_size := 8

func enqueue(recipe_id: String, inventory: Node, workbench_tier: int = 0) -> bool:
    if not RECIPES.has(recipe_id) or queue.size() >= max_queue_size:
        return false
    if not is_instance_valid(inventory) or not inventory.has_method("has_items") or not inventory.has_method("consume_cost"):
        return false
    var recipe: Dictionary = RECIPES[recipe_id]
    if int(recipe["tier"]) > workbench_tier or not bool(inventory.call("consume_cost", recipe["cost"])):
        return false
    queue.append({"recipe":recipe_id, "remaining":float(recipe["time"]), "output_remaining":int(recipe["amount"]), "cost":recipe["cost"].duplicate(true)})
    return true

func cancel_recipe(index: int, inventory: Node) -> bool:
    if index < 0 or index >= queue.size() or not is_instance_valid(inventory):
        return false
    var entry: Dictionary = queue[index]
    var recipe_id := str(entry.get("recipe", ""))
    if not RECIPES.has(recipe_id):
        queue.remove_at(index)
        return true
    var recipe: Dictionary = RECIPES[recipe_id]
    # Never trust a cost dictionary restored from a local save: only the
    # canonical recipe may be refunded, otherwise edited saves could mint items.
    var refund: Dictionary = recipe["cost"]
    var accepted_by_item: Dictionary = {}
    # Refund all ingredients or none. Roll back partial adds if capacity is low.
    for raw_item_id in refund:
        var item_id := str(raw_item_id)
        var amount := maxi(0, int(refund[raw_item_id]))
        var accepted := int(inventory.call("add_item", item_id, amount))
        accepted_by_item[item_id] = accepted
        if accepted != amount:
            for rollback_id in accepted_by_item:
                var rollback_amount := int(accepted_by_item[rollback_id])
                if rollback_amount > 0:
                    inventory.call("remove_item", str(rollback_id), rollback_amount)
            return false
    queue.remove_at(index)
    return true

func tick(delta: float, inventory: Node) -> void:
    if queue.is_empty() or not is_instance_valid(inventory) or not inventory.has_method("add_item"):
        return
    var remaining_delta := clampf(delta, 0.0, 2.0)
    var safety_steps := 0
    while not queue.is_empty() and safety_steps < 4:
        safety_steps += 1
        var required_time := maxf(0.0, float(queue[0].get("remaining", 0.0)))
        if required_time > remaining_delta:
            queue[0]["remaining"] = required_time - remaining_delta
            return
        remaining_delta -= required_time
        var recipe_id := str(queue[0].get("recipe", ""))
        if not RECIPES.has(recipe_id):
            queue.pop_front()
            continue
        var recipe: Dictionary = RECIPES[recipe_id]
        var output_remaining := clampi(int(queue[0].get("output_remaining", recipe["amount"])), 0, int(recipe["amount"]))
        if output_remaining > 0:
            var accepted := int(inventory.call("add_item", str(recipe["output"]), output_remaining))
            output_remaining -= accepted
            queue[0]["output_remaining"] = output_remaining
        if output_remaining > 0:
            queue[0]["remaining"] = 0.5
            return
        recipe_completed.emit(recipe_id, str(recipe["output"]), int(recipe["amount"]))
        queue.pop_front()
        if remaining_delta <= 0.0:
            return

func serialize() -> Dictionary:
    return {"queue":queue.duplicate(true)}

func restore(data: Dictionary) -> void:
    queue.clear()
    var saved_queue: Variant = data.get("queue", [])
    if not (saved_queue is Array):
        return
    for entry in saved_queue:
        if queue.size() >= max_queue_size:
            break
        if not (entry is Dictionary):
            continue
        var recipe_id := str(entry.get("recipe", ""))
        if not RECIPES.has(recipe_id):
            continue
        var recipe: Dictionary = RECIPES[recipe_id]
        var saved_remaining := float(entry.get("remaining", 0.0))
        if not is_finite(saved_remaining):
            saved_remaining = float(recipe["time"])
        var output_remaining := clampi(int(entry.get("output_remaining", recipe["amount"])), 0, int(recipe["amount"]))
        # Keep the canonical recipe cost; save-file values are never authoritative.
        queue.append({"recipe":recipe_id, "remaining":clampf(saved_remaining, 0.0, 3600.0), "output_remaining":output_remaining, "cost":recipe["cost"].duplicate(true)})
