class_name VerfSkin
extends Node3D

const M: float = 0.6
const SPEED: float = 2.2
const LID_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
uniform vec3 core_col = vec3(1.0, 0.19, 0.27);
uniform vec3 bg_col = vec3(0.03, 0.01, 0.04);
uniform vec3 glow_col = vec3(1.0, 0.0, 0.2);
uniform float shell = 0.8;
uniform float cue = 0.52;
uniform float fog_span = 18.0;
uniform float drop = 0.9;
void vertex() {
	float o = INSTANCE_CUSTOM.x;
	VERTEX.y -= o * drop;
	VERTEX.xz *= mix(1.0, 0.93, o);
}
void fragment() {
	vec3 n = normalize(NORMAL);
	if (!FRONT_FACING) n = -n;
	float lam = clamp(dot(n, normalize(vec3(-0.42, 0.78, -0.46))) * 0.5 + 0.5, 0.0, 1.0);
	float fr = pow(1.0 - abs(dot(n, VIEW)), 2.4);
	float fog = 1.0 - cue * 0.6 * clamp(length(VIEW) / max(fog_span, 2.0), 0.0, 1.0);
	float tone = clamp((0.30 + 0.30 * lam + 0.20 * fr) * (FRONT_FACING ? 1.0 : 0.78), 0.0, 0.96);
	ALBEDO = mix(bg_col, core_col, tone * shell) * fog;
	EMISSION = glow_col * (0.02 + 0.18 * fr) * fog;
	ROUGHNESS = 0.62;
	METALLIC = 0.15;
}
"""

static var _all: Array = []

var _surfaces: Array = []

signal cell_changed(si: int, i: int, j: int, opened: bool)

static func _v3(a: Variant) -> Vector3:
	if typeof(a) != TYPE_ARRAY:
		return Vector3.ZERO
	var arr: Array = a
	if arr.size() < 3:
		return Vector3.ZERO
	return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))

static func _raw(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)

static func attach(host: Node3D, entry: Dictionary) -> VerfSkin:
	if host == null or entry.is_empty():
		return null
	var raw: Variant = entry.get("raw", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return null
	var d: Dictionary = raw
	var sk: Variant = d.get("skin", {})
	if typeof(sk) != TYPE_DICTIONARY:
		return null
	if (sk as Dictionary).is_empty():
		return null
	var old := host.get_node_or_null("Skin")
	if old != null:
		old.queue_free()
	var s := VerfSkin.new()
	s.name = "Skin"
	host.add_child(s)
	s.setup(sk as Dictionary, d.get("groups", []))
	return s

static func blocked(x: float, z: float) -> bool:
	for s in _all:
		if s == null or not is_instance_valid(s):
			continue
		if s.blocks(x, z):
			return true
	return false

static func open_everywhere(v: bool) -> int:
	var n := 0
	for s in _all:
		if s == null or not is_instance_valid(s):
			continue
		n += s.open_all(v)
	return n

func _exit_tree() -> void:
	_all.erase(self)

func _lid(half: float, th: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(half * 2.0, th, half * 2.0)
	return b

func setup(sk: Dictionary, groups: Array) -> void:
	_surfaces.clear()
	var mod: float = float(sk.get("module", M))
	var sur: Array = sk.get("surfaces", [])
	var total := 0
	for si in sur.size():
		var sd: Dictionary = sur[si]
		var i0: int = int(sd.get("i0", 0))
		var i1: int = int(sd.get("i1", 0))
		var j0: int = int(sd.get("j0", 0))
		var j1: int = int(sd.get("j1", 0))
		var nx: int = i1 - i0 + 1
		var nz: int = j1 - j0 + 1
		if nx <= 0 or nz <= 0:
			continue
		var half: float = float(sd.get("half", 0.266))
		var th: float = float(sd.get("th", 0.02))
		var y: float = float(sd.get("y", 0.0))
		var tag: String = String(sd.get("s", "F"))
		var up: bool = tag == "C"
		var gi: int = int(sd.get("g", 0))
		var xf := Transform3D.IDENTITY
		if gi >= 0 and gi < groups.size():
			var gd: Dictionary = groups[gi]
			xf = Transform3D(Basis(Vector3.UP, float(gd.get("rot", 0.0))), _v3(gd.get("off", [0, 0, 0])))
		var yc: float = y + (th * 0.5 if up else -th * 0.5)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = _lid(half, th)
		mm.instance_count = nx * nz
		var sh := Shader.new()
		sh.code = LID_SHADER
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("core_col", _raw(Verf.CORE))
		mat.set_shader_parameter("bg_col", _raw(Verf.BG))
		mat.set_shader_parameter("glow_col", _raw(Verf.GLOW))
		mat.set_shader_parameter("shell", clampf(float(Verf.P.get("shell", 0.8)), 0.05, 1.0))
		mat.set_shader_parameter("cue", clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0))
		mat.set_shader_parameter("fog_span", 18.0)
		mat.set_shader_parameter("drop", -0.9 if up else 0.9)
		var mi := MultiMeshInstance3D.new()
		mi.name = "Lids_" + tag + str(si)
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		var tgt := PackedFloat32Array()
		var cur := PackedFloat32Array()
		var cells := PackedVector2Array()
		tgt.resize(nx * nz)
		cur.resize(nx * nz)
		cells.resize(nx * nz)
		for a in nx:
			for b in nz:
				var k: int = a * nz + b
				var wp: Vector3 = xf * Vector3(float(i0 + a) * mod, yc, float(j0 + b) * mod)
				mm.set_instance_transform(k, Transform3D(xf.basis, wp))
				mm.set_instance_custom_data(k, Color(0.0, 0.0, 0.0, 0.0))
				cells[k] = Vector2(wp.x, wp.z)
		_surfaces.append({"mi": mi, "mm": mm, "i0": i0, "j0": j0, "nx": nx, "nz": nz,
			"tgt": tgt, "cur": cur, "cells": cells, "half": half, "s": tag,
			"open": {}, "act": {}})
		total += nx * nz
	if not _all.has(self):
		_all.append(self)
	set_process(false)
	print("[ВЕРФЬ] палуба адресуема · поверхностей ", _surfaces.size(), " · ячеек ", total)

func surface_count() -> int:
	return _surfaces.size()

func cell_count() -> int:
	var n := 0
	for s in _surfaces:
		n += int(s["nx"]) * int(s["nz"])
	return n

func _idx(s: Dictionary, i: int, j: int) -> int:
	var a: int = i - int(s["i0"])
	var b: int = j - int(s["j0"])
	if a < 0 or b < 0 or a >= int(s["nx"]) or b >= int(s["nz"]):
		return -1
	return a * int(s["nz"]) + b

func set_open(si: int, i: int, j: int, v: bool) -> void:
	if si < 0 or si >= _surfaces.size():
		return
	var s: Dictionary = _surfaces[si]
	var k: int = _idx(s, i, j)
	if k < 0:
		return
	var tgt: PackedFloat32Array = s["tgt"]
	tgt[k] = 1.0 if v else 0.0
	var op: Dictionary = s["open"]
	var act: Dictionary = s["act"]
	if v:
		op[k] = true
	else:
		op.erase(k)
	act[k] = true
	set_process(true)
	cell_changed.emit(si, i, j, v)

func open_by_tag(tag: String, i: int, j: int, v: bool) -> void:
	for si in _surfaces.size():
		if String((_surfaces[si] as Dictionary)["s"]) == tag:
			set_open(si, i, j, v)

func is_open(si: int, i: int, j: int) -> bool:
	if si < 0 or si >= _surfaces.size():
		return false
	var s: Dictionary = _surfaces[si]
	var k: int = _idx(s, i, j)
	if k < 0:
		return false
	return (s["open"] as Dictionary).has(k)

func open_all(v: bool) -> int:
	var n := 0
	for si in _surfaces.size():
		var s: Dictionary = _surfaces[si]
		if String(s["s"]) != "F":
			continue
		var nx: int = int(s["nx"])
		var nz: int = int(s["nz"])
		for a in nx:
			for b in nz:
				set_open(si, int(s["i0"]) + a, int(s["j0"]) + b, v)
				n += 1
	return n

func blocks(x: float, z: float) -> bool:
	var p: Vector3 = global_transform.affine_inverse() * Vector3(x, 0.0, z)
	for s in _surfaces:
		if String(s["s"]) != "F":
			continue
		var op: Dictionary = s["open"]
		if op.is_empty():
			continue
		var cells: PackedVector2Array = s["cells"]
		var half: float = float(s["half"])
		for kk in op:
			var c: Vector2 = cells[int(kk)]
			if absf(p.x - c.x) <= half and absf(p.z - c.y) <= half:
				return true
	return false

func _process(dt: float) -> void:
	var busy := false
	for s in _surfaces:
		var act: Dictionary = s["act"]
		if act.is_empty():
			continue
		var mm: MultiMesh = s["mm"]
		var cur: PackedFloat32Array = s["cur"]
		var tgt: PackedFloat32Array = s["tgt"]
		var done: Array = []
		for kk in act:
			var k: int = int(kk)
			var t: float = tgt[k]
			var nc: float = move_toward(cur[k], t, dt * SPEED)
			cur[k] = nc
			mm.set_instance_custom_data(k, Color(nc, 0.0, 0.0, 0.0))
			if absf(nc - t) < 0.002:
				cur[k] = t
				mm.set_instance_custom_data(k, Color(t, 0.0, 0.0, 0.0))
				done.append(k)
			else:
				busy = true
		for k in done:
			act.erase(k)
	if not busy:
		set_process(false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_Y:
			var any := false
			for s in _surfaces:
				if not (s["open"] as Dictionary).is_empty():
					any = true
					break
			var n := open_all(not any)
			print("[ВЕРФЬ] крышки ", "открыты" if not any else "закрыты", " · ", n)
			get_viewport().set_input_as_handled()