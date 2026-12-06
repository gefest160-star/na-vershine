class_name QTE
extends CanvasLayer
## QTE-драка (глава 1, ресторан). Конечный автомат:
##   INTRO → (PROMPT → WAIT → RESOLVE) × такты → OUTCOME.
## Такт: противник замахивается (время замедляется), на экране клавиша и кольцо-таймер.
## Успел — уклон/блок/удар и отклик противника; не успел или нажал не то — пропущенный удар.
## У героя 3 «силы»: кончились — падение и ветка поражения. Победа — только если прошёл добивающий удар.
## Использование:  var res: Dictionary = await Game.qte.run(hero, thug1, thug2)   # {"win", "hp", "hits"}

enum S { IDLE, INTRO, PROMPT, RESOLVE, OUTCOME }

const QTE_KEYS := [KEY_A, KEY_D, KEY_S, KEY_W, KEY_SPACE, KEY_E]

## Сценарий драки: по такту на строку.
const BEATS := [
	{"kind": "defend", "by": "foe", "atk": "hook_r", "keys": [KEY_A], "key": "A", "text": "Уклониться влево", "win": 1.6,
		"ok": "dodge_l", "fail": "hit_head", "ok_msg": "Уклонился", "fail_msg": "Пропустил удар"},
	{"kind": "attack", "keys": [KEY_SPACE], "key": "Пробел", "text": "Ударить в ответ", "win": 1.2,
		"hero": "punch_r", "target": "foe", "react": "hit_head", "miss": "block", "ok_msg": "Попал", "fail_msg": "Закрылся"},
	{"kind": "defend", "by": "foe2", "atk": "punch_l", "keys": [KEY_S], "key": "S", "text": "Блок", "win": 0.95,
		"ok": "block", "fail": "hit_body", "ok_msg": "Блок", "fail_msg": "Под дых"},
	{"kind": "mash", "keys": [KEY_E], "key": "E", "text": "Бей! Жми быстрее", "win": 2.4, "need": 7, "target": "foe2",
		"react": "stagger", "ok_msg": "Отбросил", "fail_msg": "Оттолкнул тебя"},
	{"kind": "defend", "by": "foe", "atk": "hook_l", "keys": [KEY_D], "key": "D", "text": "Уклониться вправо", "win": 0.8,
		"ok": "dodge_r", "fail": "hit_head", "ok_msg": "Уклонился", "fail_msg": "Пропустил удар"},
	{"kind": "finish", "keys": [KEY_SPACE], "key": "Пробел", "text": "Добить", "win": 0.65,
		"hero": "hook_r", "target": "foe", "react": "fall", "ok_msg": "Нокаут", "fail_msg": "Опоздал"},
]

## Тренировка на груше (обучение): окна шире, противник — PunchBag.
const TRAINING := [
	{"kind": "attack", "keys": [KEY_SPACE], "key": "Пробел", "text": "Ударь грушу", "win": 3.0,
		"hero": "punch_r", "target": "foe", "react": "hit_body", "miss": "block", "ok_msg": "Есть удар", "fail_msg": "Не успел"},
	{"kind": "defend", "by": "foe", "atk": "swing", "keys": [KEY_A], "key": "A", "text": "Груша летит на тебя — уклонись влево", "win": 2.5,
		"ok": "dodge_l", "fail": "hit_body", "ok_msg": "Уклонился", "fail_msg": "Получил грушей"},
	{"kind": "defend", "by": "foe", "atk": "swing", "keys": [KEY_S], "key": "S", "text": "Закройся блоком", "win": 2.5,
		"ok": "block", "fail": "hit_body", "ok_msg": "Блок", "fail_msg": "Пропустил"},
	{"kind": "mash", "keys": [KEY_E], "key": "E", "text": "Серия! Жми E как можно чаще", "win": 3.5, "need": 6, "target": "foe",
		"react": "stagger", "ok_msg": "Серия прошла", "fail_msg": "Мало ударов"},
	{"kind": "finish", "keys": [KEY_SPACE], "key": "Пробел", "text": "Сильный удар", "win": 2.0,
		"hero": "hook_r", "target": "foe", "react": "big", "ok_msg": "Мощно", "fail_msg": "Опоздал"},
]

