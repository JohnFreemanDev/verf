extends Node3D

signal exit_requested

const CELL: float = 0.6
const SNAP_RADIUS: float = 3.2
const DRAG_PX: float = 6.0

var boot_error: String = ""

var cam: Camera3D
var yaw: float = 0.72
var pitch: float = 0.62
var dist: float = 14.0
var focus: Vector3 = Vector3()

var layout: VerfLayout
var rooms: Array = []
var room_sockets: Array = []
var room_cells: PackedVector3Array = PackedVector3Array()

var ghost_seed: String = ""
var ghost_entry: Dictionary = {}
var ghost_sockets: Array = []
var ghost_cells: PackedVector3Array = PackedVector3Array()
var ghost_center: Vector3 = Vector3()
var ghost_xf: Transform3D = Transform3D()
var ghost_rot: float = 0.0
var ghost_ok: bool = true
var ghost_snap: String = ""
var ghost_live: bool = false

var sel: int = -1
var cursor: Vector3 = Vector3()
var has_cursor: bool = false

var _drag: int = 0
var _moved: float = 0.0
var _mouse: Vector2 = Vector2()
var _ghost_mi: MeshInstance3D
var _ghost_im: ImmediateMesh
var _ghost_mat: StandardMaterial3D
var _font: FontVariation
var _ui: Control
var _stat: Label
var _hint: Label
var _libbox: VBoxContainer
var _placebox: VBoxContainer
var _hud: Label

func _ready() -> void:
	name = "Editor"
	Verf.reset_runtime()
	VerfRoom.current = null

	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_2X
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = clampf(float(Verf.P.get("ss", 2.0)), 0.5, 3.0)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.glow_enabled = false
	Verf.env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	Verf.push_all()

	cam = Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.05
	cam.far = 400.0
	add_child(cam)
	cam.current = true

	_ghost_mat = Verf.plain(true)
	_ghost_im = ImmediateMesh.new()
	_ghost_mi = MeshInstance3D.new()
	_ghost_mi.name = "Ghost"
	_ghost_mi.mesh = _ghost_im
	_ghost_mi.material_override = _ghost_mat
	_ghost_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 60, 800))
	add_child(_ghost_mi)

	layout = VerfLayout.new()

	var lib := VerfLibrary.load_lib()
	if not bool(lib["ok"]):
		boot_error = "Библиотека не открылась: " + String(lib["why"]) + "\nПоложи rooms.library.json в res://data/"
		return

	_build_ui()

	if layout.load_file():
		for i in layout.items.size():
			var it: Dictionary = layout.items[i]
			_spawn(String(it["seed"]), VerfLayout.xf_of(it), false)
		_reindex()
	_refresh()
	_frame_all()

func _process(delta: float) -> void:
	if cam == null:
		return
	Verf.set_viewport(get_viewport().get_visible_rect().size)
	var cp := cos(pitch)
	var dir := Vector3(sin(yaw) * cp, sin(pitch), cos(yaw) * cp)
	cam.global_position = focus + dir * dist
	cam.look_at(focus, Vector3(0.0, 1.0, 0.0))
	_mouse = get_viewport().get_mouse_position()
	_update_cursor()
	for r in rooms:
		if is_instance_valid(r):
			r.tick_lines(cam, delta)
	_update_ghost()
	_redraw()

