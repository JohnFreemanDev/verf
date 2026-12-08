extends Node3D

signal exit_requested

const CELL: float = 0.6
const SNAP_RADIUS: float = 3.2
const DRAG_PX: float = 6.0
const PICK_R: float = 0.45
const CACHE_FILE: String = "user://verf_room_cache.res"
const SPARE_MAX: int = 6
const FIT_TOL: float = 0.3
const MODE_NAMES: Array = ["ПАНЦИРЬ", "ТЕЛО", "КАРКАС"]
const LOOK_KEYS: Array = ["width", "glow", "cue", "inner", "shell", "glass", "neon"]
const LOOK_DEF: Dictionary = {"width": 1.25, "glow": 0.68, "cue": 0.52, "inner": 0.52, "shell": 0.80, "glass": 0.45, "neon": 1.15}
const HULL_KEYS: Array = ["tone_gain", "tone_lift", "gamma_out"]
const HULL_DEF: Dictionary = {"tone_gain": 1.0, "tone_lift": 0.0, "gamma_out": 1.0}
const HELP: String = "ЛКМ — поставить / выбрать · тяни — обзор · ПКМ — панорама\nколесо — масштаб (или листать стыки) · 1 2 3 — изо / фас / план\nM — режим · G — сетка · C — клетки · V — внутрь\nSPACE — мышь/обзор внутри · D — отстыковка\nR — следующий стык · T — автостык · Q — отмена / вернуть\nX — удалить · F — к выбранному · H — вписать всё\nCtrl+Z — отменить · Ctrl+S — сохранить · TAB — панель\nEsc — выход с подтверждением"

var boot_error: String = ""

var cam: Camera3D
var yaw: float = 0.72
var pitch: float = 0.62
var dist: float = 14.0
var focus: Vector3 = Vector3()

var layout: VerfLayout
var placed: Array = []
var _uid: int = 0
var _spare: Dictionary = {}
var room_sockets: Array = []
var room_cells: PackedVector3Array = PackedVector3Array()
var _undo: Array = []
var _dirty: bool = false

var ghost_seed: String = ""
var ghost_entry: Dictionary = {}
var ghost_sockets: Array = []
var ghost_cells: PackedVector3Array = PackedVector3Array()
var ghost_center: Vector3 = Vector3()
var ghost_bmin: Vector3 = Vector3()
var ghost_bmax: Vector3 = Vector3()
var ghost_xf: Transform3D = Transform3D()
var ghost_rot: float = 0.0
var ghost_ok: bool = true
var ghost_snap: String = ""
var ghost_live: bool = false

var snap_list: Array = []
var snap_ix: int = -1
var snap_sig: String = ""
var snap_match: bool = true
var snap_blocked: int = 0
var snap_gap: float = 0.6
var collars_on: bool = true
var joints: Array = []
var _cells_hash: Dictionary = {}
var bloom_val: float = 0.0
var bloom_thr: float = 0.60
var grid_lift: float = 0.006
var grid_bias: float = 0.002
var rib_on: bool = true
var rib_width: float = 1.6
var rib_inner: float = 0.55
var rib_dist: float = 60.0
var rib_cap: int = 5000
var _rib_mi: MeshInstance3D
var _rib_im: ImmediateMesh
var _rib_mat: StandardMaterial3D
var _rib_cam: Vector3 = Vector3(1e9, 1e9, 1e9)
var _rib_fwd: Vector3 = Vector3.ZERO
var _rib_fov: float = -1.0
var _rib_sig: String = ""
var _col_hull_mi: MeshInstance3D
var _col_hull_im: ImmediateMesh
var _col_hull_mat: ShaderMaterial
var _col_line_mi: MeshInstance3D
var _col_line_im: ImmediateMesh
var _col_line_mat: StandardMaterial3D

var sel_uid: int = -1
var hover_uid: int = -1
var cursor: Vector3 = Vector3()
var has_cursor: bool = false
var _carry: Dictionary = {}
var detach_arm: bool = false
var _near: float = -1.0

var mode_ix: int = 0
var grid_on: bool = true
var cells_on: bool = false
var look: Dictionary = {}
var hull: Dictionary = {}
var _look_labs: Dictionary = {}

var nav_on: bool = false
var nav_mouse: bool = true
var nav_pos: Vector3 = Vector3()
var nav_yaw: float = 0.0
var nav_pitch: float = 0.0
var nav_eye: float = 1.62
var nav_spd: float = 0.0
var nav_zone: int = 0

var _drag: int = 0
var _moved: float = 0.0
var _mouse: Vector2 = Vector2()
var _ghost_mi: MeshInstance3D
var _ghost_im: ImmediateMesh
var _ghost_mat: StandardMaterial3D
var _ov_mi: MeshInstance3D
var _ov_im: ImmediateMesh
var _ov_mat: StandardMaterial3D
var _grid_mi: MeshInstance3D
var _grid_mat: ShaderMaterial
var _grid_sig: String = ""
var _font: FontVariation
var _ui: Control
var _panel: PanelContainer
var _stat: Label
var _hint: Label
var _hud: Label
var _hud2: Label
var _libbox: VBoxContainer
var _lib_pick: OptionButton
var _lib_search: LineEdit
var _lib_filter: String = ""
var _lib_only: String = ""
var _placebox: VBoxContainer
var _toastbox: VBoxContainer
var _toasts: Array = []
var _mode_row: HBoxContainer
var _tg: Dictionary = {}
var _sb_off: StyleBoxFlat
var _sb_on: StyleBoxFlat
var _sb_off_h: StyleBoxFlat
var _sb_on_h: StyleBoxFlat
var _exit_modal: Control = null
var _exit_text: Label = null

func _mk_add(depth_test: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	m.no_depth_test = not depth_test
	return m

func _ready() -> void:
	name = "Editor"
	Verf.reset_runtime()
	VerfRoom.current = null
	for k in LOOK_KEYS:
		look[k] = float(LOOK_DEF[k])
		Verf.P[k] = look[k]
	for k in HULL_KEYS:
		hull[k] = float(HULL_DEF[k])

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

	_grid_mi = MeshInstance3D.new()
	_grid_mi.name = "Grid"
	_grid_mi.material_override = _grid_mat
	_grid_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grid_mi.custom_aabb = AABB(Vector3(-400, -2, -400), Vector3(800, 8, 800))
	add_child(_grid_mi)

	_ov_mat = _mk_add(false)
	_ov_im = ImmediateMesh.new()
	_ov_mi = MeshInstance3D.new()
	_ov_mi.name = "Overlay"
	_ov_mi.mesh = _ov_im
	_ov_mi.material_override = _ov_mat
	_ov_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ov_mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 60, 800))
	add_child(_ov_mi)

	_ghost_mat = _mk_add(false)
	_ghost_im = ImmediateMesh.new()
	_ghost_mi = MeshInstance3D.new()
	_ghost_mi.name = "Ghost"
	_ghost_mi.mesh = _ghost_im
	_ghost_mi.material_override = _ghost_mat
	_ghost_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_mi.custom_aabb = AABB(Vector3(-400, -20, -400), Vector3(800, 60, 800))
	add_child(_ghost_mi)

	var gsh := Shader.new()
	gsh.code = "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, ambient_light_disabled, specular_disabled, world_vertex_coords;\nuniform float depth_bias = 0.002;\nvoid vertex() {\n\tPOSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(VERTEX, 1.0);\n\tPOSITION.z = max(0.0, POSITION.z - depth_bias * POSITION.w);\n}\nvoid fragment() {\n\tALBEDO = COLOR.rgb;\n\tALPHA = 1.0;\n}\n"
	_grid_mat = ShaderMaterial.new()
	_grid_mat.shader = gsh
	_grid_mat.set_shader_parameter("depth_bias", grid_bias)
	_grid_mi.material_override = _grid_mat

	_rib_mat = _mk_add(true)
	_rib_im = ImmediateMesh.new()
	_rib_mi = MeshInstance3D.new()
	_rib_mi.name = "EvenRibbon"
	_rib_mi.mesh = _rib_im
	_rib_mi.material_override = _rib_mat
	_rib_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rib_mi.custom_aabb = AABB(Vector3(-800, -40, -800), Vector3(1600, 120, 1600))
	add_child(_rib_mi)

	_col_hull_mat = ShaderMaterial.new()
	_col_hull_mat.shader = preload("res://verf/hull.gdshader")
	_col_hull_im = ImmediateMesh.new()
	_col_hull_mi = MeshInstance3D.new()
	_col_hull_mi.name = "CollarHull"
	_col_hull_mi.mesh = _col_hull_im
	_col_hull_mi.material_override = _col_hull_mat
	_col_hull_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_col_hull_mi.custom_aabb = AABB(Vector3(-600, -20, -600), Vector3(1200, 60, 1200))
	add_child(_col_hull_mi)

	_col_line_mat = _mk_add(true)
	_col_line_im = ImmediateMesh.new()
	_col_line_mi = MeshInstance3D.new()
	_col_line_mi.name = "CollarLines"
	_col_line_mi.mesh = _col_line_im
	_col_line_mi.material_override = _col_line_mat
	_col_line_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_col_line_mi.custom_aabb = AABB(Vector3(-600, -20, -600), Vector3(1200, 60, 1200))
	add_child(_col_line_mi)

	layout = VerfLayout.new()

	var lib := VerfLibrary.load_all()
	if not bool(lib["ok"]):
		boot_error = "Библиотека не открылась: " + String(lib["why"]) + "\nПоложи rooms.library.json в res://data/"
		return

	_build_ui()

	if layout.load_file():
		var lowered := _level_deck()
		if lowered > 0:
			_toast("на палубу опущено отсеков: " + str(lowered), 1)
		for i in layout.items.size():
			var it: Dictionary = layout.items[i]
			_spawn(String(it["seed"]), VerfLayout.xf_of(it))
		_reindex()
	_frame_all()
	_build_grid()
	_build_overlay()
	_apply_view()
	_dirty = false
	_refresh()
	_toast("редактор готов · " + VerfLibrary.info, 0)

func _process(delta: float) -> void:
	if cam == null:
		return
	Verf.set_viewport(get_viewport().get_visible_rect().size)
	_mouse = get_viewport().get_mouse_position()
	if Verf.env != null and is_instance_valid(Verf.env):
		var want_glow := bloom_val > 0.001
		if Verf.env.glow_enabled != want_glow or absf(Verf.env.glow_intensity - bloom_val) > 0.001:
			_apply_bloom()
	if nav_on:
		_nav_step(delta)
	else:
		var cp := cos(pitch)
		var dir := Vector3(sin(yaw) * cp, sin(pitch), cos(yaw) * cp)
		cam.global_position = focus + dir * dist
		cam.look_at(focus, Vector3(0.0, 1.0, 0.0))
		_update_cursor()
	hover_uid = -1
	_near = -1.0
	if detach_arm and not ghost_live and has_cursor and not nav_on:
		var r := _pick_rec()
		if not r.is_empty():
			hover_uid = int(r["uid"])
	for p in placed:
		var n: Node = p["node"]
		if is_instance_valid(n):
			(n as VerfRoom).tick_lines(cam, delta)
	if not nav_on:
		_update_ghost()
	_redraw()
	_hud_tick()
	_toast_tick(delta)

func _rec(uid: int) -> Dictionary:
	for p in placed:
		if int(p["uid"]) == uid:
			return p
	return {}

func _clear_box(box: Node) -> void:
	if box == null:
		return
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _hud_tick() -> void:
	if _hud == null:
		return
	var s := "РЕДАКТОР · " + String(MODE_NAMES[mode_ix])
	if nav_on:
		s += " · ВНУТРИ · " + ("ОБЗОР" if nav_mouse else "МЫШЬ")
	elif not _carry.is_empty() or ghost_live:
		s += (" · НЕСУ " if not _carry.is_empty() else " · ПРИЗРАК ") + ghost_seed
		if ghost_snap != "":
			s += " · СТЫК " + ghost_snap
			if snap_list.size() > 1:
				s += " · " + (str(snap_ix + 1) if snap_ix >= 0 else "АВТО") + "/" + str(snap_list.size())
		else:
			s += " · СВОБОДНО"
		if not ghost_ok:
			s += " · ПЕРЕСЕЧЕНИЕ"
	elif detach_arm:
		s += " · ОТСТЫКОВКА"
		var hr := _rec(hover_uid)
		if not hr.is_empty():
			s += " · ВОЗЬМУ " + String(hr["seed"])
	else:
		var sr := _rec(sel_uid)
		if not sr.is_empty():
			s += " · ВЫБРАН " + String(sr["seed"])
	if _dirty:
		s += " · НЕ СОХРАНЕНО"
	_hud.text = s
	if _hud2 == null:
		return
	if nav_on:
		_hud2.text = "X %.1f  Z %.1f  ·  %.1f м/с  ·  отсек %d  ·  SPACE — %s  ·  V — выйти" % [
			nav_pos.x, nav_pos.z, nav_spd, nav_zone, ("мышь" if nav_mouse else "обзор")]
	elif not _carry.is_empty():
		_hud2.text = "тяни · отпусти ЛКМ — поставить · R — другой стык · T — авто · Q — вернуть"
	elif detach_arm:
		var t := "ЛКМ по отсеку — взять и тяни · ПКМ или Q — выйти"
		if hover_uid < 0 and _near >= 0.0:
			t += " · до клетки %.2f м" % _near
		_hud2.text = t
	elif ghost_live:
		_hud2.text = "ЛКМ — поставить · R — другой стык (" + str(snap_list.size()) + ") · T — авто · Q — снять"
	elif sel_uid >= 0:
		_hud2.text = "D — отстыковать · X — удалить · F — камера · Ctrl+Z — отмена"
	else:
		_hud2.text = "ЛКМ — выбрать · тяни — обзор · D — отстыковка · Ctrl+Z — отмена"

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

