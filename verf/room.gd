class_name VerfRoom
extends Node3D

const LIFT: float = 0.003
const BASE_PX: float = 1.6
const DETAIL_K: float = 0.63
const CELL: float = 0.6
const TICK: float = 0.10
const WELD_MM: float = 1000.0
const FOG_REF: float = 18.0
const VER: String = "room v27"
const CACHE_VER: String = "c4"
const CACHE_PATH: String = "user://verf_room_cache.res"

const LINE_SHADER: Shader = preload("res://verf/line.gdshader")
const HULL_SHADER: Shader = preload("res://verf/hull.gdshader")
const GLOW_SHADER: Shader = preload("res://verf/glow.gdshader")

var _mi: MeshInstance3D = null
var _ml: MeshInstance3D = null
var _ok: bool = false
var _gpu: bool = true
var _cpu_ready: bool = false
var _msaa_done: bool = false
var _spawn: Vector3 = Vector3.ZERO
var _info: String = "комната не собрана"
var _px: float = 0.0
var _upd: int = 0
var _acc: float = 0.0
var _force: bool = true
var _last_cam: Vector3 = Vector3(1e9, 1e9, 1e9)
var _last_fwd: Vector3 = Vector3.ZERO
var _last_fov: float = -1.0
var _last_vh: float = -1.0
var _last_ss: float = -1.0
var _last_vs: Vector2 = Vector2.ZERO
var _last_focal: float = -1.0

var _hp: PackedVector3Array = PackedVector3Array()
var _hn: PackedVector3Array = PackedVector3Array()
var _fp: PackedVector3Array = PackedVector3Array()
var _fn: PackedVector3Array = PackedVector3Array()
var _gp: PackedVector3Array = PackedVector3Array()
var _gn: PackedVector3Array = PackedVector3Array()
var _tp: PackedVector3Array = PackedVector3Array()
var _tn: PackedVector3Array = PackedVector3Array()
var _ea: PackedVector3Array = PackedVector3Array()
var _eb: PackedVector3Array = PackedVector3Array()
var _en: PackedVector3Array = PackedVector3Array()
var _es: PackedByteArray = PackedByteArray()
var _lp: PackedVector3Array = PackedVector3Array()
var _lc: PackedColorArray = PackedColorArray()
var _li: PackedInt32Array = PackedInt32Array()
var _surf_class: PackedByteArray = PackedByteArray()
var _st_mesh: ArrayMesh = null
var _ln_mesh: ArrayMesh = null

var _mat_h: ShaderMaterial = null
var _mat_f: ShaderMaterial = null
var _mat_g: ShaderMaterial = null
var _mat_t: ShaderMaterial = null
var _mat_l: StandardMaterial3D = null
var _mat_gpu: ShaderMaterial = null

var _groups: Array = []
var _ports: Array = []
var _cells_w: PackedVector3Array = PackedVector3Array()
var _deck_cells: PackedVector3Array = PackedVector3Array()
var _deck_n: int = 0

static var current: VerfRoom = null

static func from_json(path: String) -> Dictionary:
	var inst := VerfRoom.new()
	var res := inst.load_mesh(path)
	if bool(res["ok"]):
		current = inst
	return res

static func drop_cache() -> void:
	if FileAccess.file_exists(CACHE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE_PATH))

static func stat() -> String:
	if current != null and is_instance_valid(current):
		var gl := 0.0
		if Verf.env != null:
			gl = Verf.env.glow_intensity if Verf.env.glow_enabled else 0.0
		return current._info + (" · линия GPU" if current._gpu else " · линия CPU") + " · bloom %.2f" % gl
	return "комната не собрана"

static func px_now() -> float:
	if current != null and is_instance_valid(current):
		return current._px
	return 0.0

static func updates() -> int:
	if current != null and is_instance_valid(current):
		return current._upd
	return 0

static func restyle() -> void:
	if current != null and is_instance_valid(current):
		current.rebuild()

static func tick(cam: Camera3D, delta: float) -> void:
	if current != null and is_instance_valid(current):
		current.tick_lines(cam, delta)

static func sockets() -> Array:
	if current != null and is_instance_valid(current):
		return current._ports
	return []

static func cells_world() -> PackedVector3Array:
	if current != null and is_instance_valid(current):
		return current._cells_w
	return PackedVector3Array()

func room_cells() -> PackedVector3Array:
	return _cells_w

func room_ports() -> Array:
	return _ports

func room_spawn() -> Vector3:
	return _spawn

func room_info() -> String:
	return _info

func deck_cells() -> PackedVector3Array:
	return _deck_cells

func deck_parts() -> int:
	return _deck_n

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_G:
			_gpu = not _gpu
			_force = true
			rebuild()
			print("[ВЕРФЬ] линия комнаты: ", "GPU" if _gpu else "CPU")

func _v3(a: Variant) -> Vector3:
	if typeof(a) != TYPE_ARRAY:
		return Vector3.ZERO
	var arr: Array = a
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))

