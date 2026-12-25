extends Control

var player_ref: Node3D = null
var world_mgr: Node = null
var full_map_mode: bool = false
var hp_ratio: float = 1.0
var stam_ratio: float = 1.0

func _ready() -> void:
	gui_input.connect(_on_gui_input)
	EventBus.player_stats_changed.connect(func(s):
		hp_ratio = clampf(float(s["hp"]) / maxf(1.0, float(s["max_hp"])), 0.0, 1.0)
		stam_ratio = clampf(float(s["stamina"]) / maxf(1.0, float(s["max_stamina"])), 0.0, 1.0)
	)

func _process(_delta: float) -> void:
	if visible:
		queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		if not full_map_mode:
			EventBus.map_toggled.emit(true)

func _draw() -> void:
	var sz := size
	var center := sz * 0.5
	if full_map_mode:
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.06, 0.09, 0.08, 0.88))
		draw_rect(Rect2(Vector2.ZERO, sz), Color(0.75, 0.82, 0.72, 0.55), false, 2.0)
	else:
		var rad := minf(sz.x, sz.y) * 0.5 - 6.0
		# Circular Far Cry 3 radar disc
		draw_circle(center, rad, Color(0.24, 0.38, 0.22, 0.84))
		draw_arc(center, rad, 0.0, TAU, 48, Color(0.08, 0.09, 0.08, 0.92), 6.0)
		# Curved HP arc along outer left/top rim (golden-orange like Far Cry 3)
		var hp_start := PI * 0.65
		var hp_span := PI * 0.85 * hp_ratio
		draw_arc(center, rad + 3.0, hp_start, hp_start + PI * 0.85, 28, Color(0.15, 0.15, 0.15, 0.6), 4.0)
		if hp_ratio > 0.01:
			draw_arc(center, rad + 3.0, hp_start, hp_start + hp_span, 28, Color(0.95, 0.68, 0.16, 0.96), 4.5)
		# Curved Stamina arc along right rim
		var st_start := -PI * 0.35
		var st_span := PI * 0.70 * stam_ratio
		if stam_ratio > 0.01:
			draw_arc(center, rad + 3.0, st_start, st_start + st_span, 24, Color(0.32, 0.84, 0.96, 0.85), 3.0)

	if not is_instance_valid(player_ref) or not world_mgr:
		return

	var scale_m := (minf(sz.x, sz.y) * 0.46) / 200.0 if full_map_mode else 1.25
	var origin_world := Vector3.ZERO if full_map_mode else player_ref.global_position
	var max_radar_r := minf(sz.x, sz.y) * 0.5 - 12.0

	if full_map_mode and not world_mgr.radio_unlocked:
		draw_circle(center, minf(sz.x, sz.y) * 0.46, Color(0.12, 0.14, 0.16, 0.45))
		var p_scr := center + Vector2(player_ref.global_position.x, player_ref.global_position.z) * scale_m
		draw_circle(p_scr, 55.0 * scale_m, Color(0.18, 0.30, 0.20, 0.55))
	else:
		# Lake water
		var lake_scr := center + Vector2(world_mgr.LAKE_CENTER.x - origin_world.x, world_mgr.LAKE_CENTER.y - origin_world.z) * scale_m
		if full_map_mode or lake_scr.distance_to(center) < max_radar_r + 18.0:
			var lr := 38.0 * scale_m
			if not full_map_mode:
				lr = minf(lr, max_radar_r * 0.55)
			draw_circle(lake_scr, lr, Color(0.16, 0.46, 0.72, 0.72))

	# Landmarks
	_draw_marker(origin_world, world_mgr.CAMPFIRE_POS, scale_m, center, max_radar_r, Color(1.0, 0.65, 0.18), 6.0 if full_map_mode else 4.5)
	_draw_marker(origin_world, world_mgr.RADIO_TOWER_POS, scale_m, center, max_radar_r, Color(0.25, 0.85, 1.0), 6.0 if full_map_mode else 4.5)
	var out_col := Color(0.22, 0.75, 1.0) if world_mgr.outpost_captured else Color(0.95, 0.24, 0.22)
	_draw_marker(origin_world, world_mgr.OUTPOST_POS, scale_m, center, max_radar_r, out_col, 8.0 if full_map_mode else 5.5)

	for v in get_tree().get_nodes_in_group("vehicle"):
		if is_instance_valid(v):
			_draw_marker(origin_world, v.global_position, scale_m, center, max_radar_r, Color(0.95, 0.95, 0.95), 4.2)

	for e in get_tree().get_nodes_in_group("enemy"):
		if is_instance_valid(e) and e.get("alive"):
			if full_map_mode and not world_mgr.radio_unlocked and e.global_position.distance_to(player_ref.global_position) > 55.0:
				continue
			_draw_marker(origin_world, e.global_position, scale_m, center, max_radar_r, Color(1.0, 0.22, 0.22), 3.6)

	# Player Arrow
	var p_dot := center + Vector2(player_ref.global_position.x - origin_world.x, player_ref.global_position.z - origin_world.z) * scale_m
	var yaw := player_ref.rotation.y
	var tip := p_dot + Vector2(-sin(yaw), -cos(yaw)) * 8.5
	var left := p_dot + Vector2(-sin(yaw + 2.4), -cos(yaw + 2.4)) * 6.0
	var right := p_dot + Vector2(-sin(yaw - 2.4), -cos(yaw - 2.4)) * 6.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(1.0, 1.0, 1.0))

func _draw_marker(origin_w: Vector3, world_p: Vector3, scale_m: float, center: Vector2, max_r: float, col: Color, rad: float) -> void:
	var offset := Vector2(world_p.x - origin_w.x, world_p.z - origin_w.z) * scale_m
	if not full_map_mode and offset.length() > max_r:
		offset = offset.normalized() * max_r
	var pos := center + offset
	if full_map_mode:
		pos.x = clampf(pos.x, 8.0, size.x - 8.0)
		pos.y = clampf(pos.y, 8.0, size.y - 8.0)
	draw_circle(pos, rad, col)
