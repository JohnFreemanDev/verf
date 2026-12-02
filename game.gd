extends Node3D

const ROOM_JSON := "res://data/room.mesh.json"
const RIG_JSON := "res://data/tripod.rig.json"
const RIG_GLTF := "res://data/tripod.gltf"
const DRIVE_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_DOWN, KEY_LEFT, KEY_RIGHT, KEY_SPACE, KEY_F]

var boot_error := ""
var tripod: Tripod
var casings: Casings
var look: Look
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.5
var cam_dist := 3.4
var cam_off := 0.0
var cam_len := 3.4
var _focus := Vector3.ZERO
var _spawn := Vector3.ZERO
var _room: Node3D
var _hud: Label
var _mode: Label
var _fps: Label
var _fps_t := 0.0
var _font: FontVariation
var _last_mode := true
var _warned := false
var _tm := 0
var _laps: Array = []

func _lap(label: String) -> void:
	var now := Time.get_ticks_msec()
	_laps.append(label + " " + str(now - _tm))
	_tm = now

func _ready() -> void:
	name = "Game"
	_tm = Time.get_ticks_msec()
	Verf.reset_runtime()
	VerfRoom.current = null
	TripodLines.clear()

	var vp := get_viewport()
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.msaa_2d = Viewport.MSAA_DISABLED
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = 2.0
	_lap("сброс")
	if not FileAccess.file_exists(ROOM_JSON):
		boot_error = "Нет " + ROOM_JSON + "\nВыгрузи отсек кнопкой МЕШ .JSON и положи файл сюда."
		return
	if not ResourceLoader.exists(RIG_GLTF):
		boot_error = "Нет " + RIG_GLTF + "\nНажми РИГ ДЛЯ GODOT в генераторе пехоты."
		return
	var meta := Verf.load_json(RIG_JSON)
	if meta.is_empty():
		boot_error = "Нет или не читается " + RIG_JSON
		return
	_lap("риг-json")

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.set("glow_levels/1", 0.0)
	env.set("glow_levels/2", 1.0)
	env.set("glow_levels/3", 0.7)
	env.set("glow_levels/4", 0.35)
	env.set("glow_levels/5", 0.15)
	env.set("glow_levels/6", 0.0)
	env.set("glow_levels/7", 0.0)
	Verf.env = env
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_lap("среда")

	var r := VerfRoom.from_json(ROOM_JSON)
	if not bool(r["ok"]):
		boot_error = "Комната не собралась: " + String(r["why"])
		return
	_room = r["node"] as Node3D
	add_child(_room)
	_spawn = r["spawn"]
	var faces: PackedVector3Array = r["faces"]
	_lap("комната")
	var tris := _make_collision(faces)
	_lap("коллизия")
	print("[ВЕРФЬ] ", String(r["info"]), " · коллизия ", tris)

	casings = Casings.new()
	add_child(casings)
	_lap("гильзы")

	tripod = Tripod.new()
	add_child(tripod)
	var rroot := (load(RIG_GLTF) as PackedScene).instantiate() as Node3D
	_lap("gltf")
	Verf.dress(rroot)
	_lap("dress")
	var err := tripod.setup(rroot, meta)
	_lap("setup+ленты")
	if err != "":
		boot_error = "Риг не встал: " + err
		tripod.queue_free()
		tripod = null
		return
	tripod.casings = casings
	tripod.global_position = _spawn + Vector3(0, 0.03, 0)
	_focus = tripod.global_position + Vector3(0, tripod.h * 0.55, 0)

	cam = Camera3D.new()
	cam.fov = 70.0
	cam.near = 0.1
	cam.far = 200.0
	add_child(cam)
	cam.current = true
	cam_yaw = tripod.yaw + PI
	_lap("камера")

	look = Look.new()
	add_child(look)
	_lap("пульт")

	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Cascadia Mono", "JetBrains Mono", "Consolas", "DejaVu Sans Mono", "monospace"])
	_font = FontVariation.new()
	_font.base_font = mono
	_font.spacing_glyph = 1

	var layer := CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	_hud = Label.new()
	_hud.position = Vector2(16, 12)
	_hud.add_theme_font_override("font", _font)
	_hud.add_theme_font_size_override("font_size", 13)
	_hud.add_theme_color_override("font_color", Color(1, 0.886, 0.902, 0.88))
	_hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	_hud.add_theme_constant_override("shadow_offset_x", 1)
	_hud.add_theme_constant_override("shadow_offset_y", 1)
	_hud.text = String(meta.get("name", "—")) + " · " + String(meta.get("arch", "")) + " · семя " + String(meta.get("seed", "")) \
		+ "\nW/S — ход · A/D — поворот · SHIFT — бегом · SPACE — прыжок · ЛКМ/F — огонь" \
		+ "\nESC — меню · колесо — дистанция · TAB — мышь ↔ игра"
	layer.add_child(_hud)

	_mode = Label.new()
	_mode.position = Vector2(16, 74)
	_mode.add_theme_font_override("font", _font)
	_mode.add_theme_font_size_override("font_size", 15)
	_mode.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_mode.add_theme_constant_override("shadow_offset_x", 1)
	_mode.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(_mode)

	_fps = Label.new()
	_fps.position = Vector2(16, 98)
	_fps.add_theme_font_override("font", _font)
	_fps.add_theme_font_size_override("font_size", 12)
	_fps.add_theme_color_override("font_color", Color(0.62, 0.98, 0.72, 0.9))
	_fps.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	_fps.add_theme_constant_override("shadow_offset_x", 1)
	_fps.add_theme_constant_override("shadow_offset_y", 1)
	_fps.text = "FPS —"
	layer.add_child(_fps)
	_lap("hud")

	Verf.set_console(true)
	_last_mode = true
	_paint_mode()
	Verf.push_all()
	_lap("финал")
	print("[ВЕРФЬ] этапы мс · ", " · ".join(_laps))