func _ray_at(y: float) -> Vector3:
	if cam == null:
		return cursor
	var o := cam.project_ray_origin(_mouse)
	var n := cam.project_ray_normal(_mouse)
	if absf(n.y) < 1e-4:
		return cursor
	var t := (y - o.y) / n.y
	if t <= 0.0 or t > 600.0:
		return cursor
	return o + n * t

func _level_deck() -> int:
	var n := 0
	for it in layout.items:
		var d: Dictionary = it
		var p: Vector3 = d["pos"]
		if absf(p.y) > 0.001:
			d["pos"] = Vector3(p.x, 0.0, p.z)
			n += 1
	return n

func _nav_mouse_toggle() -> void:
	if not nav_on:
		_toast("сначала войди внутрь · V", 2)
		return
	nav_mouse = not nav_mouse
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if nav_mouse else Input.MOUSE_MODE_VISIBLE
	_refresh()
	_toast("внутри · " + ("обзор мышью, WASD идти" if nav_mouse else "курсор свободен, WASD идти"), 0)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k0 := event as InputEventKey
		if _exit_modal != null and _exit_modal.visible:
			if k0.physical_keycode == KEY_ESCAPE:
				_exit_show(false)
				get_viewport().set_input_as_handled()
			return
		if k0.physical_keycode == KEY_SPACE and nav_on:
			_nav_mouse_toggle()
			get_viewport().set_input_as_handled()
			return
		if k0.physical_keycode == KEY_TAB:
			if _ui:
				_ui.visible = not _ui.visible
			get_viewport().set_input_as_handled()
			return
		if k0.ctrl_pressed and k0.physical_keycode == KEY_Z:
			_do_undo()
			get_viewport().set_input_as_handled()
			return
		if k0.ctrl_pressed and k0.physical_keycode == KEY_S:
			_save()
			get_viewport().set_input_as_handled()
			return
	if not nav_on or not nav_mouse:
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		nav_yaw -= mm.relative.x * 0.0026
		nav_pitch = clampf(nav_pitch + mm.relative.y * 0.0022, -1.30, 1.30)
		get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if _exit_modal != null and _exit_modal.visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var kk := event as InputEventKey
		match kk.physical_keycode:
			KEY_V:
				_nav_toggle()
				get_viewport().set_input_as_handled()
				return
			KEY_D:
				_detach_toggle()
				get_viewport().set_input_as_handled()
				return
			KEY_R:
				_cycle_snap()
				get_viewport().set_input_as_handled()
				return
			KEY_T:
				_auto_snap()
				get_viewport().set_input_as_handled()
				return
			KEY_Y:
				_match_toggle()
				get_viewport().set_input_as_handled()
				return
			KEY_K:
				_collar_toggle()
				get_viewport().set_input_as_handled()
				return
			KEY_M:
				_set_mode((mode_ix + 1) % MODE_NAMES.size())
				return
			KEY_G:
				_toggle_grid()
				return
			KEY_C:
				_toggle_cells()
				return
			KEY_1:
				_view_preset(0)
				return
			KEY_2:
				_view_preset(1)
				return
			KEY_3:
				_view_preset(2)
				return
			KEY_H:
				_frame_all()
				_toast("кадр по всей раскладке", 0)
				return
			KEY_F:
				_focus_sel()
				return
			KEY_Q:
				if not nav_on:
					_cancel()
				return
			KEY_DELETE, KEY_X:
				if not nav_on:
					_delete_uid(sel_uid)
				return
		return
	if nav_on:
		return
	if event is InputEventMouseMotion:
		var mm2 := event as InputEventMouseMotion
		if _drag != 0:
			_moved += mm2.relative.length()
			if _drag == 1:
				yaw -= mm2.relative.x * 0.006
				pitch = clampf(pitch + mm2.relative.y * 0.005, -0.15, 1.45)
			elif _drag == 2:
				var k := dist * 0.0016
				focus.x -= cos(yaw) * mm2.relative.x * k
				focus.z += sin(yaw) * mm2.relative.x * k
				focus.x -= sin(yaw) * mm2.relative.y * k
				focus.z -= cos(yaw) * mm2.relative.y * k
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if ghost_live and snap_list.size() > 1:
				_cycle_snap()
			else:
				dist = clampf(dist * 0.9, 0.6, 160.0)
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if ghost_live and snap_list.size() > 1:
				_cycle_snap_back()
			else:
				dist = clampf(dist * 1.1, 0.6, 160.0)
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_moved = 0.0
				_drag = 1
				if detach_arm and not ghost_live:
					var r := _pick_rec()
					if not r.is_empty():
						if _detach_rec(r):
							_drag = 3
			else:
				var was := _moved
				var mode := _drag
				_drag = 0
				if mode == 3:
					if was >= DRAG_PX:
						_place()
				elif was < DRAG_PX:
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

func _pick_rec() -> Dictionary:
	if cam == null:
		return {}
	var best: Dictionary = {}
	var bd := PICK_R
	_near = 1e9
	for p in placed:
		var cells: PackedVector3Array = p["cells"]
		if cells.is_empty():
			continue
		var n: Node = p["node"]
		if not is_instance_valid(n):
			continue
		var hit := _ray_at((n as Node3D).transform.origin.y)
		for c in cells:
			var d := Vector2(c.x - hit.x, c.z - hit.z).length()
			if d < _near:
				_near = d
			if d < bd:
				bd = d
				best = p
	if _near > 1e8:
		_near = -1.0
	return best

func _click() -> void:
	if ghost_live and ghost_seed != "":
		_place()
		return
	var r := _pick_rec()
	sel_uid = int(r["uid"]) if not r.is_empty() else -1
	if not r.is_empty():
		_toast("выбран " + String(r["seed"]) + " · D — нести", 0)
	_refresh()

func _push_undo(kind: String, data: Dictionary) -> void:
	data["kind"] = kind
	_undo.append(data)
	while _undo.size() > 40:
		_undo.pop_front()

func _pop_undo(kind: String, sd: String) -> void:
	if _undo.is_empty():
		return
	var u: Dictionary = _undo[_undo.size() - 1]
	if String(u["kind"]) == kind and String(u.get("seed", "")) == sd:
		_undo.pop_back()

func _do_undo() -> void:
	if _undo.is_empty():
		_toast("отменять нечего", 2)
		return
	var u: Dictionary = _undo.pop_back()
	var k := String(u["kind"])
	var sd := String(u.get("seed", ""))
	if k == "place":
		var p := _rec(int(u["uid"]))
		if not p.is_empty():
			_drop(p)
			if sel_uid == int(u["uid"]):
				sel_uid = -1
		_toast("отменена постановка " + sd, 0)
	elif k == "move":
		var p2 := _rec(int(u["uid"]))
		if not p2.is_empty():
			_drop(p2)
		_carry = {}
		ghost_live = false
		ghost_seed = ""
		detach_arm = false
		var back := _spawn(sd, u["xf"])
		if not back.is_empty():
			sel_uid = int(back["uid"])
		_toast("перенос отменён · " + sd + " на прежнем месте", 0)
	elif k == "detach" or k == "delete":
		_carry = {}
		ghost_live = false
		ghost_seed = ""
		detach_arm = false
		var rec := _spawn(sd, u["xf"])
		if not rec.is_empty():
			sel_uid = int(rec["uid"])
		_toast("возвращён " + sd, 0)
	elif k == "clear":
		var list: Array = u["list"]
		for it in list:
			_spawn(String(it["seed"]), it["xf"])
		_toast("восстановлено отсеков: " + str(list.size()), 0)
	_dirty = true
	_reindex()
	_build_grid()
	_build_overlay()
	_apply_view()
	_refresh()

func _carry_restore() -> void:
	if _carry.is_empty():
		return
	var sd := String(_carry["seed"])
	var xf: Transform3D = _carry["xf"]
	var rec := _reuse_carried(xf)
	_carry = {}
	ghost_live = false
	ghost_seed = ""
	ghost_snap = ""
	snap_ix = -1
	snap_list = []
	detach_arm = false
	if rec.is_empty():
		rec = _spawn(sd, xf)
	if not rec.is_empty():
		_pop_undo("detach", sd)
		_reindex()
		_build_grid()
		_build_overlay()
		_apply_view()
		_toast("возвращён на место · " + sd, 0)

func _reuse_carried(xf: Transform3D) -> Dictionary:
	if not _carry.has("rec"):
		return {}
	var p: Dictionary = _carry["rec"]
	if p.is_empty():
		return {}
	var n: Node = p["node"]
	if not is_instance_valid(n):
		return {}
	_refresh_rec(p, xf)
	n.visible = true
	placed.append(p)
	return p

func _detach_toggle() -> void:
	if nav_on:
		_toast("сначала выйди наружу · V", 2)
		return
	if not _carry.is_empty():
		_toast("уже несёшь " + String(_carry["seed"]) + " · отпусти ЛКМ или Q", 2)
		return
	if ghost_live:
		_toast("сначала поставь или сними призрак · Q", 2)
		return
	detach_arm = not detach_arm
	if detach_arm:
		sel_uid = -1
		_toast("отстыковка · возьми отсек ЛКМ и тяни", 1)
	else:
		_toast("отстыковка выключена", 0)
	_refresh()

func _detach_rec(p: Dictionary) -> bool:
	if nav_on or p.is_empty():
		return false
	var sd := String(p["seed"])
	var n: Node = p["node"]
	if not is_instance_valid(n):
		return false
	var xf: Transform3D = (n as Node3D).transform
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	if e.is_empty():
		_toast("семя " + sd + " не найдено в библиотеке", 2)
		return false
	_push_undo("detach", {"seed": sd, "xf": xf})
	var i := placed.find(p)
	if i >= 0:
		placed.remove_at(i)
	n.visible = false
	sel_uid = -1
	hover_uid = -1
	_dirty = true
	_reindex()
	_build_grid()
	_build_overlay()
	ghost_seed = sd
	ghost_entry = e
	ghost_sockets = VerfLibrary.sockets_of(e)
	ghost_cells = VerfLibrary.cells_of(e)
	ghost_center = VerfLibrary.center_of(e)
	ghost_bmin = e["bmin"]
	ghost_bmax = e["bmax"]
	ghost_rot = xf.basis.get_euler().y
	ghost_xf = xf
	ghost_snap = ""
	ghost_ok = true
	ghost_live = true
	snap_ix = -1
	snap_sig = ""
	snap_list = []
	_carry = {"seed": sd, "xf": xf, "rec": p}
	_refresh()
	_toast("взял " + sd + " · R — вариант стыка · Q — вернуть", 1)
	return true

func _detach_uid(uid: int) -> void:
	if not _carry.is_empty():
		_toast("уже несёшь отсек · Q", 2)
		return
	if ghost_live:
		_toast("сначала сними призрак · Q", 2)
		return
	var p := _rec(uid)
	if p.is_empty():
		_toast("этот отсек уже не в сцене", 2)
		_refresh()
		return
	detach_arm = true
	_detach_rec(p)

func _cancel() -> void:
	if not _carry.is_empty():
		_carry_restore()
		_refresh()
		return
	if detach_arm:
		detach_arm = false
		_toast("отстыковка выключена", 0)
		_refresh()
		return
	if ghost_live:
		ghost_live = false
		ghost_seed = ""
		ghost_snap = ""
		snap_ix = -1
		snap_list = []
		_toast("призрак снят", 0)
	else:
		sel_uid = -1
	_refresh()

func _pick(sd: String) -> void:
	if not _carry.is_empty():
		_carry_restore()
	detach_arm = false
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	if e.is_empty():
		return
	ghost_seed = sd
	ghost_entry = e
	ghost_sockets = VerfLibrary.sockets_of(e)
	ghost_cells = VerfLibrary.cells_of(e)
	ghost_center = VerfLibrary.center_of(e)
	ghost_bmin = e["bmin"]
	ghost_bmax = e["bmax"]
	ghost_rot = 0.0
	ghost_live = true
	snap_ix = -1
	snap_sig = ""
	snap_list = []
	sel_uid = -1
	_toast("призрак · " + sd + " · R листает стыки", 0)
	_refresh()

func _occupied(a: Vector3, skip_uid: int) -> bool:
	for p in placed:
		if int(p["uid"]) == skip_uid:
			continue
		var arr: Array = p["sockets"]
		for s in arr:
			var c: Vector3 = s["center"]
			if absf(c.y - a.y) > 0.6:
				continue
			if Vector2(c.x - a.x, c.z - a.z).length() < 0.12:
				return true
	return false

func _cycle_snap() -> void:
	if nav_on:
		return
	if not ghost_live:
		_toast("сначала возьми отсек из библиотеки или отстыкуй · D", 2)
		return
	if snap_list.is_empty():
		ghost_rot += PI * 0.5
		_toast("стыков рядом нет · поворот %.0f°" % fposmod(rad_to_deg(ghost_rot), 360.0), 0)
		return
	var n := snap_list.size()
	snap_ix = (1 if snap_ix < 0 else snap_ix + 1) % n
	_update_ghost()
	_redraw()
	_hud_tick()
	_refresh()
	_toast("стык " + str(snap_ix + 1) + "/" + str(n) + " · " + String(snap_list[snap_ix]["desc"]), 0)

