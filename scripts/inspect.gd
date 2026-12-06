class_name Inspect
extends CanvasLayer
## Осмотр предмета в стиле Resident Evil: предмет крупно поверх размытой сцены, вращается мышью,
## справа название, описание и действие на [E] (перевернуть, достать, развернуть, прочесть...).
## Предмет живёт в отдельном 3D-мире (SubViewport), поэтому свет и камера игры не мешают.
## Использование из сюжета:  await Game.inspector.open("photo")

signal closed

const FOV := 30.0

var active: bool = false
var auto: bool = false             # автопрохождение и бот: действия выполняются сами
var serif: SystemFont
var hand: SystemFont               # «рукописный» шрифт для писем
var typed: SystemFont              # машинопись для записок

var _root: Control                 # всё содержимое слоя (для плавного появления)
var _cont: SubViewportContainer
var _vp: SubViewport
var _cam: Camera3D
var _pivot: Node3D                 # вращается мышью
var _item: Node3D                  # сам предмет (его части двигают действия)
var _back_light: OmniLight3D
var _bg: ColorRect
var _panel: VBoxContainer
var _title: Label
var _desc: Label
var _act: Label
var _keys: Label
var _paper: PanelContainer
var _paper_text: Label

var _def: Dictionary = {}
var _step: int = 0
var _running: bool = false
var _yaw: float = 0.0
var _pitch: float = 0.0
var _dist: float = 1.0
var _zoom: float = 1.0
var _focus: Vector3 = Vector3.ZERO
var _drag: bool = false
var _touched: bool = false
var _t: float = 0.0


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	serif = SystemFont.new()
	serif.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	hand = SystemFont.new()
	hand.font_names = PackedStringArray(["Segoe Script", "Gabriola", "Monotype Corsiva", "Georgia"])
	hand.font_italic = true
	typed = SystemFont.new()
	typed.font_names = PackedStringArray(["Courier New", "Consolas", "DejaVu Sans Mono", "monospace"])
	_build_ui()


# ============================ ИНТЕРФЕЙС ============================

func _lbl(size: int, col: Color, font: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	# размытая и притемнённая сцена за предметом
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float dim = 0.32;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 3.5).rgb;
	float v = 1.0 - smoothstep(0.25, 0.95, length(UV - vec2(0.42, 0.5)));
	COLOR = vec4(c * dim * (0.55 + 0.45 * v), 1.0);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = sh
	_bg.material = sm
	_root.add_child(_bg)

	_cont = SubViewportContainer.new()
	_cont.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cont.anchor_right = 0.64          # предмет — в левых двух третях, справа текст
	_cont.offset_right = 0.0
	_cont.stretch = true
	_cont.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_cont)
	_vp = SubViewport.new()
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_4X
	_vp.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	_cont.add_child(_vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	# небо только для отражений: металл и лак без него выходят чёрными
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.5, 0.45, 0.4)
	sky_mat.sky_horizon_color = Color(0.9, 0.8, 0.65)
	sky_mat.ground_horizon_color = Color(0.35, 0.3, 0.26)
	sky_mat.ground_bottom_color = Color(0.08, 0.07, 0.06)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.5, 0.46)
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.35
	var we := WorldEnvironment.new()
	we.environment = env
	_vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_color = Color(1.0, 0.9, 0.78)
	key.light_energy = 1.7
	key.shadow_enabled = true
	key.basis = Basis.looking_at(Vector3(0.55, -0.6, -0.6).normalized())
	_vp.add_child(key)
	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.6, 0.7, 1.0)
	rim.light_energy = 0.9
	rim.basis = Basis.looking_at(Vector3(-0.4, -0.2, 0.9).normalized())
	_vp.add_child(rim)
	_back_light = OmniLight3D.new()
	_back_light.light_color = Color(1.0, 0.85, 0.6)
	_back_light.light_energy = 0.0
	_back_light.omni_range = 2.0
	_vp.add_child(_back_light)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.01
	_cam.far = 50.0
	_vp.add_child(_cam)
	_pivot = Node3D.new()
	_vp.add_child(_pivot)

	# правая колонка: название, описание, действие, клавиши
	var col := VBoxContainer.new()
	col.anchor_left = 0.66
	col.anchor_right = 0.96
	col.anchor_top = 0.2
	col.anchor_bottom = 0.9
	col.add_theme_constant_override("separation", 14)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(col)
	_panel = col
	_title = _lbl(34, Color(0.91, 0.75, 0.44), serif)
	col.add_child(_title)
	var line := ColorRect.new()
	line.color = Color(0.91, 0.75, 0.44, 0.45)
	line.custom_minimum_size = Vector2(0, 1)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line)
	_desc = _lbl(21, Color(0.9, 0.88, 0.83), serif)
	col.add_child(_desc)
	_act = _lbl(22, Color(0.91, 0.75, 0.44), serif)
	col.add_child(_act)
	_keys = _lbl(15, Color(0.6, 0.62, 0.66), serif)
	_keys.text = "ЛКМ и мышь — вращать   ·   колесо — ближе / дальше   ·   Esc — убрать"
	col.add_child(_keys)

	# лист с текстом (письмо, записка, приглашение)
	_paper = PanelContainer.new()
	var ps: StyleBox
	if ResourceLoader.exists("res://textures/paper/sheet.png"):
		# настоящий лист: волокна, пятна, сгиб, рваный край (tools/make_paper.py)
		var st := StyleBoxTexture.new()
		st.texture = load("res://textures/paper/sheet.png")
		st.set_content_margin_all(70)
		st.content_margin_top = 80
		ps = st
	else:
		var sf := StyleBoxFlat.new()
		sf.bg_color = Color(0.93, 0.89, 0.8, 0.97)
		sf.set_content_margin_all(34)
		ps = sf
	_paper.add_theme_stylebox_override("panel", ps)
	_paper.anchor_left = 0.1
	_paper.anchor_right = 0.58
	_paper.anchor_top = 0.04
	_paper.anchor_bottom = 0.69          # ниже — субтитры диалога
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.visible = false
	_paper_text = _lbl(26, Color(0.1, 0.09, 0.16), hand)
	_paper_text.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	_paper_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_paper_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_paper.add_child(_paper_text)
	_root.add_child(_paper)


# ============================ ОТКРЫТЬ / ЗАКРЫТЬ ============================

