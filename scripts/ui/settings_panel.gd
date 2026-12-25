extends PanelContainer
class_name SettingsPanel

@onready var btn_gfx_low: Button = $Scroll/VBox/GfxRow/BtnLow
@onready var btn_gfx_med: Button = $Scroll/VBox/GfxRow/BtnMed
@onready var btn_gfx_high: Button = $Scroll/VBox/GfxRow/BtnHigh
@onready var btn_gfx_auto: Button = $Scroll/VBox/GfxRow/BtnGfxAuto

@onready var btn_ori_sensor: Button = $Scroll/VBox/OrientRow/BtnSensor
@onready var btn_ori_left: Button = $Scroll/VBox/OrientRow/BtnLeft
@onready var btn_ori_right: Button = $Scroll/VBox/OrientRow/BtnRight

@onready var btn_fps_30: Button = $Scroll/VBox/FpsRow/Btn30
@onready var btn_fps_45: Button = $Scroll/VBox/FpsRow/Btn45
@onready var btn_fps_60: Button = $Scroll/VBox/FpsRow/Btn60
@onready var btn_fps_auto: Button = $Scroll/VBox/FpsRow/BtnAuto
@onready var btn_fps_uncapped: Button = $Scroll/VBox/FpsRow/BtnUncapped

@onready var slider_sens: HSlider = $Scroll/VBox/SensRow/SensSlider
@onready var label_sens_val: Label = $Scroll/VBox/SensRow/SensValLabel

@onready var slider_master: HSlider = $Scroll/VBox/MasterVolRow/MasterSlider
@onready var label_master_val: Label = $Scroll/VBox/MasterVolRow/MasterVal
@onready var slider_music: HSlider = $Scroll/VBox/MusicVolRow/MusicSlider
@onready var label_music_val: Label = $Scroll/VBox/MusicVolRow/MusicVal
@onready var slider_sfx: HSlider = $Scroll/VBox/SfxVolRow/SfxSlider
@onready var label_sfx_val: Label = $Scroll/VBox/SfxVolRow/SfxVal

@onready var btn_gore: Button = $Scroll/VBox/GoreRow/BtnGore
@onready var btn_benchmark: Button = $Scroll/VBox/ActionRow/BtnBenchmark
@onready var btn_reset_defaults: Button = $Scroll/VBox/ActionRow/BtnResetDefaults
@onready var btn_clear_save: Button = $Scroll/VBox/ActionRow/BtnClearSave
@onready var btn_close: Button = $Scroll/VBox/HeaderRow/BtnClose
@onready var status_label: Label = $Scroll/VBox/StatusLabel


func _ready() -> void:
	visible = false

	btn_gfx_low.pressed.connect(func() -> void: _set_graphics_mode("low"))
	btn_gfx_med.pressed.connect(func() -> void: _set_graphics_mode("medium"))
	btn_gfx_high.pressed.connect(func() -> void: _set_graphics_mode("high"))
	btn_gfx_auto.pressed.connect(func() -> void: _set_graphics_mode("auto"))

	btn_ori_sensor.pressed.connect(func() -> void: _set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE))
	btn_ori_left.pressed.connect(func() -> void: _set_orientation(DisplayServer.SCREEN_LANDSCAPE))
	btn_ori_right.pressed.connect(func() -> void: _set_orientation(DisplayServer.SCREEN_REVERSE_LANDSCAPE))

	btn_fps_30.pressed.connect(func() -> void: _set_fps_mode("30"))
	btn_fps_45.pressed.connect(func() -> void: _set_fps_mode("45"))
	btn_fps_60.pressed.connect(func() -> void: _set_fps_mode("60"))
	btn_fps_auto.pressed.connect(func() -> void: _set_fps_mode("auto"))
	btn_fps_uncapped.pressed.connect(func() -> void: _set_fps_mode("uncapped"))

	slider_sens.value_changed.connect(_on_sens_changed)
	slider_master.value_changed.connect(_on_master_changed)
	slider_music.value_changed.connect(_on_music_changed)
	slider_sfx.value_changed.connect(_on_sfx_changed)

	btn_gore.pressed.connect(_toggle_gore)
	btn_benchmark.pressed.connect(_on_benchmark_pressed)
	btn_reset_defaults.pressed.connect(_on_reset_defaults_pressed)
	btn_clear_save.pressed.connect(_on_clear_save_pressed)
	btn_close.pressed.connect(close_panel)

	EventBus.settings_changed.connect(_refresh_ui)
	_refresh_ui()