func _update_cursor() -> void:
	has_cursor = false
	if cam == null:
		return
	var o := cam.project_ray_origin(_mouse)
	var n := cam.project_ray_normal(_mouse)
	if absf(n.y) < 1e-4:
		return
	var t := -o.y / n.y
	if t <= 0.0 or t > 600.0:
		return
	cursor = o + n * t
	has_cursor = true

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag != 0:
			_moved += mm.relative.length()
			if _drag == 1:
				yaw -= mm.relative.x * 0.006
				pitch = clampf(pitch + mm.relative.y * 0.005, -0.15, 1.45)
			else:
				var k := dist * 0.0016
				focus.x -= cos(yaw) * mm.relative.x * k
				focus.z += sin(yaw) * mm.relative.x * k
				focus.x += sin(yaw) * mm.relative.y * k
				focus.z += cos(yaw) * mm.relative.y * k
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			dist = clampf(dist * 0.9, 1.0, 160.0)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			dist = clampf(dist * 1.1, 1.0, 160.0)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_drag = 1
				_moved = 0.0
			else:
				var was := _moved
				_drag = 0
				if was < DRAG_PX:
					_click()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_drag = 2
				_moved = 0.0
			else:
				var was2 := _moved
				_drag = 0
				if was2 < DRAG_PX:
					_cancel()
			return
	if event is InputEventKey and event.pressed and not event.echo:
		var kk := event as InputEventKey
		if kk.ctrl_pressed and kk.physical_keycode == KEY_S:
			_save()
			get_viewport().set_input_as_handled()
			return
		match kk.physical_keycode:
			KEY_R:
				ghost_rot += PI * 0.5
				ghost_snap = ""
			KEY_Q:
				_cancel()
			KEY_DELETE, KEY_X:
				_remove_sel()
			KEY_F:
				_frame_all()
			KEY_TAB:
				if _ui:
					_ui.visible = not _ui.visible
				get_viewport().set_input_as_handled()

func _cells_of_item(i: int) -> PackedVector3Array:
	if i < 0 or i >= layout.items.size():
		return PackedVector3Array()
	var sd := String(layout.items[i]["seed"])
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	return VerfLayout.cells_xf(VerfLibrary.cells_of(e), VerfLayout.xf_of(layout.items[i]))

func _click() -> void:
	if ghost_live and ghost_seed != "":
		_place()
		return
	var best := -1
	var bd := 0.45
	for i in rooms.size():
		for c in _cells_of_item(i):
			var d := Vector2(c.x - cursor.x, c.z - cursor.z).length()
			if d < bd:
				bd = d
				best = i
	sel = best
	_refresh()

func _cancel() -> void:
	if ghost_live:
		ghost_live = false
		ghost_seed = ""
		ghost_snap = ""
	else:
		sel = -1
	_refresh()

func _pick(sd: String) -> void:
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	if e.is_empty():
		return
	ghost_seed = sd
	ghost_entry = e
	ghost_sockets = VerfLibrary.sockets_of(e)
	ghost_cells = VerfLibrary.cells_of(e)
	ghost_center = VerfLibrary.center_of(e)
	ghost_rot = 0.0
	ghost_live = true
	sel = -1
	_refresh()

func _occupied(a: Vector3, skip_room: int) -> bool:
	for j in room_sockets.size():
		if j == skip_room:
			continue
		var arr: Array = room_sockets[j]
		for s in arr:
			if a.distance_to(s["center"]) < 0.08:
				return true
	return false

func _update_ghost() -> void:
	if not ghost_live or ghost_seed == "":
		return
	if not has_cursor:
		ghost_ok = false
		return
	var best_xf := Transform3D()
	var best_score := 1e18
	var best_desc := ""
	var found := false
	for i in room_sockets.size():
		var arr: Array = room_sockets[i]
		for ai in arr.size():
			var a: Dictionary = arr[ai]
			var ac: Vector3 = a["center"]
			if Vector2(ac.x - cursor.x, ac.z - cursor.z).length() > SNAP_RADIUS:
				continue
			if _occupied(ac, i):
				continue
			for b in ghost_sockets:
				var xf := VerfLayout.snap(ac, a["n"], b["center"], b["n"])
				var c := xf * ghost_center
				var score := Vector2(c.x - cursor.x, c.z - cursor.z).length()
				if score < best_score:
					best_score = score
					best_xf = xf
					best_desc = "%s:%s → %s" % [String(layout.items[i]["seed"]), String(a["d"]), String(b["d"])]
					found = true
	if found:
		ghost_xf = best_xf
		ghost_snap = best_desc
	else:
		var gx := roundf(cursor.x / CELL) * CELL
		var gz := roundf(cursor.z / CELL) * CELL
		ghost_xf = Transform3D(Basis(Vector3(0.0, 1.0, 0.0), ghost_rot), Vector3(gx, 0.0, gz))
		ghost_snap = ""
	var cand := VerfLayout.cells_xf(ghost_cells, ghost_xf)
	ghost_ok = not VerfLayout.overlaps(cand, room_cells)