## Показать предмет и ждать, пока игрок его уберёт.
func open(id: String) -> void:
	# реплика перед осмотром могла оставить окно диалога на экране — убираем, иначе оно «держит» клавиши
	UI.hide_dialog()
	_def = _item_def(id)
	if _def.is_empty():
		push_warning("Inspect: нет предмета " + id)
		return
	auto = Game.autoplay or Game.demo or Game.args.has("bot")
	Game.log_line("    [осмотр] %s" % _def.title)
	for c in _pivot.get_children():
		_pivot.remove_child(c)
		c.queue_free()
	_item = (_def.build as Callable).call()
	_pivot.add_child(_item)
	# центр предмета — в ноль, дистанция камеры — по размеру
	var box := _aabb(_item, Transform3D.IDENTITY)
	_item.position = -box.get_center()
	var r := box.size.length() * 0.5
	_dist = r / tan(deg_to_rad(FOV * 0.5)) * float(_def.get("fit", 1.15))
	_zoom = 1.0
	_focus = Vector3.ZERO
	_yaw = float(_def.get("yaw", 0.0))
	_pitch = float(_def.get("pitch", 0.12))
	_pivot.rotation = Vector3(_pitch, _yaw, 0.0)
	_back_light.light_energy = 0.0
	_step = 0
	_touched = false
	_paper.visible = false
	_title.text = _def.title
	_desc.text = _def.desc
	_update_act()
	_place_camera()
	active = true
	visible = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_root.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 1.0, 0.25)
	Au.sfx("paper", -10.0)
	_hero_anim("raise_face", true)
	if auto:
		_autorun.call_deferred()
	await closed


func close() -> void:
	if not active or _running:
		return
	active = false
	_drag = false
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.2)
	await tw.finished
	visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_hero_anim("lower_item", false)
	closed.emit()


## Герой в мире повторяет действие с предметом (поднёс к лицу / опустил).
func _hero_anim(a: String, hold: bool) -> void:
	var pl: Variant = Game.get("player")
	if pl != null and is_instance_valid(pl) and (pl as Node).is_inside_tree():
		(pl.human as Human).play(a, hold)


func _autorun() -> void:
	await get_tree().create_timer(0.6 if Game.demo else 0.05, false).timeout
	while _step < _def.steps.size():
		await _do_step()
		await get_tree().create_timer(0.8 if Game.demo else 0.05, false).timeout
	close()


func _update_act() -> void:
	var steps: Array = _def.steps
	if _step < steps.size():
		_act.text = "[ E ]   " + String(steps[_step].label)
	else:
		_act.text = "[ E ]   " + String(_def.get("done", "Убрать"))
	_act.visible = true


func _do_step() -> void:
	var steps: Array = _def.steps
	if _running or _step >= steps.size():
		return
	_running = true
	_act.visible = false
	var st: Dictionary = steps[_step]
	await (st.run as Callable).call()
	if st.has("desc"):
		_desc.text = st.desc
	_step += 1
	_running = false
	_update_act()


# ============================ УПРАВЛЕНИЕ ============================

func _input(event: InputEvent) -> void:
	if not active or auto:
		return
	if _running and UI.dialog.visible:   # во время действия идёт реплика (письмо) — клавиши у диалога
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).physical_keycode
		if k == KEY_E or k == KEY_SPACE or k == KEY_ENTER:
			get_viewport().set_input_as_handled()
			if _step < _def.steps.size():
				_do_step()
			else:
				close()
		elif k == KEY_ESCAPE or k == KEY_Q or k == KEY_BACKSPACE:
			get_viewport().set_input_as_handled()
			close()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT or mb.button_index == MOUSE_BUTTON_RIGHT:
			_drag = mb.pressed
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom = clampf(_zoom * 0.9, 0.45, 1.6)
			get_viewport().set_input_as_handled()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom = clampf(_zoom / 0.9, 0.45, 1.6)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _drag:
		var mm := event as InputEventMouseMotion
		_yaw += mm.relative.x * 0.008
		_pitch = clampf(_pitch + mm.relative.y * 0.006, -1.3, 1.3)
		_touched = true
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if not active:
		return
	_t += delta
	# клавиши-стрелки тоже вращают
	var kx := float(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))
	var ky := float(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W))
	if not auto and (kx != 0.0 or ky != 0.0) and not (_running and UI.dialog.visible):
		_yaw += kx * delta * 1.8
		_pitch = clampf(_pitch + ky * delta * 1.4, -1.3, 1.3)
		_touched = true
	var sway := 0.0 if _touched else sin(_t * 0.7) * 0.12
	var target := Vector3(_pitch, _yaw + sway, 0.0)
	_pivot.rotation = _pivot.rotation.lerp(target, minf(1.0, delta * 10.0))
	_place_camera()


func _place_camera() -> void:
	_cam.position = _focus + Vector3(0, 0, _dist * _zoom)
	_cam.look_at(_focus)


## Плавно повернуть предмет к камере нужной стороной и сбросить вращение игрока.
func _face(yaw: float, pitch: float, dur: float) -> Tween:
	_touched = true
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(v: float): _yaw = v, _yaw, yaw, dur)
	tw.tween_method(func(v: float): _pitch = v, _pitch, pitch, dur)
	return tw


## Навести камеру на точку предмета (в осях _pivot) и приблизить.
func _look(point: Vector3, dist: float, dur: float) -> Tween:
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(func(v: Vector3): _focus = v, _focus, point, dur)
	tw.tween_method(func(v: float): _dist = v, _dist, dist, dur)
	tw.tween_method(func(v: float): _zoom = v, _zoom, 1.0, dur)
	return tw


func _aabb(n: Node, xf: Transform3D) -> AABB:
	var res := AABB()
	var first := true
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		res = xf * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var b := _aabb(c, xf)
		if b.size == Vector3.ZERO:
			continue
		res = b if first else res.merge(b)
		first = false
	return res


# ============================ ЛИСТ С ТЕКСТОМ ============================

func paper_show(text: String, font: String = "hand") -> void:
	_paper_text.add_theme_font_override("font", hand if font == "hand" else typed)
	_paper_text.add_theme_font_size_override("font_size", 22 if font == "hand" else 22)
	_paper_text.text = text
	_paper.visible = true
	_paper.modulate.a = 0.0
	create_tween().tween_property(_paper, "modulate:a", 1.0, 0.35)
	Au.sfx("paper", -6.0)


func paper_append(text: String) -> void:
	if not _paper.visible:
		paper_show("")
	_paper_text.text += ("\n" if _paper_text.text != "" else "") + "      " + text


func paper_hide() -> void:
	var tw := create_tween()
	tw.tween_property(_paper, "modulate:a", 0.0, 0.3)
	await tw.finished
	_paper.visible = false


## Показать текст и ждать нажатия (для записок без озвучки).
func paper_read(text: String, font: String = "typed") -> void:
	paper_show(text, font)
	_act.text = "[ E ]   Дальше"
	_act.visible = true
	if auto:
		await get_tree().create_timer(1.5 if Game.demo else 0.05, false).timeout
	else:
		# отпустить клавишу, которой открыли лист, затем ждать нового нажатия и отпускания
		for want in [false, true, false]:
			while _confirm_down() != want:
				await get_tree().process_frame
	await paper_hide()


func _confirm_down() -> bool:
	return Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_ENTER) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


