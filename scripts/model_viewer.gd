extends Node3D
## Облёт модулей кита в Godot: улица из собранных кодом домов, каталог всех модулей с подписями,
## рамка с фото, отчёт проверки импорта на экране.
## Запуск: открыть preview/model_viewer.tscn и нажать F6 (или kit_viewer.bat в корне проекта).
## Параметры командной строки (для скриншотов): -- --view=1..4 --night --out=путь.png

const Validator := preload("res://devtools/kit_validator.gd")

const HELP := "[b]Облёт кита[/b]   ПКМ или ЛКМ — захватить мышь, Esc — отпустить
WASD — лететь   E / Пробел — вверх   Q / Ctrl — вниз   Shift — быстрее   Alt — медленнее   колёсико — скорость
1 улица   2 каталог   3 сверху   4 рамка с фото   F — перевернуть рамку и раскрыть записку
N — день / ночь   F1 — отчёт проверки подробно   H — скрыть подсказку   F12 — скриншот в screenshots/"

var cam: Camera3D
var yaw := 0.0
var pitch := 0.0
var speed := 6.0
var night := false
var env: Environment
var sun: DirectionalLight3D
var lamps: Array[Node3D] = []
var hud: RichTextLabel
var info: Label
var report_panel: PanelContainer
var report_rt: RichTextLabel
var report_full := false
var frame_big: Node3D
var frame_open := false
var check: Dictionary

var views := {
	1: [Vector3(4.0, 1.7, 15.0), Vector3(12.0, 7.0, 0.0)],
	2: [Vector3(68.0, 14.0, 22.0), Vector3(68.0, 0.0, -10.0)],
	3: [Vector3(-18.0, 34.0, 34.0), Vector3(16.0, 6.0, -6.0)],
	4: [Vector3(57.0, 1.35, 10.9), Vector3(57.6, 0.95, 8.0)],
}


func _ready() -> void:
	_quiet_game()
	check = Validator.run()
	print(Validator.report_text(check, true))
	_environment()
	_world()
	_ui()
	cam = Camera3D.new()
	cam.fov = 65.0
	cam.near = 0.02
	cam.far = 1500.0
	add_child(cam)
	cam.make_current()
	var view := 1
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			view = int(a.substr(7))
		elif a == "--night":
			_set_night(true)
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a == "--open":
			_toggle_frame.call_deferred()
	_go(view)
	if out != "":
		await get_tree().create_timer(3.0).timeout
		get_viewport().get_texture().get_image().save_png(out)
		get_tree().quit()


## Автозагрузки игры работают и здесь: прячем меню, затемнение и музыку.
func _quiet_game() -> void:
	var ui := get_node_or_null("/root/UI")
	if ui:
		ui.hide_menu()
		if ui.fade_rect:
			ui.fade_rect.color.a = 0.0
	var au := get_node_or_null("/root/Au")
	if au:
		au.music_stop_now()


func _environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_hdr_threshold = 1.2
	env.fog_enabled = true
	env.fog_density = 0.002
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	sun.basis = Basis.looking_at(Vector3(-0.45, -0.75, -0.5).normalized())
	add_child(sun)
	_set_night(false)


func _set_night(on: bool) -> void:
	night = on
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	if on:
		sm.sky_top_color = Color(0.01, 0.015, 0.04)
		sm.sky_horizon_color = Color(0.05, 0.05, 0.08)
		sm.ground_horizon_color = Color(0.03, 0.03, 0.04)
		sm.ground_bottom_color = Color(0.0, 0.0, 0.0)
		sm.sky_energy_multiplier = 0.4
		sun.light_color = Color(0.55, 0.65, 0.9)
		sun.light_energy = 0.12
		env.ambient_light_energy = 0.25
		env.fog_light_color = Color(0.05, 0.06, 0.09)
	else:
		sm.sky_top_color = Color(0.32, 0.5, 0.78)
		sm.sky_horizon_color = Color(0.72, 0.78, 0.86)
		sm.ground_horizon_color = Color(0.6, 0.62, 0.66)
		sm.ground_bottom_color = Color(0.25, 0.25, 0.27)
		sm.sky_energy_multiplier = 1.0
		sun.light_color = Color(1.0, 0.95, 0.86)
		sun.light_energy = 1.6
		env.ambient_light_energy = 1.0
		env.fog_light_color = Color(0.7, 0.75, 0.82)
	for l in lamps:
		l.visible = on