func _place() -> void:
	if not ghost_ok:
		return
	if _spawn(ghost_seed, ghost_xf, true):
		_reindex()
		_refresh()

func _spawn(sd: String, xf: Transform3D, announce: bool) -> bool:
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	if e.is_empty():
		return false
	var inst := VerfRoom.new()
	var r := inst.load_mesh(String(e["path"]))
	if not bool(r["ok"]):
		push_warning("[ВЕРФЬ] отсек не собрался: " + String(r["why"]))
		return false
	add_child(inst)
	inst.name = "Room_" + sd
	inst.transform = xf
	rooms.append(inst)
	layout.add(sd, xf.origin, xf.basis.get_euler().y)
	if announce:
		VerfRoom.current = inst
	return true

func _reindex() -> void:
	room_sockets = []
	room_cells = PackedVector3Array()
	for i in rooms.size():
		var inst: VerfRoom = rooms[i]
		var arr: Array = []
		for s in inst.sockets():
			var d: Dictionary = s.duplicate()
			d["center"] = inst.transform * s["center"]
			d["n"] = (inst.transform.basis * s["n"]).normalized()
			d["u"] = (inst.transform.basis * s["u"]).normalized()
			d["v"] = (inst.transform.basis * s["v"]).normalized()
			arr.append(d)
		room_sockets.append(arr)
		for c in inst.cells_world():
			room_cells.append(inst.transform * c)

func _remove_sel() -> void:
	if sel < 0 or sel >= rooms.size():
		return
	var inst: Node = rooms[sel]
	rooms.remove_at(sel)
	layout.remove_at(sel)
	if is_instance_valid(inst):
		inst.queue_free()
	sel = -1
	_reindex()
	_refresh()

func _clear_all() -> void:
	for r in rooms:
		if is_instance_valid(r):
			r.queue_free()
	rooms = []
	layout.clear()
	sel = -1
	_reindex()
	_refresh()

func _save() -> void:
	if layout.save():
		_hint.text = "раскладка сохранена · res://data/layout.json"
	else:
		_hint.text = "не удалось записать layout.json"

func _reload() -> void:
	_clear_all()
	if layout.load_file():
		for i in layout.items.size():
			var it: Dictionary = layout.items[i]
			_spawn(String(it["seed"]), VerfLayout.xf_of(it), false)
		_reindex()
	_frame_all()
	_refresh()

func _frame_all() -> void:
	if room_cells.is_empty():
		focus = Vector3()
		dist = 14.0
		return
	var mn := Vector3(1e18, 1e18, 1e18)
	var mx := Vector3(-1e18, -1e18, -1e18)
	for c in room_cells:
		mn.x = minf(mn.x, c.x)
		mn.z = minf(mn.z, c.z)
		mx.x = maxf(mx.x, c.x)
		mx.z = maxf(mx.z, c.z)
	focus = Vector3((mn.x + mx.x) * 0.5, 1.0, (mn.z + mx.z) * 0.5)
	dist = clampf(maxf(mx.x - mn.x, mx.z - mn.z) * 1.5 + 4.0, 5.0, 160.0)

func _restyle_all() -> void:
	for r in rooms:
		if is_instance_valid(r):
			r.rebuild()

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	_ghost_im.surface_add_vertex(a)
	_ghost_im.surface_add_vertex(b)
	_ghost_im.surface_add_vertex(b)
	_ghost_im.surface_add_vertex(c)
	_ghost_im.surface_add_vertex(c)
	_ghost_im.surface_add_vertex(d)
	_ghost_im.surface_add_vertex(d)
	_ghost_im.surface_add_vertex(a)

func _box(mn: Vector3, mx: Vector3) -> void:
	var p: Array = [
		Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z),
		Vector3(mx.x, mn.y, mx.z), Vector3(mn.x, mn.y, mx.z),
		Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z),
		Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z)]
	var es: Array = [[0,1],[1,2],[2,3],[3,0],[4,5],[5,6],[6,7],[7,4],[0,4],[1,5],[2,6],[3,7]]
	for e in es:
		_ghost_im.surface_add_vertex(p[int(e[0])])
		_ghost_im.surface_add_vertex(p[int(e[1])])