func open_panel() -> void:
	visible = true
	status_label.text = ""
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func close_panel() -> void:
	visible = false
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _set_graphics_mode(mode: String) -> void:
	Config.set_graphics_mode(mode)
	status_label.text = "ปรับกราฟิกเป็น: %s" % (Config.get_tier_label() if mode != "auto" else "อัตโนมัติ (%s)" % Config.get_tier_label())
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _set_orientation(mode: int) -> void:
	Config.set_orientation_mode(mode)
	status_label.text = "ตั้งค่าการหมุนจอ: %s" % Config.get_orientation_label(mode)
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _set_fps_mode(mode: String) -> void:
	Config.fps_mode = mode
	Config.save_config()
	Config.apply_settings()
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _on_sens_changed(val: float) -> void:
	Config.look_sensitivity_mult = val
	label_sens_val.text = "%.2fx" % val
	Config.save_config()


func _on_master_changed(val: float) -> void:
	Config.master_volume = val
	label_master_val.text = "%d%%" % int(round(val * 100.0))
	Config.apply_audio_settings()
	Config.save_config()


func _on_music_changed(val: float) -> void:
	Config.music_volume = val
	label_music_val.text = "%d%%" % int(round(val * 100.0))
	Config.apply_audio_settings()
	Config.save_config()


func _on_sfx_changed(val: float) -> void:
	Config.sfx_volume = val
	label_sfx_val.text = "%d%%" % int(round(val * 100.0))
	Config.apply_audio_settings()
	Config.save_config()


func _toggle_gore() -> void:
	Config.gore_enabled = not Config.gore_enabled
	Config.save_config()
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _on_benchmark_pressed() -> void:
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)
	visible = false
	Perf.start_benchmark(30.0)


func _on_reset_defaults_pressed() -> void:
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)
	Config.reset_to_defaults()
	status_label.text = "คืนค่าเริ่มต้นแล้ว"
	_refresh_ui()


func _on_clear_save_pressed() -> void:
	Config.trigger_haptic(Config.HAPTIC_DAMAGE_MS)
	SaveSystem.clear_save()
	status_label.text = "ล้างไฟล์เซฟเกมเรียบร้อยแล้ว"


func _refresh_ui() -> void:
	btn_gfx_low.button_pressed = (Config.graphics_mode == "low")
	btn_gfx_med.button_pressed = (Config.graphics_mode == "medium")
	btn_gfx_high.button_pressed = (Config.graphics_mode == "high")
	btn_gfx_auto.button_pressed = (Config.graphics_mode == "auto")
	btn_gfx_auto.text = "อัตโนมัติ (%s)" % Config.get_tier_label()

	btn_ori_sensor.button_pressed = (Config.orientation_mode == DisplayServer.SCREEN_SENSOR_LANDSCAPE)
	btn_ori_left.button_pressed = (Config.orientation_mode == DisplayServer.SCREEN_LANDSCAPE)
	btn_ori_right.button_pressed = (Config.orientation_mode == DisplayServer.SCREEN_REVERSE_LANDSCAPE)

	btn_fps_30.button_pressed = (Config.fps_mode == "30")
	btn_fps_45.button_pressed = (Config.fps_mode == "45")
	btn_fps_60.button_pressed = (Config.fps_mode == "60")
	btn_fps_auto.button_pressed = (Config.fps_mode == "auto")
	btn_fps_auto.text = "อัตโนมัติ (%d)" % Config.auto_fps_cap
	btn_fps_uncapped.button_pressed = (Config.fps_mode == "uncapped")

	slider_sens.set_value_no_signal(Config.look_sensitivity_mult)
	label_sens_val.text = "%.2fx" % Config.look_sensitivity_mult

	slider_master.set_value_no_signal(Config.master_volume)
	label_master_val.text = "%d%%" % int(round(Config.master_volume * 100.0))
	slider_music.set_value_no_signal(Config.music_volume)
	label_music_val.text = "%d%%" % int(round(Config.music_volume * 100.0))
	slider_sfx.set_value_no_signal(Config.sfx_volume)
	label_sfx_val.text = "%d%%" % int(round(Config.sfx_volume * 100.0))

	btn_gore.text = "เปิด" if Config.gore_enabled else "ปิด"
