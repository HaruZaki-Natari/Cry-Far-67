extends Control
class_name TouchControls

var player: PlayerController = null
var blocking_overlay: Control = null
var interactive_hud_rects: Array[Control] = []

@onready var btn_jump: PanelContainer = $ActionCluster/JumpButton
@onready var btn_crouch: PanelContainer = $ActionCluster/CrouchButton
@onready var btn_sprint: PanelContainer = $ActionCluster/SprintButton
@onready var action_cluster: Control = $ActionCluster

var _joy_finger: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_current: Vector2 = Vector2.ZERO
var _joy_vector: Vector2 = Vector2.ZERO
var _joy_radius: float = 95.0

var _look_finger: int = -1
var _button_fingers: Dictionary = {}

var _crouch_active: bool = false
var _sprint_active: bool = false
var _safe_rect_canvas: Rect2 = Rect2(0, 0, 1940, 900)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_refresh_dp_sizes()
	EventBus.player_crouch_changed.connect(_on_crouch_changed)
	EventBus.player_sprint_changed.connect(_on_sprint_changed)


func set_safe_rect_canvas(rect: Rect2) -> void:
	_safe_rect_canvas = rect
	_refresh_dp_sizes()
	queue_redraw()


func _refresh_dp_sizes() -> void:
	var joy_diameter: float = Config.dp_to_canvas_px(Config.JOYSTICK_SIZE_DP)
	_joy_radius = joy_diameter * 0.5

	var min_px: float = Config.dp_to_canvas_px(Config.BUTTON_MIN_DP)
	var jump_px: float = maxf(Config.dp_to_canvas_px(64.0), min_px)
	var sub_px: float = maxf(Config.dp_to_canvas_px(52.0), min_px)
	var arc_gap: float = maxf(Config.dp_to_canvas_px(14.0), 24.0)

	if is_instance_valid(action_cluster) and is_instance_valid(btn_jump) and is_instance_valid(btn_crouch) and is_instance_valid(btn_sprint):
		var arc_radius: float = (jump_px * 0.5) + arc_gap + (sub_px * 0.5)
		var cluster_w: float = arc_radius + (sub_px * 0.5) + (jump_px * 0.5) + 16.0
		var cluster_h: float = arc_radius + (sub_px * 0.5) + (jump_px * 0.5) + 16.0

		action_cluster.offset_left = -cluster_w
		action_cluster.offset_top = -cluster_h
		action_cluster.offset_right = 0.0
		action_cluster.offset_bottom = 0.0

		# ปุ่มกระโดดอยู่ที่ฐานโค้งมุมขวาล่าง
		var jump_center := Vector2(cluster_w - jump_px * 0.5 - 8.0, cluster_h - jump_px * 0.5 - 8.0)
		btn_jump.custom_minimum_size = Vector2(jump_px, jump_px)
		btn_jump.size = Vector2(jump_px, jump_px)
		btn_jump.position = jump_center - Vector2(jump_px, jump_px) * 0.5

		# ปุ่มย่องและวิ่งเรียงเป็นโค้งรอบปุ่มกระโดด (มุม 165 องศา และ 110 องศา)
		var crouch_angle: float = deg_to_rad(172.0)
		var sprint_angle: float = deg_to_rad(112.0)
		var crouch_center := jump_center + Vector2(cos(crouch_angle), -sin(crouch_angle)) * arc_radius
		var sprint_center := jump_center + Vector2(cos(sprint_angle), -sin(sprint_angle)) * arc_radius

		btn_crouch.custom_minimum_size = Vector2(sub_px, sub_px)
		btn_crouch.size = Vector2(sub_px, sub_px)
		btn_crouch.position = crouch_center - Vector2(sub_px, sub_px) * 0.5

		btn_sprint.custom_minimum_size = Vector2(sub_px, sub_px)
		btn_sprint.size = Vector2(sub_px, sub_px)
		btn_sprint.position = sprint_center - Vector2(sub_px, sub_px) * 0.5


func _input(event: InputEvent) -> void:
	if player == null:
		return
	if blocking_overlay != null and blocking_overlay.visible:
		_release_all_fingers()
		return

	if event is InputEventScreenTouch:
		var touch: InputEventScreenTouch = event
		var pos: Vector2 = _to_local_canvas(touch.position)
		if touch.pressed:
			_handle_touch_down(touch.index, pos)
		else:
			_handle_touch_up(touch.index)
	elif event is InputEventScreenDrag:
		var drag: InputEventScreenDrag = event
		var pos: Vector2 = _to_local_canvas(drag.position)
		_handle_touch_drag(drag.index, pos, drag.relative)


func _handle_touch_down(finger_idx: int, pos: Vector2) -> void:
	if _try_press_button(finger_idx, pos):
		return
	if _is_over_interactive_hud(pos):
		return

	# โซนแตะจอยเทียม: 40% ล่างซ้ายของพื้นที่ปลอดภัย
	var left_zone_limit_x: float = _safe_rect_canvas.position.x + _safe_rect_canvas.size.x * 0.40
	var top_zone_limit_y: float = _safe_rect_canvas.position.y + _safe_rect_canvas.size.y * 0.45

	if _joy_finger == -1 and pos.x <= left_zone_limit_x and pos.y >= top_zone_limit_y:
		_joy_finger = finger_idx
		var min_x: float = _safe_rect_canvas.position.x + _joy_radius
		var max_x: float = left_zone_limit_x - _joy_radius * 0.20
		var min_y: float = top_zone_limit_y + _joy_radius * 0.35
		var max_y: float = _safe_rect_canvas.end.y - _joy_radius
		_joy_origin = Vector2(clampf(pos.x, min_x, maxf(min_x, max_x)), clampf(pos.y, min_y, maxf(min_y, max_y)))
		_joy_current = pos
		_update_joystick_output()
		queue_redraw()
		return

	if _look_finger == -1:
		_look_finger = finger_idx


