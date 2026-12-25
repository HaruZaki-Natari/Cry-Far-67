extends Control

var player_ref: Node = null
var in_vehicle: bool = false
var ui_blocked: bool = false

var _move_touch_id: int = -1
var _move_origin: Vector2 = Vector2.ZERO
var _move_current: Vector2 = Vector2.ZERO
var _look_touch_id: int = -1
var _look_last: Vector2 = Vector2.ZERO
var _joy_radius: float = 82.0
var _deadzone: float = 0.20

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_reset_touches)
	EventBus.vehicle_state_changed.connect(func(v, _t, _s):
		in_vehicle = v
		queue_redraw()
	)
	EventBus.settings_toggled.connect(func(o):
		ui_blocked = o
		if o:
			_reset_touches()
	)
	EventBus.map_toggled.connect(func(o):
		ui_blocked = o
		if o:
			_reset_touches()
	)
	EventBus.wheel_toggled.connect(func(o):
		ui_blocked = o
		if o:
			_reset_touches()
	)
	EventBus.armory_toggled.connect(func(o):
		ui_blocked = o
		if o:
			_reset_touches()
	)

func _reset_touches() -> void:
	_move_touch_id = -1
	_look_touch_id = -1
	_move_current = _move_origin
	if is_instance_valid(player_ref):
		player_ref.set("move_input", Vector2.ZERO)
		var veh = player_ref.get("current_vehicle")
		if is_instance_valid(veh) and veh.has_method("set_drive_controls"):
			veh.set_drive_controls(0.0, 0.0)
	queue_redraw()

func _to_canvas(pos: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * pos

func _input(event: InputEvent) -> void:
	if ui_blocked or not is_instance_valid(player_ref):
		return
	var vp_size := get_viewport_rect().size

	if event is InputEventScreenTouch:
		var p := _to_canvas(event.position)
		if event.pressed:
			# Ignore top trigger strip & bottom-left minimap circle
			if p.y < 115.0:
				return
			if p.x < 190.0 and p.y > vp_size.y - 180.0:
				return
			if p.x <= vp_size.x * 0.44 and p.y >= vp_size.y * 0.36 and _move_touch_id == -1:
				_move_touch_id = event.index
				_move_origin = p
				_move_current = p
				queue_redraw()
			elif p.x > vp_size.x * 0.44 and p.x < vp_size.x * 0.80 and _look_touch_id == -1:
				_look_touch_id = event.index
				_look_last = p
		else:
			if event.index == _move_touch_id:
				_move_touch_id = -1
				_move_current = _move_origin
				player_ref.set("move_input", Vector2.ZERO)
				var veh = player_ref.get("current_vehicle")
				if is_instance_valid(veh) and veh.has_method("set_drive_controls"):
					veh.set_drive_controls(0.0, 0.0)
				queue_redraw()
			elif event.index == _look_touch_id:
				_look_touch_id = -1

	elif event is InputEventScreenDrag:
		var p := _to_canvas(event.position)
		if event.index == _move_touch_id:
			var diff := p - _move_origin
			if diff.length() > _joy_radius:
				diff = diff.normalized() * _joy_radius
			_move_current = _move_origin + diff
			var norm := diff / _joy_radius
			if norm.length() < _deadzone:
				norm = Vector2.ZERO
			if in_vehicle:
				var veh = player_ref.get("current_vehicle")
				if is_instance_valid(veh) and veh.has_method("set_drive_controls"):
					veh.set_drive_controls(-norm.y, -norm.x)
			else:
				player_ref.set("move_input", Vector2(norm.x, -norm.y))
			queue_redraw()
		elif event.index == _look_touch_id:
			var d := p - _look_last
			_look_last = p
			if not in_vehicle and player_ref.has_method("add_look_delta"):
				player_ref.add_look_delta(d)

func _draw() -> void:
	if ui_blocked:
		return
	var vp := get_viewport_rect().size
	# Positioned in classic GameHub Xbox Left-Stick spot above/next to minimap
	var base := _move_origin if _move_touch_id != -1 else Vector2(150.0, vp.y - 255.0)
	var knob := _move_current if _move_touch_id != -1 else base

	if in_vehicle:
		draw_arc(base, _joy_radius * 0.88, 0.0, TAU, 32, Color(0.95, 0.85, 0.45, 0.55), 4.0)
		draw_line(base - Vector2(_joy_radius * 0.72, 0), base + Vector2(_joy_radius * 0.72, 0), Color(0.95, 0.85, 0.45, 0.45), 3.0)
		draw_circle(knob, 24.0, Color(1.0, 0.88, 0.42, 0.55))
	else:
		draw_circle(base, _joy_radius, Color(1.0, 1.0, 1.0, 0.07))
		draw_arc(base, _joy_radius, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.34), 2.0)
		draw_arc(base, 36.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.22), 1.5)
		draw_circle(knob, 32.0, Color(1.0, 1.0, 1.0, 0.22))
		draw_arc(knob, 32.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.48), 2.0)
