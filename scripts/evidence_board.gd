class_name EvidenceBoard
extends CanvasLayer
## Доска улик: на пробке — карточки того, что герой видел и осмотрел. Щелчок по двум карточкам — связать нитью.
## Верная пара даёт вывод (записка на доске + мысль героя), неверная — «не сходится».
## Все выводы вместе — догадка. Не найденная улика висит пустой карточкой «?».
##   var res := await Game.board.run(cards, pairs, cb)   # {"solved": n, "deduced": bool}
## cards: [{"id", "title", "text", "have"}], pairs: [{"a", "b", "title"}], cb(i) — озвученная мысль (i = -1 — итог).

signal _closed

const CARD_W := 250.0
const NOTE_TEXT_W := 250.0

var auto: bool = false
var active: bool = false
var _root: Control
var _board: Control
var _threads: Control
var _pins: Control
var _notes: VBoxContainer         # колонка «Выводы» справа на доске
var _hint: Label
var _final: Label
var _font: SystemFont
var _cards: Dictionary = {}       # id -> Control
var _pairs: Array = []
var _found: Array = []            # индексы решённых пар
var _sel: String = ""
var _busy: bool = false
var _cb: Callable


func _ready() -> void:
	layer = 9           # ниже окна диалога: мысли героя видны поверх доски
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.8)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	# слои снизу вверх: пробка, нити, карточки, булавки — нити уходят под карточки, как на настоящей доске
	var cork := Panel.new()
	var sb := StyleBoxTexture.new()
	if ResourceLoader.exists("res://textures/cardboard_albedo.png"):
		sb.texture = load("res://textures/cardboard_albedo.png")
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		sb.modulate_color = Color(0.85, 0.62, 0.42)
	cork.add_theme_stylebox_override("panel", sb)
	_board_rect(cork)
	_root.add_child(cork)
	_threads = Control.new()
	_threads.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_threads.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_threads.draw.connect(_draw_threads)
	_root.add_child(_threads)
	_board = Control.new()
	_board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board_rect(_board)
	_root.add_child(_board)
	_pins = Control.new()
	_pins.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pins.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pins.draw.connect(_draw_pins)
	_root.add_child(_pins)
	_hint = _lbl(19, Color(0.88, 0.86, 0.8))
	_hint.anchor_left = 0.05
	_hint.anchor_right = 0.95
	_hint.anchor_top = 0.88
	_hint.anchor_bottom = 0.98
	_root.add_child(_hint)
	_final = _lbl(40, Color(1.0, 0.86, 0.55))
	_final.add_theme_constant_override("outline_size", 14)
	_final.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.02, 0.92))
	# по центру круга с карточками (он в левой части доски, справа — колонка выводов)
	_final.anchor_left = 0.06
	_final.anchor_right = 0.70
	_final.anchor_top = 0.4
	_final.anchor_bottom = 0.6
	_final.visible = false
	_root.add_child(_final)


func _board_rect(c: Control) -> void:
	c.anchor_left = 0.05
	c.anchor_right = 0.95
	c.anchor_top = 0.07
	c.anchor_bottom = 0.86


