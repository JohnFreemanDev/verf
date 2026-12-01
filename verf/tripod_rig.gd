class_name TripodRig
extends Node3D

var meta: Dictionary = {}
var rest: Dictionary = {}
var legs: Array = []
var body: Dictionary = {}
var parts: Array = []
var last_j: Dictionary = {}
var brl: float = 0.0
var height: float = 1.8
var exclude: Array[RID] = []
var feet_clamp: bool = true
var gun_probe: bool = true

const LEAN_KEYS: Array = ["chest", "neck", "head", "wpGrip", "wpMuzzle",
	"handL", "handR", "elbowL", "elbowR", "shoulderL", "shoulderR"]
const FOOT_MARGIN: float = 0.06
const KNEE_MARGIN: float = 0.045
const GUN_MARGIN: float = 0.06
const GUN_PUSH_MAX: float = 0.15

func setup(scene: Node3D, m: Dictionary) -> String:
	meta = m
	if not m.has("rest") or not m.has("parts"):
		return "в JSON нет rest/parts — это не риг"
	var r: Dictionary = m["rest"]
	for k in r.keys():
		rest[String(k)] = Verf.v3(r[k])
	if rest.is_empty():
		return "rest пуст"
	legs = m.get("legs", [])
	body = m.get("body", {})
	height = float(body.get("h", 1.8))

	add_child(scene)
	var light_mat := Verf.neon_mat(1.0)
	var plist: Array = m["parts"]
	for i in plist.size():
		var pd: Dictionary = plist[i]
		var node_name := String(pd.get("node", "p%02d" % i))
		var mi := scene.find_child(node_name, true, false) as MeshInstance3D
		if mi == null:
			return "узел " + node_name + " не найден в glTF"
		parts.append({"mi": mi, "bind": pd.get("bind", {})})
		for ld in pd.get("lights", []):
			var bulb := MeshInstance3D.new()
			bulb.set_meta("bulb", true)
			var sm := SphereMesh.new()
			sm.radius = 0.016
			sm.height = 0.032
			sm.radial_segments = 6
			sm.rings = 4
			bulb.mesh = sm
			bulb.material_override = light_mat
			bulb.position = Verf.v3(ld["p"])
			bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.add_child(bulb)

	last_j = rest.duplicate(true)
	apply_pose(last_j)
	return ""

func muzzle_local() -> Vector3:
	if last_j.has("wpMuzzle"):
		var v: Vector3 = last_j["wpMuzzle"]
		return v
	return Vector3.ZERO

func grip_local() -> Vector3:
	if last_j.has("wpGrip"):
		var v: Vector3 = last_j["wpGrip"]
		return v
	return Vector3.ZERO

func gun_push() -> Vector3:
	if not gun_probe:
		return Vector3.ZERO
	if not is_inside_tree() or not Engine.is_in_physics_frame():
		return Vector3.ZERO
	if not last_j.has("wpGrip") or not last_j.has("wpMuzzle"):
		return Vector3.ZERO
	var w := get_world_3d()
	if w == null:
		return Vector3.ZERO
	var space := w.direct_space_state
	if space == null:
		return Vector3.ZERO
	var grip_g: Vector3 = to_global(grip_local())
	var muz_g: Vector3 = to_global(muzzle_local())
	var axis: Vector3 = muz_g - grip_g
	var gl: float = axis.length()
	if gl < 0.01:
		return Vector3.ZERO
	var dir: Vector3 = axis / gl
	var q := PhysicsRayQueryParameters3D.create(grip_g, muz_g + dir * GUN_MARGIN, 0xFFFFFFFF, exclude)
	var hit: Dictionary = space.intersect_ray(q)
	if hit.is_empty():
		return Vector3.ZERO
	var hp: Vector3 = hit["position"]
	var hn: Vector3 = hit["normal"]
	if hn.dot(dir) > 0.0:
		hn = -hn
	var free: float = grip_g.distance_to(hp)
	var pen: float = (gl + GUN_MARGIN) - free
	if pen <= 0.002:
		return Vector3.ZERO
	pen = minf(pen, 0.25)
	var push: Vector3 = hn * pen
	push.y = 0.0
	var pl: float = push.length()
	if pl < 0.0005:
		return Vector3.ZERO
	if pl > GUN_PUSH_MAX:
		push = push * (GUN_PUSH_MAX / pl)
	return push

