class_name Tripod
extends CharacterBody3D

var rig: TripodRig
var casings: Casings

var yaw := 0.0
var speed := 0.0
var phase := 0.0
var turn := 0.0
var piv := 0.0
var vy := 0.0
var grounded := true
var grav := 14.0
var walk_scale := 1.0
var h := 1.8
var shake := 0.0
var muzzle_t := 0.0
var brl_t := 0.0
var fire_cd := 0.0
var case_l := 0.02
var case_w := 0.4

var _flash: MeshInstance3D
var _flash_mat: StandardMaterial3D
var _beam: MeshInstance3D
var _beam_mat: StandardMaterial3D
var _beam_t := 0.0
var _spark: MeshInstance3D
var _spark_mat: StandardMaterial3D
var _spark_t := 0.0

func _glow_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_ambient_light = true
	m.albedo_color = Color(0, 0, 0, 0)
	return m

func setup(scene: Node3D, meta: Dictionary) -> String:
	h = float(meta.get("body", {}).get("h", 1.8))
	var cs: Dictionary = meta.get("case", {"l": 0.02, "w": 0.4})
	case_l = float(cs.get("l", 0.02))
	case_w = float(cs.get("w", 0.4))

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = maxf(1.2, h * 0.98)
	col.shape = cap
	col.position = Vector3(0.0, cap.height * 0.5, 0.0)
	add_child(col)

	rig = TripodRig.new()
	add_child(rig)
	var err := rig.setup(scene, meta)
	if err != "":
		return err
	rig.exclude = [get_rid()]

	TripodLines.attach(rig)
	print("[ВЕРФЬ] ", TripodLines.stat())

	_flash_mat = _glow_mat()
	_flash = MeshInstance3D.new()
	_flash.set_meta("bulb", true)
	var sm := SphereMesh.new()
	sm.radius = 0.10
	sm.height = 0.20
	sm.radial_segments = 8
	sm.rings = 6
	_flash.mesh = sm
	_flash.material_override = _flash_mat
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)

	_beam_mat = _glow_mat()
	_beam = MeshInstance3D.new()
	_beam.set_meta("bulb", true)
	var cm := CylinderMesh.new()
	cm.top_radius = 0.022
	cm.bottom_radius = 0.022
	cm.height = 1.0
	cm.radial_segments = 6
	cm.rings = 1
	_beam.mesh = cm
	_beam.material_override = _beam_mat
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beam.top_level = true
	_beam.visible = false
	add_child(_beam)

	_spark_mat = _glow_mat()
	_spark = MeshInstance3D.new()
	_spark.set_meta("bulb", true)
	var spm := SphereMesh.new()
	spm.radius = 0.055
	spm.height = 0.11
	spm.radial_segments = 6
	spm.rings = 4
	_spark.mesh = spm
	_spark.material_override = _spark_mat
	_spark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_spark.top_level = true
	_spark.visible = false
	add_child(_spark)
	return ""

func _process(delta: float) -> void:
	TripodLines.tick(get_viewport().get_camera_3d(), delta)

func _unhandled_input(event: InputEvent) -> void:
	if Verf.console_mode:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE and grounded:
			vy = 4.4
			grounded = false

