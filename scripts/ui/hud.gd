extends CanvasLayer

var player_ref: Node = null
var world_mgr: Node = null

@onready var safe_root: Control = $SafeRoot
@onready var oxy_bar: ProgressBar = $SafeRoot/TopLeftStatus/OxyBar
@onready var status_lbl: Label = $SafeRoot/TopLeftStatus/StatusLabel
@onready var time_lbl: Label = $SafeRoot/TopLeftStatus/TimeLabel
@onready var outpost_lbl: Label = $SafeRoot/TopCenter/OutpostLabel
@onready var toast_lbl: Label = $SafeRoot/TopCenter/ToastLabel
@onready var weapon_lbl: Label = $SafeRoot/RightWeapon/WeaponLabel
@onready var proximity_prompt: Control = $SafeRoot/ProximityPrompt
@onready var hitmarker_lbl: Label = $SafeRoot/Center/Hitmarker
@onready var stealth_lbl: Label = $SafeRoot/Center/StealthLabel
@onready var minimap: Control = $SafeRoot/MinimapHolder/Minimap
@onready var full_map_modal: PanelContainer = $SafeRoot/FullMapModal
@onready var full_map_view: Control = $SafeRoot/FullMapModal/VBox/FullMapView
@onready var craft_wheel: PanelContainer = $SafeRoot/CraftWheel
@onready var armory_panel: PanelContainer = $SafeRoot/ArmoryPanel
@onready var settings_panel: PanelContainer = $SafeRoot/SettingsPanel
@onready var touch_controls: Control = $SafeRoot/TouchControls
@onready var death_modal: PanelContainer = $SafeRoot/DeathModal

var _toast_timer: float = 0.0
var _hit_timer: float = 0.0

func _ready() -> void:
	_apply_safe_area()
	get_viewport().size_changed.connect(_apply_safe_area)
	if get_window():
		get_window().size_changed.connect(_apply_safe_area)

	EventBus.player_stats_changed.connect(_on_stats_changed)
	EventBus.weapon_changed.connect(_on_weapon_changed)
	EventBus.hitmarker.connect(_on_hitmarker)
	EventBus.stealth_changed.connect(_on_stealth_changed)
	EventBus.outpost_status_changed.connect(_on_outpost_changed)
	EventBus.time_updated.connect(_on_time_updated)
	EventBus.toast_message.connect(_on_toast)
	EventBus.map_toggled.connect(func(o): full_map_modal.visible = o)
	EventBus.player_died.connect(func(): death_modal.visible = true)
	EventBus.player_respawned.connect(func(): death_modal.visible = false)

	_style_xbox_overlay()
	_wire_buttons()
	full_map_modal.visible = false
	death_modal.visible = false
	toast_lbl.text = ""
	hitmarker_lbl.visible = false
	stealth_lbl.visible = false

func bind(player: Node, world: Node) -> void:
	player_ref = player
	world_mgr = world
	touch_controls.set("player_ref", player)
	minimap.set("player_ref", player)
	minimap.set("world_mgr", world)
	full_map_view.set("player_ref", player)
	full_map_view.set("world_mgr", world)
	full_map_view.set("full_map_mode", true)
	craft_wheel.set("player_ref", player)
	armory_panel.set("player_ref", player)
	proximity_prompt.set("player_ref", player)

func _apply_safe_area() -> void:
	if not safe_root:
		return
	var win_size := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp_size := get_viewport().get_visible_rect().size
	var sx := vp_size.x / maxf(1.0, float(win_size.x))
	var sy := vp_size.y / maxf(1.0, float(win_size.y))
	var pad_l := maxf(14.0, float(safe.position.x) * sx)
	var pad_t := maxf(12.0, float(safe.position.y) * sy)
	var pad_r := maxf(14.0, float(win_size.x - safe.end.x) * sx)
	var pad_b := maxf(12.0, float(win_size.y - safe.end.y) * sy)
	safe_root.offset_left = pad_l
	safe_root.offset_top = pad_t
	safe_root.offset_right = -pad_r
	safe_root.offset_bottom = -pad_b

