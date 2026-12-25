extends PanelContainer

var _scale_lbl: Label
var _scale_slider: HSlider

func _ready() -> void:
	visible = false
	_build_ui()
	EventBus.settings_toggled.connect(func(o):
		visible = o
		if o:
			_sync_scale_ui()
	)

func _build_ui() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.09, 0.11, 0.95)
	sb.corner_radius_top_left = 14; sb.corner_radius_top_right = 14
	sb.corner_radius_bottom_left = 14; sb.corner_radius_bottom_right = 14
	sb.content_margin_left = 18; sb.content_margin_right = 18
	sb.content_margin_top = 14; sb.content_margin_bottom = 14
	add_theme_stylebox_override("panel", sb)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(580, 405)
	add_child(scroll)

	var vbox := VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_theme_constant_override("separation", 10)
	scroll.add_child(vbox)

	var top := HBoxContainer.new()
	var title := Label.new(); title.text = "ตั้งค่าเกม (Cry Far 67)"; title.add_theme_font_size_override("font_size", 22)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var resume := Button.new(); resume.text = "เล่นต่อ"; resume.custom_minimum_size = Vector2(110, 48)
	resume.pressed.connect(func(): EventBus.settings_toggled.emit(false))
	top.add_child(resume)
	vbox.add_child(top)

	# Graphics presets (includes Ultra-Low 0.45x GameHub mode!)
	vbox.add_child(_mk_hdr("คุณภาพกราฟิก (ลดความละเอียด 3D ให้ลื่นแบบ GameHub):"))
	var g_row := HBoxContainer.new()
	for pair in [["ต่ำมาก", "ultra_low"], ["ต่ำ", "low"], ["กลาง", "medium"], ["สูง", "high"], ["อัตโนมัติ", "auto"]]:
		var b := Button.new(); b.text = pair[0]; b.custom_minimum_size = Vector2(98, 46)
		var m: String = pair[1]
		var lbl_s: String = pair[0]
		b.pressed.connect(func():
			Config.set_graphics_mode(m)
			_sync_scale_ui()
			EventBus.toast_message.emit("กราฟิก: " + lbl_s, Color(0.5, 0.9, 1.0))
		)
		g_row.add_child(b)
	vbox.add_child(g_row)

	# Direct 3D Resolution Scale slider (40% - 100%)
	_scale_lbl = _mk_hdr("ความคมชัด 3D (Resolution Scale): 55%")
	vbox.add_child(_scale_lbl)
	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.40; _scale_slider.max_value = 1.00; _scale_slider.step = 0.05
	_scale_slider.custom_minimum_size = Vector2(360, 34)
	_scale_slider.value_changed.connect(func(v):
		Config.set_render_scale_override(v)
		_scale_lbl.text = "ความคมชัด 3D (ลดลง = ลื่นขึ้นมาก): %d%%" % roundi(v * 100.0)
	)
	vbox.add_child(_scale_slider)

	# FPS modes
	vbox.add_child(_mk_hdr("ขีดจำกัดเฟรมเรต (FPS Cap):"))
	var f_row := HBoxContainer.new()
	for fm in ["30", "45", "60", "auto", "uncapped"]:
		var b := Button.new(); b.text = "ไม่จำกัด" if fm == "uncapped" else fm; b.custom_minimum_size = Vector2(96, 46)
		var mode_s := fm
		b.pressed.connect(func():
			Config.set_fps_mode(mode_s)
			EventBus.toast_message.emit("FPS: " + b.text, Color(0.5, 0.9, 1.0))
		)
		f_row.add_child(b)
	vbox.add_child(f_row)

	# Screen orientation
	vbox.add_child(_mk_hdr("การหมุนหน้าจอแนวนอน:"))
	var o_row := HBoxContainer.new()
	for op in [["หมุนได้ 2 ด้าน", 4], ["ล็อกซ้าย", 0], ["ล็อกขวา", 2]]:
		var b := Button.new(); b.text = op[0]; b.custom_minimum_size = Vector2(145, 46)
		var om: int = op[1]
		b.pressed.connect(func(): Config.set_orientation_mode(om))
		o_row.add_child(b)
	vbox.add_child(o_row)

	# Sensitivity slider
	vbox.add_child(_mk_hdr("ความไวกล้อง:"))
	var sens := HSlider.new(); sens.min_value = 0.4; sens.max_value = 2.4; sens.step = 0.05; sens.value = Config.camera_sensitivity
	sens.custom_minimum_size = Vector2(360, 34)
	sens.value_changed.connect(func(v): Config.set_sensitivity(v))
	vbox.add_child(sens)

	# Audio sliders
	vbox.add_child(_mk_hdr("เสียงรวม / บรรยากาศ / เอฟเฟกต์:"))
	for bus in [["เสียงรวม", "master"], ["บรรยากาศ", "music"], ["เอฟเฟกต์", "sfx"]]:
		var row := HBoxContainer.new()
		var lb := Label.new(); lb.text = bus[0]; lb.custom_minimum_size = Vector2(140, 30)
		var sl := HSlider.new(); sl.min_value = 0.0; sl.max_value = 1.0; sl.step = 0.05; sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.value = Config.master_vol if bus[1] == "master" else (Config.music_vol if bus[1] == "music" else Config.sfx_vol)
		var key: String = bus[1]
		sl.value_changed.connect(func(v):
			if key == "master":
				Config.set_volumes(v, Config.music_vol, Config.sfx_vol)
			elif key == "music":
				Config.set_volumes(Config.master_vol, v, Config.sfx_vol)
			else:
				Config.set_volumes(Config.master_vol, Config.music_vol, v)
		)
		row.add_child(lb); row.add_child(sl)
		vbox.add_child(row)

	# Bottom utility buttons
	var util := HBoxContainer.new()
	var gore := CheckButton.new(); gore.text = "เอฟเฟกต์เลือด"; gore.button_pressed = Config.gore_enabled
	gore.toggled.connect(func(on): Config.set_gore(on))
	util.add_child(gore)

	var bench := Button.new(); bench.text = "วัดประสิทธิภาพ 30 วิ"; bench.custom_minimum_size = Vector2(180, 48)
	bench.pressed.connect(func():
		EventBus.settings_toggled.emit(false)
		Perf.start_benchmark()
	)
	util.add_child(bench)

	var rst := Button.new(); rst.text = "ค่าเริ่มต้น"; rst.custom_minimum_size = Vector2(115, 48)
	rst.pressed.connect(func():
		Config.reset_defaults()
		_sync_scale_ui()
	)
	util.add_child(rst)

	var clr := Button.new(); clr.text = "ล้างเซฟ"; clr.custom_minimum_size = Vector2(100, 48)
	clr.pressed.connect(func(): SaveSystem.clear_save())
	util.add_child(clr)
	vbox.add_child(util)

	_sync_scale_ui()

func _sync_scale_ui() -> void:
	if not _scale_slider or not _scale_lbl:
		return
	var s := Config.get_effective_render_scale()
	_scale_slider.set_value_no_signal(s)
	_scale_lbl.text = "ความคมชัด 3D (ลดลง = ลื่นขึ้นมาก): %d%%" % roundi(s * 100.0)

func _mk_hdr(txt: String) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 16)
	l.modulate = Color(0.82, 0.9, 0.98)
	return l
