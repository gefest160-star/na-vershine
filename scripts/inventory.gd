class_name Inventory
extends CanvasLayer
## Инвентарь: что герой несёт с собой (ключ, конверт, документы, записки, пистолет, приглашение).
## В правом верхнем углу — ячейки с маленькими вращающимися 3D-моделями и подписями.
## Клавиша I — окно вещей: щелчок по вещи (или цифра) открывает её осмотр. Esc или I — закрыть.
## По сюжету:  Game.inv.add("key")   Game.inv.remove("key")   Game.inv.clear()

signal changed

const SLOT := Vector2(96, 96)

var items: Array = []
var _bar: HBoxContainer
var _toast: Label
var _panel: PanelContainer
var _grid: GridContainer
var _hint: Label
var _font: SystemFont
var _open: bool = false
var _was_busy: bool = false


func _ready() -> void:
	layer = 8
	process_mode = Node.PROCESS_MODE_ALWAYS
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	# правый верхний угол: ячейки, под ними подсказка и «Получено» — одной колонкой,
	# чтобы двухстрочные названия вещей раздвигали её, а не налезали на подсказку
	var col := VBoxContainer.new()
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.offset_left = -900
	col.offset_right = -20
	col.offset_top = 18
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(col)
	_bar = HBoxContainer.new()
	_bar.alignment = BoxContainer.ALIGNMENT_END
	_bar.add_theme_constant_override("separation", 8)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_bar)
	_hint = _lbl("I — вещи", 14, Color(0.7, 0.68, 0.62))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	col.add_child(_hint)
	_toast = _lbl("", 20, Color(0.91, 0.75, 0.44))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_toast.modulate.a = 0.0
	col.add_child(_toast)
	# окно вещей
	_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.03, 0.03, 0.04, 0.93)
	sb.border_color = Color(0.91, 0.75, 0.44, 0.6)
	sb.set_border_width_all(1)
	sb.set_content_margin_all(26)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.anchor_left = 0.2
	_panel.anchor_right = 0.8
	_panel.anchor_top = 0.18
	_panel.anchor_bottom = 0.82
	_panel.visible = false
	root.add_child(_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	_panel.add_child(vb)
	var t := _lbl("Вещи", 34, Color(0.91, 0.75, 0.44))
	vb.add_child(t)
	_grid = GridContainer.new()
	_grid.columns = 4
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	vb.add_child(_grid)
	var help := _lbl("Щелчок или цифра — осмотреть   ·   I или Esc — закрыть", 15, Color(0.6, 0.6, 0.62))
	vb.add_child(help)
	_refresh()


func _lbl(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ============================ ВЕЩИ ============================

func add(id: String) -> void:
	if id in items:
		return
	items.append(id)
	_refresh()
	_toast.text = "Получено: " + Game.inspector.item_title(id)
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(2.2)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.8)
	Game.log_line("    [вещи] + %s" % id)
	changed.emit()


func remove(id: String) -> void:
	if id in items:
		items.erase(id)
		_refresh()
		Game.log_line("    [вещи] - %s" % id)
		changed.emit()


func replace(old_id: String, new_id: String) -> void:
	var i := items.find(old_id)
	if i < 0:
		add(new_id)
		return
	items[i] = new_id
	_refresh()
	changed.emit()


func has(id: String) -> bool:
	return id in items


## Деньги переходят из главы в главу; остальное остаётся в своей главе.
const PERSIST := ["money"]


func clear() -> void:
	items = items.filter(func(id): return id in PERSIST)
	_refresh()


func clear_all() -> void:
	items.clear()
	_refresh()


## Ячейка: маленький отдельный 3D-мир с предметом, который медленно вращается.
func _slot(id: String, size: Vector2, show_name: bool) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.04, 0.05, 0.72)
	sb.border_color = Color(0.91, 0.75, 0.44, 0.55)
	sb.set_border_width_all(1)
	frame.add_theme_stylebox_override("panel", sb)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(frame)
	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.custom_minimum_size = size
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.66, 0.6)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var key := DirectionalLight3D.new()
	key.light_energy = 1.4
	key.basis = Basis.looking_at(Vector3(0.5, -0.6, -0.6).normalized())
	vp.add_child(key)
	var spin := Node3D.new()
	vp.add_child(spin)
	var item := Game.inspector.build_item(id)
	spin.add_child(item)
	var aabb := _aabb(item, Transform3D.IDENTITY)
	item.position = -aabb.get_center()
	var cam := Camera3D.new()
	cam.fov = 30.0
	vp.add_child(cam)
	# ячейка ещё не в дереве сцены — наводим камеру без look_at
	cam.look_at_from_position(Vector3(0, aabb.size.length() * 0.2, aabb.size.length() * 1.75), Vector3.ZERO)
	spin.rotation.x = 0.3
	spin.set_meta("spin", true)
	if show_name:
		var l := _lbl(Game.inspector.item_title(id), 13, Color(0.86, 0.84, 0.78))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size = Vector2(size.x, 0)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	box.set_meta("spin", spin)
	return box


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


func _refresh() -> void:
	for c in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	for id in items:
		_bar.add_child(_slot(id, SLOT, true))
	_hint.visible = not items.is_empty()
	if _open:
		_fill_grid()


func _fill_grid() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for i in items.size():
		var id: String = items[i]
		var s := _slot(id, Vector2(150, 150), true)
		s.mouse_filter = Control.MOUSE_FILTER_STOP
		s.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		s.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				_inspect(id))
		var num := _lbl(str(i + 1), 16, Color(0.91, 0.75, 0.44))
		s.add_child(num)
		_grid.add_child(s)


func _process(delta: float) -> void:
	for c in _bar.get_children() + _grid.get_children():
		if c.has_meta("spin"):
			(c.get_meta("spin") as Node3D).rotation.y += delta * 0.9
	visible = Game.started and not UI.menu.visible and not Game.inspector.active and not Game.fps_mode


# ============================ ОКНО ВЕЩЕЙ ============================

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var k: int = (event as InputEventKey).physical_keycode
	if _open:
		if k == KEY_I or k == KEY_ESCAPE or k == KEY_TAB:
			get_viewport().set_input_as_handled()
			close()
		elif k >= KEY_1 and k <= KEY_9 and k - KEY_1 < items.size():
			get_viewport().set_input_as_handled()
			_inspect(items[k - KEY_1])
	elif (k == KEY_I or k == KEY_TAB) and Game.started and not Game.busy and not Game.paused and not UI.menu.visible:
		get_viewport().set_input_as_handled()
		open()


func open() -> void:
	if _open:
		return
	_open = true
	_was_busy = Game.busy
	Game.busy = true
	_fill_grid()
	_panel.visible = true
	Au.sfx("paper", -10.0)


func close() -> void:
	if not _open:
		return
	_open = false
	_panel.visible = false
	Game.busy = _was_busy


func is_open() -> bool:
	return _open


func _inspect(id: String) -> void:
	_panel.visible = false
	await Game.inspector.open(id)
	if _open:
		_panel.visible = true
		_fill_grid()