func _style_xbox_overlay() -> void:
	var circle_nodes := [
		$SafeRoot/XboxRight/BtnA,
		$SafeRoot/XboxRight/BtnB,
		$SafeRoot/XboxRight/BtnX,
		$SafeRoot/XboxRight/BtnY,
		$SafeRoot/XboxRight/BtnL3,
		$SafeRoot/XboxRight/BtnR3
	]
	for btn in circle_nodes:
		_apply_glass_style(btn, 48, Color(1.0, 1.0, 1.0, 0.08), Color(1.0, 1.0, 1.0, 0.42))

	var pill_nodes := [
		$SafeRoot/BtnLT,
		$SafeRoot/XboxTopRight/BtnRT,
		$SafeRoot/XboxTopRight/BtnLB,
		$SafeRoot/XboxTopRight/BtnRB,
		$SafeRoot/BottomCenter/BtnViewMap,
		$SafeRoot/BottomCenter/BtnMenu,
		$SafeRoot/DPad/DPadUp,
		$SafeRoot/DPad/DPadDown,
		$SafeRoot/DPad/DPadLeft,
		$SafeRoot/DPad/DPadRight
	]
	for btn in pill_nodes:
		_apply_glass_style(btn, 14, Color(1.0, 1.0, 1.0, 0.07), Color(1.0, 1.0, 1.0, 0.36))

func _apply_glass_style(btn: Button, radius: int, fill_col: Color, border_col: Color) -> void:
	var norm := StyleBoxFlat.new()
	norm.bg_color = fill_col
	norm.border_color = border_col
	norm.border_width_left = 2; norm.border_width_right = 2
	norm.border_width_top = 2; norm.border_width_bottom = 2
	norm.corner_radius_top_left = radius; norm.corner_radius_top_right = radius
	norm.corner_radius_bottom_left = radius; norm.corner_radius_bottom_right = radius

	var pres := norm.duplicate()
	pres.bg_color = Color(1.0, 1.0, 1.0, 0.24)
	pres.border_color = Color(1.0, 1.0, 1.0, 0.85)

	btn.add_theme_stylebox_override("normal", norm)
	btn.add_theme_stylebox_override("hover", norm)
	btn.add_theme_stylebox_override("pressed", pres)
	btn.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98, 0.88))

func _process(delta: float) -> void:
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			toast_lbl.text = ""
	if _hit_timer > 0.0:
		_hit_timer -= delta
		if _hit_timer <= 0.0:
			hitmarker_lbl.visible = false

func _wire_buttons() -> void:
	# Top Triggers
	$SafeRoot/BtnLT.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_ads()
	)
	var btn_rt: Button = $SafeRoot/XboxTopRight/BtnRT
	btn_rt.button_down.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_fire_pressed(true)
	)
	btn_rt.button_up.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_fire_pressed(false)
	)
	$SafeRoot/XboxTopRight/BtnLB.pressed.connect(func():
		EventBus.wheel_toggled.emit(not craft_wheel.visible)
	)
	$SafeRoot/XboxTopRight/BtnRB.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.throw_molotov()
	)

	# Xbox ABXY + L3/R3
	$SafeRoot/XboxRight/BtnA.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.request_jump()
	)
	$SafeRoot/XboxRight/BtnB.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_crouch()
	)
	var btn_x: Button = $SafeRoot/XboxRight/BtnX
	btn_x.button_down.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_interact_held(true)
	)
	btn_x.button_up.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_interact_held(false)
	)
	$SafeRoot/XboxRight/BtnY.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.cycle_weapon()
	)
	var btn_l3: Button = $SafeRoot/XboxRight/BtnL3
	btn_l3.button_down.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_sprint(true)
	)
	btn_l3.button_up.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_sprint(false)
	)
	$SafeRoot/XboxRight/BtnR3.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.quick_melee()
	)

	# D-Pad quick survival actions
	$SafeRoot/DPad/DPadUp.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.use_heal()
	)
	$SafeRoot/DPad/DPadDown.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_fire_mode()
	)
	$SafeRoot/DPad/DPadLeft.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.throw_rock()
	)
	$SafeRoot/DPad/DPadRight.pressed.connect(func():
		EventBus.wheel_toggled.emit(not craft_wheel.visible)
	)

	# Bottom Center View (Map) & Menu (Settings)
	$SafeRoot/BottomCenter/BtnViewMap.pressed.connect(func():
		EventBus.map_toggled.emit(not full_map_modal.visible)
	)
	$SafeRoot/BottomCenter/BtnMenu.pressed.connect(func():
		EventBus.settings_toggled.emit(not settings_panel.visible)
	)

	$SafeRoot/FullMapModal/VBox/Header/BtnCloseMap.pressed.connect(func():
		EventBus.map_toggled.emit(false)
	)
	$SafeRoot/DeathModal/VBox/BtnRespawn.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.respawn()
	)