## Сторож в конторе Громова (гл. 2): короткая стычка.
const WATCHMAN := [
	{"kind": "defend", "by": "foe", "atk": "shove", "keys": [KEY_S], "key": "S", "text": "Устоять — блок", "win": 1.3,
		"ok": "block", "fail": "stagger", "ok_msg": "Устоял", "fail_msg": "Отбросил"},
	{"kind": "mash", "keys": [KEY_E], "key": "E", "text": "Вырвись! Жми E", "win": 2.5, "need": 7, "target": "foe",
		"react": "stagger", "ok_msg": "Вырвался", "fail_msg": "Держит крепко"},
	{"kind": "finish", "keys": [KEY_SPACE], "key": "Пробел", "text": "Оттолкнуть", "win": 0.85,
		"hero": "shove", "target": "foe", "react": "fall", "ok_msg": "Упал", "fail_msg": "Опоздал"},
]

## Охрана типографии (гл. 2): толкаются и не пускают.
const GUARDS := [
	{"kind": "defend", "by": "foe", "atk": "shove", "keys": [KEY_S], "key": "S", "text": "Устоять — блок", "win": 1.3,
		"ok": "block", "fail": "stagger", "ok_msg": "Устоял", "fail_msg": "Отбросили"},
	{"kind": "attack", "keys": [KEY_SPACE], "key": "Пробел", "text": "Ударить", "win": 1.1,
		"hero": "punch_l", "target": "foe", "react": "hit_head", "miss": "block", "ok_msg": "Попал", "fail_msg": "Закрылся"},
	{"kind": "defend", "by": "foe2", "atk": "hook_r", "keys": [KEY_D], "key": "D", "text": "Уклониться вправо", "win": 0.95,
		"ok": "dodge_r", "fail": "hit_head", "ok_msg": "Уклонился", "fail_msg": "Пропустил удар"},
	{"kind": "mash", "keys": [KEY_E], "key": "E", "text": "Прорвись! Жми E", "win": 2.5, "need": 8, "target": "foe2",
		"react": "stagger", "ok_msg": "Прорвался", "fail_msg": "Зажали"},
	{"kind": "finish", "keys": [KEY_SPACE], "key": "Пробел", "text": "Оттолкнуть с дороги", "win": 0.75,
		"hero": "shove", "target": "foe", "react": "fall", "ok_msg": "С дороги", "fail_msg": "Опоздал"},
]

## Рыбаки на пристани (гл. 4): заступаются за Марка, их надо растолкать.
const FISHERMEN := [
	{"kind": "defend", "by": "foe", "atk": "punch_r", "keys": [KEY_A], "key": "A", "text": "Уклониться влево", "win": 1.3,
		"ok": "dodge_l", "fail": "hit_head", "ok_msg": "Уклонился", "fail_msg": "Пропустил удар"},
	{"kind": "defend", "by": "foe2", "atk": "shove", "keys": [KEY_S], "key": "S", "text": "Устоять — блок", "win": 1.1,
		"ok": "block", "fail": "stagger", "ok_msg": "Устоял", "fail_msg": "Чуть не в воду"},
	{"kind": "mash", "keys": [KEY_E], "key": "E", "text": "Растолкай их! Жми E", "win": 2.6, "need": 8, "target": "foe",
		"react": "stagger", "ok_msg": "Растолкал", "fail_msg": "Держат крепко"},
	{"kind": "attack", "keys": [KEY_SPACE], "key": "Пробел", "text": "Отбросить второго", "win": 1.0,
		"hero": "shove", "target": "foe2", "react": "stagger", "miss": "block", "ok_msg": "Отбросил", "fail_msg": "Упёрся"},
	{"kind": "finish", "keys": [KEY_SPACE], "key": "Пробел", "text": "Прорваться", "win": 0.75,
		"hero": "shove", "target": "foe", "react": "fall", "ok_msg": "Прорвался", "fail_msg": "Опоздал"},
]

