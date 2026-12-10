@tool
extends EditorScript

const PAYLOAD := "res://payload.txt"
const MARK := "=== FILE: "

func _run() -> void:
	if not FileAccess.file_exists(PAYLOAD):
		print("[ВЕРФЬ] нет файла ", PAYLOAD, " — сохрани посылку в корень проекта")
		return
	var f := FileAccess.open(PAYLOAD, FileAccess.READ)
	if f == null:
		print("[ВЕРФЬ] не открылся ", PAYLOAD)
		return
	var txt := f.get_as_text().replace("\r\n", "\n").replace("\r", "\n")
	f.close()

	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var backup := "user://verf_backup/" + stamp
	var path := ""
	var buf := PackedStringArray()
	var report := PackedStringArray()
	var written := 0
	var bad := 0

	for raw in txt.split("\n"):
		var line: String = raw
		if line.begins_with(MARK):
			if path != "":
				if _write(path, buf, backup, report):
					written += 1
				else:
					bad += 1
			path = line.substr(MARK.length()).strip_edges()
			buf = PackedStringArray()
		elif path != "":
			if line.begins_with("```"):
				print("[ВЕРФЬ] ВНИМАНИЕ: в посылке ограждение блока — убери строки ``` из ", path)
				bad += 1
			buf.append(line)

	if path != "":
		if _write(path, buf, backup, report):
			written += 1
		else:
			bad += 1

	print("[ВЕРФЬ] ─── установка ───")
	for r in report:
		print("  ", r)
	print("[ВЕРФЬ] записано ", written, " · ошибок ", bad)
	print("[ВЕРФЬ] резерв: ", ProjectSettings.globalize_path(backup))
	if written > 0:
		get_editor_interface().get_resource_filesystem().scan()
		print("[ВЕРФЬ] сканирование запущено — дождись полосы импорта, потом F5")


func _write(path: String, buf: PackedStringArray, backup: String, report: PackedStringArray) -> bool:
	if not path.begins_with("res://"):
		report.append("ПРОПУСК (не res://): " + path)
		return false
	var body := "\n".join(buf)
	while body.ends_with("\n"):
		body = body.substr(0, body.length() - 1)
	body += "\n"

	var dir := path.get_base_dir()
	var abs_dir := ProjectSettings.globalize_path(dir)
	if not DirAccess.dir_exists_absolute(abs_dir):
		var err := DirAccess.make_dir_recursive_absolute(abs_dir)
		if err != OK:
			report.append("ПАПКА НЕ СОЗДАЛАСЬ: " + dir)
			return false

	var old := ""
	if FileAccess.file_exists(path):
		var rf := FileAccess.open(path, FileAccess.READ)
		if rf != null:
			old = rf.get_as_text()
			rf.close()
		var bdir := backup + "/" + dir.trim_prefix("res://")
		var babs := ProjectSettings.globalize_path(bdir)
		if not DirAccess.dir_exists_absolute(babs):
			DirAccess.make_dir_recursive_absolute(babs)
		var bf := FileAccess.open(bdir + "/" + path.get_file(), FileAccess.WRITE)
		if bf != null:
			bf.store_string(old)
			bf.close()

	var wf := FileAccess.open(path, FileAccess.WRITE)
	if wf == null:
		report.append("ЗАПИСЬ НЕ УДАЛАСЬ: " + path)
		return false
	wf.store_string(body)
	wf.close()

	var head := body.get_slice("\n", 0).strip_edges()
	if head.length() > 58:
		head = head.substr(0, 58)
	var mark := "новый"
	if old == body:
		mark = "без изменений"
	elif old != "":
		mark = "обновлён"
	report.append("%s · %s · %s" % [path, mark, head])
	return true