# ============================ ПРЕДМЕТЫ ============================

func _item_def(id: String) -> Dictionary:
	match id:
		"photo":
			return {
				"title": "Фото с мамой",
				"desc": "Рамка из тёмного дерева. Мы с мамой у крыльца школы в день выпуска: на мне пиджак с чужого плеча, в руке диплом. Мама держит меня за локоть, будто боится, что я убегу.",
				"build": func() -> Node3D: return Kit.scene("photo_frame").instantiate(),
				"fit": 1.05,
				"steps": [
					{"label": "Перевернуть рамку", "run": _photo_flip,
						"desc": "Картонный задник, поворотные лапки. Под нижней лапкой торчит сложенный листок. Я его здесь не оставлял."},
					{"label": "Достать записку", "run": _photo_pull,
						"desc": "Листок сложен вдвое и пожелтел по краю. Его прятали так, чтобы нашёл только тот, кто разберёт рамку."},
					{"label": "Развернуть", "run": _photo_unfold,
						"desc": "Мамин почерк. Буквы наклонены вперёд, будто торопятся успеть."},
					{"label": "Прочесть", "run": _photo_read,
						"desc": "Я складываю листок и убираю обратно, под лапку. Пусть лежит там, где его спрятали."},
				],
				"done": "Поставить рамку на место",
			}
		"key":
			return {
				"title": "Ключ от ячейки № 13",
				"desc": "Латунный, тёплый от чужой ладони. На бирке выбито «13». Патрон отдал его так, будто это пустяк.",
				"build": _build_key, "pitch": 0.6,
				"steps": [{"label": "Перевернуть бирку", "run": _key_flip,
					"desc": "На обороте бирки карандашом: «Яч. 13 — оплачено 11 мая». А в «Фазане» я сидел двенадцатого. Ячейку сняли за день до того, как я встал."}],
				"done": "Убрать",
			}
		"bottle":
			return {
				"title": "Бутылка на полу",
				"desc": "Пустая бутылка дешёвого вина. Громила выронил её, когда убегал. Этикетка подписана от руки.",
				"build": _build_bottle, "pitch": 0.2,
				"steps": [{"label": "Прочесть этикетку", "run": _bottle_read,
					"desc": "Почерк ровный, канцелярский. Так пишут счетоводы, а не громилы из подворотни."}],
				"done": "Поставить",
			}
		"poster":
			return {
				"title": "Афиша театра «Луч»",
				"desc": "Старая афиша, выцветшая от клея. Театр «Луч» закрыли прошлой осенью — нечем стало платить актёрам.",
				"build": _build_poster, "pitch": 0.05,
				"steps": [{"label": "Присмотреться к лицам", "run": _poster_look,
					"desc": "Двое в центре: один в гриме злодея, другой — с накладной бородой. Лица знакомые. Не могу вспомнить, где я их видел."}],
				"done": "Отойти",
			}
		"gromov_photo":
			return {
				"title": "Фото у Громова",
				"desc": "Двое молодых мужчин на крыльце, в обнимку. Один — Громов. Второй — Патрон, тогда ещё с тёмными волосами. Справа снимок обрезан: видно только чьё-то плечо.",
				"build": _build_gromov_photo, "pitch": 0.1,
				"steps": [{"label": "Перевернуть", "run": _photo_flip_simple,
					"desc": "На обороте выцветшими чернилами: «После „Фазана“. Наш первый». Первый — кто?"}],
				"done": "Повесить на место",
			}
		# ---- пасхалки ----
		"campus_photo":
			return {
				"title": "Фото кампуса",
				"desc": "Новый кампус калужской Бауманки: корпуса среди леса, стадион, общежития. Вырезано из буклета для поступающих и вставлено в рамку. Я хотел туда. Потом стало не до учёбы.",
				"build": _build_campus_photo, "pitch": 0.05,
				"steps": [{"label": "Перевернуть", "run": _flip_plain,
					"desc": "На обороте карандашом: «ИУК2-53Б. Романов, Ворохаев. Мы дошли». Не помню, кто это написал."}],
				"done": "Повесить на место",
			}
		"witcher_swords":
			return {
				"title": "Два меча",
				"desc": "Стальной и серебряный, крест-накрест над дверью кабинета. Клинки в зазубринах: ими не любовались, ими работали.",
				"build": _build_witcher_swords, "pitch": 0.15,
				"steps": [{"label": "Присмотреться к серебряному", "run": _swords_look,
					"desc": "На серебряном клинке выбиты руны, на навершии волчья голова. Один для людей, другой для чудовищ."}],
				"done": "Повесить обратно",
			}
		"relic_chip":
			return {
				"title": "Странный чип",
				"desc": "Пластинка размером с ноготь в прозрачном корпусе. Холодная, как будто только из морозилки. На корпусе выбито: «ARASAKA. RELIC».",
				"build": _build_relic_chip, "pitch": 0.6,
				"steps": [{"label": "Поднести к уху", "run": _chip_listen,
					"desc": "Внутри что-то тихо тикает. И шёпот, будто издалека: «Проснись, самурай. Нам ещё город сжечь»."}],
				"done": "Положить на место",
			}
		"wanted_poster":
			return {
				"title": "Плакат «Разыскивается»",
				"desc": "Жёлтая бумага, старый шрифт. «Разыскивается живым или мёртвым. Артур Морган. Награда 5000 долларов». Как он попал в участок, никто не знает.",
				"build": _build_wanted_poster, "pitch": 0.05,
				"steps": [{"label": "Присмотреться", "run": _poster_closer,
					"desc": "Под портретом приписка карандашом: «У меня есть план. Нужно только немного денег»."}],
				"done": "Отойти",
			}
		"folder":
			return {
				"title": "Папка для Громова",
				"desc": "Картонная папка на тесёмках. Внутри — бумаги, которые должны найти в чужом столе. Лёгкая. Слишком лёгкая.",
				"build": _build_folder, "pitch": 0.5, "steps": [], "done": "Убрать",
			}
		"contract", "contract_signed":
			var signed := id == "contract_signed"
			return {
				"title": "Договор с подписью Семёнова" if signed else "Договор для Семёнова",
				"desc": "Один лист. Типография на Мельничной переходит в другие руки." + (" Внизу — подпись, продавленная так, что бумага порвалась." if signed else " Место для подписи пока пустое."),
				"build": _build_doc.bind(signed), "pitch": 0.15,
				"steps": [{"label": "Прочесть", "run": paper_read.bind("ДОГОВОР КУПЛИ-ПРОДАЖИ\n\nТипография на Мельничной улице со станками, запасами бумаги и краски переходит в собственность товарищества «Вершина».\n\nПродавец претензий не имеет.\n\n" + ("Подпись: Семёнов" if signed else "Подпись: ________"), "typed")}],
				"done": "Убрать",
			}
		"money":
			return {
				"title": "Деньги",
				"desc": "Пачка в банковской ленте. Больше, чем я зарабатывал за полгода. Тяжелее, чем выглядит.",
				"build": _build_money, "pitch": 0.6, "steps": [], "done": "Убрать",
			}
		"accounts":
			return {
				"title": "Счета фонда Рейнера",
				"desc": "Банковские выписки. По ним выходит, что фонд годами переводил деньги самому себе. Чернила ещё пахнут.",
				"build": _build_accounts, "pitch": 0.4, "steps": [], "done": "Убрать",
			}
		"tut_letter":
			return {
				"title": "Памятка",
				"desc": "Сложенный листок. Кто-то написал на нём всё, что пригодится в этом городе.",
				"build": _build_note.bind(Color(0.96, 0.94, 0.88)),
				"steps": [{"label": "Развернуть", "run": _note_unfold.bind("Как здесь жить:\n\nW A S D — ходить, Shift — бежать.\nЛКМ и мышь, ← → — камера, колесо — ближе.\nE — действие, разговор, осмотр.\nПробел — дальше, 1–3 — выбор ответа.\nI — вещи. Esc — меню.\n\nЗолотой ромб показывает, куда идти."),
					"desc": "Памятка. Её можно перечитать в любой момент — она в вещах (клавиша I)."}],
				"done": "Убрать в карман",
			}
		"gamepad":
			return {
				"title": "Странная вещица",
				"desc": "Белый гладкий пластик, две рукояти, кнопки с непонятными значками. Ни проводов, ни клейма мастерской. Лёгкая, как пустой портсигар.",
				"build": func() -> Node3D: return (load("res://models/props/gamepad.gltf") as PackedScene).instantiate(),
				"pitch": 0.55,
				"steps": [
					{"label": "Нажать на кнопку", "run": _gamepad_press,
						"desc": "Щелчок. Ничего не происходит. Где-то далеко, за сорок лет отсюда, кто-то, наверное, сейчас прыгнул."},
				],
				"done": "Положить на стол",
			}
		"envelope":
			return {
				"title": "Конверт из ячейки № 13",
				"desc": "Плотная бумага, тяжелее, чем кажется. Запечатан красным сургучом без оттиска. Ни имени, ни адреса.",
				"build": _build_envelope,
				"steps": [
					{"label": "Посмотреть на просвет", "run": _envelope_light,
						"desc": "Сквозь бумагу проступают сложенные листы и что-то твёрдое, размером с ключ. Больше ничего не разглядеть."},
				],
				"done": "Убрать под куртку",
			}
		"note3":
			return {
				"title": "Записка без подписи",
				"desc": "Листок, сложенный вдвое. Её подсунули под дверь, пока я спал. Хорошая бумага — такую не продают в нашем квартале.",
				"build": _build_note.bind(Color(0.95, 0.93, 0.87)),
				"steps": [
					{"label": "Развернуть", "run": _note_unfold.bind("Завтра. Мой офис. Сорок второй этаж.\n\nРабота для человека, который не задаёт вопросов.\n\n                                                    — П."),
						"desc": "Машинопись. Лента почти новая. Вместо подписи — одна буква."},
				],
				"done": "Положить на стол",
			}
		"note4":
			return {
				"title": "Ещё одна записка",
				"desc": "Та же бумага, тот же сгиб. Уголок примят — её несли в кармане.",
				"build": _build_note.bind(Color(0.93, 0.91, 0.84)),
				"steps": [
					{"label": "Развернуть", "run": _note_unfold.bind("Особняк. Сегодня.\n\nПоследнее дело — и вы наверху.\n\n                                                    — П."),
						"desc": "Короче прежней. Он больше не тратит на меня слов."},
				],
				"done": "Положить на стол",
			}
		"invite":
			return {
				"title": "Приглашение",
				"desc": "Плотная карточка с золотым обрезом. Тиснение: «Клуб „Вершина“». Пахнет дорогой типографией — не той, что на Мельничной.",
				"build": _build_invite,
				"pitch": 0.35,
				"steps": [
					{"label": "Прочесть", "run": _invite_read,
						"desc": "Внизу, мелко: «Вход по приглашению. Возврат не предусмотрен»."},
				],
				"done": "Убрать во внутренний карман",
			}
		"pistol":
			return {
				"title": "Пистолет",
				"desc": "Воронёная сталь, накладки из ореха. Номер спилен. Он тяжелее, чем выглядит, — как всё, что даёт Патрон.",
				"build": _build_pistol,
				"yaw": -0.5,
				"steps": [
					{"label": "Проверить магазин", "run": _pistol_mag,
						"desc": "Полный. Семь патронов. Кто-то позаботился, чтобы мне хватило."},
				],
				"done": "Убрать за пояс",
			}
	return {}