func _frame_ur(up: Vector3, right: Vector3) -> Basis:
	var u := up.normalized()
	var r := right - u * right.dot(u)
	if r.length() < 1e-6:
		r = Vector3.RIGHT if absf(u.x) < 0.9 else Vector3.BACK
	r = r.normalized()
	return Basis(r, u, r.cross(u))

func _frame_fr(fwd: Vector3, right: Vector3) -> Basis:
	var f := fwd.normalized()
	var r := right - f * right.dot(f)
	if r.length() < 1e-6:
		r = Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT
	r = r.normalized()
	return Basis(r, f.cross(r), f)

func _min_rot(a: Vector3, b: Vector3) -> Basis:
	var c := clampf(a.dot(b), -1.0, 1.0)
	var ax := a.cross(b)
	var s := ax.length()
	if s < 1e-7:
		if c > 0.0:
			return Basis.IDENTITY
		var p := Vector3.RIGHT if absf(a.x) < 0.9 else Vector3.UP
		return Basis(a.cross(p).normalized(), PI)
	return Basis(ax / s, atan2(s, c))

func _ik(root_pos: Vector3, target: Vector3, l1: float, l2: float, bend: Vector3) -> Vector3:
	var d := target - root_pos
	var lo := absf(l1 - l2) * 1.05
	if lo < 0.001:
		lo = 0.001
	var dist := clampf(d.length(), lo, (l1 + l2) * 0.995)
	var dir := d.normalized()
	var a := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var hgt := sqrt(maxf(0.0, l1 * l1 - a * a))
	var perp := bend - dir * bend.dot(dir)
	if perp.length() < 1e-6:
		perp = Vector3.BACK
	return root_pos + dir * a + perp.normalized() * hgt

