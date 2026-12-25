extends CanvasLayer
class_name HudController

@onready var safe_margin: MarginContainer = $SafeMargin
@onready var touch_controls: TouchControls = $SafeMargin/TouchControls
@onready var hp_bar: ProgressBar = $SafeMargin/RootLayout/TopRow/StatusBox/HpBar
@onready var hp_label: Label = $SafeMargin/RootLayout/TopRow/StatusBox/HpLabel
@onready var stamina_bar: ProgressBar = $SafeMargin/RootLayout/TopRow/StatusBox/StaminaBar
@onready var stamina_label: Label = $SafeMargin/RootLayout/TopRow/StatusBox/StaminaLabel
@onready var damage_flash: ColorRect = $DamageFlash

var _flash_alpha: float = 0.0
var _last_window_size: Vector2i = Vector2i.ZERO


func _ready() -> void:
	EventBus.player_hp_changed.connect(_on_hp_changed)
	EventBus.player_stamina_changed.connect(_on_stamina_changed)
	EventBus.player_damaged.connect(_on_player_damaged)
	_apply_safe_area()


func bind_player(player_node: PlayerController) -> void:
	touch_controls.player = player_node
	_on_hp_changed(player_node.hp, player_node.max_hp)
	_on_stamina_changed(player_node.stamina, player_node.max_stamina)


func _process(delta: float) -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	if win_size != _last_window_size:
		_apply_safe_area()

	if _flash_alpha > 0.0:
		_flash_alpha = maxf(0.0, _flash_alpha - delta * 1.8)
		damage_flash.color = Color(0.85, 0.08, 0.08, _flash_alpha)


func _apply_safe_area() -> void:
	var win_size: Vector2i = DisplayServer.window_get_size()
	_last_window_size = win_size
	var visible_size: Vector2 = get_viewport().get_visible_rect().size
	if visible_size.x <= 0.0 or visible_size.y <= 0.0:
		visible_size = Vector2(900.0, 1940.0)

	var base_pad: float = 20.0
	var left_m: float = base_pad
	var top_m: float = base_pad
	var right_m: float = base_pad
	var bottom_m: float = base_pad

	if win_size.x > 0 and win_size.y > 0:
		var safe: Rect2i = DisplayServer.get_display_safe_area()
		if safe.size.x > 0 and safe.size.y > 0:
			var scale_x: float = visible_size.x / float(win_size.x)
			var scale_y: float = visible_size.y / float(win_size.y)
			left_m = maxf(base_pad, float(safe.position.x) * scale_x + 12.0)
			top_m = maxf(base_pad, float(safe.position.y) * scale_y + 12.0)
			right_m = maxf(base_pad, float(win_size.x - (safe.position.x + safe.size.x)) * scale_x + 12.0)
			bottom_m = maxf(base_pad, float(win_size.y - (safe.position.y + safe.size.y)) * scale_y + 12.0)

	safe_margin.add_theme_constant_override("margin_left", int(round(left_m)))
	safe_margin.add_theme_constant_override("margin_top", int(round(top_m)))
	safe_margin.add_theme_constant_override("margin_right", int(round(right_m)))
	safe_margin.add_theme_constant_override("margin_bottom", int(round(bottom_m)))

	var safe_rect := Rect2(
		Vector2(left_m, top_m),
		Vector2(maxf(100.0, visible_size.x - left_m - right_m), maxf(100.0, visible_size.y - top_m - bottom_m))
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
