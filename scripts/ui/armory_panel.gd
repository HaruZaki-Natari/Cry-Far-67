extends PanelContainer

var player_ref: Node = null
var _status_lbl: Label

func _ready() -> void:
	visible = false
	_build_ui()
	EventBus.armory_toggled.connect(func(o):
		visible = o
		if o:
			_refresh()
	)
	EventBus.inventory_changed.connect(func(_i):
		if visible:
			_refresh()
	)

func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.12, 0.10, 0.96)
	sb.border_color = Color(0.72, 0.20, 0.16, 0.95)
	sb.border_width_left = 3; sb.border_width_right = 3
	sb.border_width_top = 3; sb.border_width_bottom = 3
	sb.corner_radius_top_left = 10; sb.corner_radius_top_right = 10
	sb.corner_radius_bottom_left = 10; sb.corner_radius_bottom_right = 10
	sb.content_margin_left = 18; sb.content_margin_right = 18
	sb.content_margin_top = 14; sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	add_child(vbox)

	var top := HBoxContainer.new()
	var title := Label.new()
	title.text = "GUNS FOR SALE — ตู้คลังอาวุธ (SELF SERVICE)"
	title.add_theme_font_size_override("font_size", 21)
	title.modulate = Color(0.96, 0.42, 0.34)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "ปิด (B)"
	close_btn.custom_minimum_size = Vector2(96, 46)
	close_btn.pressed.connect(func(): EventBus.armory_toggled.emit(false))
	top.add_child(close_btn)
	vbox.add_child(top)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 16)
	_status_lbl.modulate = Color(0.95, 0.88, 0.55)
	vbox.add_child(_status_lbl)

	var eq_lbl := Label.new(); eq_lbl.text = "เบิก/สลับอาวุธจากตู้:"; eq_lbl.add_theme_font_size_override("font_size", 16)
	vbox.add_child(eq_lbl)
	var w_grid := GridContainer.new()
	w_grid.columns = 3
	w_grid.add_theme_constant_override("h_separation", 8)
	w_grid.add_theme_constant_override("v_separation", 8)
	var w_names := ["หอกดึกดำบรรพ์", "ธนูดึกดำบรรพ์", "ปืนพกเก็บเสียง", "ไรเฟิลจู่โจม", "ลูกซองจู่โจม"]
	for i in w_names.size():
		var b := Button.new()
		b.text = w_names[i]
		b.custom_minimum_size = Vector2(175, 48)
		var idx := i
		b.pressed.connect(func():
			if is_instance_valid(player_ref):
				player_ref.select_weapon(idx)
			EventBus.armory_toggled.emit(false)
		)
		w_grid.add_child(b)
	vbox.add_child(w_grid)

	var s_lbl := Label.new(); s_lbl.text = "ซื้อกระสุน & ยุทโธปกรณ์ (ใช้เศษเหล็ก):"; s_lbl.add_theme_font_size_override("font_size", 16)
	vbox.add_child(s_lbl)
	var s_grid := GridContainer.new()
	s_grid.columns = 2
	s_grid.add_theme_constant_override("h_separation", 8)
	s_grid.add_theme_constant_override("v_separation", 8)
	var items := [
		["เติมกระสุนทุกชนิด (4 เศษเหล็ก)", "refill_all"],
		["ซื้อยาฉีดฟื้นฟู +2 (3 เศษเหล็ก)", "buy_medkit"],
		["ซื้อขวดเพลิง +2 (3 เศษเหล็ก)", "buy_molotov"],
		["ติดตั้งเกราะยุทธวิธี -25% (6 เศษเหล็ก)", "buy_armor"],
		["ติดตั้งซองกระสุนใหญ่ +50% (6 เศษเหล็ก)", "buy_pouch"]
	]
	for it in items:
		var b := Button.new()
		b.text = it[0]
		b.custom_minimum_size = Vector2(265, 48)
		var item_id: String = it[1]
		b.pressed.connect(func():
			if is_instance_valid(player_ref):
				player_ref.buy_armory_item(item_id)
		)
		s_grid.add_child(b)
	vbox.add_child(s_grid)

func _refresh() -> void:
	if not is_instance_valid(player_ref):
		return
	var inv: Dictionary = player_ref.get("inventory")
	_status_lbl.text = "เศษเหล็กที่มี: %d | ยาฉีด: %d | ขวดเพลิง: %d | เกราะ: %s" % [
		int(inv["scrap"]), int(inv["medkits"]), int(inv["molotovs"]),
		("ติดตั้งแล้ว" if inv["leather_armor"] else "ยังไม่มี")
	]