func _cycle_snap_back() -> void:
	if nav_on or not ghost_live or snap_list.is_empty():
		return
	var n := snap_list.size()
	snap_ix = (n - 1 if snap_ix < 0 else snap_ix - 1 + n) % n
	_update_ghost()
	_redraw()
	_hud_tick()
	_refresh()
	_toast("стык " + str(snap_ix + 1) + "/" + str(n) + " · " + String(snap_list[snap_ix]["desc"]), 0)

func _auto_snap() -> void:
	if not ghost_live:
		_toast("призрака нет — листать нечего", 2)
		return
	snap_ix = -1
	_update_ghost()
	_redraw()
	_hud_tick()
	_refresh()
	_toast("стык снова выбирается автоматически", 0)

func _update_ghost() -> void:
	if not ghost_live or ghost_seed == "":
		return
	if not has_cursor:
		ghost_ok = false
		return
	var cands: Array = []
	var best_auto: Dictionary = {}
	var best_score := 1e18
	snap_blocked = 0
	for p in placed:
		var arr: Array = _docks(p)
		var bmin: Vector3 = p["bmin"]
		var bmax: Vector3 = p["bmax"]
		var span: float = maxf(bmax.x - bmin.x, bmax.z - bmin.z)
		var reach: float = SNAP_RADIUS + clampf(span * 0.45, 0.0, 14.0)
		for ai in arr.size():
			if cands.size() > 600:
				break
			var a: Dictionary = arr[ai]
			var ac: Vector3 = a["center"]
			if Vector2(ac.x - cursor.x, ac.z - cursor.z).length() > reach:
				continue
			if _occupied(ac, int(p["uid"])):
				continue
			for bi in ghost_sockets.size():
				var b: Dictionary = ghost_sockets[bi]
				if snap_match and not _ports_match(a, b):
					snap_blocked += 1
					continue
				var xf := VerfLayout.snap(ac, a["n"], b["center"], b["n"], snap_gap)
				var c := xf * ghost_center
				var score := Vector2(c.x - cursor.x, c.z - cursor.z).length()
				var cand := {
					"xf": xf,
					"key": str(p["uid"]) + ":" + str(ai) + ":" + str(bi),
					"desc": String(p["seed"]) + ":" + String(a["d"]) + " " + _port_tag(a) + " → " + String(b["d"]) + " " + _port_tag(b),
					"port": ac,
					"tuid": int(p["uid"])
				}
				cands.append(cand)
				if score < best_score:
					best_score = score
					best_auto = cand
	cands.sort_custom(func(x, y): return String(x["key"]) < String(y["key"]))
	var sig := ""
	for c in cands:
		sig += String(c["key"]) + "|"
	if sig != snap_sig:
		snap_sig = sig
		if snap_ix >= cands.size():
			snap_ix = -1
	snap_list = cands
	var chosen: Dictionary = {}
	if snap_ix >= 0 and snap_ix < cands.size():
		chosen = cands[snap_ix]
	elif not best_auto.is_empty():
		chosen = best_auto
	if not chosen.is_empty():
		ghost_xf = chosen["xf"]
		ghost_snap = String(chosen["desc"])
	else:
		var gx := roundf(cursor.x / CELL) * CELL
		var gz := roundf(cursor.z / CELL) * CELL
		ghost_xf = Transform3D(Basis(Vector3(0.0, 1.0, 0.0), ghost_rot), Vector3(gx, 0.0, gz))
		ghost_snap = ""
	var cand_cells := VerfLayout.cells_xf(ghost_cells, ghost_xf)
	if chosen.is_empty():
		ghost_ok = not _hits_static(cand_cells, -1, Vector3.ZERO)
	else:
		ghost_ok = not _hits_static(cand_cells, int(chosen["tuid"]), chosen["port"])

func _place() -> void:
	if not ghost_ok:
		_toast("пересечение клеток — не ставлю, тяни дальше", 2)
		return
	var sd := ghost_seed
	var snap_desc := ghost_snap
	var moved := not _carry.is_empty()
	var from_xf: Transform3D = _carry["xf"] if moved else Transform3D()
	var rec := _reuse_carried(ghost_xf) if moved else {}
	if rec.is_empty():
		rec = _spawn(sd, ghost_xf)
	if rec.is_empty():
		return
	if moved:
		_pop_undo("detach", sd)
		_push_undo("move", {"seed": sd, "xf": from_xf, "uid": int(rec["uid"])})
	else:
		_push_undo("place", {"seed": sd, "uid": int(rec["uid"])})
	_carry = {}
	detach_arm = false
	ghost_live = false
	ghost_seed = ""
	snap_ix = -1
	snap_sig = ""
	snap_list = []
	sel_uid = int(rec["uid"])
	_dirty = true
	_reindex()
	_build_grid()
	_build_overlay()
	_apply_view()
	_refresh()
	var act := "переставлен " if moved else "поставлен "
	_toast(act + sd + (" · стык " + snap_desc if snap_desc != "" else " · свободно"), 1)

func _drop_cache_file() -> void:
	if FileAccess.file_exists(CACHE_FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_FILE))

func _node_aabb(inst: Node) -> AABB:
	var mi: Node = inst.get("_mi")
	if mi != null and mi is MeshInstance3D:
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m != null:
			return m.get_aabb()
	return AABB()

func _fits(a: AABB, mn: Vector3, mx: Vector3) -> bool:
	if a.size.length() < 1e-4:
		return false
	return a.position.distance_to(mn) <= FIT_TOL and a.end.distance_to(mx) <= FIT_TOL

func _refresh_rec(p: Dictionary, xf: Transform3D) -> void:
	var n: Node = p["node"]
	if not is_instance_valid(n):
		return
	(n as Node3D).transform = xf
	var e: Dictionary = VerfLibrary.by_seed.get(String(p["seed"]), {})
	var cells := PackedVector3Array()
	for c in (n as VerfRoom).room_cells():
		cells.append(xf * c)
	if cells.is_empty():
		cells = VerfLayout.cells_xf(VerfLibrary.cells_of(e), xf)
	p["cells"] = cells
	var src: Array = (n as VerfRoom).room_ports()
	if src.is_empty():
		src = VerfLibrary.sockets_of(e)
	var socks: Array = []
	for s in src:
		var d: Dictionary = s.duplicate()
		d["center"] = xf * s["center"]
		d["n"] = (xf.basis * s["n"]).normalized()
		d["u"] = (xf.basis * s["u"]).normalized()
		d["v"] = (xf.basis * s["v"]).normalized()
		socks.append(d)
	p["sockets"] = socks
	p["docks"] = _dock_points(p)

func _spare_trim() -> void:
	var total := 0
	for k in _spare:
		total += (_spare[k] as Array).size()
	while total > SPARE_MAX:
		var took := false
		for k in _spare:
			var arr: Array = _spare[k]
			if arr.size() > 0:
				_free_node(arr.pop_front())
				_spare[k] = arr
				total -= 1
				took = true
				break
		if not took:
			break

func _free_node(p: Dictionary) -> void:
	var n: Node = p["node"]
	if is_instance_valid(n):
		if n.get_parent() == self:
			remove_child(n)
		n.queue_free()

func _spawn(sd: String, xf: Transform3D) -> Dictionary:
	var e: Dictionary = VerfLibrary.by_seed.get(sd, {})
	if e.is_empty():
		_toast("семени " + sd + " нет в библиотеке", 2)
		return {}
	var pool: Array = _spare.get(sd, [])
	while pool.size() > 0:
		var p: Dictionary = pool.pop_back()
		_spare[sd] = pool
		var pn: Node = p["node"]
		if is_instance_valid(pn):
			_refresh_rec(p, xf)
			pn.visible = true
			placed.append(p)
			return p
	var wmin: Vector3 = e["bmin"]
	var wmax: Vector3 = e["bmax"]
	var want_cells: int = VerfLibrary.cells_of(e).size()
	var path := String(e["path"])
	var inst: VerfRoom = null
	var box := AABB()
	var good := false
	for attempt in 2:
		_drop_cache_file()
		inst = VerfRoom.new()
		var r := inst.load_mesh(path)
		if not bool(r["ok"]):
			_toast("отсек не собрался: " + String(r["why"]), 2)
			inst.queue_free()
			return {}
		box = _node_aabb(inst)
		var got: int = inst.room_cells().size()
		var cells_ok: bool = got == 0 or want_cells == 0 or got == want_cells
		if _fits(box, wmin, wmax) and cells_ok:
			good = true
			break
		push_warning("[ВЕРФЬ] чужой меш для " + sd + " · попытка " + str(attempt + 1) +
			" · габарит " + _fmt_box(box) + " вместо " + _fmt_want(wmin, wmax) +
			" · клеток " + str(got) + "/" + str(want_cells))
		inst.queue_free()
		inst = null
	if not good or inst == null:
		_toast("меш " + sd + " не совпал с библиотекой — не ставлю", 2)
		return {}
	var cells := PackedVector3Array()
	for c in inst.room_cells():
		cells.append(xf * c)
	if cells.is_empty():
		cells = VerfLayout.cells_xf(VerfLibrary.cells_of(e), xf)
	var lib_socks := inst.room_ports()
	if lib_socks.is_empty():
		lib_socks = VerfLibrary.sockets_of(e)
	if cells.is_empty():
		_toast("у " + sd + " нет клеток в nav — выгрузи отсек заново", 2)
		inst.queue_free()
		return {}
	add_child(inst)
	_uid += 1
	inst.name = "Room_" + sd + "_" + str(_uid)
	inst.transform = xf
	var socks: Array = []
	for s in lib_socks:
		var d: Dictionary = s.duplicate()
		d["center"] = xf * s["center"]
		d["n"] = (xf.basis * s["n"]).normalized()
		d["u"] = (xf.basis * s["u"]).normalized()
		d["v"] = (xf.basis * s["v"]).normalized()
		socks.append(d)
	var rec := {
		"uid": _uid, "seed": sd, "node": inst,
		"cells": cells, "sockets": socks,
		"bmin": box.position, "bmax": box.end
	}
	placed.append(rec)
	return rec

func _fmt_box(a: AABB) -> String:
	return "%.2f/%.2f/%.2f … %.2f/%.2f/%.2f" % [a.position.x, a.position.y, a.position.z, a.end.x, a.end.y, a.end.z]

func _fmt_want(mn: Vector3, mx: Vector3) -> String:
	return "%.2f/%.2f/%.2f … %.2f/%.2f/%.2f" % [mn.x, mn.y, mn.z, mx.x, mx.y, mx.z]

func _drop(p: Dictionary) -> void:
	var i := placed.find(p)
	if i >= 0:
		placed.remove_at(i)
	var n: Node = p["node"]
	if not is_instance_valid(n):
		return
	n.visible = false
	var sd := String(p["seed"])
	var arr: Array = _spare.get(sd, [])
	arr.append(p)
	while arr.size() > 2:
		_free_node(arr.pop_front())
	_spare[sd] = arr
	_spare_trim()

func _reindex() -> void:
	room_sockets = []
	room_cells = PackedVector3Array()
	_cells_hash = {}
	for p in placed:
		room_sockets.append(p["sockets"])
		var cells: PackedVector3Array = p["cells"]
		for c in cells:
			room_cells.append(c)
			_hash_put(c, int(p["uid"]))
	_rebuild_joints()
	for jt in joints:
		var j: Dictionary = jt
		var ca: Vector3 = j["ca"]
		var cb: Vector3 = j["cb"]
		var steps := maxi(1, int(ceil(ca.distance_to(cb) / (CELL * 0.5))))
		for s in range(steps + 1):
			var mp := ca.lerp(cb, float(s) / float(steps))
			var bc := Vector3(mp.x, 0.0, mp.z)
			room_cells.append(bc)
			_hash_put(bc, -1)
	_build_collars()

func _snapshot() -> Array:
	var out: Array = []
	for p in placed:
		var n: Node = p["node"]
		if is_instance_valid(n):
			out.append({"seed": String(p["seed"]), "xf": (n as Node3D).transform})
	return out

func _delete_uid(uid: int) -> void:
	var p := _rec(uid)
	if p.is_empty():
		_toast("нечего удалять — выбери отсек", 2)
		return
	var sd := String(p["seed"])
	var n: Node = p["node"]
	var xf: Transform3D = (n as Node3D).transform if is_instance_valid(n) else Transform3D()
	_push_undo("delete", {"seed": sd, "xf": xf})
	_drop(p)
	if sel_uid == uid:
		sel_uid = -1
	if hover_uid == uid:
		hover_uid = -1
	_dirty = true
	_reindex()
	_build_grid()
	_build_overlay()
	_refresh()
	_toast("удалён " + sd + " · Ctrl+Z вернёт", 2)

func _clear_all() -> void:
	var snap := _snapshot()
	if snap.size() > 0:
		_push_undo("clear", {"list": snap})
		_dirty = true
	_carry = {}
	detach_arm = false
	ghost_live = false
	ghost_seed = ""
	snap_ix = -1
	snap_list = []
	for p in placed.duplicate():
		_drop(p)
	placed = []
	sel_uid = -1
	hover_uid = -1
	_reindex()
	_build_grid()
	_build_overlay()
	_refresh()

