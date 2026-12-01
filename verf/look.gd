class_name Look
extends CanvasLayer

const RESTYLE_KEYS := ["inner", "neon", "shell", "face", "cue", "fog", "width"]
const PANEL_W := 326.0

var panel: PanelContainer
var chips: Dictionary = {}
var sliders: Dictionary = {}
var frac := 0.0

var mode_btn: Button
var hint: Label
var diag: Label
var scan_rect: TextureRect
var vig_rect: TextureRect
var crt_on := true
var crt_box: CheckBox

var _font: FontVariation
var _mono: SystemFont
var _last_mode := true
var _dirty := false
var _wait := 0.0
var _diag_t := 0.0
var _last_scan := -1.0
var _last_vig := -1.0
var _last_ss := -1.0


func _ready() -> void:
	layer = 8
	_mono = SystemFont.new()
	_mono.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	_font = FontVariation.new()
	_font.base_font = _mono
	_font.spacing_glyph = 1

	scan_rect = TextureRect.new()
	scan_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scan_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scan_rect.stretch_mode = TextureRect.STRETCH_TILE
	scan_rect.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	add_child(scan_rect)

	vig_rect = TextureRect.new()
	vig_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vig_rect.stretch_mode = TextureRect.STRETCH_SCALE
	add_child(vig_rect)
	_rebuild_crt()

	panel = PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -PANEL_W
	panel.offset_right = -10.0
	panel.offset_top = 10.0
	panel.offset_bottom = -10.0
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.020, 0.045, 0.97)
	sb.border_color = Color(Verf.CORE, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", sb)
	add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll.follow_focus = false
	panel.add_child(scroll)
	_style_scrollbar(scroll)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_right", 12)
	mg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(mg)

	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 5)
	mg.add_child(box)

	mode_btn = Button.new()
	mode_btn.custom_minimum_size = Vector2(0, 38)
	mode_btn.focus_mode = Control.FOCUS_NONE
	mode_btn.add_theme_font_override("font", _font)
	mode_btn.add_theme_font_size_override("font_size", 13)
	mode_btn.pressed.connect(_toggle_mode)
	box.add_child(mode_btn)
	_paint_mode_btn()

	box.add_child(_head("ДИАГНОСТИКА", "ПРАВДА"))
	diag = Label.new()
	diag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	diag.custom_minimum_size = Vector2(232, 0)
	diag.add_theme_font_override("font", _font)
	diag.add_theme_font_size_override("font_size", 10)
	diag.add_theme_color_override("font_color", Color(0.85, 0.90, 0.98))
	diag.text = "собираю…"
	box.add_child(diag)

	var erow := HBoxContainer.new()
	erow.add_theme_constant_override("separation", 5)
	box.add_child(erow)
	erow.add_child(_btn("ЭКСТРЕМУМ", _extreme))
	erow.add_child(_btn("СНИМОК", _shot))

	box.add_child(_head("СИГНАЛ", "ПАЛИТРА"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	box.add_child(grid)
	for k in Verf.PAL_ORDER:
		var key := String(k)
		var d: Dictionary = Verf.PALETTES[key]
		var b := Button.new()
		b.tooltip_text = String(d["n"])
		b.custom_minimum_size = Vector2(0, 24)
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bs := StyleBoxFlat.new()
		bs.bg_color = d["core"]
		bs.set_corner_radius_all(6)
		bs.set_border_width_all(2)
		bs.border_color = Color(1, 1, 1, 0.9) if key == Verf.pal else Color(1, 1, 1, 0.10)
		b.add_theme_stylebox_override("normal", bs)
		var bh := bs.duplicate() as StyleBoxFlat
		bh.border_color = Color(1, 1, 1, 0.65)
		b.add_theme_stylebox_override("hover", bh)
		b.add_theme_stylebox_override("pressed", bh)
		b.add_theme_stylebox_override("focus", bh)
		b.pressed.connect(_pick.bind(key))
		grid.add_child(b)
		chips[key] = b

	box.add_child(_head("ЛИНИЯ", "ПИКСЕЛИ"))
	_slider(box, "width", "ТОЛЩИНА px", 0.30, 3.00, 0.02)
	_slider(box, "inner", "ДЕТАЛИ", 0.0, 1.00, 0.01)
	_slider(box, "neon", "ЯРКОСТЬ", 0.05, 3.00, 0.01)

	box.add_child(_head("ПАНЦИРЬ", "ТЕЛО"))
	_slider(box, "shell", "ПЛОТНОСТЬ", 0.10, 1.00, 0.01)
	_slider(box, "face", "СВЕТ ПОЛОС", 0.0, 1.60, 0.01)
	_slider(box, "cue", "ГЛУБИНА", 0.0, 1.00, 0.01)
	_slider(box, "fog", "ДАЛЬ ТУМАНА", 4.0, 40.0, 0.5)

	box.add_child(_head("СВЕЧЕНИЕ", "BLOOM"))
	_slider(box, "bloom", "СИЛА", 0.0, 2.00, 0.01)
	_slider(box, "thresh", "ПОРОГ", 0.05, 1.20, 0.01)

	box.add_child(_head("РАСТР", "НАГРУЗКА"))
	_slider(box, "ss", "СУПЕРСЭМПЛ", 1.00, 2.00, 0.25)

	box.add_child(_head("ЭЛТ", "СЛОЙ"))
	crt_box = CheckBox.new()
	crt_box.text = "ЭЛТ-СЛОЙ ВКЛ"
	crt_box.button_pressed = true
	crt_box.focus_mode = Control.FOCUS_NONE
	crt_box.add_theme_font_override("font", _font)
	crt_box.add_theme_font_size_override("font_size", 11)
	crt_box.add_theme_color_override("font_color", Verf.HOT)
	crt_box.toggled.connect(_crt_toggle)
	box.add_child(crt_box)
	_slider(box, "scan", "СТРОКИ", 0.0, 0.70, 0.01)
	_slider(box, "vig", "ВИНЬЕТКА", 0.0, 1.20, 0.01)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 5)
	box.add_child(row)
	row.add_child(_btn("СБРОС", _reset))
	row.add_child(_btn("СТИЛЬ", _random))

	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(232, 0)
	hint.add_theme_font_override("font", _font)
	hint.add_theme_font_size_override("font_size", 10)
	hint.add_theme_color_override("font_color", Color(0.58, 0.62, 0.72))
	hint.text = "Панцирь статичен, пересобирается только лента. Тринога — 20 Гц."
	box.add_child(hint)

	Verf.push_all()
	_sync()
	_last_mode = Verf.console_mode
	_refresh_diag()


func _rebuild_crt() -> void:
	var s := clampf(float(Verf.P.get("scan", 0.30)), 0.0, 0.9)
	var img := Image.create(1, 3, false, Image.FORMAT_RGBA8)
	img.set_pixel(0, 0, Color(0, 0, 0, s))
	img.set_pixel(0, 1, Color(0, 0, 0, 0))
	img.set_pixel(0, 2, Color(0, 0, 0, 0))
	scan_rect.texture = ImageTexture.create_from_image(img)
	var v := clampf(float(Verf.P.get("vig", 0.55)), 0.0, 1.5)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([
		Color(0, 0, 0, 0),
		Color(0, 0, 0, v * 0.18),
		Color(0, 0, 0, v * 0.80)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.width = 256
	gt.height = 256
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	vig_rect.texture = gt
	_last_scan = s
	_last_vig = v


func _crt_toggle(on: bool) -> void:
	crt_on = on
	crt_box.text = "ЭЛТ-СЛОЙ ВКЛ" if on else "ЭЛТ-СЛОЙ ВЫКЛ"
	scan_rect.visible = on
	vig_rect.visible = on


func _style_scrollbar(scroll: ScrollContainer) -> void:
	var vsb := scroll.get_v_scroll_bar()
	if vsb == null:
		return
	vsb.custom_minimum_size = Vector2(6, 0)
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0)
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(Verf.CORE, 0.45)
	grab.set_corner_radius_all(3)
	var gh := StyleBoxFlat.new()
	gh.bg_color = Color(Verf.HOT, 0.7)
	gh.set_corner_radius_all(3)
	vsb.add_theme_stylebox_override("scroll", track)
	vsb.add_theme_stylebox_override("scroll_focus", track)
	vsb.add_theme_stylebox_override("grabber", grab)
	vsb.add_theme_stylebox_override("grabber_highlight", gh)
	vsb.add_theme_stylebox_override("grabber_pressed", gh)


func _walk(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for c in n.get_children():
		_walk(c, out)


func _refresh_diag() -> void:
	var mis: Array = []
	_walk(get_tree().root, mis)
	var txt := "мешей в сцене: %d\n" % mis.size()
	var found := false
	for m in mis:
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		if mi.name != "RoomMesh" and mi.name != "RoomLines":
			continue
		found = true
		txt += "%s · поверхностей %d\n" % [mi.name, mi.mesh.get_surface_count()]
		for si in mi.mesh.get_surface_count():
			var vc: int = mi.mesh.surface_get_array_len(si)
			var mat := mi.get_active_material(si)
			var mn := "нет"
			var add := false
			if mat is StandardMaterial3D:
				mn = "PLAIN"
				add = (mat as StandardMaterial3D).blend_mode == BaseMaterial3D.BLEND_MODE_ADD
			elif mat is ShaderMaterial:
				mn = "SHADER!"
			txt += "  %d: %d в. · %s%s\n" % [si, vc, mn, " +ADD" if add else ""]
	if not found:
		txt += "RoomMesh НЕ НАЙДЕН\n"
	txt += VerfRoom.stat() + "\n"
	txt += "ядро %.2f px · лента %d\n" % [VerfRoom.px_now(), VerfRoom.updates()]
	txt += "тринога %d · сс %.2f" % [TripodLines.updates(), float(Verf.P.get("ss", 2.0))]
	diag.text = txt


func _extreme() -> void:
	Verf.P["width"] = 2.4
	Verf.P["neon"] = 2.0
	Verf.P["inner"] = 1.0
	Verf.P["shell"] = 0.35
	Verf.P["cue"] = 0.0
	Verf.push_all()
	_sync()
	VerfRoom.restyle()
	_refresh_diag()
	hint.text = "Экстремум: 3.8 px, яркость 2, детали 1."


func _shot() -> void:
	var img := get_viewport().get_texture().get_image()
	if img == null:
		hint.text = "Снимок не удался."
		return
	var path := "user://verf_%d.png" % Time.get_ticks_msec()
	if img.save_png(path) != OK:
		hint.text = "Снимок не записан."
		return
	var real := ProjectSettings.globalize_path(path)
	print("[ВЕРФЬ] снимок: ", real)
	hint.text = "Снимок: " + real


func _toggle_mode() -> void:
	Verf.set_console(not Verf.console_mode)
	_paint_mode_btn()


func _paint_mode_btn() -> void:
	var on := Verf.console_mode
	mode_btn.text = "▶ ИГРАТЬ · TAB" if on else "⚙ ПУЛЬТ · TAB"
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(9)
	sb.set_border_width_all(1)
	if on:
		sb.bg_color = Verf.CORE
		sb.border_color = Verf.HOT
	else:
		sb.bg_color = Color(0.12, 0.06, 0.14, 0.98)
		sb.border_color = Color(Verf.CORE, 0.6)
	mode_btn.add_theme_stylebox_override("normal", sb)
	var hh := sb.duplicate() as StyleBoxFlat
	hh.bg_color = Verf.HOT if on else Color(0.22, 0.09, 0.20, 0.98)
	mode_btn.add_theme_stylebox_override("hover", hh)
	mode_btn.add_theme_stylebox_override("pressed", hh)
	mode_btn.add_theme_stylebox_override("focus", hh)
	mode_btn.add_theme_color_override("font_color",
		Color(0.07, 0.02, 0.05) if on else Verf.HOT)


func _head(a: String, b: String) -> Control:
	var w := HBoxContainer.new()
	w.add_theme_constant_override("separation", 6)
	var l := Label.new()
	l.text = a
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(0.56, 0.60, 0.70))
	w.add_child(l)
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	w.add_child(line)
	var r := Label.new()
	r.text = b
	r.add_theme_font_override("font", _font)
	r.add_theme_font_size_override("font_size", 10)
	r.add_theme_color_override("font_color", Verf.CORE)
	w.add_child(r)
	return w


func _slider(parent: Node, key: String, label: String, lo: float, hi: float, stp: float) -> void:
	if not Verf.P.has(key):
		return
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	parent.add_child(row)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 4)
	row.add_child(top)
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(0.70, 0.74, 0.82))
	top.add_child(l)
	var val := Label.new()
	val.custom_minimum_size = Vector2(44, 0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_font_override("font", _font)
	val.add_theme_font_size_override("font_size", 11)
	val.add_theme_color_override("font_color", Verf.HOT)
	top.add_child(val)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = stp
	s.value = float(Verf.P[key])
	s.custom_minimum_size = Vector2(0, 16)
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.30, 0.33, 0.40, 0.35)
	track.set_corner_radius_all(3)
	track.content_margin_top = 3.0
	track.content_margin_bottom = 3.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(Verf.CORE, 0.85)
	fill.set_corner_radius_all(3)
	s.add_theme_stylebox_override("slider", track)
	s.add_theme_stylebox_override("grabber_area", fill)
	s.add_theme_stylebox_override("grabber_area_highlight", fill)
	s.add_theme_icon_override("grabber", _dot(Verf.HOT))
	s.add_theme_icon_override("grabber_highlight", _dot(Color(1, 1, 1)))
	s.value_changed.connect(_on_slide.bind(key, val))
	row.add_child(s)
	sliders[key] = {"s": s, "v": val}
	val.text = "%.2f" % s.value


