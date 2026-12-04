class_name VerfLayout
extends RefCounted

const CELL: float = 0.6
const PATH: String = "res://data/layout.json"
const OVERLAP_R2: float = 0.12

var items: Array = []

func count() -> int:
	return items.size()

func add(seed: String, pos: Vector3, rot: float) -> void:
	items.append({"seed": seed, "pos": pos, "rot": rot})

func remove_at(i: int) -> void:
	if i >= 0 and i < items.size():
		items.remove_at(i)

func clear() -> void:
	items = []

static func xf_of(it: Dictionary) -> Transform3D:
	var pv: Vector3 = it.get("pos", Vector3())
	return Transform3D(Basis(Vector3(0.0, 1.0, 0.0), float(it.get("rot", 0.0))), pv)

func save(path: String = PATH) -> bool:
	var out: Array = []
	for it in items:
		var p: Vector3 = it["pos"]
		out.append({"seed": String(it["seed"]), "rot": float(it["rot"]), "pos": [p.x, p.y, p.z]})
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"format": "verf-layout", "version": 1, "items": out}, "\t"))
	f.close()
	return true

func load_file(path: String = PATH) -> bool:
	items = []
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var txt := f.get_as_text()
	f.close()
	var j: Variant = JSON.parse_string(txt)
	if typeof(j) != TYPE_DICTIONARY:
		return false
	var arr: Array = (j as Dictionary).get("items", [])
	for it in arr:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = it
		var sd := String(d.get("seed", ""))
		if sd.is_empty():
			continue
		items.append({"seed": sd, "rot": float(d.get("rot", 0.0)), "pos": Verf.v3(d.get("pos", [0, 0, 0]))})
	return true

static func snap(a_center: Vector3, a_n: Vector3, b_center: Vector3, b_n: Vector3) -> Transform3D:
	var rot := atan2(-a_n.x, -a_n.z) - atan2(b_n.x, b_n.z)
	var basis := Basis(Vector3(0.0, 1.0, 0.0), rot)
	var o := a_center - basis * b_center
	o.y = 0.0
	return Transform3D(basis, o)

static func overlaps(cand: PackedVector3Array, existing: PackedVector3Array) -> bool:
	if cand.size() * existing.size() <= 4096:
		return _overlaps_small(cand, existing)
	return _overlaps_grid(cand, existing)

static func _overlaps_small(cand: PackedVector3Array, existing: PackedVector3Array) -> bool:
	for c in cand:
		for e in existing:
			if absf(c.y - e.y) > 0.3:
				continue
			var dx := c.x - e.x
			var dz := c.z - e.z
			if dx * dx + dz * dz < OVERLAP_R2:
				return true
	return false

static func cells_xf(local: PackedVector3Array, xf: Transform3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(local.size())
	for i in local.size():
		out[i] = xf * local[i]
	return out


static func _overlaps_grid(cand: PackedVector3Array, existing: PackedVector3Array) -> bool:
	if cand.is_empty() or existing.is_empty():
		return false
	var r2: float = OVERLAP_R2
	var r: float = sqrt(r2)
	var x0: float = INF
	var x1: float = -INF
	var z0: float = INF
	var z1: float = -INF
	for e in existing:
		if e.x < x0: x0 = e.x
		if e.x > x1: x1 = e.x
		if e.z < z0: z0 = e.z
		if e.z > z1: z1 = e.z
	var near := PackedVector3Array()
	for c in cand:
		if c.x >= x0 - r and c.x <= x1 + r and c.z >= z0 - r and c.z <= z1 + r:
			near.append(c)
	if near.is_empty():
		return false
	var cs: float = 0.6
	var grid: Dictionary = {}
	for e in existing:
		var k := Vector2i(int(floor(e.x / cs)), int(floor(e.z / cs)))
		if grid.has(k):
			grid[k].append(e)
		else:
			grid[k] = [e]
	for c in near:
		var gx := int(floor(c.x / cs))
		var gz := int(floor(c.z / cs))
		for ox in range(-1, 2):
			for oz in range(-1, 2):
				var bucket: Array = grid.get(Vector2i(gx + ox, gz + oz), [])
				for e in bucket:
					var ev: Vector3 = e
					if absf(c.y - ev.y) > 0.3:
						continue
					var dx: float = c.x - ev.x
					var dz: float = c.z - ev.z
					if dx * dx + dz * dz < r2:
						return true
	return false
