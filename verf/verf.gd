class_name Verf
extends RefCounted

const PALETTES := {
	"carmin": {"n": "КАРМИН", "core": Color(1.0, 0.188, 0.275), "hot": Color(1.0, 0.886, 0.902), "glow": Color(1.0, 0.0, 0.2), "bg": Color(0.027, 0.008, 0.035)},
	"ion": {"n": "ИОН", "core": Color(0.247, 0.851, 1.0), "hot": Color(0.918, 0.988, 1.0), "glow": Color(0.0, 0.659, 1.0), "bg": Color(0.008, 0.027, 0.051)},
	"phos": {"n": "ФОСФОР", "core": Color(0.286, 1.0, 0.608), "hot": Color(0.918, 1.0, 0.953), "glow": Color(0.0, 1.0, 0.482), "bg": Color(0.008, 0.039, 0.020)},
	"amber": {"n": "ЯНТАРЬ", "core": Color(1.0, 0.706, 0.227), "hot": Color(1.0, 0.953, 0.867), "glow": Color(1.0, 0.584, 0.0), "bg": Color(0.039, 0.024, 0.008)},
	"magenta": {"n": "МАГЕНТА", "core": Color(1.0, 0.302, 0.941), "hot": Color(1.0, 0.914, 0.988), "glow": Color(1.0, 0.0, 0.831), "bg": Color(0.039, 0.008, 0.063)},
	"blue": {"n": "ЧЕРТЁЖ", "core": Color(0.843, 0.914, 1.0), "hot": Color(1.0, 1.0, 1.0), "glow": Color(0.435, 0.659, 1.0), "bg": Color(0.016, 0.031, 0.063)}
}
const PAL_ORDER := ["carmin", "ion", "phos", "amber", "magenta", "blue"]

const DEFAULTS := {
	"shell": 0.80, "width": 1.00, "inner": 0.59, "neon": 1.15,
	"face": 0.55, "cue": 0.52, "fog": 17.0,
	"bloom": 0.0, "thresh": 0.60, "scan": 0.30, "vig": 0.55,
	"ss": 2.0
}

static var pal := "carmin"
static var CORE := Color(1.0, 0.188, 0.275)
static var HOT := Color(1.0, 0.886, 0.902)
static var GLOW := Color(1.0, 0.0, 0.2)
static var BG := Color(0.027, 0.008, 0.035)
static var P := DEFAULTS.duplicate()

static var LD := Vector3(-0.42, 0.78, -0.46).normalized()
static var env: Environment = null
static var console_mode := true
static var view_size := Vector2(1280, 720)
static var dress_root: Node3D = null

static var neon_mats: Array[StandardMaterial3D] = []
static var flat_mats: Array[StandardMaterial3D] = []

static var _dress_hull: StandardMaterial3D = null
static var _dress_line: StandardMaterial3D = null

static func reset_runtime() -> void:
	env = null
	dress_root = null
	neon_mats.clear()
	flat_mats.clear()
	_dress_hull = null
	_dress_line = null

static func ch(x: float) -> float:
	if x <= 0.04045:
		return x / 12.92
	return pow((x + 0.055) / 1.055, 2.4)

static func s2l(c: Color) -> Color:
	return Color(ch(c.r), ch(c.g), ch(c.b), c.a)

static func scaled(c: Color, k: float) -> Color:
	var l := s2l(c)
	return Color(l.r * k, l.g * k, l.b * k, 1.0)

static func set_console(on: bool) -> void:
	console_mode = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

static func load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var txt := f.get_as_text()
	f.close()
	var j: Variant = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		return {}
	return j as Dictionary

static func v3(a: Variant) -> Vector3:
	if typeof(a) != TYPE_ARRAY:
		return Vector3.ZERO
	var arr: Array = a
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))