func _handle_touch_drag(finger_idx: int, pos: Vector2, relative: Vector2) -> void:
	if finger_idx == _joy_finger:
		var offset: Vector2 = pos - _joy_origin
		if offset.length() > _joy_radius:
			offset = offset.normalized() * _joy_radius
		_joy_current = _joy_origin + offset
		_update_joystick_output()
		queue_redraw()
	elif finger_idx == _look_finger:
		var canvas_scale: float = _get_canvas_scale_factor()
		var scaled_rel: Vector2 = relative * canvas_scale
		player.add_look_delta(scaled_rel * Config.get_look_sensitivity())


func _handle_touch_up(finger_idx: int) -> void:
	if _button_fingers.has(finger_idx):
		_button_fingers.erase(finger_idx)
		_refresh_button_styles()
		return

	if finger_idx == _joy_finger:
		_joy_finger = -1
		_joy_vector = Vector2.ZERO
		player.set_touch_move(Vector2.ZERO)
		queue_redraw()
	elif finger_idx == _look_finger:
		_look_finger = -1


func reset_joystick() -> void:
	_release_all_fingers()


func _release_all_fingers() -> void:
	if _joy_finger != -1 or _look_finger != -1 or not _button_fingers.is_empty():
		_joy_finger = -1
		_look_finger = -1
		_button_fingers.clear()
		_joy_vector = Vector2.ZERO
		if player != null:
			player.set_touch_move(Vector2.ZERO)
		_refresh_button_styles()
		queue_redraw()


func _is_over_interactive_hud(pos: Vector2) -> bool:
	for ctrl: Control in interactive_hud_rects:
		if is_instance_valid(ctrl) and ctrl.visible and ctrl.get_global_rect().has_point(pos):
			return true
	return false


func _try_press_button(finger_idx: int, pos: Vector2) -> bool:
	if btn_jump.get_global_rect().has_point(pos):
		_button_fingers[finger_idx] = "jump"
		player.request_jump()
		Config.trigger_haptic(Config.HAPTIC_TAP_MS)
		_refresh_button_styles()
		return true
	if btn_crouch.get_global_rect().has_point(pos):
		_button_fingers[finger_idx] = "crouch"
		player.toggle_crouch()
		Config.trigger_haptic(Config.HAPTIC_TAP_MS)
		_refresh_button_styles()
		return true
	if btn_sprint.get_global_rect().has_point(pos):
		_button_fingers[finger_idx] = "sprint"
		player.toggle_sprint()
		Config.trigger_haptic(Config.HAPTIC_TAP_MS)
		_refresh_button_styles()
		return true
	return false


func _update_joystick_output() -> void:
	var raw_offset: Vector2 = (_joy_current - _joy_origin) / maxf(1.0, _joy_radius)
	var mag: float = raw_offset.length()
	if mag < Config.JOYSTICK_DEADZONE:
		_joy_vector = Vector2.ZERO
	else:
		var rescaled: float = clampf((mag - Config.JOYSTICK_DEADZONE) / (1.0 - Config.JOYSTICK_DEADZONE), 0.0, 1.0)
		_joy_vector = raw_offset.normalized() * rescaled
	player.set_touch_move(_joy_vector)


func _draw() -> void:
	if _joy_finger == -1:
		var hint_center := Vector2(
			_safe_rect_canvas.position.x + _joy_radius + 20.0,
			_safe_rect_canvas.end.y - _joy_radius - 20.0
		)
		draw_arc(hint_center, _joy_radius, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.18), 2.5)
		draw_circle(hint_center, _joy_radius * 0.28, Color(1.0, 1.0, 1.0, 0.14))
		return

	draw_circle(_joy_origin, _joy_radius, Color(0.05, 0.08, 0.07, 0.35))
	draw_arc(_joy_origin, _joy_radius, 0.0, TAU, 36, Color(0.95, 0.92, 0.84, 0.65), 3.0)
	draw_arc(_joy_origin, _joy_radius * Config.JOYSTICK_DEADZONE, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.22), 1.5)
	draw_circle(_joy_current, _joy_radius * 0.36, Color(0.92, 0.62, 0.24, 0.85))


func _on_crouch_changed(active: bool) -> void:
	_crouch_active = active
	_refresh_button_styles()


func _on_sprint_changed(active: bool) -> void:
	_sprint_active = active
	_refresh_button_styles()


func _refresh_button_styles() -> void:
	btn_jump.modulate = Color(1.0, 0.85, 0.55, 1.0) if _button_fingers.values().has("jump") else Color(1, 1, 1, 0.92)
	btn_crouch.modulate = Color(0.55, 0.9, 0.72, 1.0) if _crouch_active else Color(1, 1, 1, 0.88)
	btn_sprint.modulate = Color(0.95, 0.72, 0.32, 1.0) if _sprint_active else Color(1, 1, 1, 0.88)


func _to_local_canvas(screen_pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * screen_pos


func _get_canvas_scale_factor() -> float:
	var t: Transform2D = get_global_transform_with_canvas()
	return 1.0 / maxf(0.1, t.get_scale().x)
