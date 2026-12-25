extends Control

var player_ref: Node = null
var _prompt_text: String = ""
var _hold_progress: float = 0.0
var _hold_required: bool = true

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	EventBus.proximity_prompt_changed.connect(_on_prompt_changed)
	gui_input.connect(_on_gui_input)

func _on_prompt_changed(txt: String, progress: float, hold_req: bool) -> void:
	_prompt_text = txt
	_hold_progress = clampf(progress, 0.0, 1.0)
	_hold_required = hold_req
	visible = (txt != "")
	queue_redraw()

func _on_gui_input(ev: InputEvent) -> void:
	if not is_instance_valid(player_ref):
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		player_ref.set_interact_held(ev.pressed)
	elif ev is InputEventScreenTouch:
		player_ref.set_interact_held(ev.pressed)

func _draw() -> void:
	if _prompt_text == "":
		return
	var sz := size
	# Dark translucent horizontal banner like Far Cry 3's "Hold (X) to interact"
	draw_rect(Rect2(Vector2.ZERO, sz), Color(0.04, 0.05, 0.06, 0.78))
	draw_rect(Rect2(Vector2.ZERO, sz), Color(1.0, 1.0, 1.0, 0.25), false, 1.5)

	var badge_center := Vector2(36.0, sz.y * 0.5)
	var badge_r := 18.0
	draw_circle(badge_center, badge_r, Color(0.14, 0.24, 0.38, 0.92))
	draw_arc(badge_center, badge_r, 0.0, TAU, 24, Color(0.45, 0.75, 1.0, 0.85), 2.0)

	# Hold fill ring around (X) badge
	if _hold_progress > 0.01:
		draw_arc(badge_center, badge_r + 4.0, -PI * 0.5, -PI * 0.5 + TAU * _hold_progress, 28, Color(0.98, 0.78, 0.22, 1.0), 4.0)

	var font := ThemeDB.fallback_font
	draw_string(font, badge_center + Vector2(-6.5, 6.5), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.65, 0.88, 1.0))
	var prefix := "กดค้าง  " if _hold_required else "กด  "
	draw_string(font, Vector2(68.0, sz.y * 0.5 + 7.0), prefix + _prompt_text, HORIZONTAL_ALIGNMENT_LEFT, sz.x - 80.0, 18, Color(0.96, 0.96, 0.96))
