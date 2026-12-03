class_name VerfLibrary
extends RefCounted

const LIB_PATH: String = "res://data/rooms.library.json"
const ROOM_DIR: String = "user://verf_rooms"
const CELL: float = 0.6

static var entries: Array = []
static var by_seed: Dictionary = {}
static var info: String = "библиотека не загружена"

static func _v3(a: Variant) -> Vector3:
	return Verf.v3(a)

static func _xf(gd: Dictionary) -> Transform3D:
	return Transform3D(Basis(Vector3(0.0, 1.0, 0.0), float(gd.get("rot", 0.0))), _v3(gd.get("off", [0, 0, 0])))

static func path_for(sd: String) -> String:
	var safe := sd.replace("/", "_").replace("\\", "_").replace(":", "_")
	return ROOM_DIR + "/" + safe + ".mesh.json"

static func load_lib(path: String = LIB_PATH) -> Dictionary:
	var res := {"ok": false, "why": "", "count": 0}
	entries = []
	by_seed = {}
	if not FileAccess.file_exists(path):
		res["why"] = "нет файла " + path
		info = res["why"]
		return res
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		res["why"] = "не читается " + path
		info = res["why"]
		return res
	var txt := f.get_as_text()
	f.close()
	var j: Variant = JSON.parse_string(txt)
	var rooms: Array = []
	if typeof(j) == TYPE_DICTIONARY:
		var d: Dictionary = j
		if typeof(d.get("rooms", null)) == TYPE_ARRAY:
			rooms = d["rooms"]
		elif d.has("parts"):
			rooms = [d]
	elif typeof(j) == TYPE_ARRAY:
		rooms = j
	if rooms.is_empty():
		res["why"] = "в файле нет отсеков"
		info = res["why"]
		return res

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOM_DIR))
	var wrote := 0
	var uniq := 0
	var nonav := 0
	for r in rooms:
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = r
		if typeof(d.get("parts", null)) != TYPE_ARRAY:
			continue
		var e := _entry(d)
		var sd := String(e["seed"])
		if sd.is_empty():
			continue
		if by_seed.has(sd):
			sd = sd + "-" + str(uniq)
			uniq += 1
			e["seed"] = sd
		var p := path_for(sd)
		var body := JSON.stringify(d)
		var need := true
		if FileAccess.file_exists(p):
			need = FileAccess.get_md5(p) != body.md5_text()
		if need:
			var o := FileAccess.open(p, FileAccess.WRITE)
			if o != null:
				o.store_string(body)
				o.close()
				wrote += 1
		e["path"] = p
		if int(e["cells"]) == 0:
			nonav += 1
		entries.append(e)
		by_seed[sd] = e

	res["ok"] = not entries.is_empty()
	res["count"] = entries.size()
	if not res["ok"]:
		res["why"] = "ни один отсек не разобран"
	info = "отсеков %d · записано %d%s" % [entries.size(), wrote, (" · без nav %d" % nonav) if nonav > 0 else ""]
	return res

static func _entry(d: Dictionary) -> Dictionary:
	var meta: Dictionary = d.get("meta", {}) if typeof(d.get("meta", null)) == TYPE_DICTIONARY else {}
	var sd := String(d.get("seed", meta.get("seed", "")))
	var nav: Array = d.get("nav", []) if typeof(d.get("nav", null)) == TYPE_ARRAY else []
	var groups: Array = d.get("groups", []) if typeof(d.get("groups", null)) == TYPE_ARRAY else []
	var cells := 0
	var ports := 0
	for n in nav:
		if typeof(n) != TYPE_DICTIONARY:
			continue
		var nd: Dictionary = n
		cells += (nd.get("cells", []) as Array).size()
		ports += (nd.get("ports", []) as Array).size()
	var bb: Dictionary = d.get("bbox", {}) if typeof(d.get("bbox", null)) == TYPE_DICTIONARY else {}
	var sz: Vector3 = _v3(bb.get("size", [1, 1, 1]))
	return {
		"seed": sd,
		"name": String(d.get("name", sd)),
		"reg": String(d.get("reg", "—")),
		"arch": String(d.get("arch", "straight")),
		"cls": String(d.get("cls", "—")),
		"cells": cells, "ports": ports, "groups": maxi(1, groups.size()),
		"size": sz,
		"dims": Vector3i(int(round(sz.x / CELL)), int(round(sz.y / CELL)), int(round(sz.z / CELL))),
		"bmin": _v3(bb.get("min", [0, 0, 0])),
		"bmax": _v3(bb.get("max", [1, 1, 1])),
		"raw": d
	}

static func sockets_of(e: Dictionary) -> Array:
	var out: Array = []
	if e.is_empty():
		return out
	var raw: Dictionary = e["raw"]
	var groups: Array = raw.get("groups", [])
	var nav: Array = raw.get("nav", [])
	if groups.is_empty():
		groups = [{"rot": 0.0, "off": [0, 0, 0]}]
	for gi in groups.size():
		if gi >= nav.size():
			continue
		var xf := _xf(groups[gi])
		var nd: Dictionary = nav[gi]
		var idx := 0
		for pv in nd.get("ports", []):
			if typeof(pv) != TYPE_DICTIONARY:
				continue
			var pd: Dictionary = pv
			out.append({
				"gi": gi, "idx": idx, "d": String(pd.get("d", "")),
				"center": xf * _v3(pd.get("center", [0, 0, 0])),
				"n": (xf.basis * _v3(pd.get("n", [0, 0, 1]))).normalized(),
				"u": (xf.basis * _v3(pd.get("U", [1, 0, 0]))).normalized(),
				"v": (xf.basis * _v3(pd.get("V", [0, 1, 0]))).normalized(),
				"bw": float(pd.get("bw", 0.6)), "bh": float(pd.get("bh", 0.9)),
				"kind": int(pd.get("kind", 0))})
			idx += 1
	return out

static func cells_of(e: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	if e.is_empty():
		return out
	var raw: Dictionary = e["raw"]
	var groups: Array = raw.get("groups", [])
	var nav: Array = raw.get("nav", [])
	if groups.is_empty():
		groups = [{"rot": 0.0, "off": [0, 0, 0]}]
	for gi in groups.size():
		if gi >= nav.size():
			continue
		var xf := _xf(groups[gi])
		var nd: Dictionary = nav[gi]
		for cv in nd.get("cells", []):
			if typeof(cv) != TYPE_ARRAY:
				continue
			var ca: Array = cv
			if ca.size() < 2:
				continue
			out.append(xf * Vector3(float(ca[0]) * CELL, 0.0, float(ca[1]) * CELL))
	return out

static func center_of(e: Dictionary) -> Vector3:
	if e.is_empty():
		return Vector3()
	return (e["bmin"] + e["bmax"]) * 0.5