var beats: Array = BEATS
var state: S = S.IDLE
var auto: bool = false
var auto_lose: bool = false
var hp: int = 3
var foe_hp: int = 3
var hits: int = 0
var hero: Human
var foe            # Human или PunchBag — у обоих есть play/release/pose
var foe2

var _keys: Array = []
var _window: float = 1.0
var _t0: int = 0
var _need: int = 1
var _count: int = 0
var _wrong: bool = false
var _left: float = 1.0
var _mash_side: bool = false
var _mash_target
var _prev_scale: float = 1.0

var _root: Control
var _ring: Control
var _key_lbl: Label
var _text_lbl: Label
var _fb: Label
var _hp_bar: HBoxContainer
var _foe_bar: HBoxContainer
var _font: SystemFont


func _ready() -> void:
	layer = 11
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_font = SystemFont.new()
	_font.font_names = PackedStringArray(["Georgia", "Times New Roman", "DejaVu Serif", "serif"])
	_build_ui()


# ============================ ИНТЕРФЕЙС ============================

func _lbl(size: int, col: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", _font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _bar(title: String, col: Color, anchor_x: float) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.anchor_left = anchor_x - 0.12
	box.anchor_right = anchor_x + 0.12
	box.anchor_top = 0.05
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := _lbl(18, Color(0.85, 0.82, 0.76))
	t.text = title + "  "
	box.add_child(t)
	for i in 3:
		var seg := ColorRect.new()
		seg.color = col
		seg.custom_minimum_size = Vector2(46, 10)
		seg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(seg)
	_root.add_child(box)
	return box


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_hp_bar = _bar("Силы", Color(0.91, 0.75, 0.44), 0.3)
	_foe_bar = _bar("Громилы", Color(0.8, 0.28, 0.25), 0.7)
	# кольцо-таймер с клавишей в центре
	_ring = Control.new()
	_ring.custom_minimum_size = Vector2(150, 150)
	_ring.anchor_left = 0.5
	_ring.anchor_right = 0.5
	_ring.anchor_top = 0.62
	_ring.anchor_bottom = 0.62
	_ring.offset_left = -75
	_ring.offset_right = 75
	_ring.offset_top = -75
	_ring.offset_bottom = 75
	_ring.pivot_offset = Vector2(75, 75)
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	_root.add_child(_ring)
	_key_lbl = _lbl(40, Color(1, 0.97, 0.9))
	_key_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_key_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_ring.add_child(_key_lbl)
	_text_lbl = _lbl(26, Color(0.95, 0.92, 0.85))
	_text_lbl.anchor_left = 0.3
	_text_lbl.anchor_right = 0.7
	_text_lbl.anchor_top = 0.62
	_text_lbl.anchor_bottom = 0.62
	_text_lbl.offset_top = 86
	_text_lbl.offset_bottom = 124
	_root.add_child(_text_lbl)
	_fb = _lbl(44, Color.WHITE)
	_fb.anchor_left = 0.25
	_fb.anchor_right = 0.75
	_fb.anchor_top = 0.36
	_fb.anchor_bottom = 0.36
	_fb.offset_bottom = 60
	_fb.pivot_offset = Vector2(400, 30)
	_fb.modulate.a = 0.0
	_root.add_child(_fb)


func _draw_ring() -> void:
	var c := Vector2(75, 75)
	_ring.draw_circle(c, 62, Color(0, 0, 0, 0.55))
	_ring.draw_arc(c, 66, 0, TAU, 64, Color(1, 1, 1, 0.15), 6, true)
	var col := Color(0.91, 0.75, 0.44).lerp(Color(0.9, 0.25, 0.2), 1.0 - _left)
	if _left > 0.0:
		_ring.draw_arc(c, 66, -PI / 2.0, -PI / 2.0 + TAU * _left, 64, col, 7, true)
	if _need > 1:
		var k := clampf(float(_count) / float(_need), 0.0, 1.0)
		_ring.draw_arc(c, 54, -PI / 2.0, -PI / 2.0 + TAU * k, 48, Color(0.55, 0.9, 0.55), 5, true)


func _update_bars() -> void:
	for i in 3:
		(_hp_bar.get_child(i + 1) as ColorRect).modulate.a = 1.0 if i < hp else 0.15
		(_foe_bar.get_child(i + 1) as ColorRect).modulate.a = 1.0 if i < foe_hp else 0.15


func _feedback(text: String, good: bool) -> void:
	_fb.text = text
	_fb.add_theme_color_override("font_color", Color(0.6, 0.95, 0.6) if good else Color(1.0, 0.4, 0.35))
	_fb.scale = Vector2(1.3, 1.3)
	_fb.modulate.a = 1.0
	var tw := create_tween().set_parallel()
	tw.tween_property(_fb, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
	tw.chain().tween_interval(0.5)
	tw.chain().tween_property(_fb, "modulate:a", 0.0, 0.4)
	Game.log_line("    [QTE] %s" % text)


# ============================ ЗАПУСК ============================

func run(p_hero: Human, p_foe, p_foe2, p_beats: Array = BEATS, names: Array = ["Силы", "Громилы"]) -> Dictionary:
	hero = p_hero
	foe = p_foe
	foe2 = p_foe2
	beats = p_beats
	(_hp_bar.get_child(0) as Label).text = String(names[0]) + "  "
	(_foe_bar.get_child(0) as Label).text = String(names[1]) + "  "
	if foe is PunchBag:
		(foe as PunchBag).target = hero
	auto = Game.autoplay or Game.demo or Game.args.has("bot")
	auto_lose = (Game.autoplay and Game.auto_choice == 1) or Game.args.has("qte_lose")
	hp = 3
	foe_hp = 3
	hits = 0
	_prev_scale = Engine.time_scale
	state = S.INTRO
	visible = true
	_ring.visible = false
	_text_lbl.text = ""
	_update_bars()
	_root.modulate.a = 0.0
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.3)
	hero.pose = "fight"
	foe.pose = "fight"
	foe2.pose = "fight"
	await _wait(0.6)
	var win := false
	for b in beats:
		var r := await _beat(b)
		if hp <= 0:
			break
		if b.kind == "finish":
			win = r
	state = S.OUTCOME
	Engine.time_scale = _prev_scale
	_ring.visible = false
	await _wait(0.8)
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.4)
	await tw.finished
	visible = false
	state = S.IDLE
	Game.log_line("    [QTE] итог: %s, силы %d, попаданий %d" % ["победа" if win else "поражение", hp, hits])
	return {"win": win, "hp": hp, "hits": hits}


