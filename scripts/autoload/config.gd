extends Node

const GAME_VERSION: String = "v0.1-demo"
const TARGET_FPS: int = 30

# งบประมาณฮาร์ดแวร์เป้าหมาย (nubia V80 Design / Mali-G57 MP1)
const RENDER_SCALE_BASE: float = 0.65
const RENDER_SCALE_THERMAL: float = 0.55
const THERMAL_FRAME_MS_THRESHOLD: float = 40.0
const THERMAL_TRIGGER_SECONDS: float = 30.0
const BUDGET_MAX_DRAW_CALLS: int = 60
const BUDGET_MAX_TRIANGLES: int = 100000
const BUDGET_MAX_PARTICLES: int = 200
const VISIBILITY_FOG_END: float = 90.0

# พารามิเตอร์การเคลื่อนที่ผู้เล่น (หน่วยเมตร / วินาที)
const WALK_SPEED: float = 4.2
const SPRINT_SPEED: float = 7.0
const CROUCH_SPEED: float = 1.8
const JUMP_HEIGHT: float = 1.1
const GRAVITY: float = 22.0
const CAM_HEIGHT_STAND: float = 1.70
const CAM_HEIGHT_CROUCH: float = 1.05
const CAM_FOV_BASE: float = 75.0
const COYOTE_TIME: float = 0.12
const JUMP_BUFFER_TIME: float = 0.12

# พลังงานและความเสียหายจากการตก
const STAMINA_MAX: float = 100.0
const STAMINA_SPRINT_DRAIN: float = 12.0
const STAMINA_REGEN_RATE: float = 14.0
const STAMINA_SPRINT_MIN_RESUME: float = 8.0
const FALL_SAFE_HEIGHT: float = 4.0
const FALL_DAMAGE_PER_METER: float = 6.0

# การควบคุมสัมผัส
const JOYSTICK_SIZE_DP: float = 95.0
const JOYSTICK_DEADZONE: float = 0.20
const BUTTON_MIN_DP: float = 48.0
const HAPTIC_TAP_MS: int = 15
const HAPTIC_DAMAGE_MS: int = 25

var look_sensitivity: float = 0.0042


func _ready() -> void:
	_ensure_input_actions()


func get_jump_velocity() -> float:
	return sqrt(2.0 * GRAVITY * JUMP_HEIGHT)


func dp_to_canvas_px(dp: float) -> float:
	var dpi: int = DisplayServer.screen_get_dpi()
	if dpi <= 0:
		dpi = 320
	var screen_size: Vector2i = DisplayServer.window_get_size()
	var physical_px: float = dp * (float(dpi) / 160.0)
	if screen_size.x > 0:
		var viewport_width: float = float(ProjectSettings.get_setting("display/window/size/viewport_width", 900))
		var scale_ratio: float = viewport_width / float(screen_size.x)
		return clampf(physical_px * scale_ratio, dp * 1.4, dp * 3.0)
	return dp * 2.0


func trigger_haptic(duration_ms: int = HAPTIC_TAP_MS) -> void:
	if OS.has_feature("mobile") or OS.has_feature("android"):
		Input.vibrate_handset(duration_ms)


func _ensure_input_actions() -> void:
	var key_bindings: Dictionary = {
		"move_forward": KEY_W,
		"move_backward": KEY_S,
		"move_left": KEY_A,
		"move_right": KEY_D,
		"jump": KEY_SPACE,
		"sprint": KEY_SHIFT,
		"crouch": KEY_C,
	}
	for action_name: String in key_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, 0.2)
		if InputMap.action_get_events(action_name).is_empty():
			var ev := InputEventKey.new()
			ev.physical_keycode = key_bindings[action_name]
			InputMap.action_add_event(action_name, ev)