func _group_xf(gi: int) -> Transform3D:
	if gi < 0 or gi >= _groups.size():
		return Transform3D.IDENTITY
	var gd: Dictionary = _groups[gi]
	return Transform3D(Basis(Vector3.UP, float(gd.get("rot", 0.0))), _v3(gd.get("off", [0, 0, 0])))

func _ch(x: float) -> float:
	if x <= 0.04045:
		return x / 12.92
	return pow((x + 0.055) / 1.055, 2.4)

func _s2l(c: Color) -> Color:
	return Color(_ch(c.r), _ch(c.g), _ch(c.b), c.a)

func _scaled(c: Color, k: float) -> Color:
	var l: Color = _s2l(c)
	return Color(l.r * k, l.g * k, l.b * k, 1.0)

func _raw(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt: String = f.get_as_text()
	f.close()
	var j: Variant = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		return {}
	return j as Dictionary

func _sig(path: String) -> String:
	var mt: int = FileAccess.get_modified_time(path)
	var sz: int = 0
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f != null:
		sz = int(f.get_length())
		f.close()
	return VER + "|" + CACHE_VER + "|" + path + "|" + str(mt) + "|" + str(sz)

func _mk_mat(additive: bool) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.disable_ambient_light = true
	m.metallic = 0.0
	m.roughness = 1.0
	if additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		m.set("disable_fog", true)
	else:
		m.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	return m

func _newell(vs: Array, V: Array) -> Vector3:
	var cnt: int = vs.size()
	if cnt < 3:
		return Vector3.UP
	var n: Vector3 = Vector3.ZERO
	for i in cnt:
		var a: Vector3 = _v3(V[int(vs[i])])
		var b: Vector3 = _v3(V[int(vs[(i + 1) % cnt])])
		n.x += (a.y - b.y) * (a.z + b.z)
		n.y += (a.z - b.z) * (a.x + b.x)
		n.z += (a.x - b.x) * (a.y + b.y)
	if n.length() < 1e-7:
		return Vector3.UP
	return n.normalized()

func _focal_now(ss: float) -> float:
	var vh: float = maxf(Verf.view_size.y * ss, 1.0)
	return vh / (2.0 * tan(deg_to_rad(70.0) * 0.5))

func _push_hull() -> void:
	if _mat_h == null:
		return
	_mat_h.set_shader_parameter("core_col", _raw(Verf.CORE))
	_mat_h.set_shader_parameter("bg_col", _raw(Verf.BG))
	_mat_h.set_shader_parameter("glow_col", _raw(Verf.GLOW))
	_mat_h.set_shader_parameter("glow_amount", clampf(float(Verf.P.get("glow", 0.68)), 0.0, 2.0))
	_mat_h.set_shader_parameter("shell", clampf(float(Verf.P.get("shell", 0.8)), 0.05, 1.0))
	_mat_h.set_shader_parameter("cue", clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0))
	_mat_h.set_shader_parameter("fog_span", FOG_REF)

func _push_one_glow(m: ShaderMaterial, k: int) -> void:
	if m == null:
		return
	var face: float = clampf(float(Verf.P.get("face", 0.55)), 0.0, 2.0)
	var neon: float = clampf(float(Verf.P.get("neon", 1.15)), 0.0, 4.0)
	m.set_shader_parameter("kind", k)
	m.set_shader_parameter("core_col", _raw(Verf.CORE))
	m.set_shader_parameter("hot_col", _raw(Verf.HOT))
	m.set_shader_parameter("glow_col", _raw(Verf.GLOW))
	m.set_shader_parameter("strength", face * neon / 1.15)
	m.set_shader_parameter("glow_amount", clampf(float(Verf.P.get("glow", 0.68)), 0.0, 2.0))
	m.set_shader_parameter("glass_amount", clampf(float(Verf.P.get("glass", 0.45)), 0.0, 1.0))
	m.set_shader_parameter("field_pow", clampf(float(Verf.P.get("field", 0.84)), 0.0, 2.0))
	m.set_shader_parameter("cue", clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0))
	m.set_shader_parameter("fog_span", FOG_REF)

func _push_glow() -> void:
	_push_one_glow(_mat_f, 0)
	_push_one_glow(_mat_g, 1)
	_push_one_glow(_mat_t, 2)