func _who(id: String):
	return foe if id == "foe" else foe2


func _wait(t: float) -> void:
	await get_tree().create_timer(t if not auto else minf(t, 0.05), false).timeout


func _beat(b: Dictionary) -> bool:
	match String(b.kind):
		"defend":
			var atk = _who(b.by)
			atk.play(b.atk)
			Au.sfx("whoosh", -6.0)
			var ok := await _prompt(b, 0.3)
			if ok:
				hero.play(b.ok)
				if b.ok == "block":
					Au.sfx("block")
				else:
					Au.sfx("whoosh", -2.0, 1.2)
				_feedback(b.ok_msg, true)
			else:
				await _wait(0.12)
				_hurt(b.fail)
				_feedback(b.fail_msg, false)
			await _wait(0.9)
			return ok
		"attack", "finish":
			var target = _who(b.target)
			var ok2 := await _prompt(b, 0.45)
			hero.play(b.hero)
			Au.sfx("whoosh", -4.0)
			await _wait(0.2)
			if ok2:
				_strike(target, b.react)
				_feedback(b.ok_msg, true)
			else:
				if b.kind == "finish":
					# опоздал — противник бьёт первым
					foe.play("punch_r")
					await _wait(0.2)
					hp = 0
					_hurt("fall")
				else:
					target.play(b.miss)
					Au.sfx("block")
				_feedback(b.fail_msg, false)
			await _wait(1.1 if b.kind == "finish" else 0.8)
			return ok2
		"mash":
			_mash_target = _who(b.target)
			var ok3 := await _prompt(b, 1.0)
			if ok3:
				hero.play("hook_l")
				await _wait(0.25)
				_strike(_mash_target, b.react)
				_feedback(b.ok_msg, true)
			else:
				_mash_target.play("shove")
				await _wait(0.15)
				_hurt("stagger")
				_feedback(b.fail_msg, false)
			await _wait(1.0)
			return ok3
	return false


