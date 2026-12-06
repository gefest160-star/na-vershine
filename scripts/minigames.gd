class_name Minigames
extends CanvasLayer
## Мини-игры поверх сцены:
##   lockpick()      — взлом замка: мышь двигает отмычку, D (или →) — поворачивать цилиндр. Если замок упирается,
##                     отмычка гнётся и шумит; сломалась — следующая. Шум копится — его слышно (сторож!).
##   safe(code)      — кодовый диск: A/D (или колесо) — крутить, E — запомнить число. На верном числе диск щёлкает.
##   forge()         — подделка подписи: обвести образец мышью, точность 0..1.
## Все возвращают словарь с результатом. В автопрохождении и у бота решаются сами.

signal _done

var auto: bool = false
var kind: String = ""
var active: bool = false
var _root: Control
var _canvas: Control
var _title: Label
var _help: Label
var _status: Label
var _font: SystemFont
var _res: Dictionary = {}
var _t: float = 0.0

# взлом
var _pick := 0.0
var _sweet := 0.0
var _cyl := 0.0
var _health := 1.0
var _picks := 4
var _noise := 0.0
var _strain := 0.0
var _noise_limit := 1.0

# сейф
var _dial := 0.0            # текущее число (дробное, 0..60)
var _code: Array = []
var _entered: Array = []
var _last_tick := -1
var _fails := 0

# подпись
var _target: PackedVector2Array = []
var _stroke: PackedVector2Array = []
var _drawing := false
var _sig_rect := Rect2()


func _ready() -> void:
	layer = 12
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	_canvas = Control.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_game)
	_root.add_child(_canvas)
	_title = _lbl(34, Color(0.91, 0.75, 0.44))
	_title.anchor_left = 0.0
	_title.anchor_right = 1.0
	_title.offset_top = 40
	_root.add_child(_title)
	_help = _lbl(19, Color(0.85, 0.83, 0.78))
	_help.anchor_left = 0.15
	_help.anchor_right = 0.85
	_help.anchor_top = 1.0
	_help.anchor_bottom = 1.0
	_help.offset_top = -120
	_help.offset_bottom = -40
	_root.add_child(_help)
	_status = _lbl(24, Color(1, 1, 1))
	_status.anchor_left = 0.0
	_status.anchor_right = 1.0
	_status.anchor_top = 0.11
	_root.add_child(_status)


func _lbl(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _begin(k: String, title: String, help: String) -> void:
	kind = k
	auto = Game.autoplay or Game.demo or Game.args.has("bot")
	_title.text = title
	_help.text = help
	_status.text = ""
	_res = {}
	_t = 0.0
	active = true
	visible = true
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.25)
	Game.log_line("    [мини-игра] %s" % title)


func _finish(res: Dictionary) -> void:
	if not active:
		return
	_res = res
	active = false
	_drawing = false
	await get_tree().create_timer(0.9 if not auto else 0.01, false).timeout
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.25)
	await tw.finished
	visible = false
	_done.emit()


# ============================ ВЗЛОМ ============================

## noise_limit — сколько шума можно наделать, пока не услышат (1.0 — обычно).
func lockpick(noise_limit: float = 1.0) -> Dictionary:
	_pick = 0.0
	_sweet = randf_range(-1.25, 1.25)
	_cyl = 0.0
	_health = 1.0
	_picks = 4
	_noise = 0.0
	_strain = 0.0
	_noise_limit = noise_limit
	_begin("lockpick", "Замок ящика", "Мышь — двигать отмычку.  Зажми D или → — поворачивать замок.\nЕсли замок упирается — отпусти и ищи другое положение. Отмычка гнётся и шумит.  Esc — бросить.")
	if auto:
		_status.text = "Щёлк."
		_finish({"ok": true, "noise": 0.2, "broken": 0})
	await _done
	return _res