func _push_gpu() -> void:
	if _mat_gpu == null:
		return
	var ss: float = clampf(float(Verf.P.get("ss", 2.0)), 0.5, 3.0)
	var wpx: float = clampf(float(Verf.P.get("width", 1.0)), 0.2, 6.0) * BASE_PX
	var focal: float = _focal_now(ss)
	_mat_gpu.set_shader_parameter("res", Verf.view_size * ss)
	_mat_gpu.set_shader_parameter("width_px", wpx * ss)
	_mat_gpu.set_shader_parameter("detail_k", DETAIL_K)
	_mat_gpu.set_shader_parameter("inner", clampf(float(Verf.P.get("inner", 0.59)), 0.0, 1.0))
	_mat_gpu.set_shader_parameter("cue", clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0))
	_mat_gpu.set_shader_parameter("fog_span", maxf(2.0, float(Verf.P.get("fog", 17.0))))
	_mat_gpu.set_shader_parameter("glow_amount", clampf(float(Verf.P.get("glow", 0.68)), 0.0, 2.0))
	_mat_gpu.set_shader_parameter("core_col", _raw(Verf.CORE))
	_mat_gpu.set_shader_parameter("hot_col", _raw(Verf.HOT))
	_mat_gpu.set_shader_parameter("glow_col", _raw(Verf.GLOW))
	_last_ss = ss
	_last_vs = Verf.view_size
	_last_focal = focal

func _make_mats() -> void:
	_mat_h = ShaderMaterial.new()
	_mat_h.shader = HULL_SHADER
	_mat_f = ShaderMaterial.new()
	_mat_f.shader = GLOW_SHADER
	_mat_g = ShaderMaterial.new()
	_mat_g.shader = GLOW_SHADER
	_mat_t = ShaderMaterial.new()
	_mat_t.shader = GLOW_SHADER
	_mat_l = _mk_mat(true)
	_mat_gpu = ShaderMaterial.new()
	_mat_gpu.shader = LINE_SHADER
	_push_hull()
	_push_glow()
	_push_gpu()

func _add_surf(mesh: ArrayMesh, pos: PackedVector3Array, nrm: PackedVector3Array, cls: int) -> void:
	if pos.is_empty():
		return
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	if nrm.size() == pos.size():
		a[Mesh.ARRAY_NORMAL] = nrm
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_surf_class.append(cls)

func _build_static() -> ArrayMesh:
	_surf_class = PackedByteArray()
	var mesh: ArrayMesh = ArrayMesh.new()
	_add_surf(mesh, _hp, _hn, 0)
	_add_surf(mesh, _fp, _fn, 1)
	_add_surf(mesh, _gp, _gn, 2)
	_add_surf(mesh, _tp, _tn, 3)
	return mesh

func _bind_static(mesh: ArrayMesh) -> void:
	if mesh == null:
		return
	for i in mesh.get_surface_count():
		var cls: int = 0
		if i < _surf_class.size():
			cls = int(_surf_class[i])
		var m: Material = _mat_h
		if cls == 1:
			m = _mat_f
		elif cls == 2:
			m = _mat_g
		elif cls == 3:
			m = _mat_t
		mesh.surface_set_material(i, m)

func _build_gpu() -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()
	var n: int = _ea.size()
	if n == 0:
		return mesh
	var vp := PackedVector3Array()
	var vn := PackedVector3Array()
	var vu := PackedVector2Array()
	var vt := PackedFloat32Array()
	var vi := PackedInt32Array()
	vp.resize(n * 4)
	vn.resize(n * 4)
	vu.resize(n * 4)
	vt.resize(n * 16)
	vi.resize(n * 6)
	for i in n:
		var A: Vector3 = _ea[i]
		var B: Vector3 = _eb[i]
		var N: Vector3 = _en[i]
		var dv: Vector3 = B - A
		var dl: float = dv.length()
		var dx: float = 1.0
		var dy: float = 0.0
		var dz: float = 0.0
		if dl > 1e-7:
			dx = dv.x / dl
			dy = dv.y / dl
			dz = dv.z / dl
		var mag: float = 0.5
		if _es[i] != 0:
			mag = 1.0
		var b: int = i * 4
		vp[b] = A
		vp[b + 1] = A
		vp[b + 2] = B
		vp[b + 3] = B
		vn[b] = N
		vn[b + 1] = N
		vn[b + 2] = N
		vn[b + 3] = N
		var o: int = b * 4
		for k in 4:
			vt[o] = dx
			vt[o + 1] = dy
			vt[o + 2] = dz
			vt[o + 3] = 1.0
			o += 4
		vu[b] = Vector2(0.0, -mag)
		vu[b + 1] = Vector2(0.0, mag)
		vu[b + 2] = Vector2(1.0, mag)
		vu[b + 3] = Vector2(1.0, -mag)
		var q: int = i * 6
		vi[q] = b
		vi[q + 1] = b + 1
		vi[q + 2] = b + 2
		vi[q + 3] = b
		vi[q + 4] = b + 2
		vi[q + 5] = b + 3
	var a: Array = []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = vp
	a[Mesh.ARRAY_NORMAL] = vn
	a[Mesh.ARRAY_TEX_UV] = vu
	a[Mesh.ARRAY_TANGENT] = vt
	a[Mesh.ARRAY_INDEX] = vi
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return mesh