func _cells(cells: PackedVector3Array, col: Color, y: float) -> void:
	_ghost_im.surface_set_color(col)
	var h := CELL * 0.5
	for c in cells:
		_quad(Vector3(c.x - h, c.y + y, c.z - h), Vector3(c.x + h, c.y + y, c.z - h),
			Vector3(c.x + h, c.y + y, c.z + h), Vector3(c.x - h, c.y + y, c.z + h))

func _ports(arr: Array, xf: Transform3D, col: Color) -> void:
	_ghost_im.surface_set_color(col)
	for s in arr:
		var c: Vector3 = xf * s["center"]
		var u: Vector3 = (xf.basis * s["u"]).normalized() * float(s["bw"])
		var v: Vector3 = (xf.basis * s["v"]).normalized() * float(s["bh"])
		_quad(c - u - v, c + u - v, c + u + v, c - u + v)
		var n: Vector3 = (xf.basis * s["n"]).normalized() * 0.35
		_ghost_im.surface_add_vertex(c)
		_ghost_im.surface_add_vertex(c + n)

func _redraw() -> void:
	_ghost_im.clear_surfaces()
	if ghost_live and ghost_seed != "" and has_cursor:
		var base: Color = Verf.CORE if ghost_ok else Color(1.0, 0.25, 0.3)
		var hotc: Color = Verf.HOT if ghost_ok else Color(1.0, 0.5, 0.5)
		_ghost_im.surface_begin(Mesh.PRIMITIVE_LINES)
		_cells(VerfLayout.cells_xf(ghost_cells, ghost_xf), Color(base.r * 0.5, base.g * 0.5, base.b * 0.5, 1.0), 0.02)
		_ghost_im.surface_set_color(base)
		var bmin: Vector3 = ghost_entry["bmin"]
		var bmax: Vector3 = ghost_entry["bmax"]
		_box(ghost_xf * bmin, ghost_xf * bmax)
		_ports(ghost_sockets, ghost_xf, hotc)
		_ghost_im.surface_end()
		return
	if sel >= 0 and sel < rooms.size():
		var inst: VerfRoom = rooms[sel]
		_ghost_im.surface_begin(Mesh.PRIMITIVE_LINES)
		_cells(_cells_of_item(sel), Color(0.25, 0.85, 1.0, 1.0), 0.03)
		_ghost_im.surface_end()

func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l

func _button(t: String, fn: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 32)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", Verf.HOT)
	b.pressed.connect(fn)
	return b

func _slider(title: String, key: String, lo: float, hi: float) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var lab := _label(title, 9, Color(0.62, 0.66, 0.75))
	box.add_child(lab)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = float(Verf.P.get(key, lo))
	s.custom_minimum_size = Vector2(0, 18)
	s.value_changed.connect(func(v):
		Verf.P[key] = v
		lab.text = "%s · %.2f" % [title, v]
		_restyle_all())
	box.add_child(s)
	lab.text = "%s · %.2f" % [title, s.value]
	return box

