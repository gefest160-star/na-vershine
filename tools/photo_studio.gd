extends SceneTree
## «Фотостудия»: снимки для предметов осмотра с реалистичными персонажами.
##   godot --path . -s tools/photo_studio.gd -- --shot=mom|gromov|actors|patron --out=<png> [--w=600 --h=800]
## Сцены собираются здесь же: люди (Human с телами MPFB), фон, свет, камера. Постобработка (сепия, зерно,
## виньетка, краска афиши) — tools/photo_post.py.

var vp: SubViewport
var world: Node3D
var cam: Camera3D
var posed: Array = []


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	var shot: String = args.get("shot", "mom")
	vp = SubViewport.new()
	vp.size = Vector2i(int(args.get("w", "900")), int(args.get("h", "1200")))
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.msaa_3d = Viewport.MSAA_4X
	root.add_child(vp)
	world = Node3D.new()
	vp.add_child(world)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.current = true
	await process_frame
	match shot:
		"mom":
			await _mom()
		"gromov":
			await _gromov()
		"actors":
			await _actors()
		"patron":
			await _patron()
		"sem_son":
			await _sem_son()
	for i in 30:
		for h in posed:
			if (h as Human).body:
				(h as Human).body.sync()
		await process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(args.get("out", "user://photo.png"))
	print("PHOTO saved ", shot)
	quit()


func _env(bg: Color, ambient: float) -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.75, 0.78)
	env.ambient_light_energy = ambient
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	we.environment = env
	world.add_child(we)


func _sun(rot: Vector3, energy: float, col: Color = Color(1, 0.96, 0.9)) -> void:
	var s := DirectionalLight3D.new()
	s.rotation = rot
	s.light_energy = energy
	s.light_color = col
	s.shadow_enabled = true
	world.add_child(s)


func _person(cfg: Dictionary, pos: Vector3, rot_y: float) -> Human:
	var h := Human.new(cfg)
	world.add_child(h)
	h.position = pos
	h.rotation.y = rot_y
	return h


## Остановить анимацию и выставить позу шарниров вручную (dict: имя шарнира → поворот).
func _pose(h: Human, joints: Dictionary) -> void:
	for i in 6:
		await process_frame
	h.set_process(false)          # анимации стоп — поза задаётся руками
	for k in joints:
		var j: Node3D = h.get(k)
		if j:
			j.rotation = joints[k]
	posed.append(h)