# ---------- Фото с мамой ----------

func _photo_flip() -> void:
	Au.sfx("paper", -12.0)
	var tw := _face(0.0, 0.1, 0.9)
	tw.tween_property(_item, "rotation:y", PI, 1.1)
	await tw.finished
	_yaw = 0.0
	_pitch = 0.1


func _photo_pull() -> void:
	var note := _item.find_child("note", true, false) as Node3D
	if note == null:
		return
	Au.sfx("paper", -6.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(note, "position", note.position + Vector3(0, 0.09, -0.004), 0.9)
	await tw.finished
	var p := _pivot.to_local(note.global_position)
	await _look(p + Vector3(0, 0.03, 0), _dist * 0.55, 0.7).finished


func _photo_unfold() -> void:
	var half := _item.find_child("note_half_b", true, false) as Node3D
	var note := _item.find_child("note", true, false) as Node3D
	if half == null or note == null:
		return
	Au.sfx("paper", -4.0)
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(half, "rotation:x", 0.0, 0.8)
	await tw.finished
	await _look(_pivot.to_local(note.global_position), _dist * 0.85, 0.5).finished


func _photo_read() -> void:
	paper_show("", "hand")
	await Story.mom_letter()
	UI.hide_dialog()
	await paper_hide()
	Game.flags["mom_letter"] = true


func _gamepad_press() -> void:
	Au.sfx("blip", -2.0, 1.6)
	var tw := create_tween().set_trans(Tween.TRANS_SINE)
	tw.tween_property(_item, "position:y", _item.position.y - 0.003, 0.06)
	tw.tween_property(_item, "position:y", _item.position.y, 0.12)
	await tw.finished
	await get_tree().create_timer(0.4 if not auto else 0.05, false).timeout


# ---------- Конверт ----------

func _paper_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.albedo_texture = load("res://textures/paper_albedo.png")
	m.normal_enabled = true
	m.normal_texture = load("res://textures/paper_normal.png")
	m.roughness = 0.85
	m.uv1_scale = Vector3(2, 2, 1)
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3(PI / 2.0, 0, 0), seg: int = 24) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = seg
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build_envelope() -> Node3D:
	var root := Node3D.new()
	var paper := _paper_mat(Color(0.86, 0.8, 0.68))
	_box(root, Vector3(0.23, 0.115, 0.007), Vector3.ZERO, paper)
	# клапан на обороте: треугольник из двух повёрнутых полос
	var flap := _paper_mat(Color(0.82, 0.76, 0.64))
	for s in [-1.0, 1.0]:
		_box(root, Vector3(0.135, 0.004, 0.0015), Vector3(s * 0.057, 0.025, -0.0042), flap, Vector3(0, 0, s * 0.5))
	var wax := StandardMaterial3D.new()
	wax.albedo_color = Color(0.5, 0.04, 0.05)
	wax.roughness = 0.28
	wax.clearcoat_enabled = true
	_cyl(root, 0.017, 0.004, Vector3(0, -0.005, -0.0055), wax)
	_cyl(root, 0.011, 0.002, Vector3(0, -0.005, -0.0081), wax)
	# что лежит внутри (видно только на просвет)
	var inner := StandardMaterial3D.new()
	inner.albedo_color = Color(0.1, 0.08, 0.06)
	inner.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	inner.albedo_color.a = 0.0
	inner.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ghost := _box(root, Vector3(0.18, 0.08, 0.001), Vector3(0, 0, 0.0036), inner)
	ghost.name = "ghost"
	var key := _box(root, Vector3(0.05, 0.016, 0.001), Vector3(0.05, -0.02, 0.0037), inner.duplicate())
	key.name = "ghost_key"
	return root


