extends Node

const SAVE_PATH := "user://save_slot_1.json"

var cached_state: Dictionary = {}

func _ready() -> void:
	load_game()

func has_save() -> bool:
	return not cached_state.is_empty()

func save_game(state: Dictionary) -> void:
	cached_state = state.duplicate(true)
	var tmp_path := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(cached_state))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(SAVE_PATH))

func load_game() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		cached_state = {}
		return {}
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		cached_state = {}
		return {}
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_DICTIONARY:
		cached_state = parsed
	else:
		cached_state = {}
	return cached_state

func clear_save() -> void:
	cached_state = {}
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	EventBus.toast_message.emit("ล้างข้อมูลเซฟแล้ว (เริ่มใหม่รอบหน้า)", Color(1.0, 0.7, 0.3))
