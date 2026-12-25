extends Node

const GAME_VERSION: String = "v0.0.1"
const CONFIG_PATH: String = "user://config.json"
const CONFIG_TMP_PATH: String = "user://config.tmp"

# งบประมาณฮาร์ดแวร์เป้าหมาย (ส่วน 2)
const BUDGET_MAX_DRAW_CALLS: int = 60
const BUDGET_MAX_TRIANGLES: int = 90000
const BUDGET_MAX_PARTICLES: int = 200
const BUDGET_MAX_RAM_MB: float = 250.0
const VISIBILITY_FOG_BEGIN: float = 35.0
const VISIBILITY_FOG_END: float = 90.0

# ตารางสเปกกราฟิก 3 ระดับ (ส่วน 3.1)
const GRAPHICS_PRESETS: Dictionary = {
	"low": {
		"label": "ต่ำ",
		"render_scale": 0.55,
		"grass": 150,
		"trees": 150,
		"rocks": 60,
		"particles": 80,
		"fog_distance": 70.0,
		"clouds": false,
		"decals": 8,
		"blob_shadow": true,
	},
	"medium": {
		"label": "กลาง",
		"render_scale": 0.65,
		"grass": 300,
		"trees": 280,
		"rocks": 100,
		"particles": 140,
		"fog_distance": 85.0,
		"clouds": true,
		"decals": 14,
		"blob_shadow": true,
	},
	"high": {
		"label": "สูง",
		"render_scale": 0.80,
		"grass": 600,
		"trees": 400,
		"rocks": 150,
		"particles": 200,
		"fog_distance": 100.0,
		"clouds": true,
		"decals": 20,
		"blob_shadow": true,
	},
}

# พารามิเตอร์การเคลื่อนที่ผู้เล่น (หน่วยเมตร / วินาที)
const WALK_SPEED: float = 4.2
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 1.8
const JUMP_HEIGHT: float = 1.1
const GRAVITY: float = 22.0
const CAM_HEIGHT_STAND: float = 1.70
const CAM_HEIGHT_CROUCH: float = 1.05
const CAM_FOV_BASE: float = 75.0
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12

# พลังงานและความเสียหายจากการตก
const STAMINA_MAX: float = 100.0
const STAMINA_SPRINT_DRAIN: float = 12.0
const STAMINA_REGEN_RATE: float = 14.0
const STAMINA_SPRINT_MIN_RESUME: float = 8.0
const FALL_SAFE_HEIGHT: float = 4.0
const FALL_DAMAGE_PER_METER: float = 6.0

# การควบคุมสัมผัส
const JOYSTICK_SIZE_DP: float = 95.0
const JOYSTICK_DEADZONE: float = 0.20
const BUTTON_MIN_DP: float = 48.0
const SAFE_MARGIN_MIN_DP: float = 16.0
const HAPTIC_TAP_MS: int = 15
const HAPTIC_DAMAGE_MS: int = 25

# ค่าตั้งค่าที่บันทึกใน user://config.json
var graphics_mode: String = "auto" # "auto", "low", "medium", "high"
var active_graphics_tier: String = "medium" # "low", "medium", "high"
var fps_mode: String = "auto" # "auto", "30", "45", "60", "uncapped"
var auto_fps_cap: int = 30
var orientation_mode: int = DisplayServer.SCREEN_SENSOR_LANDSCAPE # 4 = sensor landscape, 0 = left, 2 = right
var look_sensitivity_base: float = 0.0042
var look_sensitivity_mult: float = 1.0
var master_volume: float = 1.0
var music_volume: float = 0.85
var sfx_volume: float = 1.0
var gore_enabled: bool = true

var _deferred_graphics_queued: bool = false


func _ready() -> void:
	_ensure_input_actions()
	_ensure_audio_buses()
	load_config()
	call_deferred("_apply_all_deferred")


func get_jump_velocity() -> float:
	return sqrt(2.0 * GRAVITY * JUMP_HEIGHT)


func get_effective_fps_cap() -> int:
	match fps_mode:
		"30":
			return 30
		"45":
			return 45
		"60":
			return 60
		"uncapped":
			return 0
		_:
			return clampi(auto_fps_cap, 30, 60)


