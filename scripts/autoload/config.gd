extends Node

const CONFIG_PATH := "user://config.json"

const PRESETS := {
	"ultra_low": {
		"label": "ต่ำมาก (GameHub ลื่นสุด)",
		"render_scale": 0.45,
		"trees": 110,
		"rocks": 30,
		"grass": 110,
		"particles": 60,
		"fog_end": 65.0,
		"clouds": false,
		"blob_shadow": true
	},
	"low": {
		"label": "ต่ำ (ประหยัดแบต)",
		"render_scale": 0.55,
		"trees": 150,
		"rocks": 45,
		"grass": 160,
		"particles": 85,
		"fog_end": 75.0,
		"clouds": false,
		"blob_shadow": true
	},
	"medium": {
		"label": "กลาง (แนะนำ)",
		"render_scale": 0.65,
		"trees": 230,
		"rocks": 75,
		"grass": 260,
		"particles": 140,
		"fog_end": 90.0,
		"clouds": true,
		"blob_shadow": true
	},
	"high": {
		"label": "สูง (สวยคม)",
		"render_scale": 0.85,
		"trees": 300,
		"rocks": 110,
		"grass": 380,
		"particles": 200,
		"fog_end": 108.0,
		"clouds": true,
		"blob_shadow": true
	}
}

var graphics_mode: String = "low"
var auto_tier: String = "low"
var render_scale_override: float = 0.0 # 0.0 = use preset, 0.40..1.00 = manual override
var fps_mode: String = "30"
var orientation_mode: int = 4 # 4=Sensor Landscape, 0=Lock Left, 2=Lock Reverse
var camera_sensitivity: float = 1.0
var master_vol: float = 0.85
var music_vol: float = 0.65
var sfx_vol: float = 0.90
var gore_enabled: bool = true

func _ready() -> void:
	_ensure_audio_buses()
	load_config()
	apply_all()

func _ensure_audio_buses() -> void:
	if AudioServer.get_bus_index("Music") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "Music")
		AudioServer.set_bus_send(idx, "Master")
	if AudioServer.get_bus_index("SFX") == -1:
		var idx := AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, "SFX")
		AudioServer.set_bus_send(idx, "Master")

func get_effective_tier() -> String:
	if graphics_mode == "auto":
		return auto_tier
	if PRESETS.has(graphics_mode):
		return graphics_mode
	return "low"

func get_preset() -> Dictionary:
	return PRESETS[get_effective_tier()]

func get_effective_render_scale() -> float:
	if render_scale_override >= 0.35:
		return clampf(render_scale_override, 0.40, 1.00)
	return float(get_preset()["render_scale"])

func set_graphics_mode(mode: String) -> void:
	if not PRESETS.has(mode) and mode != "auto":
		mode = "low"
	graphics_mode = mode
	if mode != "auto":
		auto_tier = mode
		render_scale_override = 0.0
	apply_graphics()
	save_config()

func set_render_scale_override(scale_val: float) -> void:
	render_scale_override = clampf(scale_val, 0.40, 1.00)
	apply_graphics()
	save_config()

func set_auto_tier(tier: String) -> void:
	if PRESETS.has(tier) and auto_tier != tier:
		auto_tier = tier
		if graphics_mode == "auto":
			apply_graphics()

func set_fps_mode(mode: String) -> void:
	fps_mode = mode
	apply_fps()
	save_config()

func set_orientation_mode(mode: int) -> void:
	if mode != 4 and mode != 0 and mode != 2:
		mode = 4
	orientation_mode = mode
	apply_orientation()
	save_config()

func set_volumes(master: float, music: float, sfx: float) -> void:
	master_vol = clampf(master, 0.0, 1.0)
	music_vol = clampf(music, 0.0, 1.0)
	sfx_vol = clampf(sfx, 0.0, 1.0)
	apply_audio()
	save_config()

func set_sensitivity(val: float) -> void:
	camera_sensitivity = clampf(val, 0.35, 2.5)
	save_config()

func set_gore(enabled: bool) -> void:
	gore_enabled = enabled
	save_config()

func apply_all() -> void:
	apply_graphics()
	apply_fps()
	apply_orientation()
	apply_audio()

func apply_graphics() -> void:
	var preset := get_preset()
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = get_effective_render_scale()
	EventBus.graphics_changed.emit(get_effective_tier(), preset)

func apply_fps() -> void:
	match fps_mode:
		"30":
			Engine.max_fps = 30
		"45":
			Engine.max_fps = 45
		"60":
			Engine.max_fps = 60
		"auto":
			Engine.max_fps = 45 if (get_effective_tier() == "medium" or get_effective_tier() == "high") else 30
		"uncapped":
			Engine.max_fps = 0
		_:
			Engine.max_fps = 30

func apply_orientation() -> void:
	if OS.has_feature("android") or OS.has_feature("mobile"):
		DisplayServer.screen_set_orientation(orientation_mode)
	EventBus.orientation_changed.emit(orientation_mode)

func apply_audio() -> void:
	_set_bus_vol("Master", master_vol)
	_set_bus_vol("Music", music_vol)
	_set_bus_vol("SFX", sfx_vol)

func _set_bus_vol(bus_name: String, linear_val: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	if linear_val <= 0.01:
		AudioServer.set_bus_mute(idx, true)
	else:
		AudioServer.set_bus_mute(idx, false)
		AudioServer.set_bus_volume_db(idx, linear_to_db(linear_val))

func reset_defaults() -> void:
	graphics_mode = "low"
	auto_tier = "low"
	render_scale_override = 0.0
	fps_mode = "30"
	orientation_mode = 4
	camera_sensitivity = 1.0
	master_vol = 0.85
	music_vol = 0.65
	sfx_vol = 0.90
	gore_enabled = true
	apply_all()
	save_config()

func save_config() -> void:
	var data := {
		"graphics_mode": graphics_mode,
		"render_scale_override": render_scale_override,
		"fps_mode": fps_mode,
		"orientation_mode": orientation_mode,
		"camera_sensitivity": camera_sensitivity,
		"master_vol": master_vol,
		"music_vol": music_vol,
		"sfx_vol": sfx_vol,
		"gore_enabled": gore_enabled
	}
	var tmp_path := CONFIG_PATH + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		f.close()
		DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp_path), ProjectSettings.globalize_path(CONFIG_PATH))

func load_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var f := FileAccess.open(CONFIG_PATH, FileAccess.READ)
	if not f:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	graphics_mode = str(parsed.get("graphics_mode", "low"))
	auto_tier = "low" if graphics_mode == "auto" else graphics_mode
	render_scale_override = float(parsed.get("render_scale_override", 0.0))
	fps_mode = str(parsed.get("fps_mode", "30"))
	orientation_mode = int(parsed.get("orientation_mode", 4))
	camera_sensitivity = float(parsed.get("camera_sensitivity", 1.0))
	master_vol = float(parsed.get("master_vol", 0.85))
	music_vol = float(parsed.get("music_vol", 0.65))
	sfx_vol = float(parsed.get("sfx_vol", 0.90))
	gore_enabled = bool(parsed.get("gore_enabled", true))
