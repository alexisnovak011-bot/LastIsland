extends Node
class_name ProgressionSystem

signal experience_changed(xp: int, level: int, next_level_xp: int)
var experience := 0
var level := 1
var unlocked: Dictionary = {"basic_building":true,"stone_tools":true}
var milestones: Dictionary = {}

func award(amount: int, reason: String = "") -> void:
    if amount <= 0:
        return
    experience += amount
    var next_level := 100 + (level - 1) * 75
    while experience >= next_level:
        experience -= next_level
        level += 1
        _unlock_for_level(level)
        next_level = 100 + (level - 1) * 75
    experience_changed.emit(experience, level, next_level)

func _unlock_for_level(value: int) -> void:
    if value >= 2:
        unlocked["improved_crafting"] = true
    if value >= 3:
        unlocked["reinforced_building"] = true
    if value >= 4:
        unlocked["advanced_survival"] = true
    if value >= 5:
        unlocked["field_medicine"] = true

func serialize() -> Dictionary:
    return {"experience":experience,"level":level,"unlocked":unlocked.duplicate(true),"milestones":milestones.duplicate(true)}

func restore(data: Dictionary) -> void:
    experience = int(data.get("experience", 0))
    level = int(data.get("level", 1))
    unlocked = data.get("unlocked", unlocked).duplicate(true)
    milestones = data.get("milestones", {}).duplicate(true)