func get_active_preset() -> Dictionary:
	return GRAPHICS_PRESETS.get(active_graphics_tier, GRAPHICS_PRESETS["medium"])


func get_tier_label(tier: String = "") -> String:
	var key: String = active_graphics_tier if tier.is_empty() else tier
	var p: Dictionary = GRAPHICS_PRESETS.get(key, GRAPHICS_PRESETS["medium"])
	return str(p.get("label", "กลาง"))


func get_orientation_label(mode: int = -1) -> String:
	var m: int = orientation_mode if mode == -1 else mode
	match m:
		DisplayServer.SCREEN_LANDSCAPE:
			return "แนวนอนซ้าย (0)"
		DisplayServer.SCREEN_REVERSE_LANDSCAPE:
			return "แนวนอนขวา (2)"
		_:
			return "ตามเซ็นเซอร์ (4)"


func get_look_sensitivity() -> float:
	return look_sensitivity_base * clampf(look_sensitivity_mult, 0.5, 2.0)


func is_sound_enabled() -> bool:
	return master_volume > 0.01


func dp_to_canvas_px(dp: float) -> float:
	var dpi: int = DisplayServer.screen_get_dpi()
	if dpi <= 0:
		dpi = 320
	var screen_size: Vector2i = DisplayServer.window_get_size()
	var physical_px: float = dp * (float(dpi) / 160.0)
	if screen_size.y > 0:
		var viewport_height: float = float(ProjectSettings.get_setting("display/window/size/viewport_height", 900))
		var scale_ratio: float = viewport_height / float(screen_size.y)
		return clampf(physical_px * scale_ratio, dp * 1.4, dp * 3.0)
	return dp * 2.0


func trigger_haptic(duration_ms: int = HAPTIC_TAP_MS) -> void:
	if OS.has_feature("mobile") or OS.has_feature("android"):
		Input.vibrate_handset(duration_ms)


func set_graphics_mode(mode: String) -> void:
	if not mode in ["auto", "low", "medium", "high"]:
		mode = "auto"
	graphics_mode = mode
	if mode != "auto":
		active_graphics_tier = mode
		if Perf != null:
			Perf.reset_auto_graphics_state()
	save_config()
	queue_apply_graphics()


func set_auto_graphics_tier(tier: String) -> void:
	if graphics_mode != "auto":
		return
	if not GRAPHICS_PRESETS.has(tier) or tier == active_graphics_tier:
		return
	active_graphics_tier = tier
	save_config()
	queue_apply_graphics(true)


func queue_apply_graphics(was_auto_change: bool = false) -> void:
	if _deferred_graphics_queued:
		return
	_deferred_graphics_queued = true
	call_deferred("_apply_graphics_deferred", was_auto_change)


func set_orientation_mode(mode: int) -> void:
	if mode not in [DisplayServer.SCREEN_SENSOR_LANDSCAPE, DisplayServer.SCREEN_LANDSCAPE, DisplayServer.SCREEN_REVERSE_LANDSCAPE]:
		mode = DisplayServer.SCREEN_SENSOR_LANDSCAPE
	orientation_mode = mode
	DisplayServer.screen_set_orientation(orientation_mode)
	save_config()
	EventBus.orientation_changed.emit(orientation_mode)
	EventBus.settings_changed.emit()


func apply_audio_settings() -> void:
	_ensure_audio_buses()
	_apply_bus_volume("Master", master_volume)
	_apply_bus_volume("Music", music_volume)
	_apply_bus_volume("SFX", sfx_volume)


func apply_settings() -> void:
	apply_audio_settings()
	DisplayServer.screen_set_orientation(orientation_mode)
	queue_apply_graphics(false)
	EventBus.settings_changed.emit()


func reset_to_defaults() -> void:
	graphics_mode = "auto"
	active_graphics_tier = "medium"
	fps_mode = "auto"
	auto_fps_cap = 30
	orientation_mode = DisplayServer.SCREEN_SENSOR_LANDSCAPE
	look_sensitivity_mult = 1.0
	master_volume = 1.0
	music_volume = 0.85
	sfx_volume = 1.0
	gore_enabled = true
	if Perf != null:
		Perf.reset_auto_graphics_state()
	save_config()
	apply_settings()


