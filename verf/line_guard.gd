extends Node
# Держит ВСЕ отсеки на GPU-пути (в редакторе VerfRoom.current пуст,
# поэтому сканируем дерево, а не current).

func _process(_delta: float) -> void:
	var rooms: Array = get_tree().root.find_children("*", "VerfRoom", true, false)
	for n in rooms:
		var r: VerfRoom = n as VerfRoom
		if r == null or not is_instance_valid(r):
			continue
		if not r._gpu:
			r._gpu = true
			r.rebuild()
