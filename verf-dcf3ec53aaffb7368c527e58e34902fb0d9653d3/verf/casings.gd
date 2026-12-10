class_name Casings
extends MultiMeshInstance3D

const MAXN := 360

var grav := 14.0
var items: Array = []
var _mm: MultiMesh


func _ready() -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.0
	cyl.bottom_radius = 1.0
	cyl.height = 2.0
	cyl.radial_segments = 6
	cyl.rings = 1
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.mesh = cyl
	_mm.instance_count = MAXN
	_mm.visible_instance_count = 0
	multimesh = _mm
	material_override = Verf.flat_mat(Verf.CORE.lerp(Verf.HOT, 0.5))
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func spawn(p: Vector3, v: Vector3, hl: float, r: float, spin: float) -> void:
	if items.size() >= MAXN:
		items.pop_front()
	items.append({
		"p": p, "v": v, "hl": hl, "r": r, "spin": spin, "rest": false,
		"ax": Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized(),
		"rot": Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5).normalized()})


func _physics_process(delta: float) -> void:
	for it in items:
		if it["rest"]:
			continue
		var v: Vector3 = it["v"]
		var p: Vector3 = it["p"]
		var r: float = it["r"]
		v.y -= grav * delta
		p += v * delta
		var spin: float = it["spin"]
		if spin > 0.02:
			var rot: Vector3 = it["rot"]
			var ax0: Vector3 = it["ax"]
			it["ax"] = (Basis(rot, spin * delta) * ax0).normalized()
			it["spin"] = spin * maxf(0.0, 1.0 - 1.4 * delta)
		if p.y <= r:
			p.y = r
			if absf(v.y) < 0.45 and Vector2(v.x, v.z).length() < 0.55:
				it["rest"] = true
				v = Vector3.ZERO
				var ax: Vector3 = it["ax"]
				var fl := Vector2(ax.x, ax.z)
				it["ax"] = Vector3(fl.x, 0.0, fl.y).normalized() if fl.length() > 0.02 else Vector3.RIGHT
			else:
				v.y *= -0.3
				v.x *= 0.55
				v.z *= 0.55
				it["spin"] = float(it["spin"]) * 0.45
		it["v"] = v
		it["p"] = p
	_mm.visible_instance_count = items.size()
	for i in items.size():
		var it: Dictionary = items[i]
		var hl: float = it["hl"]
		var rr: float = it["r"]
		var axv: Vector3 = it["ax"]
		var pos: Vector3 = it["p"]
		var b := Basis(Quaternion(Vector3.UP, axv)).scaled(Vector3(rr, hl, rr))
		_mm.set_instance_transform(i, Transform3D(b, pos))