func _wall(tset: String, tint: Color, pos: Vector3, size: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = Kit.tinted(tset, tint, 1.0) if Kit.available() else B.mat(tint.to_rgba32() >> 8)
	mi.position = pos
	world.add_child(mi)


func _look(from: Vector3, at: Vector3, fov: float) -> void:
	cam.fov = fov
	cam.look_at_from_position(from, at)


# ---------- Сцены ----------

## Выпускной: герой с дипломом и мама у крыльца школы, днём.
func _mom() -> void:
	_env(Color(0.8, 0.82, 0.85), 0.35)
	_sun(Vector3(-0.55, 0.5, 0), 0.8)
	_wall("brick_red", Color(0.42, 0.3, 0.26), Vector3(0, 2.0, -1.6), Vector3(8, 4, 0.3))
	_wall("stone_plinth", Color(0.5, 0.48, 0.44), Vector3(0, 0.12, -0.9), Vector3(4, 0.24, 1.2))      # ступень крыльца
	_wall("sidewalk", Color(0.55, 0.53, 0.5), Vector3(0, -0.05, 1.0), Vector3(10, 0.1, 6))
	var hero := _person({"body": "hero", "shirt": 0xd8d2c4, "coat": 0x4a4e58, "pants": 0x30343c, "hair": 0x4a3524}, Vector3(0.32, 0, 0), 0.08)
	var mom := _person({"body": "woman", "dress": 0x5a4a3e, "hair": 0x5a4030, "long_hair": true, "skin": 0xd8b090}, Vector3(-0.3, 0, 0.02), -0.12)
	await _pose(hero, {"arm_l": Vector3(-0.15, 0, -0.05), "elbow_l": Vector3(-1.3, 0, 0.1)})       # диплом у груди
	await _pose(mom, {"arm_r": Vector3(-0.25, 0, 0.35), "elbow_r": Vector3(-0.9, 0.3, 0)})         # держит сына за локоть
	_look(Vector3(0.0, 1.35, 3.1), Vector3(0, 1.2, 0), 32.0)


## «После "Фазана". Наш первый»: двое молодых в обнимку на крыльце; справа — чьё-то плечо.
func _gromov() -> void:
	_env(Color(0.7, 0.7, 0.72), 0.35)
	_sun(Vector3(-0.55, -0.45, 0), 0.8)
	_wall("brick_soot", Color(0.3, 0.26, 0.24), Vector3(0, 2.0, -1.4), Vector3(8, 4, 0.3))
	_wall("wood_dark", Color(0.25, 0.18, 0.14), Vector3(-0.2, 1.2, -1.2), Vector3(1.2, 2.4, 0.1))  # дверь
	_wall("sidewalk", Color(0.5, 0.5, 0.48), Vector3(0, -0.05, 1.0), Vector3(10, 0.1, 6))
	var gro := _person({"body": "man_casual", "shirt": 0x8a8a84, "coat": 0x5a5a56, "pants": 0x3a3a38, "hair": 0x2a2018}, Vector3(-0.32, 0, 0), 0.1)
	var pat := _person({"body": "man_suit_b", "shirt": 0xf2efe6, "coat": 0x2a2a30, "pants": 0x2a2a30, "tie": 0x0a0a0a, "hair": 0x1a1410}, Vector3(0.32, 0, 0), -0.1)
	await _pose(gro, {"arm_r": Vector3(0, 0, 1.4), "elbow_r": Vector3(0, 0, -1.0)})          # рука на плечах друга              # рука на плече друга
	await _pose(pat, {})                                                                            # руки вдоль тела
	var third := _person({"body": "man_suit", "shirt": 0xd8d2c4, "coat": 0x3a3a40, "pants": 0x2a2a30, "hair": 0x3a2a1c}, Vector3(1.25, 0, 0.1), -0.3)
	third.name = "Third"
	_look(Vector3(0.18, 1.4, 3.0), Vector3(0.18, 1.25, 0), 30.0)


## Афиша: двое актёров по пояс на тёмном фоне (те самые громилы из «Фазана»).
func _actors() -> void:
	_env(Color(0.06, 0.05, 0.05), 0.25)
	var key := SpotLight3D.new()
	key.light_energy = 6.0
	key.spot_range = 8.0
	key.spot_angle = 40.0
	key.shadow_enabled = true
	world.add_child(key)
	key.look_at_from_position(Vector3(-1.6, 2.6, 2.4), Vector3(0, 1.4, 0))
	var rim := OmniLight3D.new()
	rim.light_energy = 1.2
	rim.omni_range = 4.0
	rim.position = Vector3(1.2, 2.2, -1.2)
	world.add_child(rim)
	var t1 := _person(Levels.thug_style(0), Vector3(-0.33, 0, 0), 0.25)
	var t2 := _person(Levels.thug_style(1), Vector3(0.33, 0, 0), -0.25)
	await _pose(t1, {"arm_l": Vector3(-0.4, 0, -0.2), "elbow_l": Vector3(-1.6, 0, 0)})            # злодей: кулак у груди
	await _pose(t2, {"arm_r": Vector3(-0.3, 0, 0.3), "elbow_r": Vector3(-1.4, 0, 0.3)})
	t1.body.fist = 1.0
	_look(Vector3(0, 1.55, 2.3), Vector3(0, 1.45, 0), 34.0)


## Портрет Патрона над камином: в маске, по пояс, тёплый свет.
func _patron() -> void:
	_env(Color(0.12, 0.09, 0.07), 0.35)
	_sun(Vector3(-0.5, 0.7, 0), 1.6, Color(1.0, 0.85, 0.65))
	var p := _person(Levels.patron_style(), Vector3(0, 0, 0), 0.25)
	await _pose(p, {})
	_look(Vector3(0, 1.6, 1.9), Vector3(0, 1.5, 0), 30.0)

## Семёнов с сыном у типографии: отец положил руку сыну на плечо.
func _sem_son() -> void:
	_env(Color(0.78, 0.78, 0.8), 0.35)
	_sun(Vector3(-0.55, 0.4, 0), 0.8)
	_wall("brick_yellow", Color(0.5, 0.42, 0.32), Vector3(0, 2.0, -1.5), Vector3(8, 4, 0.3))
	_wall("wood_dark", Color(0.3, 0.22, 0.16), Vector3(0.9, 1.3, -1.3), Vector3(1.4, 2.6, 0.1))
	_wall("sidewalk", Color(0.5, 0.5, 0.48), Vector3(0, -0.05, 1.0), Vector3(10, 0.1, 6))
	var dad := _person({"body": "man_old_casual", "shirt": 0xd8d2c4, "coat": 0x4a4a52, "pants": 0x3a3a40, "hair": 0x8a8a8a}, Vector3(-0.3, 0, 0), 0.12)
	var son := _person({"body": "boy", "shirt": 0x8a7a6a, "coat": 0x8a7a6a, "pants": 0x2e2c2a, "hair": 0x5a3a24}, Vector3(0.3, 0, 0.1), -0.1)
	await _pose(dad, {"arm_r": Vector3(0, 0, 0.95), "elbow_r": Vector3(0, 0, 0.6)})
	await _pose(son, {})
	_look(Vector3(0.0, 1.3, 2.9), Vector3(0, 1.15, 0), 32.0)