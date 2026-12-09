extends Node
# Держит ленту отсека всегда на GPU-пути.
# CPU-путь (17k рёбер, пересборка меша каждый тик) и был источником
# мерцания «где-то видно / где-то нет» и просадки FPS после клавиши G.

func _process(_delta: float) -> void:
	var r: VerfRoom = VerfRoom.current
	if r == null or not is_instance_valid(r):
		return
	if not r._gpu:
		r._gpu = true
		r.rebuild()
