extends Label

var _hold_time: float = 0.0
var _holding: bool = false

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_font_size_override("font_size", 15)
	gui_input.connect(_on_gui_input)

func _on_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_holding = ev.pressed
		if not ev.pressed:
			_hold_time = 0.0

func _process(delta: float) -> void:
	if _holding:
		_hold_time += delta
		if _hold_time >= 1.5:
			_holding = false
			_hold_time = 0.0
			Perf.start_benchmark()

	var sa := DisplayServer.get_display_safe_area()
	var vp := get_viewport_rect().size
	var orient_txt := "2ด้าน" if Config.orientation_mode == 4 else ("ซ้าย" if Config.orientation_mode == 0 else "ขวา")
	var bench_str := " [BENCH]" if Perf.benchmark_active else ""
	text = "FPS %d (%.1fms) | DC %d | Tri %d | RAM %.0fMB\nจอ %.0fx%.0f | Safe %dx%d | หมุน:%s | %s%s" % [
		roundi(Perf.current_fps), Perf.frame_ms, Perf.draw_calls, Perf.triangles, Perf.ram_mb,
		vp.x, vp.y, sa.size.x, sa.size.y, orient_txt, Config.get_effective_tier().to_upper(), bench_str
	]
