extends PanelContainer
class_name DebugOverlay

@onready var label_stats: Label = $VBox/StatsLabel
@onready var btn_toggle: Button = $VBox/ToggleButton

var _expanded: bool = true
var _update_accum: float = 0.0


func _ready() -> void:
	btn_toggle.pressed.connect(_on_toggle_pressed)
	_update_text()


func _process(delta: float) -> void:
	_update_accum += delta
	if _update_accum >= 0.25:
		_update_accum = 0.0
		_update_text()


func _on_toggle_pressed() -> void:
	_expanded = not _expanded
	label_stats.visible = _expanded
	btn_toggle.text = "ซ่อนสถิติ" if _expanded else "แสดงสถิติ"
	Config.trigger_haptic(Config.HAPTIC_TAP_MS)


func _update_text() -> void:
	if not _expanded:
		return
	var thermal_text: String = "ทำงาน (0.55)" if Perf.thermal_guard_active else "ปกติ (%.2f)" % Perf.render_scale
	label_stats.text = (
		"รุ่น: %s\n" % Config.GAME_VERSION +
		"FPS: %.0f | %.1f ms\n" % [Perf.fps, Perf.frame_ms] +
		"Draw Call: %d / %d\n" % [Perf.draw_calls, Config.BUDGET_MAX_DRAW_CALLS] +
		"Tri: %d / %d\n" % [Perf.triangles, Config.BUDGET_MAX_TRIANGLES] +
		"RAM: %.1f MB\n" % Perf.ram_mb +
		"Thermal: %s" % thermal_text
	)