func _sync_layout() -> void:
	layout.clear()
	for it in _snapshot():
		var xf: Transform3D = it["xf"]
		layout.add(String(it["seed"]), xf.origin, xf.basis.get_euler().y)

func _save() -> bool:
	if not _carry.is_empty():
		_toast("сначала поставь или верни отсек, потом сохраняй", 2)
		return false
	_sync_layout()
	if layout.save():
		_dirty = false
		_refresh()
		_toast("раскладка сохранена · res://data/layout.json", 1)
		return true
	_toast("не удалось записать layout.json", 2)
	return false

func _reload() -> void:
	_clear_all()
	if layout.load_file():
		var lowered := _level_deck()
		if lowered > 0:
			_toast("на палубу опущено отсеков: " + str(lowered), 1)
		for i in layout.items.size():
			var it: Dictionary = layout.items[i]
			_spawn(String(it["seed"]), VerfLayout.xf_of(it))
		_reindex()
	_frame_all()
	_build_grid()
	_build_overlay()
	_apply_view()
	_dirty = false
	_refresh()
	_toast("раскладка перечитана · отсеков " + str(placed.size()), 1)

func _bounds() -> Array:
	if room_cells.is_empty():
		return [Vector3(-3, 0, -3), Vector3(3, 3, 3)]
	var mn := Vector3(1e18, 0, 1e18)
	var mx := Vector3(-1e18, 3, -1e18)
	for c in room_cells:
		mn.x = minf(mn.x, c.x)
		mn.z = minf(mn.z, c.z)
		mx.x = maxf(mx.x, c.x)
		mx.z = maxf(mx.z, c.z)
	return [mn, mx]

func _frame_all() -> void:
	var b := _bounds()
	var mn: Vector3 = b[0]
	var mx: Vector3 = b[1]
	focus = Vector3((mn.x + mx.x) * 0.5, 1.0, (mn.z + mx.z) * 0.5)
	dist = clampf(maxf(mx.x - mn.x, mx.z - mn.z) * 1.5 + 4.0, 5.0, 160.0)

func _focus_sel() -> void:
	var p := _rec(sel_uid)
	if p.is_empty():
		_frame_all()
		return
	var cells: PackedVector3Array = p["cells"]
	if cells.is_empty():
		_frame_all()
		return
	var mn := Vector3(1e18, 0, 1e18)
	var mx := Vector3(-1e18, 3, -1e18)
	for c in cells:
		mn.x = minf(mn.x, c.x)
		mn.z = minf(mn.z, c.z)
		mx.x = maxf(mx.x, c.x)
		mx.z = maxf(mx.z, c.z)
	focus = Vector3((mn.x + mx.x) * 0.5, 1.2, (mn.z + mx.z) * 0.5)
	dist = clampf(maxf(mx.x - mn.x, mx.z - mn.z) * 1.6 + 2.5, 3.0, 60.0)
	_toast("камера к " + String(p["seed"]), 0)

func _view_preset(k: int) -> void:
	if nav_on:
		_nav_toggle()
	var b := _bounds()
	var mn: Vector3 = b[0]
	var mx: Vector3 = b[1]
	var sz := mx - mn
	if k == 0:
		yaw = 0.72
		pitch = 0.62
		_frame_all()
	elif k == 1:
		yaw = 0.0
		pitch = 0.02
		focus = Vector3((mn.x + mx.x) * 0.5, sz.y * 0.5, (mn.z + mx.z) * 0.5)
		dist = clampf(sz.z * 1.6 + 3.0, 4.0, 120.0)
	else:
		yaw = 0.0
		pitch = 1.42
		focus = Vector3((mn.x + mx.x) * 0.5, 0.0, (mn.z + mx.z) * 0.5)
		dist = clampf(maxf(sz.x, sz.z) * 1.45 + 3.0, 5.0, 160.0)
	_refresh()

func _set_mode(i: int) -> void:
	mode_ix = clampi(i, 0, MODE_NAMES.size() - 1)
	_apply_view()
	_refresh()
	_toast("просмотр · " + String(MODE_NAMES[mode_ix]), 0)

func _toggle_grid() -> void:
	_set_grid(not grid_on)

func _toggle_cells() -> void:
	_set_cells(not cells_on)

func _set_grid(v: bool) -> void:
	grid_on = v
	_grid_sig = ""
	_build_grid()
	if _grid_mi:
		_grid_mi.visible = v and not nav_on
	_refresh()
	_toast("сетка " + ("вкл" if v else "выкл"), 0)

func _set_cells(v: bool) -> void:
	cells_on = v
	_build_overlay()
	_refresh()
	_toast("клетки " + ("вкл" if v else "выкл"), 0)

func _push_hull() -> void:
	for p in placed:
		var n: Node = p["node"]
		if not is_instance_valid(n):
			continue
		var mh: ShaderMaterial = n.get("_mat_h")
		if mh == null:
			continue
		for k in HULL_KEYS:
			mh.set_shader_parameter(k, float(hull[k]))
	if _col_hull_mat != null:
		_col_hull_mat.set_shader_parameter("core_col", Vector3(Verf.CORE.r, Verf.CORE.g, Verf.CORE.b))
		_col_hull_mat.set_shader_parameter("bg_col", Vector3(Verf.BG.r, Verf.BG.g, Verf.BG.b))
		_col_hull_mat.set_shader_parameter("glow_col", Vector3(Verf.GLOW.r, Verf.GLOW.g, Verf.GLOW.b))
		_col_hull_mat.set_shader_parameter("glow_amount", clampf(float(look["glow"]), 0.0, 2.0))
		_col_hull_mat.set_shader_parameter("shell", clampf(float(look["shell"]), 0.05, 1.0))
		_col_hull_mat.set_shader_parameter("cue", clampf(float(look["cue"]), 0.0, 1.0))
		_col_hull_mat.set_shader_parameter("fog_span", 18.0)
		for k in HULL_KEYS:
			_col_hull_mat.set_shader_parameter(k, float(hull[k]))

func _apply_look() -> void:
	for k in LOOK_KEYS:
		Verf.P[k] = look[k]
	Verf.P["inner"] = 1.0 if mode_ix == 2 else float(look["inner"])
	for p in placed:
		var n: Node = p["node"]
		if is_instance_valid(n):
			(n as VerfRoom).rebuild()
	_push_hull()
	_push_neon()
	_apply_bloom()

func _apply_view() -> void:
	Verf.P["inner"] = 1.0 if mode_ix == 2 else float(look["inner"])
	for p in placed:
		var n: Node = p["node"]
		if not is_instance_valid(n):
			continue
		var mi: Node = n.get("_mi")
		var ml: Node = n.get("_ml")
		if mi != null:
			mi.visible = mode_ix != 2
		if ml != null:
			ml.visible = mode_ix != 1 and not rib_on
		(n as VerfRoom).rebuild()
	_push_hull()
	if _grid_mi:
		_grid_mi.visible = grid_on and not nav_on
	if _ov_mi:
		_ov_mi.visible = cells_on and not nav_on
	if _col_hull_mi:
		_col_hull_mi.visible = collars_on and mode_ix != 2 and not joints.is_empty()
	if _col_line_mi:
		_col_line_mi.visible = collars_on and not joints.is_empty()

func _restyle_all() -> void:
	_apply_view()
	_grid_sig = ""
	_build_grid()
	_build_overlay()
	_build_collars()
	_push_hull()
	_push_neon()
	_apply_bloom()

func _look_gen() -> void:
	for k in LOOK_KEYS:
		look[k] = float(LOOK_DEF[k])
	for k in HULL_KEYS:
		hull[k] = float(HULL_DEF[k])
	_restyle_all()
	_sync_look_ui()
	_refresh()
	_toast("вид как в генераторе · тон 1.00 · подъём 0.00 · гамма 1.00", 1)

func _look_dark() -> void:
	hull["gamma_out"] = 1.85
	hull["tone_gain"] = 0.72
	hull["tone_lift"] = 0.0
	look["glow"] = 0.82
	look["shell"] = 0.62
	_restyle_all()
	_sync_look_ui()
	_refresh()
	_toast("тёмная палуба · гамма 1.85 · тон 0.72", 0)

func _sync_look_ui() -> void:
	for k in _look_labs:
		var d: Dictionary = _look_labs[k]
		var sl: HSlider = d["sl"]
		var lb: Label = d["lab"]
		var v: float = float(look[k]) if d["kind"] == "look" else float(hull[k])
		sl.value = v
		lb.text = String(d["title"]) + " · " + ("%.2f" % v)

func _in_cells(x: float, z: float) -> bool:
	var h := CELL * 0.5
	var k := _hash_key(x, z)
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var kk := k + Vector2i(dx, dy)
			if not _cells_hash.has(kk):
				continue
			for e in (_cells_hash[kk] as Array):
				var ed: Dictionary = e
				if absf(x - float(ed["x"])) <= h and absf(z - float(ed["z"])) <= h:
					return true
	return false

func _walkable(x: float, z: float) -> bool:
	var r := 0.22
	return _in_cells(x, z) and _in_cells(x + r, z) and _in_cells(x - r, z) and _in_cells(x, z + r) and _in_cells(x, z - r)

func _nav_toggle() -> void:
	if nav_on:
		nav_on = false
		nav_mouse = true
		nav_spd = 0.0
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		cam.fov = 60.0
		_apply_view()
		_toast("снаружи · обзор орбитой", 0)
		_refresh()
		return
	if not _carry.is_empty():
		_carry_restore()
	detach_arm = false
	if room_cells.is_empty():
		_toast("сначала поставь хотя бы один отсек", 2)
		return
	ghost_live = false
	ghost_seed = ""
	sel_uid = -1
	var spawn := room_cells[0]
	nav_yaw = 0.0
	if placed.size() > 0:
		var arr: Array = placed[0]["sockets"]
		if arr.size() > 0:
			var s: Dictionary = arr[0]
			var n: Vector3 = s["n"]
			var c: Vector3 = s["center"]
			var cand := Vector3(c.x - n.x * 1.4, 0.0, c.z - n.z * 1.4)
			if _walkable(cand.x, cand.z):
				spawn = cand
				nav_yaw = atan2(-n.x, -n.z)
	nav_pos = Vector3(spawn.x, 0.0, spawn.z)
	nav_pitch = 0.0
	nav_on = true
	nav_mouse = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cam.fov = 75.0
	_apply_view()
	_toast("внутри · WASD идти · SPACE — отпустить мышь · V — выйти", 1)
	_refresh()

func _nav_step(delta: float) -> void:
	var f := 0.0
	var s := 0.0
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		f += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		f -= 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		s += 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		s -= 1.0
	var l := Vector2(f, s).length()
	if l > 1.0:
		f /= l
		s /= l
	var run := 1.75 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	var tgt := 1.35 * run
	var sy := sin(nav_yaw)
	var cy := cos(nav_yaw)
	var wx := (sy * f - cy * s) * tgt
	var wz := (cy * f + sy * s) * tgt
	var nx := nav_pos.x + wx * delta
	var nz := nav_pos.z + wz * delta
	if _walkable(nx, nav_pos.z):
		nav_pos.x = nx
	if _walkable(nav_pos.x, nz):
		nav_pos.z = nz
	nav_spd = Vector2(wx, wz).length()
	nav_zone = 0
	var zn := 0
	for p in placed:
		zn += 1
		var hit := false
		var cells: PackedVector3Array = p["cells"]
		for c in cells:
			if absf(nav_pos.x - c.x) <= CELL * 0.5 and absf(nav_pos.z - c.z) <= CELL * 0.5:
				hit = true
				break
		if hit:
			nav_zone = zn
			break
	var cp := cos(nav_pitch)
	var dir := Vector3(sin(nav_yaw) * cp, -sin(nav_pitch), cos(nav_yaw) * cp)
	var eye := Vector3(nav_pos.x, nav_eye, nav_pos.z)
	cam.global_position = eye
	cam.look_at(eye + dir, Vector3(0.0, 1.0, 0.0))