func _envelope_light() -> void:
	var tw := _face(0.0, -0.15, 0.6)
	await tw.finished
	_back_light.position = Vector3(0, 0.05, -0.25)
	var t2 := create_tween().set_parallel()
	t2.tween_property(_back_light, "light_energy", 3.0, 0.6)
	for n in ["ghost", "ghost_key"]:
		var g := _item.find_child(n, true, false) as MeshInstance3D
		if g:
			t2.tween_property(g.material_override, "albedo_color:a", 0.22 if n == "ghost" else 0.42, 0.8)
	await t2.finished
	await get_tree().create_timer(0.6 if not auto else 0.05, false).timeout


# ---------- Улики ----------

func _key_flip() -> void:
	await _face(PI, 0.4, 0.8).finished
	Game.flags["clue_key"] = true


func _photo_flip_simple() -> void:
	Au.sfx("paper", -10.0)
	await _face(PI, 0.1, 0.9).finished
	Game.flags["clue_photo"] = true


func _bottle_read() -> void:
	await _face(0.0, 0.1, 0.5).finished
	await paper_read("Ребятам — за работу.\nВторой ящик — после.", "hand")
	Game.flags["clue_bottle"] = true


func _poster_look() -> void:
	await _look(Vector3(0, 0.02, 0), _dist * 0.6, 0.8).finished
	Game.flags["clue_poster"] = true


func _build_bottle() -> Node3D:
	var root := Node3D.new()
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.12, 0.25, 0.14, 0.82)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic = 0.2
	_cyl(root, 0.038, 0.2, Vector3(0, 0.1, 0), glass, Vector3.ZERO, 20)
	_cyl(root, 0.014, 0.09, Vector3(0, 0.25, 0), glass, Vector3.ZERO, 14)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.014
	cone.bottom_radius = 0.038
	cone.height = 0.05
	cone.radial_segments = 20
	var mi := MeshInstance3D.new()
	mi.mesh = cone
	mi.material_override = glass
	mi.position = Vector3(0, 0.225, 0)
	root.add_child(mi)
	var label := _paper_mat(Color(0.9, 0.84, 0.7))
	_cyl(root, 0.0395, 0.08, Vector3(0, 0.1, 0), label, Vector3.ZERO, 20)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.15, 0.12, 0.3)
	for i in 3:
		_box(root, Vector3(0.04 - i * 0.008, 0.003, 0.002), Vector3(0, 0.12 - i * 0.012, 0.04), ink)
	return root


func _build_poster() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(0.42, 0.6, 0.002), Vector3.ZERO, _paper_mat(Color(0.86, 0.8, 0.66)))
	# афиша: снимок «актёров» (те самые громилы) — tools/photo_studio.gd + photo_post.py
	_photo_quad(root, "res://textures/photos/poster.png", Vector2(0.42, 0.6), 0.0012)
	return root


## Картинка-квад поверх листа/рамки (лицом в +Z).
func _photo_quad(parent: Node3D, path: String, size: Vector2, z: float) -> MeshInstance3D:
	if not ResourceLoader.exists(path):
		return null
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = size
	q.mesh = qm
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(path)
	m.roughness = 0.75
	q.material_override = m
	q.position = Vector3(0, 0, z)
	parent.add_child(q)
	return q

func _build_gromov_photo() -> Node3D:
	var root := Node3D.new()
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.22, 0.14, 0.08)
	frame.roughness = 0.4
	_box(root, Vector3(0.3, 0.24, 0.015), Vector3.ZERO, frame)
	_box(root, Vector3(0.26, 0.2, 0.002), Vector3(0, 0, 0.008), _paper_mat(Color(0.62, 0.52, 0.38)))
	# снимок: Громов и молодой Патрон в обнимку, справа — чьё-то плечо (tools/photo_studio.gd)
	_photo_quad(root, "res://textures/photos/gromov.png", Vector2(0.26, 0.2), 0.0095)
	_box(root, Vector3(0.26, 0.2, 0.002), Vector3(0, 0, -0.008), _paper_mat(Color(0.8, 0.74, 0.62)))
	var l := Label3D.new()
	l.text = "После «Фазана».\nНаш первый."
	l.font = hand
	l.font_size = 48
	l.pixel_size = 0.0004
	l.modulate = Color(0.2, 0.15, 0.35)
	l.outline_size = 0
	l.position = Vector3(0, 0, -0.0095)
	l.rotation.y = PI
	root.add_child(l)
	return root


# ---------- Документы и мелочи ----------

func _build_key() -> Node3D:
	var root := Node3D.new()
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.78, 0.6, 0.3)
	brass.metallic = 0.85
	brass.roughness = 0.3
	var ring := TorusMesh.new()
	ring.inner_radius = 0.009
	ring.outer_radius = 0.017
	var mi := MeshInstance3D.new()
	mi.mesh = ring
	mi.material_override = brass
	mi.rotation.x = PI / 2.0
	mi.position.x = -0.035
	root.add_child(mi)
	_cyl(root, 0.0035, 0.055, Vector3(0.005, 0, 0), brass, Vector3(0, 0, PI / 2.0), 10)
	_box(root, Vector3(0.012, 0.014, 0.004), Vector3(0.026, -0.009, 0), brass)
	_box(root, Vector3(0.005, 0.008, 0.004), Vector3(0.016, -0.006, 0), brass)
	var tag := _paper_mat(Color(0.86, 0.8, 0.66))
	_box(root, Vector3(0.026, 0.016, 0.002), Vector3(-0.062, -0.012, 0), tag, Vector3(0, 0, 0.4))
	return root


