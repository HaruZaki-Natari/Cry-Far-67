extends PanelContainer
class_name SettingsPanel

@onready var btn_fps_30: Button = $VBox/FpsRow/Btn30
@onready var btn_fps_45: Button = $VBox/FpsRow/Btn45
@onready var btn_fps_60: Button = $VBox/FpsRow/Btn60
@onready var btn_fps_auto: Button = $VBox/FpsRow/BtnAuto

@onready var btn_scale_55: Button = $VBox/ScaleRow/Btn55
@onready var btn_scale_65: Button = $VBox/ScaleRow/Btn65
@onready var btn_scale_80: Button = $VBox/ScaleRow/Btn80

@onready var btn_sound: Button = $VBox/SoundRow/BtnSound
@onready var slider_sens: HSlider = $VBox/SensRow/SensSlider
@onready var label_sens_val: Label = $VBox/SensRow/SensValLabel
@onready var btn_benchmark: Button = $VBox/ActionRow/BtnBenchmark
@onready var btn_clear_save: Button = $VBox/ActionRow/BtnClearSave
@onready var btn_close: Button = $VBox/HeaderRow/BtnClose
@onready var status_label: Label = $VBox/StatusLabel


func _ready() -> void:
	visible = false
	btn_fps_30.pressed.connect(func() -> void: _set_fps_mode("30"))
	btn_fps_45.pressed.connect(func() -> void: _set_fps_mode("45"))
	btn_fps_60.pressed.connect(func() -> void: _set_fps_mode("60"))
	btn_fps_auto.pressed.connect(func() -> void: _set_fps_mode("auto"))

	btn_scale_55.pressed.connect(func() -> void: _set_render_scale(0.55))
	btn_scale_65.pressed.connect(func() -> void: _set_render_scale(0.65))
	btn_scale_80.pressed.connect(func() -> void: _set_render_scale(0.80))

	btn_sound.pressed.connect(_toggle_sound)
	slider_sens.value_changed.connect(_on_sens_changed)
	btn_benchmark.pressed.connect(_on_benchmark_pressed)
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


func _set_fps_mode(mode: String) -> void:
	Config.fps_mode = mode
	Config.apply_settings()
	Config.save_settings()
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _set_render_scale(scale_val: float) -> void:
	Config.user_render_scale = scale_val
	Config.apply_settings()
	Config.save_settings()
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _toggle_sound() -> void:
	Config.sound_enabled = not Config.sound_enabled
	Config.apply_settings()
	Config.save_settings()
	_refresh_ui()
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _on_sens_changed(val: float) -> void:
	Config.look_sensitivity_mult = val
	label_sens_val.text = "%.2fx" % val
	Config.save_settings()


func _on_benchmark_pressed() -> void:
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)
	visible = false
	Perf.start_benchmark(30.0)


func _on_clear_save_pressed() -> void:
	Config.trigger_haptic(Config.HAPTIC_DAMAGE_MS)
	SaveSystem.clear_save()
	Config.reset_settings_to_default()
	status_label.text = "ล้างไฟล์เซฟเรียบร้อยแล้ว"
	_refresh_ui()


func _refresh_ui() -> void:
	btn_fps_30.button_pressed = (Config.fps_mode == "30")
	btn_fps_45.button_pressed = (Config.fps_mode == "45")
	btn_fps_60.button_pressed = (Config.fps_mode == "60")
	btn_fps_auto.button_pressed = (Config.fps_mode == "auto")
	btn_fps_auto.text = "อัตโนมัติ (%d)" % Config.auto_fps_cap

	btn_scale_55.button_pressed = is_equal_approx(Config.user_render_scale, 0.55)
	btn_scale_65.button_pressed = is_equal_approx(Config.user_render_scale, 0.65)
	btn_scale_80.button_pressed = is_equal_approx(Config.user_render_scale, 0.80)

	btn_sound.text = "เปิด" if Config.sound_enabled else "ปิด"
	slider_sens.set_value_no_signal(Config.look_sensitivity_mult)
	label_sens_val.text = "%.2fx" % Config.look_sensitivity_mult