func _lockpick_process(dt: float) -> void:
	var vp := _canvas.get_viewport_rect().size
	var m := _canvas.get_local_mouse_position()
	_pick = clampf((m.x - vp.x * 0.5) / (vp.x * 0.28), -1.0, 1.0) * 1.45 if not _turning() else _pick
	var turning := _turning()
	var dist := absf(_pick - _sweet)
	var max_rot := PI / 2.0 if dist < 0.07 else clampf(1.0 - (dist - 0.07) / 0.55, 0.06, 0.92) * PI / 2.0
	if turning:
		_cyl = move_toward(_cyl, max_rot, dt * 1.5)
		if _cyl >= PI / 2.0 - 0.02:
			Au.sfx("locker", -2.0)
			_status.text = "Щёлк. Открыто."
			_status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
			_finish({"ok": true, "noise": _noise, "broken": 4 - _picks})
			return
		if _cyl >= max_rot - 0.01:
			# упёрлось: отмычка гнётся, шум растёт
			_health -= dt * 0.85
			_noise += dt * 0.28
			_strain = 1.0
			if fmod(_t, 0.22) < dt:
				Au.sfx("blip", -14.0, 0.5)
			if _health <= 0.0:
				_picks -= 1
				_health = 1.0
				_noise += 0.22
				_cyl = 0.0
				Au.sfx("block", -2.0, 1.6)
				_status.text = "Отмычка сломалась. Осталось: %d" % _picks
				_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
				if _picks <= 0:
					_finish({"ok": false, "noise": _noise, "broken": 4, "reason": "picks"})
					return
		else:
			_strain = 0.0
	else:
		_cyl = move_toward(_cyl, 0.0, dt * 3.0)
		_strain = 0.0
	if _noise >= _noise_limit:
		_status.text = "Слишком громко."
		_status.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35))
		_finish({"ok": false, "noise": _noise, "broken": 4 - _picks, "reason": "noise"})


func _turning() -> bool:
	return Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)


func _draw_lock() -> void:
	var vp := _canvas.get_viewport_rect().size
	var c := vp * Vector2(0.5, 0.52)
	var r := minf(vp.y * 0.24, 210.0)
	# корпус замка
	_canvas.draw_circle(c, r * 1.08, Color(0.12, 0.1, 0.08))
	_canvas.draw_circle(c, r, Color(0.62, 0.48, 0.24))
	_canvas.draw_arc(c, r, 0, TAU, 64, Color(0.82, 0.66, 0.36), 4, true)
	# цилиндр с личинкой, поворачивается
	var shake := Vector2(randf_range(-2, 2), randf_range(-2, 2)) * _strain
	var cc := c + shake
	_canvas.draw_circle(cc, r * 0.6, Color(0.5, 0.38, 0.18))
	var rot := _cyl
	var key_pts := PackedVector2Array()
	for p in [Vector2(-0.06, -0.3), Vector2(0.06, -0.3), Vector2(0.06, 0.05), Vector2(0.13, 0.32), Vector2(-0.13, 0.32), Vector2(-0.06, 0.05)]:
		key_pts.append(cc + (p * r).rotated(rot))
	_canvas.draw_colored_polygon(key_pts, Color(0.06, 0.05, 0.04))
	# отмычка: тонкий стержень сверху, угол — от мыши
	var tip := cc + Vector2(0, -r * 0.05).rotated(rot)
	var base := tip + Vector2(0, -r * 1.55).rotated(_pick)
	var bend := 1.0 - _health
	var mid := (tip + base) * 0.5 + Vector2(bend * 18.0, 0).rotated(_pick)
	_canvas.draw_polyline(PackedVector2Array([base, mid, tip]), Color(0.8, 0.8, 0.84).lerp(Color(1, 0.4, 0.3), bend), 5, true)
	# натяжитель снизу
	var tb := cc + Vector2(0, r * 0.28).rotated(rot)
	_canvas.draw_line(tb, tb + Vector2(r * 0.9, r * 0.25), Color(0.7, 0.7, 0.74), 6, true)
	# шум и запас отмычек
	var bw := 260.0
	var bp := Vector2(vp.x * 0.5 - bw * 0.5, c.y + r * 1.08 + 34)
	_canvas.draw_rect(Rect2(bp, Vector2(bw, 10)), Color(1, 1, 1, 0.12))
	_canvas.draw_rect(Rect2(bp, Vector2(bw * clampf(_noise / _noise_limit, 0, 1), 10)), Color(0.95, 0.4, 0.3))
	_canvas.draw_string(_font, bp + Vector2(0, -8), "Шум", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.9, 0.85, 0.8))
	for i in _picks:
		var px := vp.x * 0.5 + bw * 0.5 + 30 + i * 14
		_canvas.draw_line(Vector2(px, bp.y - 22), Vector2(px, bp.y + 10), Color(0.8, 0.8, 0.84), 3)