func _build_folder() -> Node3D:
	var root := Node3D.new()
	var card := _paper_mat(Color(0.72, 0.58, 0.38))
	_box(root, Vector3(0.24, 0.32, 0.012), Vector3.ZERO, card)
	_box(root, Vector3(0.235, 0.315, 0.002), Vector3(0.004, 0.0, 0.007), _paper_mat(Color(0.62, 0.48, 0.3)))
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.15, 0.12, 0.1)
	_box(root, Vector3(0.13, 0.05, 0.001), Vector3(0, 0.08, 0.0085), _paper_mat(Color(0.93, 0.9, 0.82)))
	for i in 2:
		_box(root, Vector3(0.09 - i * 0.03, 0.005, 0.0005), Vector3(0, 0.088 - i * 0.016, 0.0092), ink)
	_cyl(root, 0.0012, 0.08, Vector3(0.0, -0.15, 0.008), ink, Vector3(0, 0, 0), 6)
	return root


func _build_doc(signed: bool) -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(0.21, 0.297, 0.0008), Vector3.ZERO, _paper_mat(Color(0.95, 0.93, 0.87)))
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.12, 0.11, 0.14)
	_box(root, Vector3(0.12, 0.008, 0.0003), Vector3(0, 0.12, 0.0006), ink)
	for i in 10:
		_box(root, Vector3(0.16 - (i % 3) * 0.02, 0.003, 0.0003), Vector3(-0.005, 0.09 - i * 0.014, 0.0006), ink)
	_box(root, Vector3(0.07, 0.002, 0.0003), Vector3(0.04, -0.11, 0.0006), ink)
	if signed:
		var blue := StandardMaterial3D.new()
		blue.albedo_color = Color(0.1, 0.12, 0.4)
		for i in 5:
			_box(root, Vector3(0.016, 0.0025, 0.0003), Vector3(0.012 + i * 0.012, -0.104 + sin(i * 2.1) * 0.004, 0.0007), blue, Vector3(0, 0, sin(i * 1.7) * 0.6))
	return root


func _build_accounts() -> Node3D:
	var root := Node3D.new()
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.14, 0.13, 0.16)
	for s in 3:
		var sheet := Node3D.new()
		sheet.position = Vector3(s * 0.008, -s * 0.006, -s * 0.0012)
		sheet.rotation.z = (s - 1) * 0.04
		root.add_child(sheet)
		_box(sheet, Vector3(0.21, 0.297, 0.0008), Vector3.ZERO, _paper_mat(Color(0.93, 0.92, 0.86)))
		if s == 0:
			for i in 14:
				_box(sheet, Vector3(0.17, 0.0016, 0.0003), Vector3(0, 0.11 - i * 0.016, 0.0006), ink)
			for x in [-0.03, 0.05]:
				_box(sheet, Vector3(0.0016, 0.22, 0.0003), Vector3(x, 0.0, 0.0006), ink)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.6, 0.08, 0.08)
	_cyl(root, 0.022, 0.0005, Vector3(0.06, -0.1, 0.0009), red, Vector3(PI / 2.0, 0, 0), 20)
	return root


func _build_money() -> Node3D:
	var root := Node3D.new()
	var note := StandardMaterial3D.new()
	note.albedo_color = Color(0.55, 0.6, 0.5)
	note.roughness = 0.8
	_box(root, Vector3(0.156, 0.066, 0.014), Vector3.ZERO, note)
	var band := _paper_mat(Color(0.9, 0.86, 0.74))
	_box(root, Vector3(0.03, 0.068, 0.016), Vector3.ZERO, band)
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.2, 0.26, 0.2)
	_box(root, Vector3(0.04, 0.03, 0.0005), Vector3(-0.05, 0, 0.0073), ink)
	return root


## Модель предмета для ячейки инвентаря.
func build_item(id: String) -> Node3D:
	var d := _item_def(id)
	if d.is_empty():
		return Node3D.new()
	return (d.build as Callable).call()


func item_title(id: String) -> String:
	var d := _item_def(id)
	return String(d.get("title", id))


# ---------- Записки ----------

func _build_note(c: Color) -> Node3D:
	var root := Node3D.new()
	var m := _paper_mat(c)
	var a := Node3D.new()
	a.name = "half_a"
	root.add_child(a)
	_box(a, Vector3(0.15, 0.1, 0.0008), Vector3(0, 0.05, 0), m)
	var b := Node3D.new()
	b.name = "half_b"
	root.add_child(b)
	_box(b, Vector3(0.15, 0.1, 0.0008), Vector3(0, -0.05, 0), m)
	# внутренняя сторона: настоящая бумага с машинописью (textures/paper/note_face.png), по половине на створку
	var face_path := "res://textures/paper/note_face.png"
	if ResourceLoader.exists(face_path):
		var tex: Texture2D = load(face_path)
		for half in [[a, 0.05, 0.0], [b, -0.05, 0.5]]:
			var q := MeshInstance3D.new()
			var qm := QuadMesh.new()
			qm.size = Vector2(0.15, 0.1)
			q.mesh = qm
			var fm := StandardMaterial3D.new()
			fm.albedo_texture = tex
			fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			fm.roughness = 0.9
			fm.uv1_scale = Vector3(1.0, 0.5, 1.0)
			fm.uv1_offset = Vector3(0.0, half[2], 0.0)
			q.material_override = fm
			q.position = Vector3(0, half[1], 0.00055)
			(half[0] as Node3D).add_child(q)
	else:
		var ink := StandardMaterial3D.new()
		ink.albedo_color = Color(0.12, 0.11, 0.14)
		for i in 4:
			_box(a, Vector3(0.1 - (i % 2) * 0.03, 0.004, 0.0002), Vector3(-0.01, 0.075 - i * 0.012, 0.0006), ink)
	b.rotation.x = deg_to_rad(176.0)
	b.position.z = 0.0012
	return root


func _note_unfold(text: String) -> void:
	var b := _item.find_child("half_b", true, false) as Node3D
	Au.sfx("paper", -4.0)
	var tw := _face(0.0, 0.0, 0.5)
	if b:
		tw.tween_property(b, "rotation:x", 0.0, 0.8)
	await tw.finished
	await paper_read(text, "typed")


# ---------- Приглашение ----------

