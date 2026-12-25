extends Node

const SAVE_PATH: String = "user://save_slot_1.json"
const SAVE_TMP_PATH: String = "user://save_slot_1.tmp"
const SAVE_SCHEMA_VERSION: int = 1

var cached_data: Dictionary = {}


func _ready() -> void:
	if has_save():
		cached_data = load_game()


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game(data: Dictionary) -> bool:
	var payload: Dictionary = data.duplicate(true)
	payload["schema_version"] = SAVE_SCHEMA_VERSION
	payload["game_version"] = Config.GAME_VERSION
	payload["saved_unix"] = Time.get_unix_time_from_system()

	var json_text: String = JSON.stringify(payload, "\t")
	var file: FileAccess = FileAccess.open(SAVE_TMP_PATH, FileAccess.WRITE)
	if file == null:
		push_error("SaveSystem: failed to open temp file for writing: %s" % FileAccess.get_open_error())
		EventBus.save_completed.emit(false)
		return false

	file.store_string(json_text)
	file.flush()
	file.close()

	var abs_tmp: String = ProjectSettings.globalize_path(SAVE_TMP_PATH)
	var abs_final: String = ProjectSettings.globalize_path(SAVE_PATH)
	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_final)
	if rename_err != OK:
		push_error("SaveSystem: atomic rename failed with error %d" % rename_err)
		EventBus.save_completed.emit(false)
		return false

	cached_data = payload
	EventBus.save_completed.emit(true)
	return true


func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}

	var file: FileAccess = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("SaveSystem: failed to open save file.")
		return {}

	var content: String = file.get_as_text()
	file.close()

	var json := JSON.new()
	var parse_err: Error = json.parse(content)
	if parse_err != OK:
		push_warning("SaveSystem: JSON parse failed at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return {}

	if typeof(json.data) == TYPE_DICTIONARY:
		cached_data = json.data
		return cached_data.duplicate(true)

	return {}