func _quad(im: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	im.surface_add_vertex(a)
	im.surface_add_vertex(b)
	im.surface_add_vertex(b)
	im.surface_add_vertex(c)
	im.surface_add_vertex(c)
	im.surface_add_vertex(d)
	im.surface_add_vertex(d)
	im.surface_add_vertex(a)

func _box(im: ImmediateMesh, mn: Vector3, mx: Vector3) -> void:
	var p: Array = [
		Vector3(mn.x, mn.y, mn.z), Vector3(mx.x, mn.y, mn.z),
		Vector3(mx.x, mn.y, mx.z), Vector3(mn.x, mn.y, mx.z),
		Vector3(mn.x, mx.y, mn.z), Vector3(mx.x, mx.y, mn.z),
		Vector3(mx.x, mx.y, mx.z), Vector3(mn.x, mx.y, mx.z)]
	var es: Array = [[0,1],[1,2],[2,3],[3,0],[4,5],[5,6],[6,7],[7,4],[0,4],[1,5],[2,6],[3,7]]
	for e in es:
		im.surface_add_vertex(p[int(e[0])])
		im.surface_add_vertex(p[int(e[1])])

func _cells_draw(im: ImmediateMesh, cells: PackedVector3Array, col: Color, y: float) -> void:
	im.surface_set_color(col)
	var h := CELL * 0.5
	for c in cells:
		_quad(im, Vector3(c.x - h, c.y + y, c.z - h), Vector3(c.x + h, c.y + y, c.z - h),
			Vector3(c.x + h, c.y + y, c.z + h), Vector3(c.x - h, c.y + y, c.z + h))

func _ports_draw(im: ImmediateMesh, arr: Array, col: Color) -> void:
	im.surface_set_color(col)
	for s in arr:
		var c: Vector3 = s["center"]
		var u: Vector3 = s["u"] * float(s["bw"])
		var v: Vector3 = s["v"] * float(s["bh"])
		_quad(im, c - u - v, c + u - v, c + u + v, c - u + v)
		var n: Vector3 = s["n"] * 0.35
		im.surface_add_vertex(c)
		im.surface_add_vertex(c + n)

func _build_grid() -> void:
	if _grid_mi == null:
		return
	var b := _bounds()
	var mn: Vector3 = b[0]
	var mx: Vector3 = b[1]
	var cx := roundf((mn.x + mx.x) * 0.5 / CELL) * CELL
	var cz := roundf((mn.z + mx.z) * 0.5 / CELL) * CELL
	var hx := maxf((mx.x - mn.x) * 0.5 + 8.0, 9.0)
	var hz := maxf((mx.z - mn.z) * 0.5 + 8.0, 9.0)
	var nx := int(ceil(hx / CELL))
	var nz := int(ceil(hz / CELL))
	var step := 1
	var big := maxi(nx, nz)
	if big > 300:
		step = 5
	if big > 1500:
		step = 25
	hx = float(nx) * CELL
	hz = float(nz) * CELL
	var sig := "%.2f|%.2f|%.2f|%.2f|%d|%s|%.2f|%.4f|%.4f" % [cx, cz, hx, hz, step, Verf.pal, float(look["glow"]), grid_lift, grid_bias]
	if _grid_mat != null:
		_grid_mat.set_shader_parameter("depth_bias", grid_bias)
	if sig == _grid_sig and _grid_mi.mesh != null:
		_grid_mi.visible = grid_on and not nav_on
		return
	_grid_sig = sig
	_grid_mi.custom_aabb = AABB(Vector3(cx - hx - 2.0, -2.0, cz - hz - 2.0), Vector3(hx * 2.0 + 4.0, 8.0, hz * 2.0 + 4.0))
	var vp := PackedVector3Array()
	var vc := PackedColorArray()
	var c: Color = Verf.CORE
	var boost := 0.55 + float(look["glow"]) * 0.55
	for i in range(-nx, nx + 1):
		if i % step != 0 and i % 5 != 0:
			continue
		var tx := cx + (float(i) + 0.5) * CELL
		var major := (i % 5 == 0)
		var k := (0.34 if major else 0.16) * boost
		var fx := clampf(1.0 - absf(tx - cx) / hx, 0.0, 1.0)
		var colx := Color(c.r * k * fx, c.g * k * fx, c.b * k * fx, 1.0)
		vp.append(Vector3(tx, grid_lift, cz - hz))
		vc.append(colx)
		vp.append(Vector3(tx, grid_lift, cz + hz))
		vc.append(colx)
	for j in range(-nz, nz + 1):
		if j % step != 0 and j % 5 != 0:
			continue
		var tz := cz + (float(j) + 0.5) * CELL
		var major2 := (j % 5 == 0)
		var k2 := (0.34 if major2 else 0.16) * boost
		var fz := clampf(1.0 - absf(tz - cz) / hz, 0.0, 1.0)
		var colz := Color(c.r * k2 * fz, c.g * k2 * fz, c.b * k2 * fz, 1.0)
		vp.append(Vector3(cx - hx, grid_lift, tz))
		vc.append(colz)
		vp.append(Vector3(cx + hx, grid_lift, tz))
		vc.append(colz)
	var ac := Color(c.r * 0.62, c.g * 0.62, c.b * 0.62, 1.0)
	vp.append(Vector3(cx - hx, 0.028, cz))
	vc.append(ac)
	vp.append(Vector3(cx + hx, 0.028, cz))
	vc.append(ac)
	vp.append(Vector3(cx, 0.028, cz - hz))
	vc.append(ac)
	vp.append(Vector3(cx, 0.028, cz + hz))
	vc.append(ac)
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vp
	arr[Mesh.ARRAY_COLOR] = vc
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arr)
	_grid_mi.mesh = mesh
	_grid_mi.visible = grid_on and not nav_on

func _build_overlay() -> void:
	_ov_im.clear_surfaces()
	if not cells_on:
		_ov_mi.visible = false
		return
	_ov_im.surface_begin(Mesh.PRIMITIVE_LINES)
	for p in placed:
		_cells_draw(_ov_im, p["cells"], Color(0.16, 0.52, 0.64, 1.0), 0.032)
		_ports_draw(_ov_im, _docks(p), Color(Verf.HOT.r * 0.6, Verf.HOT.g * 0.6, Verf.HOT.b * 0.6, 1.0))
	_ov_im.surface_end()
	_ov_mi.visible = not nav_on

func _outline(p: Dictionary, col: Color, y: float) -> void:
	if p.is_empty():
		return
	var n: Node = p["node"]
	if not is_instance_valid(n):
		return
	var xf: Transform3D = (n as Node3D).transform
	_cells_draw(_ghost_im, p["cells"], col, y)
	_ghost_im.surface_set_color(col * 1.4)
	_box(_ghost_im, xf * p["bmin"], xf * p["bmax"])

func _redraw() -> void:
	_ghost_im.clear_surfaces()
	if nav_on:
		return
	if ghost_live and ghost_seed != "" and has_cursor:
		var carrying := not _carry.is_empty()
		var base: Color = Verf.CORE if ghost_ok else Color(1.0, 0.25, 0.3)
		var hotc: Color = Verf.HOT if ghost_ok else Color(1.0, 0.5, 0.5)
		if carrying:
			base = Color(1.0, 0.72, 0.28) if ghost_ok else Color(1.0, 0.25, 0.3)
			hotc = Color(1.0, 0.90, 0.62) if ghost_ok else Color(1.0, 0.5, 0.5)
		_ghost_im.surface_begin(Mesh.PRIMITIVE_LINES)
		if snap_list.size() > 1:
			var shown := 0
			for i in snap_list.size():
				if i == snap_ix:
					continue
				if shown >= 8:
					break
				shown += 1
				var cx2: Transform3D = snap_list[i]["xf"]
				_ghost_im.surface_set_color(Color(0.30, 0.26, 0.14, 1.0))
				_box(_ghost_im, cx2 * ghost_bmin, cx2 * ghost_bmax)
				var pc: Vector3 = snap_list[i]["port"]
				_ghost_im.surface_set_color(Color(0.55, 0.45, 0.20, 1.0))
				_ghost_im.surface_add_vertex(pc + Vector3(0, 0.02, 0))
				_ghost_im.surface_add_vertex(pc + Vector3(0, 0.55, 0))
		_cells_draw(_ghost_im, VerfLayout.cells_xf(ghost_cells, ghost_xf), Color(base.r * 0.5, base.g * 0.5, base.b * 0.5, 1.0), 0.036)
		_ghost_im.surface_set_color(base)
		_box(_ghost_im, ghost_xf * ghost_bmin, ghost_xf * ghost_bmax)
		var gs: Array = []
		for s in ghost_sockets:
			var d: Dictionary = s.duplicate()
			d["center"] = ghost_xf * s["center"]
			d["n"] = (ghost_xf.basis * s["n"]).normalized()
			d["u"] = (ghost_xf.basis * s["u"]).normalized()
			d["v"] = (ghost_xf.basis * s["v"]).normalized()
			gs.append(d)
		_ports_draw(_ghost_im, gs, hotc)
		if carrying:
			var old: Transform3D = _carry["xf"]
			_ghost_im.surface_set_color(Color(0.42, 0.34, 0.20, 1.0))
			_box(_ghost_im, old * ghost_bmin, old * ghost_bmax)
		_ghost_im.surface_end()
		return
	var hr := _rec(hover_uid)
	if not hr.is_empty():
		_ghost_im.surface_begin(Mesh.PRIMITIVE_LINES)
		_outline(hr, Color(1.0, 0.72, 0.28, 1.0), 0.042)
		_ghost_im.surface_end()
		return
	var sr := _rec(sel_uid)
	if not sr.is_empty():
		_ghost_im.surface_begin(Mesh.PRIMITIVE_LINES)
		_outline(sr, Color(0.25, 0.85, 1.0, 1.0), 0.042)
		_ghost_im.surface_end()

func _toast(msg: String, kind: int) -> void:
	if _toastbox == null:
		return
	var l := Label.new()
	l.text = msg
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", 11)
	var c := Verf.HOT
	if kind == 1:
		c = Color(0.35, 1.0, 0.62)
	elif kind == 2:
		c = Color(1.0, 0.45, 0.5)
	l.add_theme_color_override("font_color", c)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	_toastbox.add_child(l)
	_toasts.append({"l": l, "t": 4.0})
	while _toasts.size() > 5:
		var old: Dictionary = _toasts.pop_front()
		if is_instance_valid(old["l"]):
			old["l"].queue_free()

func _toast_tick(delta: float) -> void:
	var i := _toasts.size() - 1
	while i >= 0:
		var e: Dictionary = _toasts[i]
		e["t"] = float(e["t"]) - delta
		if float(e["t"]) <= 0.0:
			if is_instance_valid(e["l"]):
				e["l"].queue_free()
			_toasts.remove_at(i)
		elif float(e["t"]) < 0.6 and is_instance_valid(e["l"]):
			var l: Label = e["l"]
			l.modulate.a = clampf(float(e["t"]) / 0.6, 0.0, 1.0)
		i -= 1

