extends PanelContainer
class_name DebugOverlay

const HOLD_TO_BENCHMARK_SEC: float = 1.5

@onready var label_stats: Label = $VBox/StatsLabel

var _update_accum: float = 0.0
var _is_holding: bool = false
var _hold_time: float = 0.0
var _showing_summary: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	EventBus.benchmark_started.connect(_on_benchmark_started)
	EventBus.benchmark_finished.connect(_on_benchmark_finished)
	_update_text()


func _gui_input(event: InputEvent) -> void:
	if Perf.is_benchmarking:
		return
	if event is InputEventScreenTouch:
		var t: InputEventScreenTouch = event
		if t.pressed:
			_begin_hold()
		else:
			_cancel_hold()
		accept_event()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_hold()
			else:
				_cancel_hold()
			accept_event()


func _process(delta: float) -> void:
	if _is_holding and not Perf.is_benchmarking:
		_hold_time += delta
		_update_hold_text()
		if _hold_time >= HOLD_TO_BENCHMARK_SEC:
			_is_holding = false
			_hold_time = 0.0
			Config.trigger_haptic(Config.HAPTIC_DAMAGE_MS)
			Perf.start_benchmark(30.0)
		return

	_update_accum += delta
	if _update_accum >= 0.25:
		_update_accum = 0.0
		_update_text()


func _begin_hold() -> void:
	_is_holding = true
	_hold_time = 0.0
	_showing_summary = false
	_update_hold_text()


func _cancel_hold() -> void:
	if _is_holding:
		_is_holding = false
		_hold_time = 0.0
		_update_text()


func _update_hold_text() -> void:
	label_stats.text = "กดค้างเพื่อวัดงบจริง: %.1f / 1.5 วิ" % minf(_hold_time, HOLD_TO_BENCHMARK_SEC)


func _on_benchmark_started(_duration: float) -> void:
	_showing_summary = false
	_update_text()


func _on_benchmark_finished(_results: Dictionary) -> void:
	_showing_summary = true
	_update_text()


func _update_text() -> void:
	if Perf.is_benchmarking:
		var remain: float = maxf(0.0, Perf.benchmark_duration - Perf.benchmark_elapsed)
		label_stats.text = (
			"กำลังวัดเพดาน (ปลดล็อก FPS): %.0f วิ\n" % remain +
			"FPS: %.0f (%.1f ms) | DC: %d | Tri: %d" % [Perf.fps, Perf.frame_ms, Perf.draw_calls, Perf.triangles]
		)
		return

	if _showing_summary and not Perf.last_benchmark_results.is_empty():
		var r: Dictionary = Perf.last_benchmark_results
		label_stats.text = (
			"สรุปผล 30s (%s) | Cap %d\n" % [Config.GAME_VERSION, int(r["applied_cap"])] +
			"Avg: %.1f FPS (%.1f ms)\n" % [float(r["avg_fps"]), float(r["avg_ms"])] +
			"p95: %.1f ms | p99: %.1f ms\n" % [float(r["p95_ms"]), float(r["p99_ms"])] +
			"DC: %d | Tri: %d\n" % [int(r["avg_draw_calls"]), int(r["avg_triangles"])] +
			"RAM: %.1f MB | Scale: %.2f" % [float(r["ram_mb"]), float(r["render_scale"])]
		)
		return

	var cap_label: String = "%d" % Config.get_effective_fps_cap()
	var thermal_flag: String = "T!" if Perf.thermal_guard_active else "OK"
	label_stats.text = (
		"%s | FPS %.0f/%s (%.1fms)\n" % [Config.GAME_VERSION, Perf.fps, cap_label, Perf.frame_ms] +
		"DC %d/%d | Tri %d | %.0fMB [%s]" % [Perf.draw_calls, Config.BUDGET_MAX_DRAW_CALLS, Perf.triangles, Perf.ram_mb, thermal_flag]
	)
