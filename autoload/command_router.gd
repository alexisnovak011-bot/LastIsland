extends Node
## Executes gameplay commands through one boundary. Later, this entry point can
## be wrapped by server authority/RPC without coupling gameplay to MultiplayerAPI.

func dispatch(command: Resource, context: Node) -> bool:
    if command == null or context == null or not is_instance_valid(context):
        EventBus.command_executed.emit(&"invalid", false)
        return false
    if not command.has_method("execute"):
        push_error("CommandRouter: command resource has no execute(context) method.")
        EventBus.command_executed.emit(&"invalid", false)
        return false

    var command_id: StringName = StringName(command.get("command_id")) if _has_property(command, "command_id") else &"unnamed"
    var accepted: bool = bool(command.call("execute", context))
    EventBus.command_executed.emit(command_id, accepted)
    return accepted

func _has_property(object: Object, property_name: String) -> bool:
    for property_info: Dictionary in object.get_property_list():
        if String(property_info.get("name", "")) == property_name:
            return true
    return false
