extends Node3D
## Витрина анимаций персонажа: каждый человек по кругу повторяет свой клип, подпись над головой.
## Запуск: preview/anim_preview.tscn → F6. Мышь с зажатой ЛКМ — вращать камеру, колесо — приблизить.
## Командная строка: -- --t=1.2 --out=путь.png  (снимок через t секунд после старта клипов)

var cam: Camera3D
var yaw := 0.35
var pitch := 0.32
var dist := 15.0
var drag := false
var people: Array = []        # [Human, клип, тип]
var walker: Human


func _ready() -> void:
	var ui := get_node_or_null("/root/UI")
	if ui:
		ui.hide_menu()
		ui.fade_rect.color.a = 0.0
	var au := get_node_or_null("/root/Au")
	if au:
		au.music_stop_now()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.13, 0.13, 0.15)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.65)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.basis = Basis.looking_at(Vector3(-0.4, -0.8, -0.45).normalized())
	add_child(sun)
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.32, 0.3, 0.28)
	B.box(self, Vector3(40, 0.1, 30), Vector3(0, -0.05, 0), 0, {"mat": floor_mat})

	var names: Array = ["idle", "walk", "run"] + HumanAnims.POSES.keys() + HumanAnims.ACTIONS.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):          # показать только эти клипы: --only=punch_r,block
			names = Array(a.substr(7).split(","))
	var cols := mini(8, names.size())
	for i in names.size():
		var n: String = names[i]
		var hm := Human.new({"shirt": 0x4a5d73 if i % 2 == 0 else 0x6a4a3a, "coat": 0x3a3a40 if i % 3 == 0 else -1})
		hm.position = Vector3((i % cols - (cols - 1) / 2.0) * 2.2, 0, (i / cols) * 2.8 - (0.0 if names.size() <= 8 else 4.0))
		add_child(hm)
		var kind := "action" if HumanAnims.ACTIONS.has(n) else ("pose" if HumanAnims.POSES.has(n) else "move")
		if kind == "pose":
			hm.pose = n
		elif kind == "action" and HumanAnims.ACTIONS[n][0] == HumanAnims.GUARD:
			hm.pose = "fight"          # бойцовские клипы возвращаются в стойку
		people.append([hm, n, kind])
		var lab := Label3D.new()
		lab.text = n
		lab.font_size = 42
		lab.pixel_size = 0.006
		lab.outline_size = 8
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.position = hm.position + Vector3(0, 2.2, 0)
		add_child(lab)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.make_current()
	_place()
	_loop_actions()
	var out := ""
	var t := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--t="):
			t = float(a.substr(4))
		elif a.begins_with("--dist="):
			dist = float(a.substr(7))
		elif a.begins_with("--yaw="):
			yaw = float(a.substr(6))
		elif a.begins_with("--pitch="):
			pitch = float(a.substr(8))
	if out != "":
		_place()
		await get_tree().create_timer(t + 0.5).timeout
		get_viewport().get_texture().get_image().save_png(out)
		get_tree().quit()


func _loop_actions() -> void:
	await get_tree().create_timer(0.5).timeout
	while is_inside_tree():
		for p in people:
			var hm: Human = p[0]
			if p[2] == "action":
				hm.play(p[1])
		await get_tree().create_timer(2.2).timeout


func _process(delta: float) -> void:
	# «walk» и «run» — на месте, через скорость
	for p in people:
		if p[1] == "walk":
			(p[0] as Human).speed_now = 2.6
		elif p[1] == "run":
			(p[0] as Human).speed_now = 5.4


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			drag = mb.pressed
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(3.0, dist * 0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(40.0, dist / 0.9)
		_place()
	elif e is InputEventMouseMotion and drag:
		yaw -= e.relative.x * 0.006
		pitch = clampf(pitch + e.relative.y * 0.004, 0.05, 1.4)
		_place()


func _place() -> void:
	var target := Vector3(0, 1.0, 0)
	cam.position = target + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.look_at(target)
