extends Node

const AUTO_EVAL_WINDOW_SEC: float = 30.0
const DOWNGRADE_P99_MS: float = 40.0
const UPGRADE_P99_MS: float = 18.0
const UPGRADE_COOLDOWN_AFTER_DOWNGRADE_SEC: float = 120.0
const MIN_CHANGE_INTERVAL_SEC: float = 60.0
const HYSTERESIS_WINDOW_SEC: float = 300.0
const MAX_CHANGES_IN_WINDOW: int = 3

var fps: float = 0.0
var frame_ms: float = 0.0
var draw_calls: int = 0
var triangles: int = 0
var ram_mb: float = 0.0

var render_scale: float = 0.65
var particle_scale: float = 0.70
var thermal_guard_active: bool = false

# โหมดวัดประสิทธิภาพจริง (Benchmark 30 วินาที)
var is_benchmarking: bool = false
var benchmark_duration: float = 30.0
var benchmark_elapsed: float = 0.0
var last_benchmark_results: Dictionary = {}

var _metrics_timer: float = 0.0
var _bench_frame_ms: Array[float] = []
var _bench_draw_calls_sum: int = 0
var _bench_triangles_sum: int = 0
var _bench_samples: int = 0
var _bench_progress_tick: float = 0.0

# โหมดปรับกราฟิกอัตโนมัติพร้อม Hysteresis
var _eval_elapsed: float = 0.0
var _eval_frames_ms: Array[float] = []
var _high_p99_streak: int = 0
var _low_p99_streak: int = 0
var _last_change_time: float = -999.0
var _last_downgrade_time: float = -999.0
var _change_history: Array[float] = []


func _ready() -> void:
	apply_config_settings()


func reset_auto_graphics_state() -> void:
	_eval_elapsed = 0.0
	_eval_frames_ms.clear()
	_high_p99_streak = 0
	_low_p99_streak = 0


func apply_config_settings() -> void:
	if not is_benchmarking:
		Engine.max_fps = Config.get_effective_fps_cap()
	var preset: Dictionary = Config.get_active_preset()
	render_scale = float(preset.get("render_scale", 0.65))
	particle_scale = float(preset.get("particles", 140)) / float(Config.BUDGET_MAX_PARTICLES)
	_apply_viewport_scale(render_scale)


func start_benchmark(duration_sec: float = 30.0) -> void:
	if is_benchmarking:
		return
	is_benchmarking = true
	benchmark_duration = maxf(5.0, duration_sec)
	benchmark_elapsed = 0.0
	_bench_progress_tick = 0.0
	_bench_frame_ms.clear()
	_bench_draw_calls_sum = 0
	_bench_triangles_sum = 0
	_bench_samples = 0
	Engine.max_fps = 0
	EventBus.benchmark_started.emit(benchmark_duration)


func _process(delta: float) -> void:
	var current_ms: float = delta * 1000.0
	frame_ms = lerpf(frame_ms, current_ms, 0.2) if frame_ms > 0.0 else current_ms

	if is_benchmarking:
		_process_benchmark(delta, current_ms)
	elif Config.graphics_mode == "auto":
		_process_auto_graphics(delta, current_ms)

	_metrics_timer += delta
	if _metrics_timer >= 0.25:
		_metrics_timer = 0.0
		_sample_metrics()


func _process_auto_graphics(delta: float, current_ms: float) -> void:
	_eval_elapsed += delta
	_eval_frames_ms.append(current_ms)
	if _eval_elapsed < AUTO_EVAL_WINDOW_SEC:
		return

	var p99_ms: float = _compute_percentile(_eval_frames_ms, 0.99)
	_eval_elapsed = 0.0
	_eval_frames_ms.clear()

	if p99_ms > DOWNGRADE_P99_MS:
		_high_p99_streak += 1
		_low_p99_streak = 0
		if _high_p99_streak >= 2:
			_try_step_tier(-1)
	elif p99_ms < UPGRADE_P99_MS:
		_low_p99_streak += 1
		_high_p99_streak = 0
		if _low_p99_streak >= 2:
			_try_step_tier(1)
	else:
		_high_p99_streak = 0
		_low_p99_streak = 0