func _label(t: String, size: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(0, 0)
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", c)
	return l

func _style(off: bool, hot: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	if off:
		s.bg_color = Color(0.13, 0.05, 0.09, 0.96) if hot else Color(0.09, 0.03, 0.06, 0.95)
		s.border_color = Color(0.75, 0.30, 0.36) if hot else Color(0.55, 0.20, 0.26)
	else:
		s.bg_color = Color(0.42, 0.10, 0.17, 0.98) if hot else Color(0.30, 0.06, 0.12, 0.98)
		s.border_color = Verf.HOT
		s.set_border_width_all(2)
	if off:
		s.set_border_width_all(1)
	s.set_corner_radius_all(7)
	s.content_margin_left = 8.0
	s.content_margin_right = 8.0
	s.content_margin_top = 6.0
	s.content_margin_bottom = 6.0
	return s

func _button(t: String, fn: Callable, tip: String = "") -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 30)
	b.add_theme_font_override("font", _font)
	b.add_theme_font_size_override("font_size", 10)
	b.add_theme_color_override("font_color", Verf.HOT)
	b.tooltip_text = tip if tip != "" else t
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_stylebox_override("normal", _sb_off)
	b.add_theme_stylebox_override("hover", _sb_off_h)
	b.add_theme_stylebox_override("pressed", _sb_on_h)
	b.add_theme_stylebox_override("focus", _sb_off_h)
	b.pressed.connect(fn)
	return b

func _paint(b: Button, on: bool) -> void:
	if b == null:
		return
	b.add_theme_stylebox_override("normal", _sb_on if on else _sb_off)
	b.add_theme_stylebox_override("hover", _sb_on_h if on else _sb_off_h)
	b.add_theme_stylebox_override("focus", _sb_on_h if on else _sb_off_h)
	b.add_theme_color_override("font_color", Verf.HOT if on else Color(0.72, 0.66, 0.70))

func _look_slider(title: String, key: String, lo: float, hi: float, tip: String, kind: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	var cur: float = snap_gap
	if kind == "look":
		cur = float(look[key])
	elif kind == "hull":
		cur = float(hull[key])
	elif kind == "bloom":
		cur = bloom_val if key == "bloom" else bloom_thr
	elif kind == "grid":
		cur = grid_lift if key == "glift" else grid_bias
	elif kind == "rib":
		if key == "rw":
			cur = rib_width
		elif key == "ri":
			cur = rib_inner
		elif key == "rd":
			cur = rib_dist
		else:
			cur = float(rib_cap)
	var lab := _label(title + " · " + ("%.2f" % cur), 9, Color(0.72, 0.76, 0.84))
	box.add_child(lab)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = cur
	s.custom_minimum_size = Vector2(0, 18)
	s.tooltip_text = tip
	s.value_changed.connect(_on_look.bind(key, lab, title, kind))
	box.add_child(s)
	_look_labs[key] = {"sl": s, "lab": lab, "title": title, "kind": kind}
	return box

func _on_look(v: float, key: String, lab: Label, title: String, kind: String) -> void:
	lab.text = title + " · " + ("%.2f" % v)
	if kind == "grid":
		if key == "glift":
			grid_lift = v
		else:
			grid_bias = v
		_grid_sig = ""
		_build_grid()
		return
	if kind == "rib":
		if key == "rw":
			rib_width = v
		elif key == "ri":
			rib_inner = v
		elif key == "rd":
			rib_dist = v
		else:
			rib_cap = int(v)
		_rib_sig = ""
		_draw_ribbon(true)
		return
	if kind == "bloom":
		if key == "bloom":
			bloom_val = clampf(v, 0.0, 1.5)
		else:
			bloom_thr = clampf(v, 0.0, 1.5)
		_apply_bloom()
		return
	if kind == "gap":
		snap_gap = v
		snap_ix = -1
		snap_sig = ""
		_update_ghost()
		_redraw()
		_hud_tick()
		return
	if kind == "hull":
		hull[key] = v
		_push_hull()
		return
	look[key] = v
	_apply_look()
	if key == "glow":
		_grid_sig = ""
		_build_grid()

func _on_eye(v: float) -> void:
	nav_eye = v

func _on_pal(k: String) -> void:
	Verf.set_palette(k)
	_grid_sig = ""
	_restyle_all()
	_refresh()
	_toast("палитра · " + String(Verf.PALETTES[k]["n"]), 0)

func _select_uid(uid: int) -> void:
	if _rec(uid).is_empty():
		_refresh()
		return
	sel_uid = uid
	_refresh()

func _exit_show(v: bool) -> void:
	if _exit_modal == null:
		return
	_exit_modal.visible = v
	if v:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _exit_text != null:
			_exit_text.text = "В раскладке есть несохранённые изменения.\nОтсеков: %d · отмен в запасе: %d" % [placed.size(), _undo.size()]
	elif nav_on and nav_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func request_exit() -> void:
	if _exit_modal != null and _exit_modal.visible:
		_exit_show(false)
		return
	if not _carry.is_empty():
		_carry_restore()
		_refresh()
	if _dirty:
		_exit_show(true)
		return
	_exit()

func _exit_save() -> void:
	if _save():
		_exit_show(false)
		_exit()

func _exit_now() -> void:
	_exit_show(false)
	_exit()

func _exit() -> void:
	if not _carry.is_empty():
		_carry_restore()
	exit_requested.emit()

func _build_exit_modal(layer: CanvasLayer) -> void:
	_exit_modal = Control.new()
	_exit_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	_exit_modal.visible = false
	layer.add_child(_exit_modal)

	var dim := ColorRect.new()
	dim.color = Color(0.015, 0.005, 0.02, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_modal.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_exit_modal.add_child(center)

	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(420, 0)
	var cs := StyleBoxFlat.new()
	cs.bg_color = Color(0.06, 0.022, 0.045, 0.99)
	cs.border_color = Verf.HOT
	cs.set_border_width_all(2)
	cs.set_corner_radius_all(14)
	cs.content_margin_left = 20.0
	cs.content_margin_right = 20.0
	cs.content_margin_top = 18.0
	cs.content_margin_bottom = 18.0
	card.add_theme_stylebox_override("panel", cs)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	vb.add_child(_label("ВЫЙТИ ИЗ РЕДАКТОРА?", 16, Verf.HOT))
	_exit_text = _label("", 11, Color(0.80, 0.84, 0.90))
	_exit_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_exit_text)

	vb.add_child(_button("СОХРАНИТЬ И ВЫЙТИ", _exit_save, "Записать layout.json и вернуться в меню"))
	vb.add_child(_button("ВЫЙТИ БЕЗ СОХРАНЕНИЯ", _exit_now, "Изменения будут потеряны"))
	vb.add_child(_button("ОСТАНТЬСЯ · ESC", func(): _exit_show(false), "Закрыть это окно"))

func _build_ui() -> void:
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	_font = FontVariation.new()
	_font.base_font = mono
	_font.spacing_glyph = 1
	_sb_off = _style(true, false)
	_sb_off_h = _style(true, true)
	_sb_on = _style(false, false)
	_sb_on_h = _style(false, true)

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

	_hud2 = Label.new()
	_hud2.position = Vector2(16, 32)
	_hud2.add_theme_font_override("font", _font)
	_hud2.add_theme_font_size_override("font_size", 10)
	_hud2.add_theme_color_override("font_color", Color(0.66, 0.70, 0.80))
	_hud2.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_hud2.add_theme_constant_override("shadow_offset_x", 1)
	_hud2.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_hud2)

	_toastbox = VBoxContainer.new()
	_toastbox.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_toastbox.offset_left = 16
	_toastbox.offset_top = -170
	_toastbox.offset_bottom = -16
	_toastbox.add_theme_constant_override("separation", 3)
	layer.add_child(_toastbox)

	_ui = Control.new()
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)

	_panel = PanelContainer.new()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.clip_contents = true
	_panel.offset_left = -364
	_panel.offset_top = 10
	_panel.offset_bottom = -10
	_panel.offset_right = -10
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.043, 0.016, 0.035, 0.95)
	sb.border_color = Verf.CORE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 12.0
	sb.content_margin_bottom = 12.0
	_panel.add_theme_stylebox_override("panel", sb)
	_ui.add_child(_panel)

	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)

	col.add_child(_label("РЕДАКТОР ОТСЕКОВ", 15, Verf.HOT))
	_stat = _label("", 11, Verf.CORE)
	_stat.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_stat)

	col.add_child(_label("ВИД · СВЕДЕНИЕ С ГЕНЕРАТОРОМ", 10, Color(0.62, 0.66, 0.75)))
	var lr := HBoxContainer.new()
	lr.add_theme_constant_override("separation", 3)
	var bg2 := _button("КАК В ГЕНЕРАТОРЕ", _look_gen, "Все рычаги в исходные значения")
	bg2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lr.add_child(bg2)
	var bd2 := _button("ТЕМНЕЕ", _look_dark, "Гамма 1.85 · тон 0.72 — тёмная палуба, яркий неон")
	bd2.custom_minimum_size = Vector2(78, 30)
	lr.add_child(bd2)
	col.add_child(lr)
	col.add_child(_look_slider("ГАММА ПАНЦИРЯ", "gamma_out", 0.4, 3.0, "Больше 1 — плиты темнее и глубже", "hull"))
	col.add_child(_look_slider("ТОН ПАНЦИРЯ", "tone_gain", 0.2, 2.0, "Множитель освещения плит пола и свода", "hull"))
	col.add_child(_look_slider("ПОДЪЁМ ТЕНИ", "tone_lift", 0.0, 0.4, "Прибавка к тону — высветляет чёрные швы", "hull"))
	col.add_child(_look_slider("ТОЛЩИНА", "width", 0.3, 3.0, "Ширина неоновой ленты", "look"))
	col.add_child(_look_slider("СВЕЧЕНИЕ", "glow", 0.0, 1.5, "Ореол ленты и яркость сетки", "look"))
	col.add_child(_look_slider("ГЛУБИНА", "cue", 0.0, 1.0, "Затухание в глубину", "look"))
	col.add_child(_look_slider("ДЕТАЛИ", "inner", 0.0, 1.0, "Яркость внутренних рёбер", "look"))
	col.add_child(_look_slider("ПЛОТНОСТЬ", "shell", 0.25, 1.0, "Насыщенность панциря", "look"))
	col.add_child(_look_slider("СТЕКЛО", "glass", 0.0, 1.0, "Иллюминаторы", "look"))
	col.add_child(_look_slider("НЕОН", "neon", 0.2, 3.0, "Яркость ленты и светильников. Действует на все рёбра", "look"))
	col.add_child(_label("СЕТКА И ЛЕНТА", 10, Color(0.62, 0.66, 0.75)))
	col.add_child(_look_slider("ПОДЪЁМ СЕТКИ", "glift", 0.0, 0.08, "Высота сетки над палубой. Если плитка пропадает вблизи — подними", "grid"))
	col.add_child(_look_slider("СДВИГ ГЛУБИНЫ", "gbias", 0.0, 0.02, "Сетка всегда чуть ближе камеры: не исчезает вблизи, но по-прежнему скрыта за стенами", "grid"))
	_tg["rib"] = _button("РОВНАЯ ЛЕНТА · ВКЛ", _rib_toggle, "Своя лента редактора: ширина постоянна в пикселях и не зависит от угла обзора")
	col.add_child(_tg["rib"])
	col.add_child(_look_slider("ТОЛЩИНА ЛЕНТЫ", "rw", 0.4, 6.0, "Ширина в пикселях экрана, одинаковая на любом угле", "rib"))
	col.add_child(_look_slider("ДЕТАЛИ ЛЕНТЫ", "ri", 0.0, 1.0, "Видимость внутренних рёбер относительно контура", "rib"))
	col.add_child(_look_slider("ДАЛЬНОСТЬ ЛЕНТЫ", "rd", 8.0, 200.0, "Дальше этого расстояния рёбра не рисуются", "rib"))
	col.add_child(_look_slider("ЛИМИТ РЁБЕР", "rc", 500.0, 20000.0, "Бюджет на кадр. Контур рисуется первым, детали — по остатку", "rib"))
	col.add_child(_label("ОРЕОЛ · КАК В ИГРЕ", 10, Color(0.62, 0.66, 0.75)))
	col.add_child(_look_slider("ОРЕОЛ", "bloom", 0.0, 1.5, "Постобработка свечения: рёбра начинают светиться вокруг себя, как в тестовом режиме игры", "bloom"))
	col.add_child(_look_slider("ПОРОГ ОРЕОЛА", "thresh", 0.0, 1.5, "Ниже порога — светится только яркое. Выше — ореол берёт больше линий", "bloom"))
	_tg["surfaces"] = _label("поверхности: —", 9, Color(0.62, 0.66, 0.75))
	_tg["surfaces"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_tg["surfaces"])

	col.add_child(_label("ПРОСМОТР · M", 10, Color(0.62, 0.66, 0.75)))
	_mode_row = HBoxContainer.new()
	_mode_row.add_theme_constant_override("separation", 3)
	for i in MODE_NAMES.size():
		var b := _button(String(MODE_NAMES[i]), _set_mode.bind(i), String(MODE_NAMES[i]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 9)
		_mode_row.add_child(b)
	col.add_child(_mode_row)

	var vr := HBoxContainer.new()
	vr.add_theme_constant_override("separation", 3)
	var views: Array = [["ИЗО", 0], ["ФАС", 1], ["ПЛАН", 2]]
	for v in views:
		var b2 := _button(String(v[0]), _view_preset.bind(int(v[1])), "Вид · клавиша " + str(int(v[1]) + 1))
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b2.add_theme_font_size_override("font_size", 9)
		vr.add_child(b2)
	col.add_child(vr)

	var tr := HBoxContainer.new()
	tr.add_theme_constant_override("separation", 3)
	_tg["grid"] = _button("СЕТКА · G", _toggle_grid, "Сетка пола 0.6 м")
	_tg["cells"] = _button("КЛЕТКИ · C", _toggle_cells, "Клетки и рамы портов поверх сцены")
	for k in ["grid", "cells"]:
		var bt: Button = _tg[k]
		bt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bt.add_theme_font_size_override("font_size", 9)
		tr.add_child(bt)
	col.add_child(tr)

	_tg["nav"] = _button("ОТ 1-ГО ЛИЦА · V", _nav_toggle, "WASD — идти, SHIFT — бегом, V — выйти")
	col.add_child(_tg["nav"])
	_tg["navmouse"] = _button("МЫШЬ / ОБЗОР · SPACE", _nav_mouse_toggle, "Внутри отсека: захват мыши для обзора или свободный курсор для панели")
	col.add_child(_tg["navmouse"])

	var ebox := VBoxContainer.new()
	ebox.add_theme_constant_override("separation", 2)
	ebox.add_child(_label("ГЛАЗА, М", 9, Color(0.62, 0.66, 0.75)))
	var es := HSlider.new()
	es.min_value = 1.2
	es.max_value = 1.95
	es.step = 0.01
	es.value = nav_eye
	es.custom_minimum_size = Vector2(0, 18)
	es.value_changed.connect(_on_eye)
	ebox.add_child(es)
	col.add_child(ebox)

	col.add_child(_label("ОТСЕК", 10, Color(0.62, 0.66, 0.75)))
	_tg["detach"] = _button("ОТСТЫКОВАТЬ И НЕСТИ · D", _detach_toggle, "Взвести отстыковку: возьми отсек ЛКМ и тяни в сторону")
	col.add_child(_tg["detach"])

	col.add_child(_label("СТЫКОВКА", 10, Color(0.62, 0.66, 0.75)))
	var sr2 := HBoxContainer.new()
	sr2.add_theme_constant_override("separation", 3)
	_tg["snap"] = _button("ДРУГОЙ СТЫК · R", _cycle_snap, "Листает допустимые варианты крепления")
	_tg["snap"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sr2.add_child(_tg["snap"])
	_tg["autosnap"] = _button("АВТО · T", _auto_snap, "Вернуть автоматический выбор ближайшего стыка")
	_tg["autosnap"].custom_minimum_size = Vector2(84, 30)
	sr2.add_child(_tg["autosnap"])
	col.add_child(sr2)
	_tg["match"] = _button("ТОЛЬКО СВОЙ ПРОЁМ · Y", _match_toggle, "Стыковать лишь двери одного типа и близких габаритов. Выключи, чтобы разрешить смешанные")
	col.add_child(_tg["match"])
	_tg["collar"] = _button("ВОРОТНИКИ · K", _collar_toggle, "Муфта на стыке: закрывает зазор и даёт сквозной проход по палубе")
	col.add_child(_tg["collar"])
	col.add_child(_look_slider("ЗАЗОР СТЫКА", "gap", 0.0, 1.2, "Разводит плоскости портов на толщину стены, чтобы каркас соседа не вылезал внутри. Кратно 0.6 — сетка палубы сходится", "gap"))
	_tg["snapinfo"] = _label("призрака нет", 9, Color(0.62, 0.66, 0.75))
	_tg["snapinfo"].autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_tg["snapinfo"])

	var nr := HBoxContainer.new()
	nr.add_theme_constant_override("separation", 3)
	var bf := _button("К ВЫБРАННОМУ · F", _focus_sel, "Навести камеру на выбранный отсек")
	bf.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(bf)
	var bh := _button("ВПИСАТЬ · H", _frame_all, "Показать всю раскладку")
	bh.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nr.add_child(bh)
	col.add_child(nr)

	_tg["undo"] = _button("ОТМЕНИТЬ · CTRL+Z", _do_undo, "Откатить последнее действие с раскладкой")
	col.add_child(_tg["undo"])

	col.add_child(_label("ПАЛИТРА", 10, Color(0.62, 0.66, 0.75)))
	var pal := HBoxContainer.new()
	pal.add_theme_constant_override("separation", 4)
	for k in Verf.PAL_ORDER:
		var kk := String(k)
		var b3 := Button.new()
		b3.custom_minimum_size = Vector2(0, 26)
		b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b3.add_theme_font_override("font", _font)
		b3.add_theme_font_size_override("font_size", 8)
		var d: Dictionary = Verf.PALETTES[kk]
		b3.text = String(d["n"]).substr(0, 3)
		b3.tooltip_text = String(d["n"])
		b3.add_theme_color_override("font_color", d["core"])
		b3.add_theme_stylebox_override("normal", _sb_off)
		b3.add_theme_stylebox_override("hover", _sb_off_h)
		b3.pressed.connect(_on_pal.bind(kk))
		pal.add_child(b3)
	col.add_child(pal)

	col.add_child(_label("БИБЛИОТЕКИ · " + VerfLibrary.info, 10, Color(0.62, 0.66, 0.75)))
	_lib_pick = OptionButton.new()
	_lib_pick.add_theme_font_override("font", _font)
	_lib_pick.add_theme_font_size_override("font_size", 10)
	_lib_pick.custom_minimum_size = Vector2(0, 28)
	_lib_pick.fit_to_longest_item = false
	_lib_pick.clip_text = true
	_lib_pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_lib_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lib_pick.add_item("ВСЕ БИБЛИОТЕКИ", 0)
	for li in VerfLibrary.libs.size():
		var ld: Dictionary = VerfLibrary.libs[li]
		_lib_pick.add_item(String(ld["name"]) + " · " + str(ld["count"]), li + 1)
	_lib_pick.item_selected.connect(_on_lib_pick)
	col.add_child(_lib_pick)
	_lib_search = LineEdit.new()
	_lib_search.placeholder_text = "поиск: имя, семя, класс…"
	_lib_search.add_theme_font_override("font", _font)
	_lib_search.add_theme_font_size_override("font_size", 10)
	_lib_search.custom_minimum_size = Vector2(0, 28)
	_lib_search.text_changed.connect(_on_lib_search)
	col.add_child(_lib_search)
	_libbox = VBoxContainer.new()
	_libbox.add_theme_constant_override("separation", 5)
	col.add_child(_libbox)

	col.add_child(_label("ПОСТАВЛЕНО", 10, Color(0.62, 0.66, 0.75)))
	_placebox = VBoxContainer.new()
	_placebox.add_theme_constant_override("separation", 5)
	col.add_child(_placebox)

	var acts := VBoxContainer.new()
	acts.add_theme_constant_override("separation", 5)
	acts.add_child(_button("СОХРАНИТЬ · CTRL+S", _save, "Записать раскладку в res://data/layout.json"))
	acts.add_child(_button("ПЕРЕЧИТАТЬ РАСКЛАДКУ", _reload, "Отбросить текущее и загрузить из файла"))
	acts.add_child(_button("ОЧИСТИТЬ СЦЕНУ", _clear_all, "Убрать все поставленные отсеки"))
	acts.add_child(_button("В МЕНЮ · ESC", request_exit, "Выход с подтверждением, если есть несохранённое"))
	col.add_child(acts)

	col.add_child(_label("УПРАВЛЕНИЕ", 10, Color(0.62, 0.66, 0.75)))
	var hl := _label(HELP, 9, Color(0.55, 0.6, 0.7))
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(hl)

	_hint = _label("выбери отсек в библиотеке — призрак пойдёт за курсором", 9, Color(0.5, 0.55, 0.65))
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(_hint)

	_build_lib_list()

	_build_exit_modal(layer)

func _refresh() -> void:
	if _stat == null:
		return
	var free_ports := 0
	for p in placed:
		var arr: Array = p["sockets"]
		for s in arr:
			if not _occupied(s["center"], int(p["uid"])):
				free_ports += 1
	_stat.text = "отсеков %d · клеток %d · свободных портов %d\nпросмотр %s · сетка %s · клетки %s" % [
		placed.size(), room_cells.size(), free_ports,
		String(MODE_NAMES[mode_ix]), "вкл" if grid_on else "выкл", "вкл" if cells_on else "выкл"]
	_stat.text += "\nгамма %.2f · тон %.2f · подъём %.2f" % [float(hull["gamma_out"]), float(hull["tone_gain"]), float(hull["tone_lift"])]
	var sl: Label = _tg.get("surfaces", null)
	if sl != null:
		var sc := _surf_counts()
		sl.text = "поверхности · свет %d · стекло %d · поле %d%s" % [sc[0], sc[1], sc[2],
			"" if (sc[0] + sc[1] + sc[2]) > 0 else "  ← СТЕКЛО и НЕОН на светильники влиять не могут: таких граней нет"]
	if not _carry.is_empty():
		_stat.text += "\nнесу " + String(_carry["seed"]) + " · Q — вернуть"
	elif detach_arm:
		_stat.text += "\nотстыковка взведена · тяни отсек ЛКМ"
	_stat.text += "\nотмен в запасе: " + str(_undo.size())
	_stat.text += "\nсостояние: " + ("НЕ СОХРАНЕНО" if _dirty else "сохранено")
	if _mode_row:
		for i in _mode_row.get_child_count():
			_paint(_mode_row.get_child(i) as Button, i == mode_ix)
	_paint(_tg.get("grid", null), grid_on)
	_paint(_tg.get("cells", null), cells_on)
	_paint(_tg.get("nav", null), nav_on)
	_paint(_tg.get("navmouse", null), nav_on and nav_mouse)
	_paint(_tg.get("collar", null), collars_on)
	var cb: Button = _tg.get("collar", null)
	if cb != null:
		cb.text = "ВОРОТНИКИ · K · " + str(joints.size())
	_paint(_tg.get("detach", null), detach_arm or not _carry.is_empty())
	_paint(_tg.get("snap", null), snap_ix >= 0)
	_paint(_tg.get("autosnap", null), ghost_live and snap_ix < 0 and snap_list.size() > 0)
	var nm: Button = _tg.get("navmouse", null)
	if nm != null:
		nm.disabled = not nav_on
		nm.text = ("ОТПУСТИТЬ МЫШЬ · SPACE" if nav_mouse else "ЗАХВАТИТЬ МЫШЬ · SPACE")
	var si: Label = _tg.get("snapinfo", null)
	if si != null:
		if not ghost_live:
			si.text = "призрака нет · возьми отсек из библиотеки"
		elif snap_list.is_empty():
			si.text = ("проёмы не совпали: %d пар отброшено · Y — разрешить смешанные" % snap_blocked) if snap_blocked > 0 else "стыков рядом нет · R крутит блок на 90°"
		elif snap_ix >= 0:
			si.text = "вариант " + str(snap_ix + 1) + " из " + str(snap_list.size()) + " · " + String(snap_list[snap_ix]["desc"])
		else:
			si.text = "авто · вариантов " + str(snap_list.size()) + " · " + ghost_snap
	var ub: Button = _tg.get("undo", null)
	if ub != null:
		ub.disabled = _undo.is_empty()
		_paint(ub, not _undo.is_empty())
	var sb2: Button = _tg.get("snap", null)
	if sb2 != null:
		sb2.disabled = not ghost_live
	var ab: Button = _tg.get("autosnap", null)
	if ab != null:
		ab.disabled = not ghost_live or snap_list.is_empty()
	_clear_box(_placebox)
	if placed.is_empty():
		_placebox.add_child(_label("пусто · выбери отсек из библиотеки", 10, Color(0.5, 0.55, 0.65)))
	else:
		for p in placed:
			var uid := int(p["uid"])
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 4)
			var b := _button(String(p["seed"]) + " #" + str(uid), _select_uid.bind(uid), "Выбрать этот отсек")
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_paint(b, uid == sel_uid)
			row.add_child(b)
			var mv := _button("↗", _detach_uid.bind(uid), "Взять этот отсек и нести")
			mv.custom_minimum_size = Vector2(32, 30)
			row.add_child(mv)
			var x := _button("✕", _delete_uid.bind(uid), "Удалить этот отсек")
			x.custom_minimum_size = Vector2(32, 30)
			row.add_child(x)
			_placebox.add_child(row)