func _paint_mode() -> void:
	if _mode == null:
		return
	if Verf.console_mode:
		_mode.text = "⚙ ПУЛЬТ · мышь свободна · TAB или WASD → игра"
		_mode.add_theme_color_override("font_color", Verf.CORE)
	else:
		_mode.text = "▶ ИГРА · мышь захвачена · TAB → пульт"
		_mode.add_theme_color_override("font_color", Color(0.62, 0.98, 0.72))

func _make_collision(faces: PackedVector3Array) -> int:
	if faces.size() < 9:
		return 0
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	var body := StaticBody3D.new()
	add_child(body)
	body.add_child(cs)
	return faces.size() / 3

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_TAB:
			Verf.set_console(not Verf.console_mode)
			_paint_mode()
			get_viewport().set_input_as_handled()
			return
		if Verf.console_mode and DRIVE_KEYS.has(event.physical_keycode):
			Verf.set_console(false)
			_paint_mode()
	if Verf.console_mode:
		return
	if event is InputEventMouseMotion:
		cam_off -= event.relative.x * 0.0032
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.0028, -0.12, 1.30)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_dist = clampf(cam_dist * 0.9, 1.2, 12.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_dist = clampf(cam_dist * 1.1, 1.2, 12.0)

func _physics_process(_delta: float) -> void:
	if tripod == null or not is_instance_valid(tripod):
		return
	if tripod.global_position.y < _spawn.y - 8.0:
		tripod.global_position = _spawn + Vector3(0, 0.1, 0)
		tripod.velocity = Vector3.ZERO
		tripod.vy = 0.0
		tripod.speed = 0.0
		if not _warned:
			_warned = true
			push_warning("[ВЕРФЬ] трипод провалился — возвращён на спавн")
	_focus = tripod.global_position + Vector3(0, tripod.h * 0.55, 0)
	var dir := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	var w := get_world_3d()
	if w == null:
		return
	var space := w.direct_space_state
	if space == null:
		return
	var q := PhysicsRayQueryParameters3D.create(_focus, _focus + dir * cam_dist)
	q.exclude = [tripod.get_rid()]
	var hit := space.intersect_ray(q)
	cam_len = cam_dist if hit.is_empty() else maxf(0.6, _focus.distance_to(hit["position"]) - 0.2)

func _process(delta: float) -> void:
	if tripod == null or cam == null:
		return
	if not is_instance_valid(tripod) or not is_instance_valid(cam):
		return
	if Verf.console_mode != _last_mode:
		_last_mode = Verf.console_mode
		_paint_mode()
	_fps_t += delta
	if _fps_t >= 0.25:
		_fps_t = 0.0
		_fps.text = "FPS %d" % Engine.get_frames_per_second()
	cam_yaw = lerp_angle(cam_yaw, tripod.yaw + PI + cam_off, minf(1.0, delta * 6.0))
	cam_off = lerpf(cam_off, 0.0, minf(1.0, delta * 0.7))
	var dir := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	var pos := _focus + dir * cam_len
	if tripod.shake > 0.01:
		pos += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * tripod.shake * 0.05
	cam.global_position = pos
	cam.look_at(_focus, Vector3.UP)
	if look:
		cam.h_offset = look.frac * 0.5
