extends Node
## Versioned slot storage for new systems. The existing survival_save.json
## remains untouched and loadable during the migration.

const SAVE_DIRECTORY: String = "user://saves"
const SAVE_VERSION: int = 1

func _ready() -> void:
    _ensure_save_directory()

func _ensure_save_directory() -> void:
    var absolute_dir: String = ProjectSettings.globalize_path(SAVE_DIRECTORY)
    DirAccess.make_dir_recursive_absolute(absolute_dir)

func _is_valid_slot_id(slot_id: String) -> bool:
    var expression := RegEx.new()
    expression.compile("^[A-Za-z0-9_-]{1,32}$")
    return expression.search(slot_id) != null

func _slot_path(slot_id: String) -> String:
    if not _is_valid_slot_id(slot_id):
        return ""
    return "%s/%s.json" % [SAVE_DIRECTORY, slot_id]

func save_slot(slot_id: String, payload: Dictionary) -> Error:
    var destination: String = _slot_path(slot_id)
    if destination.is_empty():
        EventBus.save_completed.emit(slot_id, false)
        return ERR_INVALID_PARAMETER

    _ensure_save_directory()
    var data: Dictionary = {
        "save_version": SAVE_VERSION,
        "saved_at_unix": int(Time.get_unix_time_from_system()),
        "payload": payload
    }
    var temporary_path: String = destination + ".tmp"
    var file := FileAccess.open(temporary_path, FileAccess.WRITE)
    if file == null:
        var open_error: Error = FileAccess.get_open_error()
        EventBus.save_completed.emit(slot_id, false)
        return open_error

    file.store_string(JSON.stringify(data))
    file.flush()
    var write_error: Error = file.get_error()
    file.close()
    if write_error != OK:
        DirAccess.remove_absolute(ProjectSettings.globalize_path(temporary_path))
        EventBus.save_completed.emit(slot_id, false)
        return write_error

    var absolute_destination: String = ProjectSettings.globalize_path(destination)
    var absolute_temporary: String = ProjectSettings.globalize_path(temporary_path)
    var backup_path: String = destination + ".bak"
    var backup_new_path: String = destination + ".bak.new"
    var absolute_backup: String = ProjectSettings.globalize_path(backup_path)
    var absolute_backup_new: String = ProjectSettings.globalize_path(backup_new_path)

    # Move the previous primary save aside without destroying the older backup.
    var had_previous_save: bool = FileAccess.file_exists(destination)
    if had_previous_save:
        if FileAccess.file_exists(backup_new_path):
            DirAccess.remove_absolute(absolute_backup_new)
        var backup_error: Error = DirAccess.rename_absolute(absolute_destination, absolute_backup_new)
        if backup_error != OK:
            DirAccess.remove_absolute(absolute_temporary)
            EventBus.save_completed.emit(slot_id, false)
            return backup_error

    var rename_error: Error = DirAccess.rename_absolute(absolute_temporary, absolute_destination)
    if rename_error != OK:
        if had_previous_save and FileAccess.file_exists(backup_new_path):
            DirAccess.rename_absolute(absolute_backup_new, absolute_destination)
        DirAccess.remove_absolute(absolute_temporary)
        EventBus.save_completed.emit(slot_id, false)
        return rename_error

    # Keep the previous complete save as a recovery copy after a successful write.
    if had_previous_save and FileAccess.file_exists(backup_new_path):
        if FileAccess.file_exists(backup_path):
            DirAccess.remove_absolute(absolute_backup)
        if not FileAccess.file_exists(backup_path):
            DirAccess.rename_absolute(absolute_backup_new, absolute_backup)
    EventBus.save_completed.emit(slot_id, true)
    return OK

func load_slot(slot_id: String) -> Dictionary:
    var path: String = _slot_path(slot_id)
    if path.is_empty():
        EventBus.load_completed.emit(slot_id, false)
        return {}

    # A backup remains recoverable even when the primary slot is missing.
    var candidate_paths: Array[String] = [path, path + ".bak.new", path + ".bak"]
    for candidate_path in candidate_paths:
        if not FileAccess.file_exists(candidate_path):
            continue
        var file := FileAccess.open(candidate_path, FileAccess.READ)
        if file == null:
            continue
        var parsed: Variant = JSON.parse_string(file.get_as_text())
        file.close()
        if not (parsed is Dictionary):
            continue
        var data: Dictionary = parsed
        if int(data.get("save_version", -1)) != SAVE_VERSION:
            continue
        var payload: Variant = data.get("payload", {})
        if not (payload is Dictionary):
            continue
        EventBus.load_completed.emit(slot_id, true)
        return payload

    EventBus.load_completed.emit(slot_id, false)
    return {}

func list_slots() -> PackedStringArray:
    _ensure_save_directory()
    var slots := PackedStringArray()
    var directory := DirAccess.open(SAVE_DIRECTORY)
    if directory == null:
        return slots
    directory.list_dir_begin()
    var file_name: String = directory.get_next()
    while not file_name.is_empty():
        if not directory.current_is_dir():
            var slot_name := ""
            if file_name.ends_with(".json.bak.new"):
                slot_name = file_name.trim_suffix(".json.bak.new")
            elif file_name.ends_with(".json.bak"):
                slot_name = file_name.trim_suffix(".json.bak")
            elif file_name.ends_with(".json"):
                slot_name = file_name.trim_suffix(".json")
            if not slot_name.is_empty() and not slots.has(slot_name):
                slots.append(slot_name)
        file_name = directory.get_next()
    directory.list_dir_end()
    slots.sort()
    return slots

func delete_slot(slot_id: String) -> Error:
    var path: String = _slot_path(slot_id)
    if path.is_empty():
        return ERR_INVALID_PARAMETER
    var removed_any := false
    for candidate in [path, path + ".bak", path + ".bak.new"]:
        if FileAccess.file_exists(candidate):
            var result := DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))
            if result != OK:
                return result
            removed_any = true
    return OK if removed_any else ERR_FILE_NOT_FOUND