## Подсказка: ждать нужную клавишу (need раз) за окно win секунд реального времени.
func _prompt(b: Dictionary, slow: float) -> bool:
	state = S.PROMPT
	_keys = b.keys
	_window = float(b.win)
	_need = int(b.get("need", 1))
	_count = 0
	_wrong = false
	_left = 1.0
	_key_lbl.text = String(b.key)
	_key_lbl.add_theme_font_size_override("font_size", 40 if String(b.key).length() <= 2 else 24)
	_text_lbl.text = String(b.text)
	_ring.visible = true
	_ring.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(_ring, "scale", Vector2.ONE, 0.18).set_trans(Tween.TRANS_BACK)
	Au.sfx("blip", -4.0, 1.3)
	var ok := false
	if auto:
		await get_tree().create_timer(0.05, false).timeout
		ok = not auto_lose
		if ok and _need > 1:
			for i in _need:
				_mash_hit()
	else:
		Engine.time_scale = _prev_scale * slow
		_t0 = Time.get_ticks_msec()
		while true:
			await get_tree().process_frame
			var el := float(Time.get_ticks_msec() - _t0) / 1000.0
			_left = clampf(1.0 - el / _window, 0.0, 1.0)
			_ring.queue_redraw()
			if _count >= _need:
				ok = true
				break
			if _wrong or el >= _window:
				break
		Engine.time_scale = _prev_scale
	state = S.RESOLVE
	_ring.visible = false
	_text_lbl.text = ""
	return ok


func _input(event: InputEvent) -> void:
	if state != S.PROMPT or auto:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).physical_keycode
		if k in _keys:
			_count += 1
			if _need > 1:
				_mash_hit()
			get_viewport().set_input_as_handled()
		elif k in QTE_KEYS and _need == 1:
			_wrong = true          # нажал не ту клавишу
			get_viewport().set_input_as_handled()


## Удар в серии «жми быстрее»: руки чередуются, противник вздрагивает.
func _mash_hit() -> void:
	_mash_side = not _mash_side
	hero.play("punch_l" if _mash_side else "punch_r")
	Au.sfx("punch", -8.0, randf_range(0.9, 1.15))
	if _mash_target and _count % 2 == 0:
		_mash_target.play("hit_body")
	_ring.queue_redraw()


## Герою досталось.
func _hurt(anim: String) -> void:
	hp = maxi(hp - 1, 0)
	_update_bars()
	Au.sfx("punch")
	Game.shake(0.55)
	UI.flash(0.35, 0.22)
	if hp <= 0 or anim == "fall":
		hero.play("fall", true)
		Au.sfx("fall")
	else:
		hero.play(anim)


## Герой попал.
func _strike(target, react: String) -> void:
	hits += 1
	foe_hp = maxi(foe_hp - 1, 0)
	_update_bars()
	Au.sfx("punch", 0.0, randf_range(0.9, 1.1))
	Game.shake(0.35)
	if react == "fall":
		target.play("fall", true)
		await get_tree().create_timer(0.45, false).timeout
		Au.sfx("fall")
		Au.sfx("glass", -6.0)
	else:
		target.play(react)
