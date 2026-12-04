extends Node
class_name InventorySystem

signal inventory_changed(items: Dictionary, weight: float)
const DEFINITIONS := {
    "wood":{"name":"Дерево","weight":0.7,"stack":100}, "stone":{"name":"Камень","weight":1.2,"stack":100},
    "berries":{"name":"Ягоды","weight":0.1,"stack":30}, "water":{"name":"Вода","weight":1.0,"stack":20},
    "scrap":{"name":"Металлолом","weight":0.8,"stack":100}, "medkit":{"name":"Аптечка","weight":0.5,"stack":10},
    "rifle_ammo":{"name":"Патроны 5.56","weight":0.02,"stack":240}, "pistol_ammo":{"name":"Патроны 9 мм","weight":0.015,"stack":240},
    "shells":{"name":"Дробь","weight":0.04,"stack":80}, "cloth":{"name":"Ткань","weight":0.15,"stack":100},
    "hide":{"name":"Шкура","weight":0.9,"stack":20}, "herbs":{"name":"Лекарственные травы","weight":0.08,"stack":50},
    "bandage":{"name":"Бинт","weight":0.1,"stack":20}, "stone_axe":{"name":"Каменный топор","weight":1.8,"stack":1},
    "campfire":{"name":"Костёр","weight":3.0,"stack":5}, "reinforced_wall":{"name":"Укреплённая стена","weight":8.0,"stack":10},
    "meat":{"name":"Сырое мясо","weight":0.6,"stack":30}, "warm_jacket":{"name":"Тёплая куртка","weight":1.4,"stack":1}
}
var items: Dictionary = {}
var max_weight := 55.0

func add_item(item_id: String, amount: int) -> int:
    if amount <= 0 or not DEFINITIONS.has(item_id):
        return 0
    var room := floori((max_weight - get_weight()) / float(DEFINITIONS[item_id]["weight"]))
    var stack_room := int(DEFINITIONS[item_id]["stack"]) - int(items.get(item_id, 0))
    var accepted := mini(amount, mini(maxi(0, room), maxi(0, stack_room)))
    if accepted > 0:
        items[item_id] = int(items.get(item_id, 0)) + accepted
        inventory_changed.emit(items.duplicate(true), get_weight())
    return accepted

func remove_item(item_id: String, amount: int) -> bool:
    if amount <= 0 or int(items.get(item_id, 0)) < amount:
        return false
    items[item_id] = int(items[item_id]) - amount
    if int(items[item_id]) <= 0:
        items.erase(item_id)
    inventory_changed.emit(items.duplicate(true), get_weight())
    return true

func has_items(cost: Dictionary) -> bool:
    for item_id in cost:
        if int(items.get(str(item_id), 0)) < int(cost[item_id]):
            return false
    return true

func consume_cost(cost: Dictionary) -> bool:
    if not has_items(cost):
        return false
    for item_id in cost:
        remove_item(str(item_id), int(cost[item_id]))
    return true

func get_weight() -> float:
    var total := 0.0
    for item_id in items:
        total += float(DEFINITIONS[item_id]["weight"]) * int(items[item_id])
    return total

func serialize() -> Dictionary:
    return {"items":items.duplicate(true), "max_weight":max_weight}

func restore(data: Dictionary) -> void:
    items = data.get("items", {}).duplicate(true)
    max_weight = float(data.get("max_weight", 55.0))
    inventory_changed.emit(items.duplicate(true), get_weight())