func _lbl(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func run(cards: Array, pairs: Array, cb: Callable) -> Dictionary:
	auto = Game.autoplay or Game.demo or Game.args.has("bot")
	_pairs = pairs
	_cb = cb
	_found.clear()
	_sel = ""
	_busy = false
	for c in _board.get_children():
		_board.remove_child(c)
		c.queue_free()
	_cards.clear()
	_final.visible = false
	_hint.text = "Щёлкни по двум карточкам, чтобы связать их нитью.  Esc — хватит."
	var have := {}
	for c in cards:
		have[c.id] = c.have
	# справа — колонка для выводов, чтобы записки не закрывали карточки и нити
	_notes = VBoxContainer.new()
	_notes.anchor_left = 0.75
	_notes.anchor_right = 0.97
	_notes.anchor_top = 0.05
	_notes.anchor_bottom = 0.95
	_notes.add_theme_constant_override("separation", 16)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_board.add_child(_notes)
	var head := _lbl(24, Color(0.98, 0.9, 0.7))
	head.text = "Выводы"
	_notes.add_child(head)
	# раскладка: карточки по кругу в левой части доски с небольшим наклоном
	var n := cards.size()
	for i in n:
		var c: Dictionary = cards[i]
		var card := _card(c)
		var a := TAU * float(i) / float(n) - PI / 2.0
		card.set_meta("anchor", Vector2(0.37 + cos(a) * 0.27, 0.5 + sin(a) * 0.34))
		_board.add_child(card)
		card.reset_size()
		_cards[c.id] = card
	active = true
	visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.3)
	Game.log_line("    [доска улик] карточек %d" % n)
	await get_tree().process_frame
	_layout()
	if auto:
		for i in _pairs.size():
			if have.get(_pairs[i].a, false) and have.get(_pairs[i].b, false):
				await _solve(i)
		await _maybe_final()
		_close()
	await _closed
	return {"solved": _found.size(), "deduced": _found.size() == _pairs.size()}


func _card(c: Dictionary) -> Control:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	var ok: bool = c.have
	sb.bg_color = Color(0.95, 0.92, 0.84) if ok else Color(0.55, 0.52, 0.48, 0.8)
	sb.border_color = Color(0.3, 0.25, 0.2)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.5)
	sb.shadow_size = 6
	sb.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(CARD_W, 0)
	p.rotation = randf_range(-0.05, 0.05)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(vb)
	# у текста с переносом строк — своя ширина, иначе в первый кадр он считается
	# при нулевой ширине и вытягивает карточку в длинную полосу
	var t := _lbl(19, Color(0.15, 0.12, 0.1))
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	t.custom_minimum_size.x = CARD_W - 24.0
	t.text = c.title if ok else "?"
	vb.add_child(t)
	var d := _lbl(15, Color(0.25, 0.22, 0.2))
	d.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	d.custom_minimum_size.x = CARD_W - 24.0
	d.text = c.text if ok else "Что-то я тогда упустил."
	vb.add_child(d)
	p.set_meta("id", c.id)
	p.set_meta("have", ok)
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.gui_input.connect(_on_card.bind(String(c.id)))
	return p


func _layout() -> void:
	var size := _board.size
	for id in _cards:
		var card: Control = _cards[id]
		var a: Vector2 = card.get_meta("anchor")
		card.position = a * size - card.size * 0.5
	_threads.queue_redraw()


func _pin(id: String) -> Vector2:
	var card: Control = _cards[id]
	return _board.global_position + card.position + Vector2(card.size.x * 0.5, 8)


func _on_card(e: InputEvent, id: String) -> void:
	if _busy or not active:
		return
	if not (e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT):
		return
	var card: Control = _cards[id]
	if not card.get_meta("have"):
		Au.sfx("blip", -10.0, 0.7)
		return
	if _sel == "":
		_sel = id
		_mark(id, true)
		Au.sfx("paper", -12.0)
		return
	if _sel == id:
		_mark(id, false)
		_sel = ""
		return
	var a := _sel
	_mark(a, false)
	_sel = ""
	for i in _pairs.size():
		var pr: Dictionary = _pairs[i]
		if (pr.a == a and pr.b == id) or (pr.a == id and pr.b == a):
			if i in _found:
				return
			_busy = true
			await _solve(i)
			await _maybe_final()
			_busy = false
			return
	# не сходится
	Au.sfx("blip", -6.0, 0.6)
	_hint.text = "Нет. Не сходится."
	for cid in [a, id]:
		var c2: Control = _cards[cid]
		var tw := create_tween()
		tw.tween_property(c2, "position:x", c2.position.x + 8, 0.05)
		tw.tween_property(c2, "position:x", c2.position.x - 8, 0.1)
		tw.tween_property(c2, "position:x", c2.position.x, 0.05)


