extends Resource
class_name GameCommand
## Base class for intent-level gameplay actions. Override execute(context).

@export var command_id: StringName = &"game_command"

func execute(_context: Node) -> bool:
    push_warning("GameCommand.execute() must be implemented by a derived command.")
    return false