func pose(speed: float, phase: float, piv: float) -> Dictionary:
	var s := height
	var j: Dictionary = {}
	for k in rest.keys():
		j[k] = rest[k]

	var sp := clampf(maxf(absf(speed) / 1.5, piv * 0.7), 0.0, 1.0)
	var bob := sin(phase * 2.0) * s * 0.014 * sp
	for k in j.keys():
		var p: Vector3 = j[k]
		j[k] = p + Vector3(0.0, bob, 0.0)

	var lean := clampf(speed * 0.05, -0.1, 0.1) * s
	for k in LEAN_KEYS:
		if j.has(k):
			var p2: Vector3 = j[k]
			j[k] = p2 + Vector3(0.0, 0.0, lean)

	if j.has("chest") and j.has("pelvis") and j.has("wpGrip") and j.has("wpMuzzle"):
		var rc: Vector3 = rest["chest"]
		var rp: Vector3 = rest["pelvis"]
		var jc: Vector3 = j["chest"]
		var jp: Vector3 = j["pelvis"]
		var rg: Vector3 = rest["wpGrip"]
		var rmz: Vector3 = rest["wpMuzzle"]
		var mt := _min_rot((rc - rp).normalized(), (jc - jp).normalized())
		var grip := jp + mt * (rg - rp)
		j["wpGrip"] = grip
		j["wpMuzzle"] = grip + (rmz - rg)

	var can_query: bool = feet_clamp and is_inside_tree() and Engine.is_in_physics_frame()
	var space: PhysicsDirectSpaceState3D = null
	var xf: Transform3D = Transform3D.IDENTITY
	var iv: Transform3D = Transform3D.IDENTITY
	if can_query:
		var w := get_world_3d()
		if w != null:
			space = w.direct_space_state
			xf = global_transform
			iv = xf.affine_inverse()
		else:
			can_query = false

	for l in legs:
		var ld: Dictionary = l
		var hk := String(ld["hk"])
		var kk := String(ld["kk"])
		var fk := String(ld["fk"])
		if not j.has(hk) or not rest.has(kk) or not rest.has(fk):
			continue
		var ph := phase + float(ld["i"]) * TAU / 3.0
		var lift := maxf(0.0, sin(ph)) * s * 0.13 * sp
		var b: Vector3 = rest[fk]
		var fa := atan2(b.z, b.x)
		var pt2 := piv * s * 0.075 * cos(ph)
		var tgt := Vector3(
			b.x - sin(fa) * pt2,
			s * 0.02 + lift,
			b.z - cos(ph) * s * 0.11 * sp + cos(fa) * pt2)
		var rh: Vector3 = rest[hk]
		var rk: Vector3 = rest[kk]
		var l1 := (rk - rh).length()
		var l2 := (b - rk).length()
		var hip: Vector3 = j[hk]
		j[fk] = tgt
		var ang2 := float(ld.get("ang", 0.0))
		var bend := Vector3(cos(ang2) * 0.8, 0.5, sin(ang2) * 0.8)
		j[kk] = _ik(hip, tgt, l1, l2, bend)

		if can_query and space != null:
			var hip_g: Vector3 = xf * hip
			var foot_g: Vector3 = xf * tgt
			var q := PhysicsRayQueryParameters3D.create(hip_g, foot_g, 0xFFFFFFFF, exclude)
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				var hp2: Vector3 = hit["position"]
				var hn: Vector3 = hit["normal"]
				tgt = iv * (hp2 + hn * FOOT_MARGIN)
				j[fk] = tgt
				j[kk] = _ik(hip, tgt, l1, l2, bend)
			var knee_g: Vector3 = xf * (j[kk] as Vector3)
			var q2 := PhysicsRayQueryParameters3D.create(hip_g, knee_g, 0xFFFFFFFF, exclude)
			var hit2: Dictionary = space.intersect_ray(q2)
			if not hit2.is_empty():
				var kp: Vector3 = hit2["position"]
				var kn: Vector3 = hit2["normal"]
				j[kk] = iv * (kp + kn * KNEE_MARGIN)

	return j

func apply_pose(j: Dictionary) -> void:
	last_j = j
	for p in parts:
		var pd: Dictionary = p
		var mi: MeshInstance3D = pd["mi"]
		if mi == null:
			continue
		var braw: Variant = pd.get("bind", {})
		var bd: Dictionary = braw if braw is Dictionary else {}
		mi.transform = _bind_xform(bd, j)

