extends Node

var fps: float = 0.0
var frame_ms: float = 0.0
var draw_calls: int = 0
var triangles: int = 0
var ram_mb: float = 0.0

var render_scale: float = Config.RENDER_SCALE_BASE
var particle_scale: float = 1.0
var thermal_guard_active: bool = false

# โหมดวัดประสิทธิภาพจริง (Benchmark 30 วินาที)
var is_benchmarking: bool = false
var benchmark_duration: float = 30.0
var benchmark_elapsed: float = 0.0
var last_benchmark_results: Dictionary = {}

var _over_threshold_seconds: float = 0.0
var _metrics_timer: float = 0.0
var _bench_frame_ms: Array[float] = []
var _bench_draw_calls_sum: int = 0
var _bench_triangles_sum: int = 0
var _bench_samples: int = 0
var _bench_progress_tick: float = 0.0


func _ready() -> void:
	apply_config_settings()


func apply_config_settings() -> void:
	if not is_benchmarking:
		Engine.max_fps = Config.get_effective_fps_cap()
	if thermal_guard_active:
		render_scale = minf(Config.user_render_scale, Config.RENDER_SCALE_THERMAL)
	else:
		render_scale = Config.user_render_scale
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
	else:
		# Thermal guard: frame time > 40 ms ต่อเนื่อง 30 วินาที -> ลด render scale เป็น 0.55 และ particle -50%
		if not thermal_guard_active:
			if current_ms > Config.THERMAL_FRAME_MS_THRESHOLD:
				_over_threshold_seconds += delta
				if _over_threshold_seconds >= Config.THERMAL_TRIGGER_SECONDS:
					_activate_thermal_guard()
			else:
				_over_threshold_seconds = maxf(0.0, _over_threshold_seconds - delta * 0.5)

	_metrics_timer += delta
	if _metrics_timer >= 0.25:
		_metrics_timer = 0.0
		_sample_metrics()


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

	var sorted_ms: Array[float] = _bench_frame_ms.duplicate()
	sorted_ms.sort()

	var avg_ms: float = (sum_ms / float(count)) if count > 0 else 33.3
	var avg_fps: float = (1000.0 / avg_ms) if avg_ms > 0.0 else 0.0
	var p95_ms: float = sorted_ms[clampi(int(floor(0.95 * float(count - 1))), 0, maxi(0, count - 1))] if count > 0 else avg_ms
	var p99_ms: float = sorted_ms[clampi(int(floor(0.99 * float(count - 1))), 0, maxi(0, count - 1))] if count > 0 else avg_ms

	var avg_dc: int = int(round(float(_bench_draw_calls_sum) / float(maxi(1, _bench_samples))))
	var avg_tri: int = int(round(float(_bench_triangles_sum) / float(maxi(1, _bench_samples))))
	var rec_cap: int = 30
	if p99_ms <= 16.0:
		rec_cap = 60
	elif p99_ms <= 22.0:
		rec_cap = 45

	Config.auto_fps_cap = rec_cap
	Config.save_settings()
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
		"samples": count,
	}

	print("=== CRY FAR 67 BENCHMARK (%s) ===" % Config.GAME_VERSION)
	print("avg_fps=%.1f | avg_ms=%.2f | p95_ms=%.2f | p99_ms=%.2f" % [avg_fps, avg_ms, p95_ms, p99_ms])
	print("draw_call=%d | tri=%d | ram_mb=%.1f | render_scale=%.2f" % [avg_dc, avg_tri, ram_mb, render_scale])
	print("recommended_fps_cap=%d | active_cap=%d" % [rec_cap, Config.get_effective_fps_cap()])
	print("=====================================")

	EventBus.benchmark_finished.emit(last_benchmark_results)


func _sample_metrics() -> void:
	fps = Engine.get_frames_per_second()
	draw_calls = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	triangles = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	ram_mb = float(OS.get_static_memory_usage()) / 1048576.0


func _activate_thermal_guard() -> void:
	thermal_guard_active = true
	render_scale = Config.RENDER_SCALE_THERMAL
	particle_scale = 0.5
	_apply_viewport_scale(render_scale)
	EventBus.thermal_guard_changed.emit(true, render_scale, particle_scale)


func _apply_viewport_scale(scale_value: float) -> void:
	var vp: Viewport = get_viewport()
	if vp != null:
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = scale_value