func _try_step_tier(direction: int) -> void:
	var now_sec: float = float(Time.get_ticks_msec()) / 1000.0
	if (now_sec - _last_change_time) < MIN_CHANGE_INTERVAL_SEC:
		return

	# เก็บประวัติการเปลี่ยนในหน้าต่าง 5 นาที (ห้ามเปลี่ยนเกิน 3 ครั้ง)
	var filtered: Array[float] = []
	for t: float in _change_history:
		if (now_sec - t) <= HYSTERESIS_WINDOW_SEC:
			filtered.append(t)
	_change_history = filtered
	if _change_history.size() >= MAX_CHANGES_IN_WINDOW:
		return

	var order: Array[String] = ["low", "medium", "high"]
	var idx: int = order.find(Config.active_graphics_tier)
	if idx == -1:
		idx = 1

	if direction < 0:
		if idx <= 0:
			return
		var next_tier: String = order[idx - 1]
		_last_change_time = now_sec
		_last_downgrade_time = now_sec
		_change_history.append(now_sec)
		_high_p99_streak = 0
		_low_p99_streak = 0
		thermal_guard_active = (next_tier == "low")
		Config.set_auto_graphics_tier(next_tier)
	elif direction > 0:
		if idx >= order.size() - 1:
			return
		if (now_sec - _last_downgrade_time) < UPGRADE_COOLDOWN_AFTER_DOWNGRADE_SEC:
			return
		var next_tier: String = order[idx + 1]
		_last_change_time = now_sec
		_change_history.append(now_sec)
		_high_p99_streak = 0
		_low_p99_streak = 0
		thermal_guard_active = false
		Config.set_auto_graphics_tier(next_tier)


func _process_benchmark(delta: float, current_ms: float) -> void:
	benchmark_elapsed += delta
	_bench_frame_ms.append(current_ms)
	_bench_draw_calls_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_bench_triangles_sum += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_bench_samples += 1

	_bench_progress_tick += delta
	if _bench_progress_tick >= 0.2:
		_bench_progress_tick = 0.0
		EventBus.benchmark_progress.emit(benchmark_elapsed, benchmark_duration)

	if benchmark_elapsed >= benchmark_duration:
		_finish_benchmark()


func _finish_benchmark() -> void:
	is_benchmarking = false
	_sample_metrics()

	var count: int = _bench_frame_ms.size()
	var sum_ms: float = 0.0
	for v: float in _bench_frame_ms:
		sum_ms += v

	var avg_ms: float = (sum_ms / float(count)) if count > 0 else 33.3
	var avg_fps: float = (1000.0 / avg_ms) if avg_ms > 0.0 else 0.0
	var p95_ms: float = _compute_percentile(_bench_frame_ms, 0.95)
	var p99_ms: float = _compute_percentile(_bench_frame_ms, 0.99)

	var avg_dc: int = int(round(float(_bench_draw_calls_sum) / float(maxi(1, _bench_samples))))
	var avg_tri: int = int(round(float(_bench_triangles_sum) / float(maxi(1, _bench_samples))))
	var rec_cap: int = 30
	if p99_ms <= 16.0:
		rec_cap = 60
	elif p99_ms <= 22.0:
		rec_cap = 45

	Config.auto_fps_cap = rec_cap
	Config.save_config()
	apply_config_settings()

	last_benchmark_results = {
		"avg_fps": avg_fps,
		"avg_ms": avg_ms,
		"p95_ms": p95_ms,
		"p99_ms": p99_ms,
		"avg_draw_calls": avg_dc,
		"avg_triangles": avg_tri,
		"ram_mb": ram_mb,
		"recommended_cap": rec_cap,
		"applied_cap": Config.get_effective_fps_cap(),
		"render_scale": render_scale,
		"graphics_tier": Config.get_tier_label(),
		"samples": count,
	}

	print("=== CRY FAR 67 BENCHMARK (%s) ===" % Config.GAME_VERSION)
	print("avg_fps=%.1f | avg_ms=%.2f | p95_ms=%.2f | p99_ms=%.2f" % [avg_fps, avg_ms, p95_ms, p99_ms])
	print("draw_call=%d | tri=%d | ram_mb=%.1f | scale=%.2f | tier=%s" % [avg_dc, avg_tri, ram_mb, render_scale, Config.active_graphics_tier])
	print("recommended_fps_cap=%d | active_cap=%d" % [rec_cap, Config.get_effective_fps_cap()])
	print("=====================================")

	EventBus.benchmark_finished.emit(last_benchmark_results)


func _compute_percentile(values: Array[float], pct: float) -> float:
	if values.is_empty():
		return 33.3
	var sorted: Array[float] = values.duplicate()
	sorted.sort()
	var idx: int = clampi(int(floor(pct * float(sorted.size() - 1))), 0, sorted.size() - 1)
	return sorted[idx]


func _sample_metrics() -> void:
	fps = Engine.get_frames_per_second()
	draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	triangles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	ram_mb = float(OS.get_static_memory_usage()) / 1048576.0


func _apply_viewport_scale(scale_value: float) -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = scale_value
