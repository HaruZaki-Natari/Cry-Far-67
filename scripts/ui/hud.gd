extends CanvasLayer

var player_ref: Node = null
var world_mgr: Node = null

@onready var safe_root: Control = $SafeRoot
@onready var hp_bar: ProgressBar = $SafeRoot/TopLeft/HPBar
@onready var stam_bar: ProgressBar = $SafeRoot/TopLeft/StamBar
@onready var oxy_bar: ProgressBar = $SafeRoot/TopLeft/OxyBar
@onready var status_lbl: Label = $SafeRoot/TopLeft/StatusLabel
@onready var time_lbl: Label = $SafeRoot/TopLeft/TimeLabel
@onready var outpost_lbl: Label = $SafeRoot/TopCenter/OutpostLabel
@onready var toast_lbl: Label = $SafeRoot/TopCenter/ToastLabel
@onready var weapon_lbl: Label = $SafeRoot/RightWeapon/WeaponLabel
@onready var interact_btn: Button = $SafeRoot/InteractButton
@onready var hitmarker_lbl: Label = $SafeRoot/Center/Hitmarker
@onready var stealth_lbl: Label = $SafeRoot/Center/StealthLabel
@onready var minimap: Control = $SafeRoot/MinimapPanel/Minimap
@onready var full_map_modal: PanelContainer = $SafeRoot/FullMapModal
@onready var full_map_view: Control = $SafeRoot/FullMapModal/VBox/FullMapView
@onready var craft_wheel: PanelContainer = $SafeRoot/CraftWheel
@onready var settings_panel: PanelContainer = $SafeRoot/SettingsPanel
@onready var touch_controls: Control = $SafeRoot/TouchControls
@onready var death_modal: PanelContainer = $SafeRoot/DeathModal
@onready var btn_fire_mode: Button = $SafeRoot/ActionButtons/BtnFireMode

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
	EventBus.interact_prompt_changed.connect(_on_interact_changed)
	EventBus.toast_message.connect(_on_toast)
	EventBus.map_toggled.connect(func(o): full_map_modal.visible = o)
	EventBus.player_died.connect(func(): death_modal.visible = true)
	EventBus.player_respawned.connect(func(): death_modal.visible = false)

	_wire_buttons()
	interact_btn.visible = false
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

func _apply_safe_area() -> void:
	if not safe_root:
		return
	var win_size := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	var vp_size := get_viewport().get_visible_rect().size
	var sx := vp_size.x / maxf(1.0, float(win_size.x))
	var sy := vp_size.y / maxf(1.0, float(win_size.y))
	var pad_l := maxf(16.0, float(safe.position.x) * sx)
	var pad_t := maxf(14.0, float(safe.position.y) * sy)
	var pad_r := maxf(16.0, float(win_size.x - safe.end.x) * sx)
	var pad_b := maxf(14.0, float(win_size.y - safe.end.y) * sy)
	safe_root.offset_left = pad_l
	safe_root.offset_top = pad_t
	safe_root.offset_right = -pad_r
	safe_root.offset_bottom = -pad_b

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
	$SafeRoot/TopRight/BtnSettings.pressed.connect(func(): EventBus.settings_toggled.emit(not settings_panel.visible))
	$SafeRoot/FullMapModal/VBox/Header/BtnCloseMap.pressed.connect(func(): EventBus.map_toggled.emit(false))
	$SafeRoot/DeathModal/VBox/BtnRespawn.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.respawn()
	)
	interact_btn.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.trigger_interact()
	)

	var act := $SafeRoot/ActionButtons
	var btn_fire: Button = act.get_node("BtnFire")
	btn_fire.button_down.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_fire_pressed(true)
	)
	btn_fire.button_up.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_fire_pressed(false)
	)
	act.get_node("BtnADS").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_ads()
	)
	act.get_node("BtnReload").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.start_reload()
	)
	act.get_node("BtnJump").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.request_jump()
	)
	act.get_node("BtnCrouch").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_crouch()
	)
	var btn_sprint: Button = act.get_node("BtnSprint")
	btn_sprint.button_down.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_sprint(true)
	)
	btn_sprint.button_up.connect(func():
		if is_instance_valid(player_ref):
			player_ref.set_sprint(false)
	)
	act.get_node("BtnWheel").pressed.connect(func(): EventBus.wheel_toggled.emit(not craft_wheel.visible))
	act.get_node("BtnRock").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.throw_rock()
	)
	act.get_node("BtnHeal").pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.use_heal()
	)
	btn_fire_mode.pressed.connect(func():
		if is_instance_valid(player_ref):
			player_ref.toggle_fire_mode()
	)

func _on_stats_changed(s: Dictionary) -> void:
	hp_bar.value = float(s["hp"])
	stam_bar.value = float(s["stamina"])
	oxy_bar.value = float(s["oxygen"])
	oxy_bar.visible = float(s["oxygen"]) < float(s["max_oxygen"]) - 0.5
	var tags: Array[String] = []
	if bool(s["armor"]):
		tags.append("เกราะหนัง -25%")
	if bool(s["bleeding"]):
		tags.append("เลือดออก!")
	if bool(s["crouching"]):
		tags.append("ย่อง")
	status_lbl.text = " | ".join(tags)

func _on_weapon_changed(w: Dictionary) -> void:
	var ammo_txt := "ระยะประชิด" if w["id"] == "spear" else "%d / %d" % [int(w["mag"]), int(w["reserve"])]
	weapon_lbl.text = "%s\n%s" % [w["name"], ammo_txt]
	btn_fire_mode.visible = (w["id"] == "rifle")

func _on_hitmarker(is_kill: bool, is_head: bool) -> void:
	hitmarker_lbl.visible = true
	hitmarker_lbl.modulate = Color(1.0, 0.2, 0.2) if (is_kill or is_head) else Color(1.0, 1.0, 1.0)
	_hit_timer = 0.16

func _on_stealth_changed(in_bush: bool, _alert: float, _ang: float) -> void:
	stealth_lbl.visible = in_bush
	if in_bush:
		stealth_lbl.text = "ซ่อนตัวในพุ่มไม้ (ศัตรูมองเห็นยาก)"

func _on_outpost_changed(captured: bool, alive_g: int, alarm_on: bool, alarm_broken: bool) -> void:
	if captured:
		outpost_lbl.text = "ค่ายพยัคฆ์แดง: ปลดปล่อยแล้ว ✓"
		outpost_lbl.modulate = Color(0.35, 0.95, 0.6)
	else:
		var alm := "ตัดสัญญาณแล้ว" if alarm_broken else ("สัญญาณเตือนดัง!" if alarm_on else "สัญญาณพร้อมทำงาน")
		outpost_lbl.text = "ค่ายพยัคฆ์แดง: ศัตรู %d นาย | %s" % [alive_g, alm]
		outpost_lbl.modulate = Color(1.0, 0.38, 0.32) if alarm_on else Color(1.0, 0.85, 0.45)

func _on_time_updated(hr: float, phase: String) -> void:
	var h := int(floor(hr))
	var m := int(floor((hr - float(h)) * 60.0))
	time_lbl.text = "%02d:%02d (%s)" % [h, m, phase]

func _on_interact_changed(prompt: String) -> void:
	interact_btn.visible = (prompt != "")
	interact_btn.text = prompt

func _on_toast(msg: String, col: Color) -> void:
	toast_lbl.text = msg
	toast_lbl.modulate = col
	_toast_timer = 3.4