# ============================ СЕЙФ ============================

func safe(code: Array) -> Dictionary:
	_code = code
	_entered = []
	_dial = 0.0
	_last_tick = -1
	_fails = 0
	_begin("Сейф", "Сейф Рейнера", "A / D, стрелки или колесо мыши — крутить диск.  E — запомнить число.\nПрислушайся: на верном числе диск щёлкает громче.  Esc — отойти.")
	if auto:
		_finish({"ok": true, "fails": 0})
	await _done
	return _res


func _safe_process(dt: float) -> void:
	var d := float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT))
	if d != 0.0:
		_dial = fposmod(_dial + d * dt * (6.0 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.2), 60.0)
	var n := int(round(_dial)) % 60
	if n != _last_tick:
		_last_tick = n
		var right := _entered.size() < _code.size() and n == int(_code[_entered.size()])
		Au.sfx("blip", -2.0 if right else -16.0, 0.6 if right else 1.8)


func _safe_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_dial = fposmod(round(_dial) + 1.0, 60.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_dial = fposmod(round(_dial) - 1.0, 60.0)
	elif e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode in [KEY_E, KEY_SPACE, KEY_ENTER]:
		var n := int(round(_dial)) % 60
		_entered.append(n)
		Au.sfx("locker", -12.0, 1.4)
		if _entered.size() >= _code.size():
			var ok := true
			for i in _code.size():
				ok = ok and int(_entered[i]) == int(_code[i])
			if ok:
				Au.sfx("locker", 0.0)
				_status.text = "Дверца поддалась."
				_status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6))
				_finish({"ok": true, "fails": _fails})
			else:
				_fails += 1
				_entered = []
				_status.text = "Не открывается." + ("  Сентябрь... сорок коек..." if _fails >= 2 else "")
				_status.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))


func _draw_safe() -> void:
	var vp := _canvas.get_viewport_rect().size
	var c := vp * Vector2(0.5, 0.53)
	var r := minf(vp.y * 0.25, 220.0)
	_canvas.draw_circle(c, r * 1.25, Color(0.16, 0.18, 0.2))
	_canvas.draw_circle(c, r, Color(0.08, 0.08, 0.09))
	_canvas.draw_arc(c, r, 0, TAU, 72, Color(0.78, 0.62, 0.32), 5, true)
	var rot := -_dial / 60.0 * TAU
	for i in 60:
		var a := rot + float(i) / 60.0 * TAU - PI / 2.0
		var dir := Vector2(cos(a), sin(a))
		var big := i % 5 == 0
		_canvas.draw_line(c + dir * r * (0.86 if big else 0.92), c + dir * r * 0.98, Color(0.85, 0.75, 0.55), 3 if big else 1.5, true)
		if big:
			var tp := c + dir * r * 0.74 - Vector2(12, -7)
			_canvas.draw_string(_font, tp, str(i), HORIZONTAL_ALIGNMENT_CENTER, 24, 18, Color(0.9, 0.82, 0.6))
	_canvas.draw_circle(c, r * 0.32, Color(0.62, 0.5, 0.26))
	_canvas.draw_circle(c, r * 0.24, Color(0.45, 0.36, 0.18))
	# метка сверху
	_canvas.draw_colored_polygon(PackedVector2Array([c + Vector2(-12, -r * 1.2), c + Vector2(12, -r * 1.2), c + Vector2(0, -r * 1.02)]), Color(0.95, 0.3, 0.25))
	var shown := []
	for i in _code.size():
		shown.append(str(_entered[i]) if i < _entered.size() else ("[%d]" % (int(round(_dial)) % 60) if i == _entered.size() else "—"))
	_canvas.draw_string(_font, Vector2(0, c.y - r * 1.25 - 46), "   ".join(shown), HORIZONTAL_ALIGNMENT_CENTER, vp.x, 30, Color(0.95, 0.92, 0.85))


# ============================ ПОДПИСЬ ============================

func forge() -> Dictionary:
	_stroke = PackedVector2Array()
	_drawing = false
	_begin("forge", "Подпись Рейнера", "Зажми левую кнопку мыши и обведи подпись по пунктиру — одним движением.\nОтпусти, когда закончишь. Esc — бросить.")
	_make_signature()
	if auto:
		_finish({"ok": true, "score": 0.8})
	await _done
	return _res


