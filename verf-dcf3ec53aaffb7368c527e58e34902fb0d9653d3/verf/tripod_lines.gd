class_name TripodLines
extends RefCounted

const VER: String = "tripod-lines v4"
const BASE_PX: float = 1.6
const LIFT: float = 0.0015
const SHARP: float = 0.90
const WELD: float = 8192.0
const MATCH_TOL: float = 0.0025
const TICK: float = 0.05

static var _items: Array = []
static var _mat: StandardMaterial3D = null
static var _edges: int = 0
static var _wire: int = 0
static var _upd: int = 0
static var _acc: float = 0.0
static var _force: bool = true
static var _last_cam: Vector3 = Vector3(1e9, 1e9, 1e9)
static var _last_fwd: Vector3 = Vector3.ZERO
static var _last_fov: float = -1.0
static var _last_vh: float = -1.0

static func stat() -> String:
	return "%s · частей %d · рёбер %d (проволока %d) · пересчётов %d" % [VER, _items.size(), _edges, _wire, _upd]

static func updates() -> int:
	return _upd

static func edges() -> int:
	return _edges

static func wire() -> int:
	return _wire

static func clear() -> void:
	for it in _items:
		var d: Dictionary = it
		var rib: MeshInstance3D = d["rib"]
		if rib != null and is_instance_valid(rib):
			rib.queue_free()
	_items = []
	_edges = 0
	_wire = 0
	_upd = 0
	_acc = 0.0
	_force = true

static func _wid(weld: Dictionary, pts: Array, p: Vector3) -> int:
	var key := Vector3i(int(round(p.x * WELD)), int(round(p.y * WELD)), int(round(p.z * WELD)))
	if weld.has(key):
		return int(weld[key])
	var nid: int = pts.size()
	weld[key] = nid
	pts.append(p)
	return nid

static func _quad_line(pts: Array) -> Dictionary:
	var u: Array[Vector3] = []
	for pv in pts:
		var p: Vector3 = pv
		var dup: bool = false
		for q in u:
			if p.distance_to(q) < 0.00002:
				dup = true
				break
		if not dup:
			u.append(p)
	var n: int = u.size()
	if n < 2:
		return {}
	var A: Vector3 = u[0]
	var B: Vector3 = u[1]
	var N: Vector3 = Vector3.ZERO
	if n == 4:
		var bi: int = 0
		var bj: int = 1
		var bd: float = 1e18
		for i in 4:
			for j in range(i + 1, 4):
				var dd: float = u[i].distance_to(u[j])
				if dd < bd:
					bd = dd
					bi = i
					bj = j
		var r0: Vector3 = Vector3.ZERO
		var r1: Vector3 = Vector3.ZERO
		var got: int = 0
		for i in 4:
			if i == bi or i == bj:
				continue
			if got == 0:
				r0 = u[i]
			else:
				r1 = u[i]
			got += 1
		A = (u[bi] + u[bj]) * 0.5
		B = (r0 + r1) * 0.5
		N = (u[bi] - u[bj]).cross(B - A)
	elif n > 2:
		var li: int = 0
		var lj: int = 1
		var ld: float = -1.0
		for i in n:
			for j in range(i + 1, n):
				var d2: float = u[i].distance_to(u[j])
				if d2 > ld:
					ld = d2
					li = i
					lj = j
		A = u[li]
		B = u[lj]
	var dv: Vector3 = B - A
	if dv.length() < 0.00001:
		return {}
	if N.length() < 0.0000001:
		N = dv.cross(Vector3.UP)
		if N.length() < 0.0000001:
			N = dv.cross(Vector3.RIGHT)
	if N.length() < 0.0000001:
		N = Vector3.UP
	return {"a": A, "b": B, "n": N.normalized()}

static func _ribbon_segments(src: Mesh) -> Array:
	var out: Array = []
	for si in src.get_surface_count():
		if src.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var sarr: Array = src.surface_get_arrays(si)
		if sarr[Mesh.ARRAY_NORMAL] != null:
			continue
		var vs: PackedVector3Array = sarr[Mesh.ARRAY_VERTEX]
		if vs.size() < 3:
			continue
		var iraw: Variant = sarr[Mesh.ARRAY_INDEX]
		var idx := PackedInt32Array()
		if iraw != null:
			idx = iraw
		else:
			idx.resize(vs.size())
			for i in vs.size():
				idx[i] = i
		var t: int = 0
		while t + 5 < idx.size():
			var pts: Array = []
			for k in 6:
				pts.append(vs[idx[t + k]])
			var seg: Dictionary = _quad_line(pts)
			if not seg.is_empty():
				out.append(seg)
			t += 6
		while t + 2 < idx.size():
			var pts3: Array = [vs[idx[t]], vs[idx[t + 1]], vs[idx[t + 2]]]
			var seg3: Dictionary = _quad_line(pts3)
			if not seg3.is_empty():
				out.append(seg3)
			t += 3
	return out

