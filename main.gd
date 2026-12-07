extends Node

const GameScript := preload("res://game.gd")
const RoomEditor := preload("res://editor.gd")

enum St { MENU, PLAY, PAUSE, EDIT }

var state: int = St.MENU
var game: Node3D = null
var editor: Node3D = null
var layer: CanvasLayer
var menu: Control
var pause: Control
var err: Label
var busy: Label
var font: SystemFont

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	font = SystemFont.new()
	font.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	menu = _screen("ВЕРФЬ", "отсеки из генератора · тренога из генератора пехоты", [
		["ИГРА", Callable(self, "start_game")],
		["РЕДАКТОР ОТСЕКОВ", Callable(self, "start_editor")],
		["ВЫХОД", Callable(self, "quit_game")]])
	layer.add_child(menu)
	err = Label.new()
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.custom_minimum_size = Vector2(440, 0)
	err.add_theme_font_override("font", font)
	err.add_theme_font_size_override("font_size", 14)
	err.add_theme_color_override("font_color", Color(1.0, 0.45, 0.5))
	err.visible = false
	(menu.get_meta("box") as VBoxContainer).add_child(err)
	busy = Label.new()
	busy.text = "СБОРКА…"
	busy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	busy.add_theme_font_override("font", font)
	busy.add_theme_font_size_override("font_size", 16)
	busy.add_theme_color_override("font_color", Verf.HOT)
	busy.visible = false
	(menu.get_meta("box") as VBoxContainer).add_child(busy)
	pause = _screen("ПАУЗА", "тренога ждёт", [
		["В ГЛАВНОЕ МЕНЮ", Callable(self, "to_menu")],
		["ВЫХОД", Callable(self, "quit_game")]])
	pause.visible = false
	layer.add_child(pause)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _screen(title_text: String, sub: String, items: Array) -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.02, 0.01, 0.035, 0.94)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(440, 0)
	center.add_child(box)
	root.set_meta("box", box)
	var t := Label.new()
	t.text = title_text
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_font_override("font", font)
	t.add_theme_font_size_override("font_size", 36)
	t.add_theme_color_override("font_color", Verf.HOT)
	box.add_child(t)
	var s := Label.new()
	s.text = sub
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_font_override("font", font)
	s.add_theme_font_size_override("font_size", 13)
	s.add_theme_color_override("font_color", Color(0.62, 0.66, 0.75))
	box.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	box.add_child(gap)
	for it in items:
		var b := Button.new()
		b.text = String(it[0])
		b.custom_minimum_size = Vector2(0, 56)
		b.add_theme_font_override("font", font)
		b.add_theme_font_size_override("font_size", 19)
		b.add_theme_color_override("font_color", Verf.HOT)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.06, 0.03, 0.07, 0.96)
		sb.border_color = Verf.CORE
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(10)
		sb.content_margin_left = 18.0
		sb.content_margin_right = 18.0
		b.add_theme_stylebox_override("normal", sb)
		var hot := sb.duplicate() as StyleBoxFlat
		hot.bg_color = Color(0.17, 0.04, 0.10, 0.98)
		hot.border_color = Verf.HOT
		b.add_theme_stylebox_override("hover", hot)
		b.add_theme_stylebox_override("pressed", hot)
		b.add_theme_stylebox_override("focus", hot)
		b.pressed.connect(it[1])
		box.add_child(b)
	return root

func _drop_game() -> void:
	if game != null:
		if is_instance_valid(game):
			if game.get_parent() == self:
				remove_child(game)
			game.queue_free()
		game = null
	if editor != null:
		if is_instance_valid(editor):
			if editor.get_parent() == self:
				remove_child(editor)
			editor.queue_free()
		editor = null
	Verf.reset_runtime()
	VerfRoom.current = null
	TripodLines.clear()

func start_game() -> void:
	if state == St.PLAY:
		return
	_drop_game()
	err.visible = false
	busy.text = "СБОРКА ОТСЕКА…"
	busy.visible = true
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var g := GameScript.new()
	g.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(g)
	print("[ВЕРФЬ] сборка сцены: ", Time.get_ticks_msec() - t0, " мс")
	busy.visible = false
	if g.boot_error != "":
		err.text = g.boot_error
		err.visible = true
		if g.get_parent() == self:
			remove_child(g)
		g.queue_free()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	game = g
	menu.visible = false
	pause.visible = false
	get_tree().paused = false
	state = St.PLAY

func start_editor() -> void:
	_drop_game()
	err.visible = false
	busy.text = "СБОРКА РЕДАКТОРА…"
	busy.visible = true
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	var e := RoomEditor.new()
	e.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(e)
	print("[ВЕРФЬ] редактор: ", Time.get_ticks_msec() - t0, " мс")
	busy.visible = false
	var be := String(e.get("boot_error"))
	if be != "":
		err.text = be
		err.visible = true
		if e.get_parent() == self:
			remove_child(e)
		e.queue_free()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	e.connect("exit_requested", Callable(self, "to_menu"))
	editor = e
	menu.visible = false
	pause.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	state = St.EDIT

func to_menu() -> void:
	get_tree().paused = false
	_drop_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	pause.visible = false
	menu.visible = true
	busy.visible = false
	state = St.MENU

func quit_game() -> void:
	get_tree().quit()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if not event.pressed or event.echo:
		return
	if event.physical_keycode != KEY_ESCAPE:
		return
	if state == St.EDIT:
		if editor != null and is_instance_valid(editor):
			editor.call("request_exit")
		get_viewport().set_input_as_handled()
		return
	if state == St.PLAY:
		state = St.PAUSE
		get_tree().paused = true
		pause.visible = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
	elif state == St.PAUSE:
		state = St.PLAY
		get_tree().paused = false
		pause.visible = false
		Verf.set_console(Verf.console_mode)
		get_viewport().set_input_as_handled()
