extends Node
class_name InventorySystem

signal inventory_changed(items: Dictionary, weight: float)
const DEFINITIONS := {
    "wood":{"name":"Дерево","weight":0.7,"stack":100}, "stone":{"name":"Камень","weight":1.2,"stack":100},
    "berries":{"name":"Ягоды","weight":0.1,"stack":30}, "water":{"name":"Вода","weight":1.0,"stack":20},
    "scrap":{"name":"Металлолом","weight":0.8,"stack":100}, "medkit":{"name":"Аптечка","weight":0.5,"stack":10},
    "rifle_ammo":{"name":"Патроны 5.56","weight":0.02,"stack":240}, "pistol_ammo":{"name":"Патроны 9 мм","weight":0.015,"stack":240},
    "shells":{"name":"Дробь","weight":0.04,"stack":80}, "cloth":{"name":"Ткань","weight":0.15,"stack":100},
    "herbs":{"name":"Лекарственные травы","weight":0.08,"stack":50},
    "bandage":{"name":"Бинт","weight":0.1,"stack":20}, "stone_axe":{"name":"Каменный топор","weight":1.8,"stack":1},
    "campfire":{"name":"Костёр","weight":3.0,"stack":5}, "reinforced_wall":{"name":"Укреплённая стена","weight":8.0,"stack":10},
    "warm_jacket":{"name":"Тёплая куртка","weight":1.4,"stack":1}
}
var items: Dictionary = {}
var max_weight := 55.0
var max_slots := 36

func add_item(item_id: String, amount: int) -> int:
    if amount <= 0 or not DEFINITIONS.has(item_id):
        return 0
    var definition: Dictionary = DEFINITIONS[item_id]
    var weight_room := maxi(0, floori((max_weight - get_weight()) / float(definition["weight"])))
    var stack_size := maxi(1, int(definition["stack"]))
    var current_amount := int(items.get(item_id, 0))
    var partial_stack_room := 0
    if current_amount > 0 and current_amount % stack_size != 0:
        partial_stack_room = stack_size - (current_amount % stack_size)
    var free_slots := maxi(0, max_slots - get_used_slots())
    var slot_room := partial_stack_room + free_slots * stack_size
    var accepted := mini(amount, mini(weight_room, slot_room))
    if accepted > 0:
        items[item_id] = current_amount + accepted
        inventory_changed.emit(items.duplicate(true), get_weight())
    return accepted

func get_used_slots() -> int:
    var used := 0
    for item_id in items:
        if not DEFINITIONS.has(str(item_id)):
            continue
        var stack_size := maxi(1, int(DEFINITIONS[str(item_id)]["stack"]))
        used += ceili(float(maxi(0, int(items[item_id]))) / float(stack_size))
    return used

func remove_item(item_id: String, amount: int) -> bool:
    if amount <= 0 or int(items.get(item_id, 0)) < amount:
        return false
    items[item_id] = int(items[item_id]) - amount
    if int(items[item_id]) <= 0:
        items.erase(item_id)
    inventory_changed.emit(items.duplicate(true), get_weight())
    return true

func has_items(cost: Dictionary) -> bool:
    for raw_item_id in cost:
        var item_id := str(raw_item_id)
        var required := int(cost[raw_item_id])
        if required < 0 or not DEFINITIONS.has(item_id) or int(items.get(item_id, 0)) < required:
            return false
    return true

func consume_cost(cost: Dictionary) -> bool:
    if not has_items(cost):
        return false
    for raw_item_id in cost:
        var item_id := str(raw_item_id)
        var remaining := int(items.get(item_id, 0)) - int(cost[raw_item_id])
        if remaining <= 0:
            items.erase(item_id)
        else:
            items[item_id] = remaining
    inventory_changed.emit(items.duplicate(true), get_weight())
    return true

func get_weight() -> float:
    var total := 0.0
    for item_id in items:
        total += float(DEFINITIONS[item_id]["weight"]) * int(items[item_id])
    return total

func serialize() -> Dictionary:
    return {"items":items.duplicate(true), "max_weight":max_weight, "max_slots":max_slots, "used_slots":get_used_slots()}

func restore(data: Dictionary) -> void:
    # Save files are user data: reject unknown IDs and clamp stacks/weight
    # instead of trusting potentially old or edited inventory dictionaries.
    max_weight = clampf(float(data.get("max_weight", 55.0)), 1.0, 250.0)
    max_slots = clampi(int(data.get("max_slots", 36)), 8, 120)
    var restored: Variant = data.get("items", {})
    items.clear()
    if restored is Dictionary:
        var item_ids: Array = restored.keys()
        item_ids.sort()
        for raw_item_id in item_ids:
            var item_id := str(raw_item_id)
            if not DEFINITIONS.has(item_id):
                continue
            var amount := maxi(0, int(restored[raw_item_id]))
            if amount <= 0:
                continue
            var weight_per_item := float(DEFINITIONS[item_id]["weight"])
            var stack_limit := maxi(1, int(DEFINITIONS[item_id]["stack"]))
            var weight_room := maxi(0, floori((max_weight - get_weight()) / weight_per_item))
            var free_slots := maxi(0, max_slots - get_used_slots())
            var partial_stack_room := 0
            var existing_amount := int(items.get(item_id, 0))
            if existing_amount > 0 and existing_amount % stack_limit != 0:
                partial_stack_room = stack_limit - (existing_amount % stack_limit)
            var slot_room := partial_stack_room + free_slots * stack_limit
            var accepted := mini(amount, mini(weight_room, slot_room))
            if accepted > 0:
                items[item_id] = existing_amount + accepted
    inventory_changed.emit(items.duplicate(true), get_weight())