func _make_signature() -> void:
	var vp := _canvas.get_viewport_rect().size
	_sig_rect = Rect2(vp.x * 0.22, vp.y * 0.52, vp.x * 0.56, vp.y * 0.2)
	_target = PackedVector2Array()
	var n := 220
	for i in n:
		var t := float(i) / float(n - 1)
		# росчерк: заглавная петля, волна строчных букв, хвост вниз-вправо
		var x := t + 0.035 * sin(t * 48.0) * (1.0 - t * 0.5)
		var y := 0.5 + 0.32 * sin(t * 26.0 + 0.6) * (0.55 + 0.45 * sin(t * 3.0)) - 0.25 * exp(-t * 14.0) * sin(t * 40.0)
		if t > 0.86:
			y += (t - 0.86) * 2.4
		_target.append(_sig_rect.position + Vector2(x, y) * _sig_rect.size)


func _forge_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drawing = true
			_stroke = PackedVector2Array([_canvas.get_local_mouse_position()])
		elif _drawing:
			_drawing = false
			if _stroke.size() > 20:
				var s := _score()
				_status.text = "Похоже на %d%%." % int(round(s * 100.0))
				_status.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6) if s >= 0.6 else Color(1.0, 0.75, 0.45))
				Au.sfx("pen", -4.0)
				_finish({"ok": true, "score": s})
	elif e is InputEventMouseMotion and _drawing:
		var p := _canvas.get_local_mouse_position()
		if _stroke.is_empty() or _stroke[_stroke.size() - 1].distance_to(p) > 3.0:
			_stroke.append(p)


## Точность: доля образца, которую задел росчерк, и насколько росчерк держится у образца.
func _score() -> float:
	var tol := _sig_rect.size.y * 0.09
	var covered := 0
	for tp in _target:
		for sp in _stroke:
			if tp.distance_to(sp) < tol:
				covered += 1
				break
	var off := 0.0
	for sp in _stroke:
		var best := 1e9
		for tp in _target:
			best = minf(best, sp.distance_squared_to(tp))
		off += sqrt(best)
	off /= maxf(1.0, float(_stroke.size()))
	var cover := float(covered) / float(_target.size())
	return clampf(cover * (1.0 - clampf(off / (tol * 2.5), 0.0, 0.7)), 0.0, 1.0)


func _draw_forge() -> void:
	var r := _sig_rect.grow(40)
	_canvas.draw_rect(Rect2(r.position - Vector2(0, r.size.y * 1.15), Vector2(r.size.x, r.size.y * 2.2)), Color(0.93, 0.91, 0.84))
	# образец сверху — смета Рейнера
	var shift := Vector2(0, -r.size.y * 0.95)
	var sample := PackedVector2Array()
	for p in _target:
		sample.append(p + shift)
	_canvas.draw_polyline(sample, Color(0.12, 0.14, 0.42), 3, true)
	_canvas.draw_string(_font, r.position + shift + Vector2(20, 26), "Образец (смета фонда):", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.3, 0.28, 0.24))
	_canvas.draw_string(_font, r.position + Vector2(20, 26), "Последний лист счетов:", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.3, 0.28, 0.24))
	for i in range(0, _target.size(), 3):
		_canvas.draw_circle(_target[i], 1.6, Color(0.5, 0.5, 0.55, 0.6))
	if _stroke.size() > 1:
		_canvas.draw_polyline(_stroke, Color(0.08, 0.1, 0.38), 3.5, true)


# ============================ ОБЩЕЕ ============================

func _process(dt: float) -> void:
	if not visible:
		return
	_t += dt
	if active and not auto:
		match kind:
			"lockpick":
				_lockpick_process(dt)
			"Сейф":
				_safe_process(dt)
	_canvas.queue_redraw()


func _draw_game() -> void:
	match kind:
		"lockpick":
			_draw_lock()
		"Сейф":
			_draw_safe()
		"forge":
			_draw_forge()


func _input(e: InputEvent) -> void:
	if not active or auto:
		return
	if e is InputEventKey and e.pressed and not e.echo and (e as InputEventKey).physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_finish({"ok": false, "cancel": true, "noise": _noise})
		return
	match kind:
		"Сейф":
			_safe_input(e)
		"forge":
			_forge_input(e)
	if e is InputEventKey or e is InputEventMouseButton:
		get_viewport().set_input_as_handled()
