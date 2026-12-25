extends Node

var fps: float = 0.0
var frame_ms: float = 0.0
var draw_calls: int = 0
var triangles: int = 0
var ram_mb: float = 0.0

var render_scale: float = Config.RENDER_SCALE_BASE
var particle_scale: float = 1.0
var thermal_guard_active: bool = false

var _over_threshold_seconds: float = 0.0
var _metrics_timer: float = 0.0


func _ready() -> void:
	Engine.max_fps = Config.TARGET_FPS
	_apply_viewport_scale(Config.RENDER_SCALE_BASE)


func _process(delta: float) -> void:
	var current_ms: float = delta * 1000.0
	frame_ms = lerpf(frame_ms, current_ms, 0.2) if frame_ms > 0.0 else current_ms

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