func _world() -> void:
	if not Kit.available():
		push_error("Нет models/kit — запустите blender/build_kit.py")
		return
	# Подложка: асфальт до горизонта.
	Kit.slab(self, Vector3(-300, -0.62, -300), Vector3(300, -0.32, 300), Kit.surface("asphalt"), "Земля")
	# Квартал: три дома разной этажности, улица перед ними.
	var a := Kit.building({"bays_front": 4, "bays_side": 3, "floors": 5, "ground": "shop"})
	add_child(a)
	var b := Kit.building({"bays_front": 4, "bays_side": 3, "floors": 4, "variant": "_yellow", "ground": "house", "fire_escape": false})
	b.position.x = a.get_meta("size").x + 0.3
	add_child(b)
	var c := Kit.building({"bays_front": 3, "bays_side": 3, "floors": 3, "ground": "shop", "roof_items": false})
	c.position.x = b.position.x + b.get_meta("size").x + 0.3
	add_child(c)
	var st := Kit.street(-14.0, 44.0, 0.0, true)
	add_child(st)
	for n in st.get_children():
		if n is OmniLight3D:
			lamps.append(n)
	_catalog(Vector3(48.0, 0.0, 0.0))


## Каталог: каждый модуль на бетонной площадке с подписью (имя, треугольники, статус проверки).
func _catalog(origin: Vector3) -> void:
	var rows := {}
	for r in check.get("rows", []):
		rows[r.name] = r
	Kit.slab(self, origin + Vector3(-2, -0.32, 4), origin + Vector3(47, 0.0, -42), Kit.surface("concrete"), "Площадка каталога")
	var x := 0.0
	var z := 0.0
	var row_depth := 0.0
	for n in Kit.names():
		if n == "photo_frame":
			continue
		var r: Dictionary = rows.get(n, {})
		var size: Vector3 = r.get("size", Vector3(2, 2, 2))
		var w := maxf(size.x, 1.2)
		if x + w > 44.0:
			x = 0.0
			z -= row_depth + 5.0
			row_depth = 0.0
		var pos := origin + Vector3(x + w * 0.5, 0.0, z)
		Kit.put(self, n, pos)
		row_depth = maxf(row_depth, size.z)
		var lab := Label3D.new()
		var ok: bool = r.get("status", "OK") != "FAIL"
		lab.text = "%s\n%d тр. · %s" % [n, r.get("tris", 0), r.get("status", "?")]
		lab.font_size = 40
		lab.pixel_size = 0.006
		lab.outline_size = 10
		lab.modulate = Color(0.85, 1.0, 0.85) if ok else Color(1.0, 0.45, 0.4)
		lab.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		lab.position = pos + Vector3(0, 0.35, 1.3)
		add_child(lab)
		x += w + 3.0
	# Рамка с фото: настоящий размер на подставке и копия ×6 рядом, чтобы рассмотреть детали.
	var ped := Kit.surface("wood_dark", Color(0.6, 0.5, 0.45))
	Kit.slab(self, Vector3(55.4, 0.0, 7.6), Vector3(56.2, 1.0, 8.4), ped, "Подставка")
	Kit.put(self, "photo_frame", Vector3(55.8, 1.0, 8.0))
	frame_big = Kit.put(self, "photo_frame", Vector3(57.9, 0.0, 8.0))
	frame_big.scale = Vector3.ONE * 6.0
	var lab2 := Label3D.new()
	lab2.text = "photo_frame — настоящий размер и ×6\nF — перевернуть и раскрыть записку"
	lab2.font_size = 32
	lab2.pixel_size = 0.0025
	lab2.outline_size = 10
	lab2.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	lab2.position = Vector3(56.8, 1.25, 8.9)
	add_child(lab2)


## Демонстрация будущего осмотра: рамка поворачивается задником, записка выезжает и раскрывается.
func _toggle_frame() -> void:
	if frame_big == null:
		return
	frame_open = not frame_open
	var note := frame_big.find_child("note", true, false) as Node3D
	var half := frame_big.find_child("note_half_b", true, false) as Node3D
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if frame_open:
		tw.tween_property(frame_big, "rotation:y", PI, 1.2)
		if note:
			tw.tween_property(note, "position:y", note.position.y + 0.09, 0.8)
		if half:
			tw.tween_property(half, "rotation:x", 0.0, 0.8)
	else:
		if half:
			tw.tween_property(half, "rotation:x", deg_to_rad(176.0), 0.6)
		if note:
			tw.tween_property(note, "position:y", note.position.y - 0.09, 0.6)
		tw.tween_property(frame_big, "rotation:y", 0.0, 1.0)