func _on_stats_changed(s: Dictionary) -> void:
	oxy_bar.value = float(s["oxygen"])
	oxy_bar.visible = float(s["oxygen"]) < float(s["max_oxygen"]) - 0.5
	var tags: Array[String] = []
	tags.append("HP %d" % roundi(float(s["hp"])))
	if bool(s["armor"]):
		tags.append("เกราะ -25%")
	if bool(s["bleeding"]):
		tags.append("เลือดออก!")
	if bool(s["crouching"]):
		tags.append("ย่อง")
	status_lbl.text = " | ".join(tags)

func _on_weapon_changed(w: Dictionary) -> void:
	var ammo_txt := "ระยะประชิด" if w["id"] == "spear" else "%d / %d" % [int(w["mag"]), int(w["reserve"])]
	var mode_s := (" [" + str(w["auto_mode"]) + "]") if str(w["auto_mode"]) != "" else ""
	weapon_lbl.text = "%s%s  %s" % [w["name"], mode_s, ammo_txt]

func _on_hitmarker(is_kill: bool, is_head: bool) -> void:
	hitmarker_lbl.visible = true
	hitmarker_lbl.modulate = Color(1.0, 0.2, 0.2) if (is_kill or is_head) else Color(1.0, 1.0, 1.0)
	_hit_timer = 0.16

func _on_stealth_changed(in_bush: bool, _alert: float, _ang: float) -> void:
	stealth_lbl.visible = in_bush
	if in_bush:
		stealth_lbl.text = "ซ่อนตัวในพุ่มไม้"

func _on_outpost_changed(captured: bool, alive_g: int, alarm_on: bool, alarm_broken: bool) -> void:
	if captured:
		outpost_lbl.text = "ค่ายพยัคฆ์แดง: ปลดปล่อยแล้ว ✓"
		outpost_lbl.modulate = Color(0.35, 0.95, 0.6)
	else:
		var alm := "ตัดสัญญาณแล้ว" if alarm_broken else ("สัญญาณเตือนดัง!" if alarm_on else "สัญญาณพร้อมทำงาน")
		outpost_lbl.text = "ค่ายพยัคฆ์แดง: ศัตรู %d นาย | %s" % [alive_g, alm]
		outpost_lbl.modulate = Color(1.0, 0.38, 0.32) if alarm_on else Color(1.0, 0.88, 0.5)

func _on_time_updated(hr: float, phase: String) -> void:
	var h := int(floor(hr))
	var m := int(floor((hr - float(h)) * 60.0))
	time_lbl.text = "%02d:%02d (%s)" % [h, m, phase]

func _on_toast(msg: String, col: Color) -> void:
	toast_lbl.text = msg
	toast_lbl.modulate = col
	_toast_timer = 3.4
