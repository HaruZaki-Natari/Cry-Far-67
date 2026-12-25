extends CanvasLayer
class_name HudController

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var touch_controls: TouchControls = $SafeMargin/TouchControls
@onready var hp_bar: ProgressBar = $SafeMargin/RootLayout/TopRow/StatusBox/HpBar
@onready var hp_label: Label = $SafeMargin/RootLayout/TopRow/StatusBox/HpLabel
@onready var stamina_bar: ProgressBar = $SafeMargin/RootLayout/TopRow/StatusBox/StaminaBar
@onready var stamina_label: Label = $SafeMargin/RootLayout/TopRow/StatusBox/StaminaLabel
@onready var debug_overlay: DebugOverlay = $SafeMargin/RootLayout/TopRow/TopRightBox/DebugOverlay
@onready var btn_settings: Button = $SafeMargin/RootLayout/TopRow/TopRightBox/SettingsButton
@onready var settings_panel: SettingsPanel = $SafeMargin/SettingsPanel
@onready var damage_flash: ColorRect = $DamageFlash

var _flash_alpha: float = 0.0
var _last_window_size: Vector2i = Vector2i.ZERO
var _last_safe_area: Rect2i = Rect2i()


func _ready() -> void:
	EventBus.player_hp_changed.connect(_on_hp_changed)
	EventBus.player_stamina_changed.connect(_on_stamina_changed)
	EventBus.player_damaged.connect(_on_player_damaged)
	btn_settings.pressed.connect(_on_settings_pressed)

	touch_controls.blocking_overlay = settings_panel
	touch_controls.interactive_hud_rects = [btn_settings, debug_overlay]
	_apply_safe_area()


func bind_player(player_node: PlayerController) -> void:
	touch_controls.player = player_node
	_on_hp_changed(player_node.hp, player_node.max_hp)
	_on_stamina_changed(player_node.stamina, player_node.max_stamina)


func _process(delta: float) -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe_area: Rect2i = DisplayServer.get_display_safe_area()
	if win_size != _last_window_size or safe_area != _last_safe_area:
		_apply_safe_area()

	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 1.8)
		damage_flash.color = Color(0.85, 0.08, 0.08, _flash_alpha)


func _on_settings_pressed() -> void:
	if settings_panel.visible:
		settings_panel.close_panel()
	else:
		settings_panel.open_panel()


func _apply_safe_area() -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	var safe: Rect2i = DisplayServer.get_display_safe_area()
	_last_window_size = win_size
	_last_safe_area = safe

	var visible_size: Vector2 = get_viewport().get_visible_rect().size
	if visible_size.x <= 0.0 or visible_size.y <= 0.0:
		visible_size = Vector2(1940.0, 900.0)

	var min_edge_px: float = Config.dp_to_canvas_px(Config.SAFE_MARGIN_MIN_DP)
	var btn_min_px: float = Config.dp_to_canvas_px(Config.BUTTON_MIN_DP)
	btn_settings.custom_minimum_size = Vector2(btn_min_px, btn_min_px)

	var left_m: float = min_edge_px
	var top_m: float = min_edge_px
	var right_m: float = min_edge_px
	var bottom_m: float = min_edge_px

	if win_size.x > 0 and win_size.y > 0 and safe.size.x > 0 and safe.size.y > 0:
		var scale_x: float = visible_size.x / float(win_size.x)
		var scale_y: float = visible_size.y / float(win_size.y)
		left_m = maxf(min_edge_px, float(safe.position.x) * scale_x + 8.0)
		top_m = maxf(min_edge_px, float(safe.position.y) * scale_y + 8.0)
		right_m = maxf(min_edge_px, float(win_size.x - (safe.position.x + safe.size.x)) * scale_x + 8.0)
		bottom_m = maxf(min_edge_px, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 8.0)

	safe_margin.add_theme_constant_override("margin_left", int(round(left_m)))
	safe_margin.add_theme_constant_override("margin_top", int(round(top_m)))
	safe_margin.add_theme_constant_override("margin_right", int(round(right_m)))
	safe_margin.add_theme_constant_override("margin_bottom", int(round(bottom_m)))

	var safe_rect := Rect2(
		Vector2(left_m, top_m),
		Vector2(maxf(200.0, visible_size.x - left_m - right_m), maxf(150.0, visible_size.y - top_m - bottom_m))
	)
	touch_controls.set_safe_rect_canvas(safe_rect)


func _on_hp_changed(current_hp: float, max_hp: float) -> void:
	hp_bar.max_value = max_hp
	hp_bar.value = current_hp
	hp_label.text = "พลังชีวิต %d / %d" % [int(round(current_hp)), int(round(max_hp))]


func _on_stamina_changed(current_stamina: float, max_stamina: float) -> void:
	stamina_bar.max_value = max_stamina
	stamina_bar.value = current_stamina
	stamina_label.text = "ความอึด %d" % int(round(current_stamina))


func _on_player_damaged(_amount: float, _source_type: String) -> void:
	_flash_alpha = 0.42
	damage_flash.color = Color(0.85, 0.08, 0.08, _flash_alpha)