func _build_invite() -> Node3D:
	var root := Node3D.new()
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.85, 0.66, 0.32)
	gold.metallic = 0.8
	gold.roughness = 0.3
	var card := StandardMaterial3D.new()
	card.albedo_color = Color(0.95, 0.93, 0.88)
	card.roughness = 0.6
	_box(root, Vector3(0.17, 0.115, 0.0024), Vector3.ZERO, gold)                    # золотой обрез
	_box(root, Vector3(0.166, 0.111, 0.0032), Vector3.ZERO, card)
	for p in [[Vector3(0.15, 0.002, 0.0004), Vector3(0, 0.046, 0.0017)], [Vector3(0.15, 0.002, 0.0004), Vector3(0, -0.046, 0.0017)],
			[Vector3(0.002, 0.094, 0.0004), Vector3(-0.074, 0, 0.0017)], [Vector3(0.002, 0.094, 0.0004), Vector3(0.074, 0, 0.0017)]]:
		_box(root, p[0], p[1], gold)
	var t := Label3D.new()
	t.text = "ВЕРШИНА"
	t.font = serif
	t.font_size = 64
	t.pixel_size = 0.00034
	t.modulate = Color(0.78, 0.58, 0.25)
	t.outline_size = 0
	t.position = Vector3(0, 0.012, 0.0018)
	root.add_child(t)
	var t2 := Label3D.new()
	t2.text = "К Л У Б"
	t2.font = serif
	t2.font_size = 40
	t2.pixel_size = 0.00028
	t2.modulate = Color(0.35, 0.3, 0.25)
	t2.outline_size = 0
	t2.position = Vector3(0, 0.032, 0.0018)
	root.add_child(t2)
	var t3 := Label3D.new()
	t3.text = "сегодня  ·  маска обязательна"
	t3.font = serif
	t3.font_size = 32
	t3.pixel_size = 0.00026
	t3.modulate = Color(0.35, 0.3, 0.25)
	t3.outline_size = 0
	t3.position = Vector3(0, -0.022, 0.0018)
	root.add_child(t3)
	return root


func _invite_read() -> void:
	await _face(0.0, 0.0, 0.5).finished
	await paper_read("Клуб «Вершина»\nимеет честь принять вас\nв число своих членов.\n\nСегодня.\n\nМаска обязательна лишь для тех,\nкому ещё есть что скрывать.", "hand")


# ---------- Пистолет ----------

func _build_pistol() -> Node3D:
	var root := Node3D.new()
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.16, 0.17, 0.19)
	steel.metallic = 0.75
	steel.roughness = 0.34
	var wood := Kit.surface("wood_dark", Color(1.2, 1.1, 1.0), 0.6) if Kit.available() else steel
	# затвор и ствол
	_box(root, Vector3(0.2, 0.032, 0.026), Vector3(0.0, 0.03, 0), steel)
	for i in 7:                                                           # насечки затвора
		_box(root, Vector3(0.0025, 0.026, 0.027), Vector3(-0.088 + i * 0.006, 0.031, 0), steel)
	_cyl(root, 0.006, 0.006, Vector3(0.1, 0.028, 0), steel, Vector3(0, 0, PI / 2.0), 12)
	var bore := StandardMaterial3D.new()
	bore.albedo_color = Color(0, 0, 0)
	_cyl(root, 0.0045, 0.002, Vector3(0.1035, 0.028, 0), bore, Vector3(0, 0, PI / 2.0), 12)
	_box(root, Vector3(0.006, 0.006, 0.004), Vector3(0.09, 0.048, 0), steel)  # мушка
	# рамка, рукоять, спусковая скоба
	_box(root, Vector3(0.15, 0.02, 0.022), Vector3(-0.015, 0.006, 0), steel)
	var grip := Node3D.new()
	grip.position = Vector3(-0.07, -0.004, 0)
	grip.rotation.z = deg_to_rad(-14.0)
	root.add_child(grip)
	_box(grip, Vector3(0.034, 0.11, 0.024), Vector3(0, -0.055, 0), steel)
	_box(grip, Vector3(0.028, 0.085, 0.004), Vector3(0, -0.055, 0.013), wood)
	_box(grip, Vector3(0.028, 0.085, 0.004), Vector3(0, -0.055, -0.013), wood)
	var mag := Node3D.new()
	mag.name = "mag"
	grip.add_child(mag)
	_box(mag, Vector3(0.026, 0.012, 0.02), Vector3(0, -0.114, 0), steel)
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.8, 0.6, 0.28)
	brass.metallic = 1.0
	brass.roughness = 0.3
	_box(mag, Vector3(0.012, 0.004, 0.009), Vector3(0.004, -0.002, 0), brass)    # верхний патрон
	_box(mag, Vector3(0.024, 0.11, 0.018), Vector3(0, -0.056, 0), steel)
	_box(root, Vector3(0.05, 0.004, 0.012), Vector3(-0.012, -0.03, 0), steel)  # скоба снизу
	_box(root, Vector3(0.004, 0.032, 0.012), Vector3(0.012, -0.015, 0), steel)  # скоба спереди
	_box(root, Vector3(0.004, 0.018, 0.006), Vector3(-0.012, -0.01, 0), steel, Vector3(0, 0, 0.3))  # спуск
	_box(root, Vector3(0.012, 0.012, 0.01), Vector3(-0.098, 0.04, 0), steel, Vector3(0, 0, 0.5))  # курок
	return root


func _pistol_mag() -> void:
	var mag := _item.find_child("mag", true, false) as Node3D
	await _face(0.35, 0.25, 0.5).finished
	if mag == null:
		return
	Au.sfx("bolt", -14.0)
	var tw := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(mag, "position:y", -0.07, 0.35)
	tw.tween_interval(0.9 if not auto else 0.05)
	tw.tween_property(mag, "position:y", 0.0, 0.25)
	await tw.finished
	Au.sfx("bolt", -10.0)


# ---------- Пасхалки ----------

func _flip_plain() -> void:
	Au.sfx("paper", -10.0)
	await _face(PI, 0.1, 0.9).finished


func _swords_look() -> void:
	await _look(Vector3(0.12, 0.1, 0), _dist * 0.55, 0.8).finished


func _chip_listen() -> void:
	await _face(0.4, -0.2, 0.7).finished
	Au.sfx("blip", -14.0, 0.5)


func _poster_closer() -> void:
	await _look(Vector3(0, -0.12, 0), _dist * 0.6, 0.8).finished


static func campus_texture() -> Texture2D:
	var p := "res://textures/easter/campus.jpg"
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