func _physics_process(delta: float) -> void:
	if rig == null:
		return
	fire_cd = maxf(0.0, fire_cd - delta)
	muzzle_t = maxf(0.0, muzzle_t - delta * 8.0)
	shake = maxf(0.0, shake - delta * 10.0)
	_beam_t = maxf(0.0, _beam_t - delta)
	_spark_t = maxf(0.0, _spark_t - delta)

	var live := not Verf.console_mode
	var fwd := 0.0
	var trn := 0.0
	var run := 1.0
	if live:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			fwd += 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			fwd -= 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			trn += 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			trn -= 1.0
		run = 1.85 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0

	speed += (fwd * 1.55 * walk_scale * run - speed) * minf(1.0, delta * 9.0)
	yaw += trn * 2.3 * delta
	turn = lerpf(turn, trn, minf(1.0, delta * 7.0))
	rotation.y = yaw

	velocity.x = sin(yaw) * speed
	velocity.z = cos(yaw) * speed
	vy -= grav * delta
	velocity.y = vy
	move_and_slide()
	if is_on_floor():
		if not grounded and vy < -0.6:
			shake = maxf(shake, 0.5)
		vy = 0.0
		grounded = true
	else:
		grounded = false

	var stride := h * 0.17
	var pv := absf(turn) * (1.0 - clampf(absf(speed) / 1.2, 0.0, 1.0))
	piv = pv if grounded else 0.0
	if grounded and (absf(speed) > 0.05 or pv > 0.06):
		var den := 2.0 * stride * (0.35 + 0.65 * clampf(absf(speed) / 2.2, 0.0, 1.0))
		var wr := absf(speed) / maxf(den, 0.0001) * TAU * (1.0 if speed >= 0.0 else -1.0)
		phase += (wr + pv * TAU * 1.05 * (-1.0 if turn < 0.0 else 1.0)) * delta

	rig.brl = lerpf(rig.brl, brl_t, minf(1.0, delta * 16.0))
	rig.apply_pose(rig.pose(speed, phase, piv))

	var push := rig.gun_push()
	if push.length_squared() > 1e-8:
		var pn := push.normalized()
		var vn := velocity.dot(pn)
		if vn < 0.0:
			velocity -= pn * vn
		move_and_collide(push)

	var mz := rig.muzzle_local()
	_flash.position = mz
	var k := clampf(muzzle_t * 10.0, 0.0, 1.0)
	_flash.visible = k > 0.01
	_flash.scale = Vector3.ONE * (0.6 + 0.8 * k)
	var hc := Verf.s2l(Verf.HOT)
	_flash_mat.albedo_color = Color(hc.r * 2.0, hc.g * 2.0, hc.b * 2.0, k)

	_beam.visible = _beam_t > 0.0
	var bk := _beam_t / 0.13
	_beam_mat.albedo_color = Color(hc.r * 2.0, hc.g * 2.0, hc.b * 2.0, bk)

	_spark.visible = _spark_t > 0.0
	var sk := clampf(_spark_t / 0.16, 0.0, 1.0)
	_spark_mat.albedo_color = Color(hc.r * 2.0, hc.g * 2.0, hc.b * 2.0, sk)
	_spark.scale = Vector3.ONE * (0.5 + 1.1 * sk)

	if live and (Input.is_physical_key_pressed(KEY_F) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)):
		fire()

func fire() -> void:
	if fire_cd > 0.0 or rig == null:
		return
	fire_cd = 0.18
	muzzle_t = 0.1
	shake = maxf(shake, 0.7)
	brl_t += TAU / 3.0
	speed -= 0.35

	var m := rig.to_global(rig.muzzle_local())
	var g := rig.to_global(rig.grip_local())
	var dir := m - g
	if dir.length() < 0.0001:
		dir = global_transform.basis * Vector3.BACK
	dir = dir.normalized()

	var ln := 26.0
	var w := get_world_3d()
	if w != null:
		var space := w.direct_space_state
		if space != null:
			var q := PhysicsRayQueryParameters3D.create(m, m + dir * ln, 0xFFFFFFFF, [get_rid()])
			var hit: Dictionary = space.intersect_ray(q)
			if not hit.is_empty():
				var hp: Vector3 = hit["position"]
				var hn: Vector3 = hit["normal"]
				ln = maxf(0.2, m.distance_to(hp))
				_spark.global_position = hp + hn * 0.03
				_spark_t = 0.16

	_beam_t = 0.13
	_beam.global_transform = Transform3D(
		Basis(Quaternion(Vector3.UP, dir)).scaled(Vector3(1.0, ln, 1.0)),
		m + dir * (ln * 0.5))

	if casings == null:
		return
	var side := dir.cross(Vector3.UP)
	if side.length() < 0.0001:
		side = Vector3.RIGHT
	side = side.normalized()
	var hl := h * case_l
	var ev := pow(0.012 / maxf(case_l, 0.0001), 0.4)
	var ep := g + dir * 0.12
	casings.spawn(
		Vector3(ep.x, ep.y + hl, ep.z),
		Vector3(
			(side.x * 2.1 + randf_range(-0.3, 0.3)) * ev,
			(1.5 + randf_range(0.0, 0.8)) * ev,
			(side.z * 2.1 + randf_range(-0.3, 0.3)) * ev),
		hl, hl * case_w,
		(12.0 + randf_range(0.0, 12.0)) * (0.012 / maxf(case_l, 0.0001)))
