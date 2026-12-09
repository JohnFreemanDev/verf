extends Node
# Держит ВСЕ отсеки на GPU-пути.
# find_children по типу НЕ видит script-классы (VerfRoom), поэтому обход дерева.

var _t: float = 0.0

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.2:
		return
	_t = 0.0
	var stack: Array = [get_tree().root]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		if n is VerfRoom:
			var r: VerfRoom = n as VerfRoom
			if is_instance_valid(r) and not r._gpu:
				r._gpu = true
				r.rebuild()
		for c in n.get_children():
			stack.append(c)
