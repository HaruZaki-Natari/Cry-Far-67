extends Node

var current_fps: float = 30.0
var frame_ms: float = 33.3
var draw_calls: int = 0
var triangles: int = 0
var ram_mb: float = 0.0

var _frame_times: Array[float] = []
var _auto_eval_timer: float = 0.0
var _bad_windows: int = 0
var _good_windows: int = 0
var _cooldown_timer: float = 0.0
var _change_timestamps: Array[float] = []

var benchmark_active: bool = false
var _bench_timer: float = 0.0
var _bench_frames: Array[float] = []
var _prev_fps_mode: String = "30"

func _process(delta: float) -> void:
	var ms := delta * 1000.0
	_frame_times.append(ms)
	if _frame_times.size() > 180:
		_frame_times.pop_front()

	current_fps = Engine.get_frames_per_second()
	frame_ms = ms
	draw_calls = int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	triangles = int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	ram_mb = OS.get_static_memory_usage() / (1024.0 * 1024.0)

	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	if Config.graphics_mode == "auto" and not benchmark_active:
		_auto_eval_timer += delta
		if _auto_eval_timer >= 15.0:
			_auto_eval_timer = 0.0
			_evaluate_auto_tier()

	if benchmark_active:
		_bench_frames.append(ms)
		_bench_timer += delta
		if _bench_timer >= 30.0:
			_finish_benchmark()

func _percentile(arr: Array[float], p: float) -> float:
	if arr.is_empty():
		return 33.3
	var sorted := arr.duplicate()
	sorted.sort()
	var idx := clampi(int(floor(p * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[idx]

func _evaluate_auto_tier() -> void:
	if _cooldown_timer > 0.0 or _frame_times.size() < 30:
		return
	var now := Time.get_ticks_msec() * 0.001
	var recent_changes: Array[float] = []
	for t in _change_timestamps:
		if now - t < 300.0:
			recent_changes.append(t)
	_change_timestamps = recent_changes
	if _change_timestamps.size() >= 3:
		return

	var p99 := _percentile(_frame_times, 0.99)
	var tier := Config.get_effective_tier()
	if p99 > 40.0:
		_bad_windows += 1
		_good_windows = 0
		if _bad_windows >= 2:
			_bad_windows = 0
			var next_tier := "medium" if tier == "high" else "low"
			if next_tier != tier:
				Config.set_auto_tier(next_tier)
				_cooldown_timer = 60.0
				_change_timestamps.append(now)
	elif p99 < 18.0:
		_good_windows += 1
		_bad_windows = 0
		if _good_windows >= 4:
			_good_windows = 0
			var up_tier := "medium" if tier == "low" else "high"
			if up_tier != tier:
				Config.set_auto_tier(up_tier)
				_cooldown_timer = 120.0
				_change_timestamps.append(now)
	else:
		_bad_windows = 0
		_good_windows = 0

func start_benchmark() -> void:
	if benchmark_active:
		return
	benchmark_active = true
	_bench_timer = 0.0
	_bench_frames.clear()
	_prev_fps_mode = Config.fps_mode
	Engine.max_fps = 0
	EventBus.toast_message.emit("เริ่มวัดประสิทธิภาพ 30 วินาที (ปลดล็อก FPS)...", Color(0.3, 0.85, 1.0))

func _finish_benchmark() -> void:
	benchmark_active = false
	Config.set_fps_mode(_prev_fps_mode)
	var total := 0.0
	for v in _bench_frames:
		total += v
	var avg_ms := total / maxf(1.0, float(_bench_frames.size()))
	var avg_fps := 1000.0 / maxf(1.0, avg_ms)
	var p95 := _percentile(_bench_frames, 0.95)
	var p99 := _percentile(_bench_frames, 0.99)
	var summary := {
		"avg_fps": avg_fps,
		"p95_ms": p95,
		"p99_ms": p99,
		"draw_calls": draw_calls,
		"triangles": triangles,
		"ram_mb": ram_mb
	}
	print("[CryFar67 Benchmark] ", summary)
	EventBus.benchmark_finished.emit(summary)
	EventBus.toast_message.emit(
		"Benchmark เสร็จ: เฉลี่ย %.1f FPS | p99 %.1f ms | DC %d" % [avg_fps, p99, draw_calls],
		Color(0.35, 1.0, 0.55)
	)
