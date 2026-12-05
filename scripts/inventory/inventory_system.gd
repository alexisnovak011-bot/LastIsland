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
var equipment: Dictionary = {"head":"", "body":"", "back":"", "tool":""}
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

func equip_item(item_id: String, slot: String) -> bool:
    if not DEFINITIONS.has(item_id) or not items.has(item_id):
        return false
    var allowed_slot := "body" if item_id == "warm_jacket" else ("tool" if item_id == "stone_axe" else "")
    if allowed_slot.is_empty() or slot != allowed_slot:
        return false
    var previous := str(equipment.get(slot, ""))
    if previous == item_id:
        return true
    if not remove_item(item_id, 1):
        return false
    if not previous.is_empty():
        var returned := add_item(previous, 1)
        if returned != 1:
            add_item(item_id, 1)
            return false
    equipment[slot] = item_id
    inventory_changed.emit(items.duplicate(true), get_weight())
    return true

func unequip_item(slot: String) -> bool:
    if not equipment.has(slot):
        return false
    var item_id := str(equipment.get(slot, ""))
    if item_id.is_empty() or add_item(item_id, 1) != 1:
        return false
    equipment[slot] = ""
    inventory_changed.emit(items.duplicate(true), get_weight())
    return true

func get_equipment_bonus() -> Dictionary:
    var insulation_bonus := 5.0 if str(equipment.get("body", "")) == "warm_jacket" else 0.0
    return {"insulation":insulation_bonus, "tool":str(equipment.get("tool", ""))}

func get_weight() -> float:
    var total := 0.0
    for item_id in items:
        total += float(DEFINITIONS[item_id]["weight"]) * int(items[item_id])
    for item_id in equipment.values():
        if not str(item_id).is_empty() and DEFINITIONS.has(str(item_id)):
            total += float(DEFINITIONS[str(item_id)]["weight"])
    return total

func serialize() -> Dictionary:
    return {"items":items.duplicate(true), "equipment":equipment.duplicate(true), "max_weight":max_weight, "max_slots":max_slots, "used_slots":get_used_slots()}

func restore(data: Dictionary) -> void:
    # Save files are user data: reject unknown IDs and clamp stacks/weight
    # instead of trusting potentially old or edited inventory dictionaries.
    var saved_max_weight := float(data.get("max_weight", 55.0))
    max_weight = clampf(saved_max_weight, 5.0, 250.0) if is_finite(saved_max_weight) else 55.0
    max_slots = clampi(int(data.get("max_slots", 36)), 8, 120)
    var saved_equipment: Variant = data.get("equipment", {})
    equipment = {"head":"", "body":"", "back":"", "tool":""}
    if saved_equipment is Dictionary:
        if str(saved_equipment.get("body", "")) == "warm_jacket":
            equipment["body"] = "warm_jacket"
        if str(saved_equipment.get("tool", "")) == "stone_axe":
            equipment["tool"] = "stone_axe"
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
    # Normalize duplicated/over-capacity saves. An item cannot exist both in
    # a slot and in the backpack, and restoring gear must respect max_weight.
    for slot in equipment.keys():
        var equipped_id := str(equipment[slot])
        if not equipped_id.is_empty() and items.has(equipped_id):
            var remaining_amount := int(items[equipped_id]) - 1
            if remaining_amount > 0:
                items[equipped_id] = remaining_amount
            else:
                items.erase(equipped_id)
    while get_weight() > max_weight and not items.is_empty():
        var heaviest_id := ""
        var heaviest_weight := -1.0
        for item_id in items:
            var item_weight := float(DEFINITIONS[str(item_id)]["weight"])
            if item_weight > heaviest_weight:
                heaviest_weight = item_weight
                heaviest_id = str(item_id)
        if heaviest_id.is_empty():
            break
        var reduced_amount := int(items[heaviest_id]) - 1
        if reduced_amount > 0:
            items[heaviest_id] = reduced_amount
        else:
            items.erase(heaviest_id)
    if get_weight() > max_weight:
        equipment["tool"] = ""
        if get_weight() > max_weight:
            equipment["body"] = ""
    inventory_changed.emit(items.duplicate(true), get_weight())