static func plain(additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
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

static func neon_mat(strength: float = -1.0) -> StandardMaterial3D:
	var m := plain(true)
	m.set_meta("auto", strength < 0.0)
	m.set_meta("k", maxf(0.0, strength))
	neon_mats.append(m)
	_push_neon(m)
	return m

static func flat_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = s2l(c)
	m.disable_ambient_light = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	flat_mats.append(m)
	return m

static func _push_neon(m: StandardMaterial3D) -> void:
	var k: float = float(P["neon"])
	if not bool(m.get_meta("auto", false)):
		k = float(m.get_meta("k", 1.0))
	m.albedo_color = scaled(CORE.lerp(HOT, 0.35), k)

static func push_all() -> void:
	for m in neon_mats:
		if m != null and is_instance_valid(m):
			_push_neon(m)
	for m in flat_mats:
		if m != null and is_instance_valid(m):
			m.albedo_color = s2l(CORE.lerp(HOT, 0.5))
	if env == null or not is_instance_valid(env):
		return
	env.background_color = BG
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_white = 1.0
	env.glow_enabled = float(P["bloom"]) > 0.001
	env.glow_intensity = float(P["bloom"])
	env.glow_bloom = 0.0
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_hdr_threshold = float(P["thresh"])
	env.glow_hdr_scale = 1.0
	env.fog_enabled = false

static func set_viewport(sz: Vector2) -> void:
	if sz.x > 2.0 and sz.y > 2.0:
		view_size = sz

static func set_palette(key: String) -> void:
	if not PALETTES.has(key):
		return
	pal = key
	var d: Dictionary = PALETTES[key]
	CORE = d["core"]
	HOT = d["hot"]
	GLOW = d["glow"]
	BG = d["bg"]
	push_all()

static func reset_params() -> void:
	P = DEFAULTS.duplicate()
	push_all()

static func all_meshes(root: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if root == null or not is_instance_valid(root):
		return out
	_collect(root, out)
	return out

static func _collect(n: Node, out: Array[MeshInstance3D]) -> void:
	if n == null or not is_instance_valid(n):
		return
	if n is MeshInstance3D:
		out.append(n as MeshInstance3D)
	for c in n.get_children():
		_collect(c, out)

static func surface_faces(mesh: Mesh, si: int) -> PackedVector3Array:
	if mesh.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
		return PackedVector3Array()
	var st := SurfaceTool.new()
	st.create_from(mesh, si)
	var tmp := ArrayMesh.new()
	st.commit(tmp)
	if tmp.get_surface_count() == 0:
		return PackedVector3Array()
	return tmp.get_faces()

static func dress(root: Node3D) -> Dictionary:
	var info := {"meshes": 0, "hull": 0, "neon": 0, "skip": 0}
	if root == null or not is_instance_valid(root):
		dress_root = null
		return info
	dress_root = root
	if _dress_hull == null or not is_instance_valid(_dress_hull):
		_dress_hull = plain(false)
	if _dress_line == null or not is_instance_valid(_dress_line):
		_dress_line = plain(true)
	var shell := float(P["shell"])
	var linec := scaled(CORE.lerp(HOT, 0.35), float(P["neon"]))
	for mi in all_meshes(root):
		if mi.has_meta("bulb"):
			continue
		var src: Mesh = mi.mesh
		if mi.has_meta("src_mesh"):
			src = mi.get_meta("src_mesh") as Mesh
		elif src != null:
			mi.set_meta("src_mesh", src)
		if src == null:
			continue
		info["meshes"] = int(info["meshes"]) + 1
		var out := ArrayMesh.new()
		for si in src.get_surface_count():
			var prim: int = src.surface_get_primitive_type(si)
			var sarr: Array = src.surface_get_arrays(si)
			var had_normal: bool = sarr[Mesh.ARRAY_NORMAL] != null
			if prim == Mesh.PRIMITIVE_TRIANGLES and not had_normal:
				info["skip"] = int(info["skip"]) + 1
				continue
			var st := SurfaceTool.new()
			st.create_from(src, si)
			var tmp := ArrayMesh.new()
			st.commit(tmp)
			if tmp.get_surface_count() == 0:
				continue
			var arr: Array = tmp.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cols := PackedColorArray()
			cols.resize(vs.size())
			var is_hull: bool = had_normal and prim == Mesh.PRIMITIVE_TRIANGLES
			if is_hull:
				var na: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
				for i in vs.size():
					var lam := clampf(na[i].normalized().dot(LD) * 0.5 + 0.5, 0.0, 1.0)
					var tone := clampf((0.30 + 0.42 * lam) * (0.45 + 0.55 * shell), 0.0, 0.96)
					cols[i] = s2l(BG.lerp(CORE, tone))
				info["hull"] = int(info["hull"]) + 1
			else:
				for i in vs.size():
					cols[i] = Color(linec.r, linec.g, linec.b, 0.5)
				info["neon"] = int(info["neon"]) + 1
			arr[Mesh.ARRAY_COLOR] = cols
			var base: int = out.get_surface_count()
			out.add_surface_from_arrays(tmp.surface_get_primitive_type(0), arr)
			out.surface_set_material(base, _dress_hull if is_hull else _dress_line)
		mi.mesh = out
		for si in out.get_surface_count():
			mi.set_surface_override_material(si, null)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return info