func _mark(id: String, on: bool) -> void:
	var card: Control = _cards[id]
	var sb := (card.get_theme_stylebox("panel") as StyleBoxFlat).duplicate() as StyleBoxFlat
	sb.border_color = Color(0.91, 0.6, 0.2) if on else Color(0.3, 0.25, 0.2)
	sb.set_border_width_all(4 if on else 1)
	card.add_theme_stylebox_override("panel", sb)
	card.reset_size()


func _solve(i: int) -> void:
	_found.append(i)
	var pr: Dictionary = _pairs[i]
	Au.sfx("paper", -6.0)
	# записка с выводом — в колонку «Выводы», с подписью, из каких двух улик он сложился
	var note := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.98, 0.9, 0.55)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 5
	sb.set_content_margin_all(10)
	note.add_theme_stylebox_override("panel", sb)
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.add_child(vb)
	var l := _lbl(17, Color(0.25, 0.08, 0.05))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	l.custom_minimum_size.x = NOTE_TEXT_W
	l.text = String(pr.title)
	vb.add_child(l)
	var src := _lbl(13, Color(0.45, 0.3, 0.2))
	src.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	src.custom_minimum_size.x = NOTE_TEXT_W
	src.text = "%s + %s" % [_card_title(pr.a), _card_title(pr.b)]
	vb.add_child(src)
	_notes.add_child(note)
	note.modulate.a = 0.0
	create_tween().tween_property(note, "modulate:a", 1.0, 0.35)
	_threads.queue_redraw()
	_hint.text = "Нить натянута."
	Game.log_line("    [доска улик] вывод: %s" % pr.title)
	if _cb.is_valid():
		await _cb.call(i)
		UI.hide_dialog()
	_hint.text = "Связей найдено: %d из %d.  Esc — хватит." % [_found.size(), _pairs.size()]


func _card_title(id: String) -> String:
	var card: Control = _cards[id]
	var vb := card.get_child(0)
	return (vb.get_child(0) as Label).text


func _maybe_final() -> void:
	if _found.size() < _pairs.size():
		return
	_final.text = "Драка в ресторане была спектаклем.\nМеня выбрали заранее."
	_final.visible = true
	_final.modulate.a = 0.0
	create_tween().tween_property(_final, "modulate:a", 1.0, 0.8)
	Game.log_line("    [доска улик] ДОГАДКА")
	if _cb.is_valid():
		await _cb.call(-1)
		UI.hide_dialog()
	_hint.text = "E или Esc — убрать доску."


func _draw_threads() -> void:
	for i in _found:
		var pr: Dictionary = _pairs[i]
		var a := _pin(pr.a) - _threads.global_position
		var b := _pin(pr.b) - _threads.global_position
		var sag := Vector2(0, a.distance_to(b) * 0.08)
		var pts := PackedVector2Array()
		for k in 17:
			var t := float(k) / 16.0
			pts.append(a.lerp(b, t) + sag * sin(t * PI))
		_threads.draw_polyline(pts, Color(0.75, 0.08, 0.08), 3.0, true)
	_pins.queue_redraw()


func _draw_pins() -> void:
	for id in _cards:
		var at := _pin(id) - _pins.global_position
		_pins.draw_circle(at, 7, Color(0.8, 0.1, 0.1))
		_pins.draw_circle(at + Vector2(-2, -2), 2.5, Color(1, 0.6, 0.6))


func _input(e: InputEvent) -> void:
	if not active or auto or _busy:
		return
	if UI.dialog.visible:
		return
	if e is InputEventKey and e.pressed and not e.echo:
		var k: int = (e as InputEventKey).physical_keycode
		if k == KEY_ESCAPE or (k == KEY_E and _final.visible):
			get_viewport().set_input_as_handled()
			_close()


func _close() -> void:
	if not active:
		return
	active = false
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.3)
	await tw.finished
	visible = false
	_closed.emit()