static func _match_edge(ha: PackedVector3Array, hb: PackedVector3Array, A: Vector3, B: Vector3) -> int:
	for i in ha.size():
		var p: Vector3 = ha[i]
		if p.distance_to(A) > MATCH_TOL and p.distance_to(B) > MATCH_TOL:
			continue
		var q: Vector3 = hb[i]
		if p.distance_to(A) <= MATCH_TOL and q.distance_to(B) <= MATCH_TOL:
			return i
		if p.distance_to(B) <= MATCH_TOL and q.distance_to(A) <= MATCH_TOL:
			return i
	return -1

static func attach(root: Node3D) -> void:
	clear()
	if root == null:
		return
	if _mat == null:
		_mat = Verf.plain(true)
	for mi in Verf.all_meshes(root):
		if mi.has_meta("bulb"):
			continue
		var src: Mesh = mi.mesh
		if mi.has_meta("src_mesh"):
			src = mi.get_meta("src_mesh") as Mesh
		if src == null:
			continue
		var weld: Dictionary = {}
		var pts: Array = []
		var emap: Dictionary = {}
		for si in src.get_surface_count():
			if src.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var sarr: Array = src.surface_get_arrays(si)
			if sarr[Mesh.ARRAY_NORMAL] == null:
				continue
			var vs: PackedVector3Array = sarr[Mesh.ARRAY_VERTEX]
			var iraw: Variant = sarr[Mesh.ARRAY_INDEX]
			var tris := PackedInt32Array()
			if iraw != null:
				tris = iraw
			else:
				tris.resize(vs.size())
				for i in vs.size():
					tris[i] = i
			var t: int = 0
			while t + 2 < tris.size():
				var p: Array[Vector3] = [vs[tris[t]], vs[tris[t + 1]], vs[tris[t + 2]]]
				var fn: Vector3 = (p[1] - p[0]).cross(p[2] - p[0])
				if fn.length() < 1e-10:
					t += 3
					continue
				fn = fn.normalized()
				var ids: Array[int] = []
				for c in 3:
					ids.append(_wid(weld, pts, p[c]))
				for c in 3:
					var a: int = ids[c]
					var b: int = ids[(c + 1) % 3]
					if a == b:
						continue
					var ek: int = mini(a, b) * 1000000 + maxi(a, b)
					if not emap.has(ek):
						emap[ek] = {"a": pts[a], "b": pts[b], "n": fn, "c": 1, "s": false}
					else:
						var rec: Dictionary = emap[ek]
						var n0: Vector3 = rec["n"]
						rec["c"] = int(rec["c"]) + 1
						if n0.dot(fn) < SHARP:
							rec["s"] = true
						if n0.dot(fn) >= 0.4:
							rec["n"] = (n0 + fn).normalized()
				t += 3
		var ea := PackedVector3Array()
		var eb := PackedVector3Array()
		var en := PackedVector3Array()
		for ek in emap.keys():
			var rec: Dictionary = emap[ek]
			if int(rec["c"]) == 1 or bool(rec["s"]):
				ea.append(rec["a"])
				eb.append(rec["b"])
				en.append(rec["n"])
		var segs: Array = _ribbon_segments(src)
		for sv in segs:
			var seg: Dictionary = sv
			var A: Vector3 = seg["a"]
			var B: Vector3 = seg["b"]
			if _match_edge(ea, eb, A, B) >= 0:
				continue
			ea.append(A)
			eb.append(B)
			en.append(seg["n"])
			_wire += 1
		if ea.is_empty():
			continue
		var rib := MeshInstance3D.new()
		rib.name = "Ribbons"
		rib.set_meta("bulb", true)
		rib.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(rib)
		_items.append({"mi": mi, "rib": rib, "ea": ea, "eb": eb, "en": en,
			"last": Transform3D(), "seen": false})
		_edges += ea.size()
	_force = true