func _ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	hud = RichTextLabel.new()
	hud.bbcode_enabled = true
	hud.fit_content = true
	hud.text = HELP
	hud.position = Vector2(16, 12)
	hud.size = Vector2(1100, 90)
	hud.add_theme_font_size_override("normal_font_size", 15)
	hud.add_theme_font_size_override("bold_font_size", 17)
	hud.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	hud.add_theme_constant_override("shadow_offset_x", 1)
	hud.add_theme_constant_override("shadow_offset_y", 1)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	info = Label.new()
	info.position = Vector2(16, 110)
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	layer.add_child(info)
	# Отчёт проверки импорта (F1).
	report_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.82)
	sb.set_content_margin_all(12)
	report_panel.add_theme_stylebox_override("panel", sb)
	report_panel.anchor_left = 1.0
	report_panel.anchor_right = 1.0
	report_panel.offset_left = -560
	report_panel.offset_right = -14
	report_panel.offset_top = 14
	report_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	report_rt = RichTextLabel.new()
	report_rt.bbcode_enabled = true
	report_rt.fit_content = true
	report_rt.custom_minimum_size = Vector2(530, 0)
	report_rt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	report_rt.add_theme_font_size_override("normal_font_size", 13)
	report_panel.add_child(report_rt)
	layer.add_child(report_panel)
	report_full = int(check.get("fail", 0)) > 0 or int(check.get("warn", 0)) > 0
	_show_report()


## Кратко — одна строка итога; подробно (F1) — каждый модуль. При ошибках сразу подробно.
func _show_report() -> void:
	report_rt.text = _report_bbcode(report_full)
	report_panel.reset_size()


func _report_bbcode(full: bool) -> String:
	var s := "[b]Проверка импорта кита[/b]  (F1 — %s)\n" % ("свернуть" if full else "подробно")
	s += "[color=#8f8]%d OK[/color]   [color=#fd6]%d замечаний[/color]   [color=#f66]%d ошибок[/color]" % [check.get("ok", 0), check.get("warn", 0), check.get("fail", 0)]
	if not full:
		return s
	s += "\n"
	for r in check.get("rows", []):
		var col: String = {"OK": "#8f8", "WARN": "#fd6", "FAIL": "#f66"}.get(r.status, "#fff")
		s += "[color=%s]%-4s[/color] %s  %d тр.  %.2f×%.2f×%.2f м\n" % [col, r.status, r.name, r.tris, r.size.x, r.size.y, r.size.z]
		for p in r.problems:
			s += "      [color=#f66]✗ %s[/color]\n" % p
		for p in r.warnings:
			s += "      [color=#fd6]! %s[/color]\n" % p
	s += "\nГабариты, треугольники, материалы и текстуры сверены с манифестом Blender."
	return s


func _go(v: int) -> void:
	if not views.has(v):
		return
	var p: Array = views[v]
	cam.position = p[0]
	cam.look_at(p[1])
	yaw = cam.rotation.y
	pitch = cam.rotation.x


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			speed = minf(speed * 1.25, 200.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			speed = maxf(speed / 1.25, 0.1)
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := e as InputEventMouseMotion
		yaw -= mm.relative.x * 0.0025
		pitch = clampf(pitch - mm.relative.y * 0.0025, -1.55, 1.55)
		cam.rotation = Vector3(pitch, yaw, 0.0)
	elif e is InputEventKey and e.pressed and not e.echo:
		match (e as InputEventKey).physical_keycode:
			KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			KEY_1, KEY_2, KEY_3, KEY_4:
				_go((e as InputEventKey).physical_keycode - KEY_0)
			KEY_N:
				_set_night(not night)
			KEY_F:
				_toggle_frame()
			KEY_F1:
				report_full = not report_full
				_show_report()
			KEY_H:
				hud.visible = not hud.visible
			KEY_F12:
				DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
				var path := "res://screenshots/kit_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
				get_viewport().get_texture().get_image().save_png(path)
				print("скриншот: ", path)


func _process(dt: float) -> void:
	var d := Vector3.ZERO
	if Input.is_physical_key_pressed(KEY_W): d -= cam.global_basis.z
	if Input.is_physical_key_pressed(KEY_S): d += cam.global_basis.z
	if Input.is_physical_key_pressed(KEY_A): d -= cam.global_basis.x
	if Input.is_physical_key_pressed(KEY_D): d += cam.global_basis.x
	if Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE): d += Vector3.UP
	if Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_CTRL): d -= Vector3.UP
	var k := speed
	if Input.is_physical_key_pressed(KEY_SHIFT): k *= 4.0
	if Input.is_physical_key_pressed(KEY_ALT): k *= 0.2
	if d != Vector3.ZERO:
		cam.position += d.normalized() * k * dt
	info.text = "скорость %.1f м/с   позиция (%.1f, %.1f, %.1f)   %s   FPS %d" % [k, cam.position.x, cam.position.y, cam.position.z, "ночь" if night else "день", Engine.get_frames_per_second()]