func save_config() -> bool:
	var payload := {
		"game_version": GAME_VERSION,
		"graphics_mode": graphics_mode,
		"active_graphics_tier": active_graphics_tier,
		"fps_mode": fps_mode,
		"auto_fps_cap": auto_fps_cap,
		"orientation_mode": orientation_mode,
		"look_sensitivity_mult": look_sensitivity_mult,
		"master_volume": master_volume,
		"music_volume": music_volume,
		"sfx_volume": sfx_volume,
		"gore_enabled": gore_enabled,
	}
	var json_text: String = JSON.stringify(payload, "\t")
	var file: FileAccess = FileAccess.open(CONFIG_TMP_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Config: failed to open temp config file")
		return false
	file.store_string(json_text)
	file.flush()
	file.close()
	var err: Error = DirAccess.rename_absolute(ProjectSettings.globalize_path(CONFIG_TMP_PATH), ProjectSettings.globalize_path(CONFIG_PATH))
	return err == OK


func load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var file: FileAccess = FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if file == null:
		return
	var text: String = file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return
	var d: Dictionary = json.data
	graphics_mode = str(d.get("graphics_mode", "auto"))
	if graphics_mode not in ["auto", "low", "medium", "high"]:
		graphics_mode = "auto"
	active_graphics_tier = str(d.get("active_graphics_tier", "medium"))
	if not GRAPHICS_PRESETS.has(active_graphics_tier):
		active_graphics_tier = "medium"
	if graphics_mode != "auto":
		active_graphics_tier = graphics_mode

	fps_mode = str(d.get("fps_mode", "auto"))
	if fps_mode not in ["auto", "30", "45", "60", "uncapped"]:
		fps_mode = "auto"
	auto_fps_cap = clampi(int(d.get("auto_fps_cap", 30)), 30, 60)

	var loaded_orient: int = int(d.get("orientation_mode", DisplayServer.SCREEN_SENSOR_LANDSCAPE))
	if loaded_orient in [DisplayServer.SCREEN_SENSOR_LANDSCAPE, DisplayServer.SCREEN_LANDSCAPE, DisplayServer.SCREEN_REVERSE_LANDSCAPE]:
		orientation_mode = loaded_orient
	else:
		orientation_mode = DisplayServer.SCREEN_SENSOR_LANDSCAPE

	look_sensitivity_mult = clampf(float(d.get("look_sensitivity_mult", 1.0)), 0.5, 2.0)
	master_volume = clampf(float(d.get("master_volume", 1.0)), 0.0, 1.0)
	music_volume = clampf(float(d.get("music_volume", 0.85)), 0.0, 1.0)
	sfx_volume = clampf(float(d.get("sfx_volume", 1.0)), 0.0, 1.0)
	gore_enabled = bool(d.get("gore_enabled", true))


func _apply_all_deferred() -> void:
	apply_settings()


func _apply_graphics_deferred(was_auto_change: bool = false) -> void:
	_deferred_graphics_queued = false
	var preset: Dictionary = get_active_preset()
	if Perf != null:
		Perf.apply_config_settings()
	EventBus.graphics_tier_changed.emit(active_graphics_tier, was_auto_change and graphics_mode == "auto", preset)
	EventBus.settings_changed.emit()


func _ensure_audio_buses() -> void:
	for bus_name: String in ["Music", "SFX"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx: int = AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _apply_bus_volume(bus_name: String, linear_val: float) -> void:
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var clamped: float = clampf(linear_val, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, clamped <= 0.005)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(clamped, 0.0001)))


func _ensure_input_actions() -> void:
	var key_bindings: Dictionary = {
		"move_forward": KEY_W,
		"move_backward": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sprint": KEY_SHIFT,
		"crouch": KEY_C,
	}
	for action_name: String in key_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, 0.2)
		if InputMap.action_get_events(action_name).is_empty():
			var ev := InputEventKey.new()
			ev.physical_keycode = key_bindings[action_name]
			InputMap.action_add_event(action_name, ev)