static func tick(cam: Camera3D, delta: float) -> void:
	if _items.is_empty() or cam == null:
		return
	_acc += delta
	var cp: Vector3 = cam.global_position
	var cf: Vector3 = -cam.global_transform.basis.z
	var cu: Vector3 = cam.global_transform.basis.y
	var vh: float = float(Verf.view_size.y)
	var cam_dirty: bool = _force
	if not cam_dirty:
		if cp.distance_to(_last_cam) > 0.01:
			cam_dirty = true
		elif cf.dot(_last_fwd) < 0.99998:
			cam_dirty = true
		elif absf(cam.fov - _last_fov) > 0.01:
			cam_dirty = true
		elif absf(vh - _last_vh) > 0.5:
			cam_dirty = true
	var any_part: bool = false
	if not cam_dirty:
		for it in _items:
			var d0: Dictionary = it
			var m0: MeshInstance3D = d0["mi"]
			if not is_instance_valid(m0):
				continue
			if not bool(d0["seen"]):
				any_part = true
				break
			var lt: Transform3D = d0["last"]
			if not m0.global_transform.is_equal_approx(lt):
				any_part = true
				break
	if not cam_dirty and not any_part:
		return
	if _acc < TICK and not _force:
		return
	_acc = 0.0
	var all: bool = _force or cam_dirty
	_force = false
	_last_cam = cp
	_last_fwd = cf
	_last_fov = cam.fov
	_last_vh = vh

	var focal: float = vh / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))
	if focal < 1.0:
		focal = 1.0
	var wpx: float = clampf(float(Verf.P.get("width", 1.0)), 0.2, 6.0) * BASE_PX
	var neon: float = clampf(float(Verf.P.get("neon", 1.15)), 0.0, 4.0)
	var cue: float = clampf(float(Verf.P.get("cue", 0.52)), 0.0, 1.0)
	var span: float = maxf(2.0, float(Verf.P.get("fog", 17.0)))
	var lc: Color = Verf.scaled(Verf.CORE.lerp(Verf.HOT, 0.35), neon)
	var touched: int = 0

	for it in _items:
		var d: Dictionary = it
		var mi: MeshInstance3D = d["mi"]
		var rib: MeshInstance3D = d["rib"]
		if not is_instance_valid(mi) or not is_instance_valid(rib):
			continue
		var xf: Transform3D = mi.global_transform
		var part_dirty: bool = not bool(d["seen"])
		if not part_dirty:
			var lt2: Transform3D = d["last"]
			part_dirty = not xf.is_equal_approx(lt2)
		if not all and not part_dirty:
			continue
		d["last"] = xf
		d["seen"] = true
		touched += 1
		var inv: Transform3D = xf.affine_inverse()
		var lcp: Vector3 = inv * cp
		var lcf: Vector3 = (inv.basis * cf).normalized()
		var lcu: Vector3 = (inv.basis * cu).normalized()
		var sc: float = maxf(xf.basis.x.length(), 0.0001)
		var unit: float = wpx * 0.5 / (focal * sc)
		var ea: PackedVector3Array = d["ea"]
		var eb: PackedVector3Array = d["eb"]
		var en: PackedVector3Array = d["en"]
		var n: int = ea.size()
		var lp := PackedVector3Array()
		var lcol := PackedColorArray()
		var li := PackedInt32Array()
		lp.resize(n * 4)
		lcol.resize(n * 4)
		li.resize(n * 6)
		for i in n:
			var A: Vector3 = ea[i]
			var B: Vector3 = eb[i]
			var b: int = i * 4
			var q: int = i * 6
			li[q] = b
			li[q + 1] = b + 1
			li[q + 2] = b + 2
			li[q + 3] = b
			li[q + 4] = b + 2
			li[q + 5] = b + 3
			var dv: Vector3 = B - A
			var dl: float = dv.length()
			if dl < 1e-7:
				for k in 4:
					lp[b + k] = A
					lcol[b + k] = Color(0, 0, 0, 0)
				continue
			var dd: Vector3 = dv / dl
			var mid: Vector3 = (A + B) * 0.5
			var to_cam: Vector3 = lcp - mid
			var lat: Vector3 = dd.cross(to_cam)
			if lat.length() < 1e-5:
				lat = dd.cross(lcu)
			if lat.length() < 1e-5:
				lat = dd.cross(lcf)
			if lat.length() < 1e-5:
				lat = dd.cross(Vector3.UP)
			if lat.length() < 1e-6:
				lat = Vector3.RIGHT
			lat = lat.normalized()
			var nn: Vector3 = en[i]
			if nn.dot(to_cam) < 0.0:
				nn = -nn
			var za: float = maxf((A - lcp).dot(lcf), 0.15)
			var zb: float = maxf((B - lcp).dot(lcf), 0.15)
			var ha: float = clampf(unit * za, 0.00005, 0.08)
			var hb: float = clampf(unit * zb, 0.00005, 0.08)
			var ca: Vector3 = A + nn * (LIFT + ha * 0.85)
			var cb: Vector3 = B + nn * (LIFT + hb * 0.85)
			lp[b] = ca - lat * ha
			lp[b + 1] = ca + lat * ha
			lp[b + 2] = cb + lat * hb
			lp[b + 3] = cb - lat * hb
			var zm: float = (za + zb) * 0.5
			var fade: float = 1.0 - cue * 0.8 * clampf(zm / span, 0.0, 1.0)
			var c: Color = Color(lc.r, lc.g, lc.b, clampf(fade, 0.0, 1.0))
			lcol[b] = c
			lcol[b + 1] = c
			lcol[b + 2] = c
			lcol[b + 3] = c
		var mesh := ArrayMesh.new()
		var a: Array = []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = lp
		a[Mesh.ARRAY_COLOR] = lcol
		a[Mesh.ARRAY_INDEX] = li
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		mesh.surface_set_material(0, _mat)
		rib.mesh = mesh
	if touched > 0:
		_upd += 1