func _ensure_cpu() -> void:
	if _cpu_ready:
		return
	var n: int = _ea.size()
	_lp.resize(n * 4)
	_lc.resize(n * 4)
	_li.resize(n * 6)
	for i in n:
		var up: Vector3 = _en[i] * LIFT
		var lat: Vector3 = _en[i].cross(Vector3.UP) * 0.004
		if lat.length() < 1e-6:
			lat = Vector3.RIGHT * 0.004
		var b: int = i * 4
		_lp[b] = _ea[i] + up - lat
		_lp[b + 1] = _ea[i] + up + lat
		_lp[b + 2] = _eb[i] + up + lat
		_lp[b + 3] = _eb[i] + up - lat
		var c: Color = Color(1.0, 0.4, 0.5, 1.0)
		_lc[b] = c
		_lc[b + 1] = c
		_lc[b + 2] = c
		_lc[b + 3] = c
		var q: int = i * 6
		_li[q] = b
		_li[q + 1] = b + 1
		_li[q + 2] = b + 2
		_li[q + 3] = b
		_li[q + 4] = b + 2
		_li[q + 5] = b + 3
	_cpu_ready = true

func _mesh_lines() -> ArrayMesh:
	_ensure_cpu()
	var mesh: ArrayMesh = ArrayMesh.new()
	if _lp.size() > 0:
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = _lp
		a[Mesh.ARRAY_COLOR] = _lc
		a[Mesh.ARRAY_INDEX] = _li
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, _mat_l)
	return mesh

func _clear_overrides(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	for si in mi.mesh.get_surface_count():
		mi.set_surface_override_material(si, null)

func _apply_lines() -> void:
	if _ml == null or not is_instance_valid(_ml):
		return
	if _gpu:
		_push_gpu()
		if _ln_mesh == null:
			_ln_mesh = _build_gpu()
		if _ln_mesh.get_surface_count() > 0:
			_ln_mesh.surface_set_material(0, _mat_gpu)
		_ml.mesh = _ln_mesh
	else:
		_ml.mesh = _mesh_lines()
	_clear_overrides(_ml)

func rebuild() -> void:
	if not _ok:
		return
	if _mi == null or not is_instance_valid(_mi):
		return
	_push_hull()
	_push_glow()
	_force = true
	_bind_static(_st_mesh)
	_mi.mesh = _st_mesh
	_clear_overrides(_mi)
	_apply_lines()

func tick_lines(cam: Camera3D, delta: float) -> void:
	if not _ok:
		return
	if _ml == null or cam == null:
		return
	if not is_instance_valid(_ml):
		return
	if not is_inside_tree():
		return
	if not _msaa_done:
		_msaa_done = true
		var vp := get_viewport()
		if vp != null:
			vp.msaa_3d = Viewport.MSAA_4X
	if _gpu:
		var ss: float = clampf(float(Verf.P.get("ss", 2.0)), 0.5, 3.0)
		_px = clampf(float(Verf.P.get("width", 1.0)), 0.2, 6.0) * BASE_PX
		if _mat_gpu != null:
			var vh: float = maxf(Verf.view_size.y * ss, 1.0)
			var focal: float = vh / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
			if absf(ss - _last_ss) > 0.001 or Verf.view_size.distance_to(_last_vs) > 0.5 or absf(focal - _last_focal) > 0.5:
				_last_ss = ss
				_last_vs = Verf.view_size
				_last_focal = focal
				_mat_gpu.set_shader_parameter("res", Verf.view_size * ss)
				_mat_gpu.set_shader_parameter("width_px", _px * ss)
		return
	_ensure_cpu()
	_acc += delta
	var cp: Vector3 = cam.global_position
	var cf: Vector3 = -cam.global_transform.basis.z
	var cu: Vector3 = cam.global_transform.basis.y
	var vh2: float = float(Verf.view_size.y)
	var dirty: bool = _force
	if not dirty:
		if cp.distance_to(_last_cam) > 0.02:
			dirty = true
		elif cf.dot(_last_fwd) < 0.99993:
			dirty = true
		elif absf(cam.fov - _last_fov) > 0.01:
			dirty = true
		elif absf(vh2 - _last_vh) > 0.5:
			dirty = true
	if not dirty:
		return
	if _acc < TICK and not _force:
		return
	_acc = 0.0
	_force = false
	_last_cam = cp
	_last_fwd = cf
	_last_fov = cam.fov
	_last_vh = vh2
	var focal2: float = vh2 / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	if focal2 < 1.0:
		focal2 = 1.0
	var wpx: float = clampf(float(Verf.P.get("width", 1.0)), 0.2, 6.0) * BASE_PX
	_px = wpx
	var inner: float = clampf(float(Verf.P.get("inner", 0.59)), 0.0, 1.0)
	var neon: float = clampf(float(Verf.P.get("neon", 1.15)), 0.0, 4.0)
	var cue: float = clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0)
	var span: float = maxf(2.0, float(Verf.P.get("fog", 17.0)))
	var lc: Color = _scaled(Verf.CORE.lerp(Verf.HOT, 0.35), neon)
	var n: int = _ea.size()
	for i in n:
		var A: Vector3 = _ea[i]
		var B: Vector3 = _eb[i]
		var mid: Vector3 = (A + B) * 0.5
		var to_cam: Vector3 = cp - mid
		var dv: Vector3 = B - A
		var dl: float = dv.length()
		if dl < 1e-7:
			continue
		var d: Vector3 = dv / dl
		var lat_dir: Vector3 = d.cross(to_cam)
		if lat_dir.length() < 1e-5:
			lat_dir = d.cross(cu)
		if lat_dir.length() < 1e-5:
			lat_dir = d.cross(cf)
		if lat_dir.length() < 1e-5:
			continue
		lat_dir = lat_dir.normalized()
		var nn: Vector3 = _en[i]
		if nn.dot(to_cam) < 0.0:
			nn = -nn
		var za: float = maxf((A - cp).dot(cf), 0.15)
		var zb: float = maxf((B - cp).dot(cf), 0.15)
		var strong: bool = _es[i] != 0
		var k: float = DETAIL_K
		if strong:
			k = 1.0
		var unit: float = wpx * k * 0.5 / focal2
		var ha: float = clampf(unit * za, 0.0002, 0.08)
		var hb: float = clampf(unit * zb, 0.0002, 0.08)
		var ca: Vector3 = A + nn * (LIFT + ha * 0.85)
		var cb: Vector3 = B + nn * (LIFT + hb * 0.85)
		var la: Vector3 = lat_dir * ha
		var lb: Vector3 = lat_dir * hb
		var b: int = i * 4
		_lp[b] = ca - la
		_lp[b + 1] = ca + la
		_lp[b + 2] = cb + lb
		_lp[b + 3] = cb - lb
		var zm: float = (za + zb) * 0.5
		var fade: float = 1.0 - cue * 0.8 * clampf(zm / span, 0.0, 1.0)
		var alpha: float = fade
		if not strong:
			alpha = fade * inner * 0.9
		var c: Color = Color(lc.r, lc.g, lc.b, clampf(alpha, 0.0, 1.0))
		_lc[b] = c
		_lc[b + 1] = c
		_lc[b + 2] = c
		_lc[b + 3] = c
	_upd += 1
	_ml.mesh = _mesh_lines()
	_clear_overrides(_ml)