func _build_ui() -> void:
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	_font = FontVariation.new()
	_font.base_font = mono
	_font.spacing_glyph = 1

	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)

	_hud = Label.new()
	_hud.position = Vector2(16, 12)
	_hud.add_theme_font_override("font", _font)
	_hud.add_theme_font_size_override("font_size", 13)
	_hud.add_theme_color_override("font_color", Verf.HOT)
	_hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_hud.add_theme_constant_override("shadow_offset_x", 1)
	_hud.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_hud)

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	panel.offset_left = -336
	panel.offset_top = 10
	panel.offset_bottom = -10
	panel.offset_right = -10
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.043, 0.016, 0.035, 0.95)
	sb.border_color = Verf.CORE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	panel.add_theme_stylebox_override("panel", sb)
	_ui.add_child(panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	col.add_child(_label("РЕДАКТОР ОТСЕКОВ", 15, Verf.HOT))
	_stat = _label("", 11, Verf.CORE)
	_stat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_stat)

	col.add_child(_label("ПАЛИТРА", 10, Color(0.62, 0.66, 0.75)))
	var pal := HBoxContainer.new()
	pal.add_theme_constant_override("separation", 4)
	for k in Verf.PAL_ORDER:
		var kk := String(k)
		var b := Button.new()
		b.custom_minimum_size = Vector2(0, 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_override("font", _font)
		b.add_theme_font_size_override("font_size", 8)
		var d: Dictionary = Verf.PALETTES[kk]
		b.text = String(d["n"]).substr(0, 3)
		b.add_theme_color_override("font_color", d["core"])
		b.pressed.connect(func():
			Verf.set_palette(kk)
			_restyle_all()
			_refresh())
		pal.add_child(b)
	col.add_child(pal)

	col.add_child(_slider("ТОЛЩИНА", "width", 0.3, 3.0))
	col.add_child(_slider("ЯРКОСТЬ", "neon", 0.2, 3.0))

	col.add_child(_label("БИБЛИОТЕКА · " + VerfLibrary.info, 10, Color(0.62, 0.66, 0.75)))
	_libbox = VBoxContainer.new()
	_libbox.add_theme_constant_override("separation", 5)
	col.add_child(_libbox)

	col.add_child(_label("ПОСТАВЛЕНО", 10, Color(0.62, 0.66, 0.75)))
	_placebox = VBoxContainer.new()
	_placebox.add_theme_constant_override("separation", 5)
	col.add_child(_placebox)

	var acts := VBoxContainer.new()
	acts.add_theme_constant_override("separation", 5)
	acts.add_child(_button("СОХРАНИТЬ · CTRL+S", func(): _save()))
	acts.add_child(_button("ПЕРЕЧИТАТЬ РАСКЛАДКУ", func(): _reload()))
	acts.add_child(_button("ОЧИСТИТЬ СЦЕНУ", func(): _clear_all()))
	acts.add_child(_button("В МЕНЮ", func(): exit_requested.emit()))
	col.add_child(acts)

	_hint = _label("ЛКМ — поставить · тяни — обзор · ПКМ — панорама\nR — поворот · Q — отмена · X — удалить · F — кадр · TAB — панель", 10, Color(0.55, 0.6, 0.7))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_hint)

	for e in VerfLibrary.entries:
		var ee: Dictionary = e
		var sd := String(ee["seed"])
		var b2 := Button.new()
		b2.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b2.custom_minimum_size = Vector2(0, 44)
		b2.add_theme_font_override("font", _font)
		b2.add_theme_font_size_override("font_size", 10)
		b2.add_theme_color_override("font_color", Verf.HOT)
		var dm: Vector3i = ee["dims"]
		b2.text = "%s · %s\n%d×%d×%d кл · портов %d · %s" % [
			String(ee["name"]), sd, dm.x, dm.y, dm.z, int(ee["ports"]), String(ee["cls"])]
		b2.pressed.connect(func(): _pick(sd))
		_libbox.add_child(b2)

func _refresh() -> void:
	if _stat == null:
		return
	var free_ports := 0
	for i in room_sockets.size():
		for s in room_sockets[i]:
			if not _occupied(s["center"], i):
				free_ports += 1
	_stat.text = "отсеков %d · клеток %d · свободных портов %d" % [rooms.size(), room_cells.size(), free_ports]
	if _hud:
		var mode := "ОБЗОР"
		if ghost_live:
			mode = "ПРИЗРАК " + ghost_seed + (" · СТЫК " + ghost_snap if ghost_snap != "" else " · СВОБОДНО")
			if not ghost_ok:
				mode += " · ПЕРЕСЕЧЕНИЕ"
		elif sel >= 0:
			mode = "ВЫБРАН " + String(layout.items[sel]["seed"])
		_hud.text = "РЕДАКТОР · " + mode
	for c in _placebox.get_children():
		c.queue_free()
	if layout.items.is_empty():
		_placebox.add_child(_label("пусто · выбери отсек слева", 10, Color(0.5, 0.55, 0.65)))
	else:
		for i in layout.items.size():
			var idx := i
			var it: Dictionary = layout.items[i]
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var b := _button(String(it["seed"]), func():
				sel = idx
				_refresh())
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if i == sel:
				b.add_theme_color_override("font_color", Verf.CORE)
			row.add_child(b)
			var x := _button("✕", func():
				sel = idx
				_remove_sel())
			x.custom_minimum_size = Vector2(32, 32)
			row.add_child(x)
			_placebox.add_child(row)