func _bind_xform(b: Dictionary, j: Dictionary) -> Transform3D:
	var kind := String(b.get("k", "fr"))

	if kind == "axis":
		var ka := String(b.get("a", ""))
		var kb := String(b.get("b", ""))
		if not rest.has(ka) or not rest.has(kb):
			return Transform3D.IDENTITY
		var a0: Vector3 = rest[ka]
		var b0: Vector3 = rest[kb]
		var a1: Vector3 = j.get(ka, a0)
		var b1: Vector3 = j.get(kb, b0)
		var r0 := String(b.get("r0", ""))
		var r1 := String(b.get("r1", ""))
		var m: Basis
		if rest.has(r0) and rest.has(r1) and j.has(r0) and j.has(r1):
			var ar0: Vector3 = rest[r0]
			var ar1: Vector3 = rest[r1]
			var jr0: Vector3 = j[r0]
			var jr1: Vector3 = j[r1]
			var m0 := _frame_ur(b0 - a0, ar1 - ar0)
			var m1 := _frame_ur(b1 - a1, jr1 - jr0)
			m = m1 * m0.transposed()
		else:
			m = _min_rot((b0 - a0).normalized(), (b1 - a1).normalized())
		return Transform3D(m, a1 - m * a0)

	if kind == "ur":
		var u0 := String(b.get("u0", ""))
		var u1 := String(b.get("u1", ""))
		var w0 := String(b.get("r0", ""))
		var w1 := String(b.get("r1", ""))
		var ou := String(b.get("o", ""))
		if not rest.has(u0) or not rest.has(u1) or not rest.has(w0) or not rest.has(w1) or not rest.has(ou):
			return Transform3D.IDENTITY
		var au0: Vector3 = rest[u0]
		var au1: Vector3 = rest[u1]
		var aw0: Vector3 = rest[w0]
		var aw1: Vector3 = rest[w1]
		var bu0: Vector3 = j.get(u0, au0)
		var bu1: Vector3 = j.get(u1, au1)
		var bw0: Vector3 = j.get(w0, aw0)
		var bw1: Vector3 = j.get(w1, aw1)
		var mu0 := _frame_ur(au1 - au0, aw1 - aw0)
		var mu1 := _frame_ur(bu1 - bu0, bw1 - bw0)
		var mu := mu1 * mu0.transposed()
		var o0: Vector3 = rest[ou]
		var o1: Vector3 = j.get(ou, o0)
		return Transform3D(mu, o1 - mu * o0)

	if kind == "spin":
		var f0 := String(b.get("f0", ""))
		var f1 := String(b.get("f1", ""))
		var s0 := String(b.get("r0", ""))
		var s1 := String(b.get("r1", ""))
		var os := String(b.get("o", ""))
		if not rest.has(f0) or not rest.has(f1) or not rest.has(s0) or not rest.has(s1) or not rest.has(os):
			return Transform3D.IDENTITY
		var af0: Vector3 = rest[f0]
		var af1: Vector3 = rest[f1]
		var as0: Vector3 = rest[s0]
		var as1: Vector3 = rest[s1]
		var bf0: Vector3 = j.get(f0, af0)
		var bf1: Vector3 = j.get(f1, af1)
		var bs0: Vector3 = j.get(s0, as0)
		var bs1: Vector3 = j.get(s1, as1)
		var sf0 := _frame_fr(af1 - af0, as1 - as0)
		var sf1 := _frame_fr(bf1 - bf0, bs1 - bs0)
		var sm := sf1 * sf0.transposed()
		var q0: Vector3 = rest[os]
		var q1: Vector3 = j.get(os, q0)
		var ax: Vector3 = Verf.v3(b["ax"]) if b.has("ax") else (af1 - af0)
		var off: Vector3 = Verf.v3(b["off"]) if b.has("off") else Vector3.ZERO
		var axn := ax.normalized()
		if axn.length() < 0.5:
			axn = (af1 - af0).normalized()
		if axn.length() < 0.5:
			axn = Vector3.BACK
		var c := q0 + off
		var rm := Basis(axn, brl)
		var ms := sm * rm
		return Transform3D(ms, q1 + sm * (c - rm * c - q0))

	var f0f := String(b.get("f0", ""))
	var f1f := String(b.get("f1", ""))
	var r0f := String(b.get("r0", ""))
	var r1f := String(b.get("r1", ""))
	var ofr := String(b.get("o", ""))
	if not rest.has(f0f) or not rest.has(f1f) or not rest.has(r0f) or not rest.has(r1f) or not rest.has(ofr):
		return Transform3D.IDENTITY
	var af0f: Vector3 = rest[f0f]
	var af1f: Vector3 = rest[f1f]
	var ar0f: Vector3 = rest[r0f]
	var ar1f: Vector3 = rest[r1f]
	var bf0f: Vector3 = j.get(f0f, af0f)
	var bf1f: Vector3 = j.get(f1f, af1f)
	var br0f: Vector3 = j.get(r0f, ar0f)
	var br1f: Vector3 = j.get(r1f, ar1f)
	var mf0 := _frame_fr(af1f - af0f, ar1f - ar0f)
	var mf1 := _frame_fr(bf1f - bf0f, br1f - br0f)
	var mf := mf1 * mf0.transposed()
	var oo0: Vector3 = rest[ofr]
	var oo1: Vector3 = j.get(ofr, oo0)
	return Transform3D(mf, oo1 - mf * oo0)