func _on_lib_pick(idx: int) -> void:
	if idx <= 0:
		_lib_only = ""
	else:
		var li := idx - 1
		_lib_only = String(VerfLibrary.libs[li]["name"]) if li < VerfLibrary.libs.size() else ""
	_build_lib_list()

func _on_lib_search(t: String) -> void:
	_lib_filter = t.strip_edges().to_lower()
	_build_lib_list()

func _build_lib_list() -> void:
	if _libbox == null:
		return
	_clear_box(_libbox)
	var shown := 0
	for e in VerfLibrary.entries:
		var ee: Dictionary = e
		var libn := String(ee.get("lib", ""))
		if _lib_only != "" and libn != _lib_only:
			continue
		var sd := String(ee["seed"])
		if _lib_filter != "":
			var hay := (String(ee["name"]) + " " + sd + " " + String(ee["cls"]) + " " + String(ee["arch"]) + " " + libn).to_lower()
			if hay.find(_lib_filter) < 0:
				continue
		var b4 := Button.new()
		b4.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b4.custom_minimum_size = Vector2(0, 46)
		b4.clip_text = true
		b4.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b4.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b4.add_theme_font_override("font", _font)
		b4.add_theme_font_size_override("font_size", 10)
		b4.add_theme_color_override("font_color", Verf.HOT)
		b4.add_theme_stylebox_override("normal", _sb_off)
		b4.add_theme_stylebox_override("hover", _sb_off_h)
		var dm: Vector3i = ee["dims"]
		b4.text = "%s · %s\n%d×%d×%d кл · портов %d · %s" % [
			String(ee["name"]), sd, dm.x, dm.y, dm.z, int(ee["ports"]), libn]
		b4.tooltip_text = "Взять «%s» · семя %s · библиотека %s" % [String(ee["name"]), sd, libn]
		b4.pressed.connect(_pick.bind(sd))
		_libbox.add_child(b4)
		shown += 1
	if shown == 0:
		_libbox.add_child(_label("ничего не найдено · сбрось фильтр", 10, Color(0.5, 0.55, 0.65)))


func _dock_points(p: Dictionary) -> Array:
	var real: Array = p["sockets"]
	if not real.is_empty():
		return real
	var out: Array = []
	var cells: PackedVector3Array = p["cells"]
	if cells.is_empty():
		return out
	var own: Dictionary = {}
	for c in cells:
		own[Vector2i(int(round(c.x / CELL)), int(round(c.z / CELL)))] = true
	var dirs: Array = [
		["N", Vector3(0, 0, -1), Vector2i(0, -1)],
		["S", Vector3(0, 0, 1), Vector2i(0, 1)],
		["W", Vector3(-1, 0, 0), Vector2i(-1, 0)],
		["E", Vector3(1, 0, 0), Vector2i(1, 0)]]
	var idx := 0
	for c in cells:
		if idx >= 96:
			break
		var ki := Vector2i(int(round(c.x / CELL)), int(round(c.z / CELL)))
		for dd in dirs:
			var nk: Vector2i = ki + (dd[2] as Vector2i)
			if own.has(nk):
				continue
			var n: Vector3 = dd[1]
			var u := Vector3(0, 1, 0).cross(n)
			if u.length() < 1e-4:
				u = Vector3(1, 0, 0)
			u = u.normalized()
			out.append({
				"gi": 0, "idx": idx, "d": String(dd[0]) + "·авто",
				"center": Vector3(c.x + n.x * CELL * 0.5, c.y, c.z + n.z * CELL * 0.5),
				"n": n, "u": u, "v": Vector3(0, 1, 0),
				"bw": CELL * 0.5, "bh": 0.9, "kind": 0})
			idx += 1
			if idx >= 96:
				break
	return out

