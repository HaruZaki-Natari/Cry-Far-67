extends PanelContainer

var player_ref: Node = null
var _inv_label: Label
var _mastery_label: Label

func _ready() -> void:
	visible = false
	_build_ui()
	EventBus.wheel_toggled.connect(func(o): visible = o; if o: _refresh())
	EventBus.inventory_changed.connect(func(_i): if visible: _refresh())
	EventBus.mastery_changed.connect(func(_m): if visible: _refresh())

func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.11, 0.94)
	sb.corner_radius_top_left = 14; sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14; sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 18; sb.content_margin_right = 18
	sb.content_margin_top = 14; sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	var header := HBoxContainer.new()
	var title := Label.new()
	title.text = "วงล้ออาวุธ & คราฟอุปกรณ์เอาตัวรอด"
	title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var close_btn := Button.new()
	close_btn.text = "ปิด (X)"
	close_btn.custom_minimum_size = Vector2(96, 46)
	close_btn.pressed.connect(func(): EventBus.wheel_toggled.emit(false))
	header.add_child(close_btn)
	root.add_child(header)

	# Weapons row
	var w_label := Label.new(); w_label.text = "เลือกอาวุธ:"; w_label.add_theme_font_size_override("font_size", 17)
	root.add_child(w_label)
	var w_grid := GridContainer.new()
	w_grid.columns = 3
	w_grid.add_theme_constant_override("h_separation", 8)
	w_grid.add_theme_constant_override("v_separation", 8)
	var w_names := ["หอกดึกดำบรรพ์", "ธนูดึกดำบรรพ์", "ปืนพกเก็บเสียง", "ไรเฟิลจู่โจม", "ลูกซองจู่โจม"]
	for i in w_names.size():
		var b := Button.new()
		b.text = w_names[i]
		b.custom_minimum_size = Vector2(165, 50)
		var idx := i
		b.pressed.connect(func():
			if is_instance_valid(player_ref):
				player_ref.select_weapon(idx)
			EventBus.wheel_toggled.emit(false)
		)
		w_grid.add_child(b)

	var mol_btn := Button.new()
	mol_btn.text = "ปาขวดเพลิง (ไฟลาม)"
	mol_btn.custom_minimum_size = Vector2(165, 50)
	mol_btn.pressed.connect(func():
		EventBus.wheel_toggled.emit(false)
		if is_instance_valid(player_ref):
			player_ref.throw_molotov()
	)
	w_grid.add_child(mol_btn)
	root.add_child(w_grid)

	_inv_label = Label.new()
	_inv_label.add_theme_font_size_override("font_size", 16)
	_inv_label.modulate = Color(0.95, 0.88, 0.55)
	root.add_child(_inv_label)

	# Crafting grid
	var c_label := Label.new(); c_label.text = "คราฟของ & อัปเกรด:"; c_label.add_theme_font_size_override("font_size", 17)
	root.add_child(c_label)
	var c_grid := GridContainer.new()
	c_grid.columns = 3
	c_grid.add_theme_constant_override("h_separation", 8)
	c_grid.add_theme_constant_override("v_separation", 8)
	var recipes := [
		["ลูกธนู +6 (เหล็ก 2)", "arrows"],
		["ยาฉีด +1 (เหล็ก 3 + หนัง 1)", "medkit"],
		["ขวดเพลิง +1 (เหล็ก 3)", "molotov"],
		["ย่างเนื้อ (เนื้อดิบ 1)", "cook_meat"],
		["เกราะหนัง -25% (หนัง 3)", "armor"],
		["ซองกระสุน +50% (หนัง 2+เหล็ก 4)", "pouch"]
	]
	for r in recipes:
		var cb := Button.new()
		cb.text = r[0]
		cb.custom_minimum_size = Vector2(180, 48)
		var r_id: String = r[1]
		cb.pressed.connect(func():
			if is_instance_valid(player_ref):
				player_ref.craft_item(r_id)
		)
		c_grid.add_child(cb)
	root.add_child(c_grid)

	_mastery_label = Label.new()
	_mastery_label.add_theme_font_size_override("font_size", 16)
	_mastery_label.modulate = Color(0.55, 0.92, 1.0)
	root.add_child(_mastery_label)

func _refresh() -> void:
	if not is_instance_valid(player_ref):
		return
	var inv: Dictionary = player_ref.get("inventory")
	_inv_label.text = "คลัง: เศษเหล็ก %d | หนังสัตว์ %d | เนื้อดิบ %d | เนื้อย่าง %d | ยาฉีด %d | ขวดเพลิง %d" % [
		int(inv["scrap"]), int(inv["hide"]), int(inv["raw_meat"]), int(inv["cooked_meat"]), int(inv["medkits"]), int(inv["molotovs"])
	]
	var m: Dictionary = player_ref.get("mastery")
	_mastery_label.text = "ความชำนาญ (ไร้เลเวล): กำจัดศัตรู %d | สังหารเงียบ %d | เฮดช็อต %d | ล่าสัตว์ %d | ยึดค่าย %d | ชื่อเสียง %d" % [
		int(m["kills"]), int(m["takedowns"]), int(m["headshots"]), int(m["hunts"]), int(m["outposts"]), int(m["reputation"])
	]