func _dot(c: Color) -> Texture2D:
	var g := Gradient.new()
	g.colors = PackedColorArray([c, c])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.width = 12
	t.height = 12
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	return t


func _btn(text: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 28)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Verf.HOT)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.05, 0.12, 0.95)
	sb.border_color = Color(Verf.CORE, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", sb)
	var hh := sb.duplicate() as StyleBoxFlat
	hh.bg_color = Color(0.20, 0.07, 0.16, 0.98)
	hh.border_color = Verf.HOT
	b.add_theme_stylebox_override("hover", hh)
	b.add_theme_stylebox_override("pressed", hh)
	b.add_theme_stylebox_override("focus", hh)
	b.pressed.connect(fn)
	return b


func _on_slide(v: float, key: String, val: Label) -> void:
	Verf.P[key] = v
	val.text = "%.2f" % v
	Verf.push_all()
	if RESTYLE_KEYS.has(key):
		_dirty = true
		_wait = 0.0


func _pick(k: String) -> void:
	Verf.set_palette(k)
	_recolor()
	VerfRoom.restyle()
	if Verf.dress_root != null:
		Verf.dress(Verf.dress_root)
	_refresh_diag()


func _reset() -> void:
	Verf.reset_params()
	Verf.set_palette("carmin")
	crt_box.button_pressed = true
	_crt_toggle(true)
	_sync()
	_recolor()
	_rebuild_crt()
	VerfRoom.restyle()
	if Verf.dress_root != null:
		Verf.dress(Verf.dress_root)
	_refresh_diag()
	hint.text = "Сброшено: 1.6 px, яркость 1.15, детали 0.59, сс 2.0."


func _random() -> void:
	var keys: Array = Verf.PAL_ORDER
	Verf.set_palette(String(keys[randi() % keys.size()]))
	Verf.P["width"] = randf_range(0.7, 1.6)
	Verf.P["inner"] = randf_range(0.35, 0.85)
	Verf.P["shell"] = randf_range(0.55, 0.95)
	Verf.P["cue"] = randf_range(0.25, 0.75)
	Verf.push_all()
	_sync()
	_recolor()
	VerfRoom.restyle()
	if Verf.dress_root != null:
		Verf.dress(Verf.dress_root)
	_refresh_diag()


func _sync() -> void:
	for k in sliders.keys():
		var d: Dictionary = sliders[k]
		var s: HSlider = d["s"]
		var lbl: Label = d["v"]
		var v := float(Verf.P[k])
		s.set_value_no_signal(v)
		lbl.text = "%.2f" % v


func _recolor() -> void:
	for k in chips.keys():
		var b: Button = chips[k]
		var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
		if sb:
			sb.border_color = Color(1, 1, 1, 0.9) if String(k) == Verf.pal else Color(1, 1, 1, 0.10)
	var pb := panel.get_theme_stylebox("panel") as StyleBoxFlat
	if pb:
		pb.border_color = Color(Verf.CORE, 0.42)
	for k in sliders.keys():
		var d: Dictionary = sliders[k]
		var s: HSlider = d["s"]
		var f := s.get_theme_stylebox("grabber_area") as StyleBoxFlat
		if f:
			f.bg_color = Color(Verf.CORE, 0.85)
		s.add_theme_icon_override("grabber", _dot(Verf.HOT))
	_paint_mode_btn()


func _process(delta: float) -> void:
	var vp := get_viewport()
	var sz := vp.get_visible_rect().size
	Verf.set_viewport(sz)
	VerfRoom.tick(vp.get_camera_3d(), delta)

	var ss := clampf(float(Verf.P.get("ss", 2.0)), 0.5, 3.0)
	if absf(ss - _last_ss) > 0.001:
		_last_ss = ss
		vp.scaling_3d_scale = ss

	var sc := float(Verf.P.get("scan", 0.30))
	var vg := float(Verf.P.get("vig", 0.55))
	if absf(sc - _last_scan) > 0.001 or absf(vg - _last_vig) > 0.001:
		_rebuild_crt()

	if Verf.console_mode != _last_mode:
		_last_mode = Verf.console_mode
		_paint_mode_btn()

	if _dirty:
		_wait += delta
		if _wait >= 0.10:
			_dirty = false
			_wait = 0.0
			VerfRoom.restyle()
			if Verf.dress_root != null:
				Verf.dress(Verf.dress_root)

	_diag_t += delta
	if _diag_t > 1.0:
		_diag_t = 0.0
		_refresh_diag()

	var want := 0.0
	if panel:
		want = panel.size.x + 22.0
	frac = want / maxf(sz.x, 1.0)