func _mount(mn: Vector3, mx: Vector3, res: Dictionary) -> void:
	_make_mats()
	Verf.P["bloom"] = 0.0
	Verf.push_all()
	if Verf.env != null:
		Verf.env.glow_enabled = false
		Verf.env.glow_intensity = 0.0
	name = "Room"
	_mi = MeshInstance3D.new()
	_mi.name = "RoomMesh"
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)
	_ml = MeshInstance3D.new()
	_ml.name = "RoomLines"
	_ml.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ml)
	var pad: float = 0.5
	_ml.custom_aabb = AABB(mn - Vector3(pad, pad, pad), (mx - mn) + Vector3(pad, pad, pad) * 2.0)
	_ok = true
	_force = true
	_upd = 0
	_bind_static(_st_mesh)
	_mi.mesh = _st_mesh
	_apply_lines()
	res["ok"] = true
	res["node"] = self
	res["faces"] = _hp
	res["spawn"] = _spawn
	res["info"] = _info

func load_mesh(path: String) -> Dictionary:
	var res: Dictionary = {"ok": false, "why": "", "node": null,
		"faces": PackedVector3Array(), "spawn": Vector3.ZERO, "info": ""}
	var _t0: int = Time.get_ticks_msec()
	var sg: String = _sig(path)

	if ResourceLoader.exists(CACHE_PATH):
		var c: VerfRoomCache = load(CACHE_PATH) as VerfRoomCache
		if c != null and c.sig == sg and c.mesh_static != null:
			_ea = c.ea
			_eb = c.eb
			_en = c.en
			_es = c.es
			_ports = c.ports
			_cells_w = c.cells
			_spawn = c.spawn
			_info = c.info
			_st_mesh = c.mesh_static
			_ln_mesh = c.mesh_lines
			_surf_class = c.surf_class
			_deck_cells = c.deck_cells
			_deck_n = c.deck_n
			_hp = _st_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if _st_mesh.get_surface_count() > 0 else PackedVector3Array()
			_cpu_ready = false
			_mount(c.box_min, c.box_max, res)
			print("[ВЕРФЬ] комната из кэша · ", Time.get_ticks_msec() - _t0, " мс")
			return res

	var j: Dictionary = _read(path)
	var _t_read: int = Time.get_ticks_msec()
	if j.is_empty():
		res["why"] = "не читается " + path
		return res
	var parts: Array = j.get("parts", [])
	if parts.is_empty():
		res["why"] = "в json нет массива parts"
		return res

	var cap_h: int = 0
	var cap_e: int = 0
	var cap_g: int = 0
	var cap_t: int = 0
	var cap_edge: int = 0
	for p in parts:
		var pd0: Dictionary = p
		for f0 in pd0.get("F", []):
			var fd0: Dictionary = f0
			var nv0: int = (fd0.get("v", []) as Array).size()
			if nv0 < 3:
				continue
			var tri0: int = (nv0 - 2) * 3
			if int(fd0.get("gate", 0)) != 0:
				cap_t += tri0
			elif int(fd0.get("em", 0)) != 0:
				cap_e += tri0
			elif int(fd0.get("glass", 0)) != 0:
				cap_g += tri0
			else:
				cap_h += tri0
		cap_edge += (pd0.get("E", []) as Array).size()

	_hp.resize(cap_h)
	_hn.resize(cap_h)
	_fp.resize(cap_e)
	_fn.resize(cap_e)
	_gp.resize(cap_g)
	_gn.resize(cap_g)
	_tp.resize(cap_t)
	_tn.resize(cap_t)
	_ea.resize(cap_edge)
	_eb.resize(cap_edge)
	_en.resize(cap_edge)
	_es.resize(cap_edge)

	var ih: int = 0
	var ie: int = 0
	var ig: int = 0
	var it: int = 0
	var iedge: int = 0
	_lp = PackedVector3Array()
	_lc = PackedColorArray()
	_li = PackedInt32Array()
	_cpu_ready = false
	_groups = j.get("groups", [])
	_ports = []
	_cells_w = PackedVector3Array()
	_deck_cells = PackedVector3Array()
	_deck_n = 0

	var bb: Dictionary = j.get("bbox", {})
	var bsz: Vector3 = _v3(bb.get("size", [10, 3, 10]))
	var maxd: float = maxf(bsz.x, maxf(bsz.y, bsz.z))
	if maxd < 0.001:
		maxd = 10.0

	var tiles: Array[Vector3] = []
	var mn: Vector3 = Vector3(1e18, 1e18, 1e18)
	var mx: Vector3 = Vector3(-1e18, -1e18, -1e18)
	var nf: int = 0
	var ne: int = 0
	var ns: int = 0
	var dup: int = 0
	var hit_n: int = 0
	var seen: Dictionary = {}

	for p in parts:
		var pd: Dictionary = p
		var is_deck: bool = int(pd.get("deck", 0)) != 0
		if is_deck:
			_deck_n += 1
		var raw: Array = pd.get("V", [])
		var V: Array[Vector3] = []
		V.resize(raw.size())
		for ai in raw.size():
			var aa: Array = raw[ai]
			var q := Vector3(float(aa[0]), float(aa[1]), float(aa[2]))
			V[ai] = q
			mn.x = minf(mn.x, q.x)
			mn.y = minf(mn.y, q.y)
			mn.z = minf(mn.z, q.z)
			mx.x = maxf(mx.x, q.x)
			mx.y = maxf(mx.y, q.y)
			mx.z = maxf(mx.z, q.z)
		if V.is_empty():
			continue
		var F: Array = pd.get("F", [])
		var E: Array = pd.get("E", [])
		var FN: Array[Vector3] = []
		var FC: Array[Vector3] = []
		FN.resize(F.size())
		FC.resize(F.size())
		for fi in F.size():
			var fd: Dictionary = F[fi]
			var vs: Array = fd.get("v", [])
			var vn: int = vs.size()
			if vn < 3:
				FN[fi] = Vector3.UP
				FC[fi] = Vector3.ZERO
				continue
			var n: Vector3 = Vector3.ZERO
			if fd.has("n"):
				n = _v3(fd["n"])
			if n.length() < 0.5:
				n = _newell(vs, raw)
			n = n.normalized()
			var c: Vector3 = Vector3.ZERO
			for i in vn:
				c += V[int(vs[i])]
			c /= float(vn)
			FN[fi] = n
			FC[fi] = c
			nf += 1
			var gt: int = int(fd.get("gate", 0))
			var em: int = int(fd.get("em", 0))
			var gl: int = int(fd.get("glass", 0))
			var p0: Vector3 = V[int(vs[0])]
			if gt != 0:
				var nl: Vector3 = n * LIFT
				for i in range(1, vn - 1):
					_tp[it] = p0 + nl
					_tp[it + 1] = V[int(vs[i])] + nl
					_tp[it + 2] = V[int(vs[i + 1])] + nl
					_tn[it] = n
					_tn[it + 1] = n
					_tn[it + 2] = n
					it += 3
			elif em != 0:
				var nl2: Vector3 = n * LIFT
				for i in range(1, vn - 1):
					_fp[ie] = p0 + nl2
					_fp[ie + 1] = V[int(vs[i])] + nl2
					_fp[ie + 2] = V[int(vs[i + 1])] + nl2
					_fn[ie] = n
					_fn[ie + 1] = n
					_fn[ie + 2] = n
					ie += 3
			elif gl != 0:
				var nl3: Vector3 = n * LIFT
				for i in range(1, vn - 1):
					_gp[ig] = p0 + nl3
					_gp[ig + 1] = V[int(vs[i])] + nl3
					_gp[ig + 2] = V[int(vs[i + 1])] + nl3
					_gn[ig] = n
					_gn[ig + 1] = n
					_gn[ig + 2] = n
					ig += 3
			else:
				if n.y > 0.85 and c.y > -0.03 and c.y < 0.06:
					tiles.append(c)
					if is_deck:
						_deck_cells.append(Vector3(roundf(c.x / CELL) * CELL, 0.0, roundf(c.z / CELL) * CELL))
				for i in range(1, vn - 1):
					_hp[ih] = p0
					_hp[ih + 1] = V[int(vs[i])]
					_hp[ih + 2] = V[int(vs[i + 1])]
					_hn[ih] = n
					_hn[ih + 1] = n
					_hn[ih + 2] = n
					ih += 3
		var adj: Dictionary = {}
		var vfaces: Dictionary = {}
		var vf_ready: bool = false
		for fi in F.size():
			var vs2: Array = (F[fi] as Dictionary).get("v", [])
			var cnt2: int = vs2.size()
			for i in cnt2:
				var a2: int = int(vs2[i])
				var b2: int = int(vs2[(i + 1) % cnt2])
				var key: int = mini(a2, b2) * 1000000 + maxi(a2, b2)
				if not adj.has(key):
					adj[key] = [fi]
				else:
					(adj[key] as Array).append(fi)
		for e in E:
			var ea: Array = e
			if ea.size() < 2:
				continue
			var ai: int = int(ea[0])
			var bi: int = int(ea[1])
			if ai >= V.size() or bi >= V.size():
				continue
			var A: Vector3 = V[ai]
			var B: Vector3 = V[bi]
			var dv: Vector3 = B - A
			var dl: float = dv.length()
			if dl < 1e-7:
				continue
			var qa := Vector3i(int(round(A.x * WELD_MM)), int(round(A.y * WELD_MM)), int(round(A.z * WELD_MM)))
			var qb := Vector3i(int(round(B.x * WELD_MM)), int(round(B.y * WELD_MM)), int(round(B.z * WELD_MM)))
			if qa == qb:
				continue
			var lo: Vector3i = qa
			var hi: Vector3i = qb
			var swap: bool = false
			if qa.x > qb.x:
				swap = true
			elif qa.x == qb.x:
				if qa.y > qb.y:
					swap = true
				elif qa.y == qb.y and qa.z > qb.z:
					swap = true
			if swap:
				lo = qb
				hi = qa
			var bucket: Dictionary
			if seen.has(lo):
				bucket = seen[lo]
			else:
				bucket = {}
				seen[lo] = bucket
			if bucket.has(hi):
				dup += 1
				continue
			bucket[hi] = true
			ne += 1
			var d: Vector3 = dv / dl
			var is_free: bool = false
			if ea.size() > 2:
				is_free = int(ea[2]) != 0
			var N: Vector3 = Vector3.ZERO
			if ea.size() > 3 and typeof(ea[3]) == TYPE_ARRAY:
				N = _v3(ea[3])
				if N.length() > 0.5:
					hit_n += 1
			var fs: Array = adj.get(mini(ai, bi) * 1000000 + maxi(ai, bi), [])
			if N.length() < 0.5:
				if fs.size() == 1:
					N = FN[int(fs[0])]
				elif fs.size() >= 2:
					var n1: Vector3 = FN[int(fs[0])]
					var n2: Vector3 = FN[int(fs[1])]
					if n1.dot(n2) >= 0.4:
						N = (n1 + n2).normalized()
					else:
						N = (n1 + n2).normalized()
						if N.length() < 0.3:
							N = n1
			if N.length() < 0.5 and is_free:
				if not vf_ready:
					for fi3 in F.size():
						for vv in (F[fi3] as Dictionary).get("v", []):
							var iv: int = int(vv)
							if not vfaces.has(iv):
								vfaces[iv] = [fi3]
							else:
								(vfaces[iv] as Array).append(fi3)
					vf_ready = true
				var mid0: Vector3 = (A + B) * 0.5
				var tol: float = maxf(maxd * 0.0005, dl * 0.02)
				var bd: float = 1e18
				var cand: Array = []
				if vfaces.has(ai):
					cand.append_array(vfaces[ai])
				if vfaces.has(bi):
					cand.append_array(vfaces[bi])
				for cv in cand:
					var fi2: int = int(cv)
					if fi2 >= FN.size():
						continue
					var nn2: Vector3 = FN[fi2]
					var cc0: Vector3 = FC[fi2]
					if absf(nn2.dot(A - cc0)) > tol:
						continue
					if absf(nn2.dot(B - cc0)) > tol:
						continue
					if absf(nn2.dot(dv)) > dl * 0.05:
						continue
					var dd: float = cc0.distance_to(mid0)
					if dd < bd:
						bd = dd
						N = nn2
			if N.length() < 0.5:
				var ref: Vector3 = Vector3.UP
				if absf(d.y) >= 0.9:
					ref = Vector3.RIGHT
				N = d.cross(ref)
				if N.length() < 1e-6:
					N = Vector3.UP
			N = N.normalized()
			var strong: bool = true
			if is_free:
				strong = false
			elif fs.size() >= 2:
				strong = FN[int(fs[0])].dot(FN[int(fs[1])]) < 0.4
			if strong:
				ns += 1
			_ea[iedge] = A
			_eb[iedge] = B
			_en[iedge] = N
			_es[iedge] = 1 if strong else 0
			iedge += 1

	_hp.resize(ih)
	_hn.resize(ih)
	_fp.resize(ie)
	_fn.resize(ie)
	_gp.resize(ig)
	_gn.resize(ig)
	_tp.resize(it)
	_tn.resize(it)
	_ea.resize(iedge)
	_eb.resize(iedge)
	_en.resize(iedge)
	_es.resize(iedge)

	if _hp.is_empty() and _ea.is_empty():
		res["why"] = "ни одной грани не собралось"
		return res
	if mn.x > mx.x:
		mn = Vector3.ZERO
		mx = Vector3.ONE

	var _t_edges: int = Time.get_ticks_msec()
	var nav: Array = j.get("nav", [])
	for gi in _groups.size():
		var xf2 := _group_xf(gi)
		if gi >= nav.size():
			continue
		var nd: Dictionary = nav[gi]
		for cv in nd.get("cells", []):
			if typeof(cv) != TYPE_ARRAY:
				continue
			var ca: Array = cv
			if ca.size() < 2:
				continue
			_cells_w.append(xf2 * Vector3(float(ca[0]) * CELL, 0.0, float(ca[1]) * CELL))
		for pv in ports_src(nd):
			var pd2: Dictionary = pv
			_ports.append({
				"gi": gi,
				"d": String(pd2.get("d", "")),
				"center": xf2 * _v3(pd2.get("center", [0, 0, 0])),
				"n": (xf2.basis * _v3(pd2.get("n", [0, 0, 1]))).normalized(),
				"u": (xf2.basis * _v3(pd2.get("U", [1, 0, 0]))).normalized(),
				"v": (xf2.basis * _v3(pd2.get("V", [0, 1, 0]))).normalized(),
				"bw": float(pd2.get("bw", 0.6)),
				"bh": float(pd2.get("bh", 0.9)),
				"kind": int(pd2.get("kind", 0))})

	_spawn = Vector3((mn.x + mx.x) * 0.5, 0.0, (mn.z + mx.z) * 0.5)
	if not tiles.is_empty():
		var best: Vector3 = tiles[0]
		var bd2: float = 1e18
		for t in tiles:
			var d2: float = Vector2(t.x - _spawn.x, t.z - _spawn.z).length_squared()
			if d2 < bd2:
				bd2 = d2
				best = t
		_spawn = Vector3(best.x, best.y, best.z)

	_info = "%s · групп %d · частей %d (палуба %d) · граней %d · рёбер %d (контур %d / деталь %d) · нормалей %d · дублей %d · стекло %d · поле %d · портов %d · клеток %d" % [
		VER, _groups.size(), parts.size(), _deck_n, nf, ne, ns, ne - ns, hit_n, dup,
		_gp.size() / 3, _tp.size() / 3, _ports.size(), _cells_w.size()]

	_st_mesh = _build_static()
	_ln_mesh = _build_gpu()

	var cache := VerfRoomCache.new()
	cache.sig = sg
	cache.mesh_static = _st_mesh
	cache.mesh_lines = _ln_mesh
	cache.surf_class = _surf_class
	cache.ea = _ea
	cache.eb = _eb
	cache.en = _en
	cache.es = _es
	cache.ports = _ports
	cache.cells = _cells_w
	cache.deck_cells = _deck_cells
	cache.deck_n = _deck_n
	cache.spawn = _spawn
	cache.box_min = mn
	cache.box_max = mx
	cache.info = _info
	var err := ResourceSaver.save(cache, CACHE_PATH)
	if err != OK:
		push_warning("[ВЕРФЬ] кэш не записан: " + str(err))

	_mount(mn, mx, res)
	var _t_mesh: int = Time.get_ticks_msec()
	print("[ВЕРФЬ] фазы мс · чтение+парс ", _t_read - _t0, " · грани+рёбра ", _t_edges - _t_read, " · меши+nav+кэш ", _t_mesh - _t_edges)
	return res

func ports_src(nd: Dictionary) -> Array:
	var out: Array = []
	for pv in nd.get("ports", []):
		if typeof(pv) == TYPE_DICTIONARY:
			out.append(pv)
	return out