func _build_campus_photo() -> Node3D:
	var root := Node3D.new()
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.12, 0.1, 0.09)
	frame.roughness = 0.35
	frame.metallic = 0.3
	_box(root, Vector3(0.34, 0.21, 0.015), Vector3.ZERO, frame)
	var pic := StandardMaterial3D.new()
	var tex := campus_texture()
	if tex:
		pic.albedo_texture = tex
	else:
		pic.albedo_color = Color(0.5, 0.6, 0.7)
	pic.roughness = 0.3
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.3, 0.169)
	q.mesh = qm
	q.material_override = pic
	q.position = Vector3(0, 0, 0.0085)
	root.add_child(q)
	_box(root, Vector3(0.3, 0.169, 0.002), Vector3(0, 0, -0.008), _paper_mat(Color(0.82, 0.78, 0.7)))
	var l := Label3D.new()
	l.text = "ИУК2-53Б\nРоманов, Ворохаев.\nМы дошли."
	l.font = hand
	l.font_size = 48
	l.pixel_size = 0.00045
	l.modulate = Color(0.25, 0.25, 0.3)
	l.outline_size = 0
	l.position = Vector3(0, 0, -0.0095)
	l.rotation.y = PI
	root.add_child(l)
	return root


func _sword(parent: Node3D, silver: bool, ang: float) -> void:
	var s := Node3D.new()
	s.rotation.z = ang
	parent.add_child(s)
	var blade := StandardMaterial3D.new()
	blade.albedo_color = Color(0.82, 0.84, 0.88) if silver else Color(0.42, 0.44, 0.47)
	blade.metallic = 1.0
	blade.roughness = 0.18 if silver else 0.35
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.12, 0.07, 0.04) if not silver else Color(0.06, 0.06, 0.07)
	leather.roughness = 0.7
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.55, 0.5, 0.42) if not silver else Color(0.75, 0.76, 0.8)
	metal.metallic = 1.0
	metal.roughness = 0.3
	_box(s, Vector3(0.05, 0.86, 0.006), Vector3(0, 0.2, 0), blade)                 # клинок
	_box(s, Vector3(0.02, 0.06, 0.007), Vector3(0, 0.66, 0), blade, Vector3(0, 0, PI / 4.0))   # остриё
	_box(s, Vector3(0.24, 0.03, 0.03), Vector3(0, -0.24, 0), metal)                # гарда
	_box(s, Vector3(0.035, 0.2, 0.035), Vector3(0, -0.355, 0), leather)            # рукоять
	var pommel := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.032
	sm.height = 0.064
	pommel.mesh = sm
	pommel.material_override = metal
	pommel.position = Vector3(0, -0.47, 0)
	s.add_child(pommel)
	if silver:
		var rune := StandardMaterial3D.new()
		rune.albedo_color = Color(0.25, 0.3, 0.45)
		rune.emission_enabled = true
		rune.emission = Color(0.4, 0.55, 0.9)
		rune.emission_energy_multiplier = 0.6
		for i in 4:
			_box(s, Vector3(0.012, 0.03, 0.0065), Vector3(0, 0.0 + i * 0.09, 0.0005), rune, Vector3(0, 0, 0.5 * (1 - 2 * (i % 2))))


func _build_witcher_swords() -> Node3D:
	var root := Node3D.new()
	_sword(root, false, 0.6)
	var second := Node3D.new()
	second.position = Vector3(0, 0, 0.012)
	root.add_child(second)
	_sword(second, true, -0.6)
	return root


func _build_relic_chip() -> Node3D:
	var root := Node3D.new()
	var shell := StandardMaterial3D.new()
	shell.albedo_color = Color(0.7, 0.85, 0.95, 0.35)
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.roughness = 0.05
	_box(root, Vector3(0.05, 0.034, 0.008), Vector3.ZERO, shell)
	var core := StandardMaterial3D.new()
	core.albedo_color = Color(0.1, 0.02, 0.03)
	core.emission_enabled = true
	core.emission = Color(0.9, 0.06, 0.12)
	core.emission_energy_multiplier = 0.7
	_box(root, Vector3(0.03, 0.02, 0.003), Vector3.ZERO, core)
	# дорожки микросхемы
	var trace := StandardMaterial3D.new()
	trace.albedo_color = Color(0.9, 0.75, 0.35)
	trace.metallic = 1.0
	trace.emission_enabled = true
	trace.emission = Color(1.0, 0.8, 0.4)
	trace.emission_energy_multiplier = 0.4
	for i in 4:
		_box(root, Vector3(0.022, 0.0008, 0.0005), Vector3(-0.002 + (i % 2) * 0.004, -0.006 + i * 0.004, 0.0018), trace)
	_box(root, Vector3(0.0008, 0.014, 0.0005), Vector3(0.011, 0, 0.0018), trace)
	_box(root, Vector3(0.006, 0.006, 0.0006), Vector3(-0.009, 0.002, 0.0019), trace)
	var pins := StandardMaterial3D.new()
	pins.albedo_color = Color(0.85, 0.7, 0.3)
	pins.metallic = 1.0
	for i in 6:
		_box(root, Vector3(0.003, 0.006, 0.002), Vector3(-0.015 + i * 0.006, -0.02, 0), pins)
	var l := Label3D.new()
	l.text = "ARASAKA · RELIC"
	l.font_size = 48
	l.pixel_size = 0.00012
	l.modulate = Color(0.95, 0.9, 0.9)
	l.outline_size = 0
	l.position = Vector3(0, 0.0125, 0.0045)
	root.add_child(l)
	return root


func _build_wanted_poster() -> Node3D:
	var root := Node3D.new()
	_box(root, Vector3(0.4, 0.56, 0.002), Vector3.ZERO, _paper_mat(Color(0.86, 0.74, 0.46)))
	var ink := StandardMaterial3D.new()
	ink.albedo_color = Color(0.14, 0.1, 0.07)
	# портрет: карандашный рисунок Артура Моргана
	_box(root, Vector3(0.21, 0.21, 0.001), Vector3(0, 0.02, 0.0015), ink)
	var pm := StandardMaterial3D.new()
	var pp := "res://textures/easter/morgan.jpg"
	if ResourceLoader.exists(pp):
		pm.albedo_texture = load(pp)
	else:
		pm.albedo_color = Color(0.7, 0.6, 0.4)
	pm.roughness = 0.9
	var pq := MeshInstance3D.new()
	var pqm := QuadMesh.new()
	pqm.size = Vector2(0.2, 0.2)
	pq.mesh = pqm
	pq.material_override = pm
	pq.position = Vector3(0, 0.02, 0.0022)
	root.add_child(pq)
	for txt in [["РАЗЫСКИВАЕТСЯ", 0.215, 0.00052], ["живым или мёртвым", 0.165, 0.00026], ["АРТУР МОРГАН", -0.125, 0.00042],
			["НАГРАДА $5000", -0.19, 0.00036], ["У меня есть план. Нужно только немного денег", -0.245, 0.00016]]:
		var l := Label3D.new()
		l.text = txt[0]
		l.font = serif if txt[0] != "У меня есть план. Нужно только немного денег" else hand
		l.font_size = 64
		l.pixel_size = txt[2]
		l.modulate = Color(0.16, 0.1, 0.06)
		l.outline_size = 0
		l.position = Vector3(0, txt[1], 0.0025)
		root.add_child(l)
	return root