func _cells_without_door(uid: int, port: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var r := CELL * 1.6
	for p in placed:
		var mine := int(p["uid"]) == uid
		var cells: PackedVector3Array = p["cells"]
		for c in cells:
			if mine and Vector2(c.x - port.x, c.z - port.z).length() < r:
				continue
			out.append(c)
	return out


func _port_tag(s: Dictionary) -> String:
	return "%.1f×%.1f" % [float(s.get("bw", 0.3)) * 2.0, float(s.get("bh", 0.9)) * 2.0]

func _ports_match(a: Dictionary, b: Dictionary) -> bool:
	if int(a.get("kind", 0)) != int(b.get("kind", 0)):
		return false
	var aw := float(a.get("bw", 0.3))
	var bw2 := float(b.get("bw", 0.3))
	var ah := float(a.get("bh", 0.9))
	var bh2 := float(b.get("bh", 0.9))
	var tw := maxf(0.18, minf(aw, bw2) * 0.28)
	var th := maxf(0.22, minf(ah, bh2) * 0.28)
	return absf(aw - bw2) <= tw and absf(ah - bh2) <= th

func _match_toggle() -> void:
	snap_match = not snap_match
	snap_ix = -1
	snap_sig = ""
	_update_ghost()
	_redraw()
	_hud_tick()
	_refresh()
	_toast("стыковка: " + ("только свой проём" if snap_match else "любые проёмы"), 0)


func _collar_toggle() -> void:
	collars_on = not collars_on
	_build_collars()
	_apply_view()
	_refresh()
	_toast("воротники " + ("вкл" if collars_on else "выкл") + " · стыков " + str(joints.size()), 0)

func _rebuild_joints() -> void:
	joints = []
	for i in placed.size():
		var pa: Dictionary = placed[i]
		var arr_a: Array = pa["sockets"]
		for k in range(i + 1, placed.size()):
			var pb: Dictionary = placed[k]
			var arr_b: Array = pb["sockets"]
			for sa in arr_a:
				var a: Dictionary = sa
				var n: Vector3 = a["n"]
				var ca: Vector3 = a["center"]
				for sb in arr_b:
					var b: Dictionary = sb
					var nb: Vector3 = b["n"]
					if n.dot(nb) > -0.85:
						continue
					var cb2: Vector3 = b["center"]
					var d := cb2 - ca
					var along := d.dot(n)
					if along < 0.04 or along > 1.35:
						continue
					var hw: float = minf(float(a["bw"]), float(b["bw"]))
					var hh: float = minf(float(a["bh"]), float(b["bh"]))
					var lat := (d - n * along).length()
					if lat > maxf(0.15, hw * 0.6):
						continue
					joints.append({
						"a": int(pa["uid"]), "b": int(pb["uid"]),
						"ca": ca, "cb": cb2, "n": n,
						"u": a["u"], "v": a["v"],
						"hw": hw, "hh": hh})

func _cq(a: Vector3, b: Vector3, c: Vector3, d: Vector3, nrm: Vector3) -> void:
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(a)
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(b)
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(c)
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(a)
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(c)
	_col_hull_im.surface_set_normal(nrm)
	_col_hull_im.surface_add_vertex(d)

func _cl(a: Vector3, b: Vector3) -> void:
	_col_line_im.surface_add_vertex(a)
	_col_line_im.surface_add_vertex(b)

func _cring(c0: Vector3, u: Vector3, v: Vector3, hw: float, hh: float) -> void:
	var p0 := c0 - u * hw - v * hh
	var p1 := c0 + u * hw - v * hh
	var p2 := c0 + u * hw + v * hh
	var p3 := c0 - u * hw + v * hh
	_cl(p0, p1)
	_cl(p1, p2)
	_cl(p2, p3)
	_cl(p3, p0)

func _build_collars() -> void:
	if _col_hull_im == null or _col_line_im == null:
		return
	_col_hull_im.clear_surfaces()
	_col_line_im.clear_surfaces()
	if not collars_on or joints.is_empty():
		_col_hull_mi.visible = false
		_col_line_mi.visible = false
		return
	var c: Color = Verf.CORE
	_col_hull_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for jt in joints:
		var j: Dictionary = jt
		var ca: Vector3 = j["ca"]
		var cb: Vector3 = j["cb"]
		var u: Vector3 = (j["u"] as Vector3).normalized()
		var v: Vector3 = (j["v"] as Vector3).normalized()
		var hw: float = float(j["hw"])
		var hh: float = float(j["hh"])
		var a0 := ca - u * hw - v * hh
		var a1 := ca + u * hw - v * hh
		var a2 := ca + u * hw + v * hh
		var a3 := ca - u * hw + v * hh
		var b0 := cb - u * hw - v * hh
		var b1 := cb + u * hw - v * hh
		var b2 := cb + u * hw + v * hh
		var b3 := cb - u * hw + v * hh
		_cq(a0, a1, b1, b0, -v)
		_cq(a1, a2, b2, b1, u)
		_cq(a2, a3, b3, b2, v)
		_cq(a3, a0, b0, b3, -u)
	_col_hull_im.surface_end()
	_col_line_im.surface_begin(Mesh.PRIMITIVE_LINES)
	var neon: float = clampf(float(look["neon"]), 0.0, 4.0)
	var lc := Verf.scaled(c.lerp(Verf.HOT, 0.35), neon)
	var inner: float = clampf(float(look["inner"]), 0.0, 1.0)
	_col_line_im.surface_set_color(Color(lc.r, lc.g, lc.b, 1.0))
	for jt in joints:
		var j2: Dictionary = jt
		var ca2: Vector3 = j2["ca"]
		var cb3: Vector3 = j2["cb"]
		var u2: Vector3 = (j2["u"] as Vector3).normalized()
		var v2: Vector3 = (j2["v"] as Vector3).normalized()
		var hw2: float = float(j2["hw"])
		var hh2: float = float(j2["hh"])
		_cring(ca2, u2, v2, hw2, hh2)
		_cring(cb3, u2, v2, hw2, hh2)
		for sgn in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
			var off := u2 * (hw2 * float(sgn[0])) + v2 * (hh2 * float(sgn[1]))
			_cl(ca2 + off, cb3 + off)
		var span := ca2.distance_to(cb3)
		var ribs := int(floor(span / 0.3))
		for r in range(1, ribs + 1):
			var t := float(r) / float(ribs + 1)
			_col_line_im.surface_set_color(Color(lc.r * inner * 0.8, lc.g * inner * 0.8, lc.b * inner * 0.8, 1.0))
			_cring(ca2.lerp(cb3, t), u2, v2, hw2, hh2)
	_col_line_im.surface_end()
	_col_hull_mi.visible = mode_ix != 2
	_col_line_mi.visible = true


func _hash_key(x: float, z: float) -> Vector2i:
	return Vector2i(int(round(x / CELL)), int(round(z / CELL)))

func _hash_put(c: Vector3, uid: int) -> void:
	var k := _hash_key(c.x, c.z)
	var rec := {"u": uid, "x": c.x, "y": c.y, "z": c.z}
	if _cells_hash.has(k):
		(_cells_hash[k] as Array).append(rec)
	else:
		_cells_hash[k] = [rec]

func _hits_static(cand: PackedVector3Array, skip_uid: int, port: Vector3) -> bool:
	var door := CELL * 1.6
	var r2 := VerfLayout.OVERLAP_R2
	for c in cand:
		var k := _hash_key(c.x, c.z)
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var kk := k + Vector2i(dx, dy)
				if not _cells_hash.has(kk):
					continue
				for e in (_cells_hash[kk] as Array):
					var ed: Dictionary = e
					if absf(c.y - float(ed["y"])) > 0.3:
						continue
					var ex := float(ed["x"])
					var ez := float(ed["z"])
					if skip_uid >= 0 and int(ed["u"]) == skip_uid:
						if Vector2(ex - port.x, ez - port.z).length() < door:
							continue
					var ddx := c.x - ex
					var ddz := c.z - ez
					if ddx * ddx + ddz * ddz < r2:
						return true
	return false

func _docks(p: Dictionary) -> Array:
	if p.has("docks"):
		return p["docks"]
	var d := _dock_points(p)
	p["docks"] = d
	return d


func _apply_bloom() -> void:
	Verf.P["bloom"] = bloom_val
	Verf.P["thresh"] = bloom_thr
	var e := Verf.env
	if e == null or not is_instance_valid(e):
		return
	e.glow_enabled = bloom_val > 0.001
	e.glow_intensity = bloom_val
	e.glow_bloom = 0.0
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	e.glow_hdr_threshold = bloom_thr
	e.glow_hdr_scale = 1.0

func _push_neon() -> void:
	var ne := clampf(float(look["neon"]), 0.0, 4.0)
	var gl := clampf(float(look["glow"]), 0.0, 2.0)
	for p in placed:
		var n: Node = p["node"]
		if not is_instance_valid(n):
			continue
		var mg: ShaderMaterial = n.get("_mat_gpu")
		if mg != null:
			mg.set_shader_parameter("glow_amount", gl * ne)

func _surf_counts() -> Array:
	var em := 0
	var gl := 0
	var gt := 0
	for p in placed:
		var n: Node = p["node"]
		if not is_instance_valid(n):
			continue
		var sc: PackedByteArray = n.get("_surf_class")
		for c in sc:
			if c == 1:
				em += 1
			elif c == 2:
				gl += 1
			elif c == 3:
				gt += 1
	return [em, gl, gt]


func _rib_toggle() -> void:
	rib_on = not rib_on
	var b: Button = _tg.get("rib", null)
	if b != null:
		b.text = "РОВНАЯ ЛЕНТА · " + ("ВКЛ" if rib_on else "ВЫКЛ")
	_paint(b, rib_on)
	_apply_view()
	_rib_sig = ""
	_draw_ribbon(true)
	_toast("ровная лента " + ("вкл · ширина в пикселях" if rib_on else "выкл · лента комнаты"), 0)

func _draw_ribbon(force: bool = false) -> void:
	if _rib_im == null:
		return
	if not rib_on or cam == null:
		if _rib_im.get_surface_count() > 0:
			_rib_im.clear_surfaces()
		_rib_mi.visible = false
		return
	_rib_mi.visible = true
	var cp := cam.global_position
	var cf := -cam.global_transform.basis.z
	var cu := cam.global_transform.basis.y
	var vh := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var sig := "%d|%d|%.2f|%.2f|%.1f|%d|%s|%.2f" % [placed.size(), joints.size(), rib_width, rib_inner, rib_dist, rib_cap, Verf.pal, float(look["neon"])]
	var dirty := force or sig != _rib_sig
	if not dirty:
		if cp.distance_to(_rib_cam) > 0.01:
			dirty = true
		elif cf.dot(_rib_fwd) < 0.999995:
			dirty = true
		elif absf(cam.fov - _rib_fov) > 0.01:
			dirty = true
	if not dirty:
		return
	_rib_sig = sig
	_rib_cam = cp
	_rib_fwd = cf
	_rib_fov = cam.fov
	var focal := vh / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	var lc := Verf.scaled(Verf.CORE.lerp(Verf.HOT, 0.35), clampf(float(look["neon"]), 0.0, 4.0))
	var cue := clampf(float(look["cue"]), 0.0, 1.0)
	var span := maxf(2.0, float(look.get("fog", 17.0)))
	var lift := 0.004
	var budget := maxi(200, rib_cap)
	var used := 0
	_rib_im.clear_surfaces()
	_rib_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for pass_i in 2:
		for p in placed:
			var n: Node = p["node"]
			if not is_instance_valid(n):
				continue
			var xf: Transform3D = (n as Node3D).transform
			var ea: PackedVector3Array = n.get("_ea")
			var eb: PackedVector3Array = n.get("_eb")
			var en: PackedVector3Array = n.get("_en")
			var es: PackedByteArray = n.get("_es")
			var cnt := mini(ea.size(), mini(eb.size(), en.size()))
			for i in cnt:
				if used >= budget:
					break
				var strong: bool = i < es.size() and es[i] != 0
				if pass_i == 0 and not strong:
					continue
				if pass_i == 1 and strong:
					continue
				var A := xf * ea[i]
				var B := xf * eb[i]
				var mid := (A + B) * 0.5
				var to_cam := cp - mid
				if to_cam.length() > rib_dist:
					continue
				var dv := B - A
				var dl := dv.length()
				if dl < 1e-7:
					continue
				var d := dv / dl
				var lat := d.cross(to_cam)
				if lat.length() < 1e-5:
					lat = d.cross(cu)
				if lat.length() < 1e-5:
					lat = d.cross(cf)
				if lat.length() < 1e-5:
					continue
				lat = lat.normalized()
				var nn := (xf.basis * en[i]).normalized()
				if nn.dot(to_cam) < 0.0:
					nn = -nn
				var za := maxf((A - cp).dot(cf), 0.15)
				var zb := maxf((B - cp).dot(cf), 0.15)
				var unit := rib_width * 0.5 / focal
				var ha := clampf(unit * za, 0.0002, 0.12)
				var hb := clampf(unit * zb, 0.0002, 0.12)
				var ca := A + nn * lift
				var cb := B + nn * lift
				var la := lat * ha
				var lb := lat * hb
				var fade := 1.0 - cue * 0.8 * clampf(((za + zb) * 0.5) / span, 0.0, 1.0)
				var al := fade if strong else fade * rib_inner
				var col := Color(lc.r, lc.g, lc.b, clampf(al, 0.0, 1.0))
				_rib_im.surface_set_color(col)
				var v0 := ca - la
				var v1 := ca + la
				var v2 := cb + lb
				var v3 := cb - lb
				_rib_im.surface_add_vertex(v0)
				_rib_im.surface_add_vertex(v1)
				_rib_im.surface_add_vertex(v2)
				_rib_im.surface_add_vertex(v0)
				_rib_im.surface_add_vertex(v2)
				_rib_im.surface_add_vertex(v3)
				used += 1
		if used >= budget:
			break
	_rib_im.surface_end()
