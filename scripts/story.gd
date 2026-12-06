extends Node
## Сюжет: главы, этапы, реплики и постановочные сцены.
## ВАЖНО: реплики в say/think/me пишутся одной строкой-литералом — по ним tools/gen_voice.py строит озвучку.

const TITLES := {
	"apartment": "Моя квартира",
	"restaurant": "Ресторан «Золотой фазан»",
	"station": "Северный вокзал",
	"penthouse": "Квартира Патрона",
	"gromov": "Контора Громова",
	"shop": "Типография Семёнова",
	"tower": "Офис Патрона. Сорок второй этаж",
	"reiner": "Фонд Рейнера",
	"mansion": "Особняк Патрона",
	"pier": "Старая пристань",
	"cabinet": "Кабинет",
	"police": "Центральный полицейский участок",
	"sem_home": "Квартира Семёнова на Мельничной",
}

var chapters: Dictionary = {}
var finished: bool = false
var guilt: int = 0


func _ready() -> void:
	rebuild_chapters()


## Главы и этапы. Ветка «Месть» (flags.revenge) меняет конец главы 4 и всю главу 5.
func rebuild_chapters() -> void:
	chapters = {
		0: {"name": "Обучение", "stages": [
			{"scene": "tutorial", "target": "table", "obj": "Подойти к столу и нажать E", "act": _t_table, "noexit": true},
			{"scene": "tutorial", "target": "bag", "obj": "Боксёрская груша: отработать удары", "act": _t_bag, "noexit": true},
			{"scene": "tutorial", "target": "chest", "obj": "Вскрыть запертый сундук", "act": _t_chest, "noexit": true},
			{"scene": "tutorial", "target": "exit", "obj": "Выйти через дверь — обучение закончится"},
		]},
		1: {"name": "Шанс", "stages": [
			{"scene": "restaurant", "target": "waiter", "obj": "Подозвать официанта", "enter": _c1_intro, "act": _c1_waiter, "noexit": true},
			{"scene": "restaurant", "target": "thug1", "obj": "Вмешаться", "act": _c1_fight, "noexit": true},
			{"scene": "apartment", "target": "bed", "obj": "Вернуться домой и дождаться утра", "act": _c1_sleep},
			{"scene": "station", "target": "locker13", "obj": "Северный вокзал: забрать конверт из ячейки № 13", "enter": _c1_station, "act": _c1_locker},
			{"scene": "restaurant", "target": "patron", "obj": "Отнести конверт Патрону в ресторан", "act": _c1_deliver},
			{"scene": "apartment", "target": "bed", "obj": "Вернуться домой", "act": _c1_end},
		]},
		2: {"name": "Грязная работа", "stages": [
			{"scene": "apartment", "target": "phone", "obj": "Ответить на звонок", "enter": _c2_intro, "act": _c2_phone},
			{"scene": "penthouse", "target": "patron", "obj": "Приехать к Патрону", "enter": _c2_penthouse, "act": _c2_brief},
			{"scene": "gromov", "target": "drawer", "obj": "Контора Громова: подбросить папку в стол", "enter": _c2_gromov, "act": _c2_drawer},
			{"scene": "shop", "target": "semyonov", "obj": "Типография: получить подпись Семёнова", "enter": _c2_shop, "act": _c2_semyonov},
			{"scene": "penthouse", "target": "patron", "obj": "Вернуться к Патрону", "act": _c2_report},
			{"scene": "apartment", "target": "bed", "obj": "Вернуться домой", "act": _c2_end},
		]},
		3: {"name": "У всего есть цена", "stages": [
			{"scene": "apartment", "target": "table", "obj": "Прочесть записку", "enter": _c3_intro, "act": _c3_note},
			{"scene": "tower", "target": "patron", "obj": "Явиться в офис Патрона", "enter": _c3_tower, "act": _c3_brief},
			{"scene": "reiner", "target": "reiner", "obj": "Фонд Рейнера: попасть в кабинет", "enter": _c3_reiner, "act": _c3_talk},
			{"scene": "reiner", "target": "safe", "obj": "Подложить бумаги в сейф", "act": _c3_safe, "noexit": true},
			{"scene": "tower", "target": "patron", "obj": "Доложить Патрону", "act": _c3_report},
			{"scene": "apartment", "target": "bed", "obj": "Вернуться домой", "act": _c3_end},
		]},
		4: {"name": "Пустой трон", "stages": [
			{"scene": "apartment", "target": "table", "obj": "Прочесть записку", "enter": _c4_intro, "act": _c4_note},
			{"scene": "mansion", "target": "patron", "obj": "Приехать в особняк", "enter": _c4_mansion, "act": _c4_brief},
			{"scene": "pier", "target": "marc", "obj": "Старая пристань: найти Марка", "enter": _c4_pier, "act": _c4_marc},
			{"scene": "mansion", "target": "patron", "obj": "Вернуться в особняк", "act": _c4_report},
			{"scene": "apartment", "target": "bed", "obj": "Вернуться домой", "act": _c4_end},
		]},
		5: {"name": "На вершине", "stages": [
			{"scene": "apartment", "target": "table", "obj": "Прочесть приглашение", "enter": _c5_intro, "act": _c5_invite},
			{"scene": "mansion", "target": "patron", "obj": "Приехать на приём", "enter": _c5_mansion, "act": _c5_patron},
			{"scene": "mansion", "target": "cabinet_door", "obj": "Войти в кабинет", "act": _c5_door},
			{"scene": "cabinet", "target": "table", "obj": "Подойти к столу", "enter": _c5_cabinet, "act": _c5_final, "noexit": true},
		]},
	}
	if Game.flags.get("revenge", false):
		# ветка «Месть»: после пристани герой собирает людей, а глава 5 — не приём в «Вершину», а расплата
		var st4: Array = chapters[4].stages
		chapters[4].stages = st4.slice(0, 3) + [
			{"scene": "police", "target": "colonel", "obj": "Центральный участок: найти полковника Зубова", "enter": _r_police, "act": _r_colonel, "noexit": true},
			{"scene": "police", "target": "cells", "obj": "Камеры: выпустить Рейнера", "act": _r_cells, "noexit": true},
			{"scene": "sem_home", "target": "semyonov", "obj": "Мельничная: поговорить с Семёновым", "enter": _r_sem_enter, "act": _r_semyonov},
			{"scene": "mansion", "target": "patron", "obj": "Особняк: сказать Патрону, что дело сделано", "act": _r_report},
			{"scene": "pier", "target": "marc", "obj": "Пристань: все в сборе", "enter": _r_pier_enter, "act": _r_gather, "noexit": true},
		]
		chapters[5] = {"name": "На вершине", "stages": [
			{"scene": "apartment", "target": "table", "obj": "Прочесть приглашение", "enter": _r5_intro, "act": _r5_invite},
			{"scene": "mansion", "target": "patron", "obj": "Приём: подойти к Патрону", "enter": _r5_mansion, "act": _r5_patron},
			{"scene": "mansion", "target": "cabinet_door", "obj": "Патрон заперся в кабинете", "act": _r5_door},
			{"scene": "cabinet", "target": "patron", "obj": "Патрон", "enter": _r5_cabinet, "act": _r5_final, "noexit": true},
			{"scene": "reiner", "target": "reiner", "obj": "Сентябрь. Приют на Верфи", "enter": _r5_epi_enter, "act": _r5_epilogue, "noexit": true},
		]}


# ---------- Служебное ----------

func say(spk: String, text: String) -> void:
	_closeup(spk)
	Human.speaker = Game.level.npcs.get(spk) if Game.level != null else null
	await UI.say(spk, text)
	Human.speaker = null


func think(text: String) -> void:
	await UI.say("think", text)


func me(text: String) -> void:
	_closeup("me")
	Human.speaker = Game.player.human if Game.player != null else null
	await UI.say("me", text)
	Human.speaker = null


# ---------- Крупные планы в диалогах ----------

## С кем герой сейчас говорит (последний говоривший рядом NPC).
var _talk_with: Node3D = null


## Если идёт сцена (камера в режиме focus) и говорящий стоит рядом — средне-крупный план на него
## из-за плеча собеседника, с мягкой подсветкой лица. Следующий focus_two/focus_clear сюжета его сменит.
func _closeup(spk: String) -> void:
	if Game.focus == null or Game.level == null or Game.fps_mode or Game.menu_mode:
		return
	var who: Node3D = null
	var other: Vector3
	if spk == "me":
		if _talk_with == null or not is_instance_valid(_talk_with) or not _talk_with.is_inside_tree():
			return
		who = Game.player.human
		other = _talk_with.global_position
	else:
		var hm: Variant = Game.level.npcs.get(spk)
		if hm == null or not (hm is Human) or not (hm as Human).visible:
			return
		who = hm
		other = Game.player.global_position
		_talk_with = hm
	var d := other - who.global_position
	d.y = 0.0
	if d.length() > 5.0 or d.length() < 0.3:
		return
	var head := who.global_position + Vector3(0, 1.58 * who.scale.y, 0)
	# камера над плечом собеседника, чуть сбоку — лицо говорящего в три четверти
	Game.focus_on(head, clampf(d.length() + 0.9, 1.8, 3.2), 0.07, atan2(d.x, d.z) + 0.4)
	Game.face_light_on()

func choose(opts: Array) -> int:
	return await UI.choose(opts)


## Подсказка ведущего обучения: текст вверху экрана + голос; управление у игрока не отбирается.
func _guide(text: String) -> void:
	UI.hint(text)
	Game.log_line("    [guide] %s" % text)
	if Game.autoplay and not Au.has_voice("guide", text):
		Game.log_line("    !!! НЕТ ОЗВУЧКИ: [guide] %s" % text)
	var dur: float = Au.voice("guide", text)
	await Game.wait(maxf(dur, 1.6) + 0.4)


## Ждать, пока игрок не выполнит условие (в автопрохождении — не ждать).
func _until(cond: Callable, timeout: float = 120.0) -> void:
	if Game.autoplay or Game.demo or Game.args.has("bot"):
		return
	var t0 := Time.get_ticks_msec()
	while not cond.call() and (Time.get_ticks_msec() - t0) / 1000.0 < timeout:
		await get_tree().process_frame
	Au.sfx("blip", -8.0, 1.4)


## Обучение: ведущий объясняет управление шаг за шагом (идёт параллельно с обычными этапами главы 0).
func tutorial_run() -> void:
	var pl := Game.player
	await _guide("Это тренировочная комната. Здесь я покажу всё, что пригодится в этом городе.")
	await _guide("Ходить — клавиши W, A, S, D. Пройдись по комнате.")
	var p0 := pl.global_position
	await _until(func(): return pl.global_position.distance_to(p0) > 2.5)
	await _guide("Хорошо. Зажми Shift — и герой побежит.")
	await _until(func(): return pl.human.speed_now > 4.0)
	await _guide("Камера: зажми левую кнопку мыши и потяни. Или нажимай стрелки влево и вправо.")
	var y0: float = Game.cam_yaw
	await _until(func(): return absf(angle_difference(Game.cam_yaw, y0)) > 1.0)
	await _guide("Колёсико мыши приближает и отдаляет камеру.")
	var d0: float = Game.cam_dist
	await _until(func(): return absf(Game.cam_dist - d0) >= 1.0)
	await _guide("Золотой ромб показывает, куда идти. Подойди к столу и нажми E, когда появится подсказка.")
	UI.hint("")
	await _until(func(): return Game.stage >= 1, 600.0)
	await _guide("Взятые вещи видны в правом верхнем углу. Нажми I, чтобы открыть их.")
	await _until(func(): return Game.inv.is_open(), 600.0)
	await _guide("Щёлкни по вещи или нажми её цифру — и рассмотри снова. Закрыть — I или Esc.")
	await _until(func(): return not Game.inv.is_open(), 600.0)
	await _guide("Теперь драка. В этом городе иногда приходится бить первым. Подойди к груше и нажми E.")
	UI.hint("")
	await _until(func(): return Game.stage >= 2, 600.0)
	await _guide("Иногда двери и ящики заперты. Подойди к сундуку у стены и попробуй вскрыть замок.")
	UI.hint("")
	await _until(func(): return Game.stage >= 3, 600.0)
	await _guide("Вот и всё. Двери ведут в другие места. Выйди через эту — и обучение закончится. Меню — клавиша Esc.")
	UI.hint("")


func _t_table() -> void:
	await say("guide", "Так начинается любое действие: разговор, осмотр, работа. Пробел или щелчок мыши листают реплики.")
	var c: int = await choose(["Понятно.", "А что, если ответить иначе?"])
	if c == 0:
		await say("guide", "Отлично. Цифры от одного до трёх выбирают ответ.")
	else:
		await say("guide", "Ответы меняют, что скажут люди и чем всё закончится. Выбирай внимательно.")
	await say("guide", "На столе памятка. Возьми и рассмотри её: мышь вращает предмет, колесо приближает, E — действие, Esc — убрать.")
	var lv := Game.level
	if lv.has_meta("memo"):
		(lv.get_meta("memo") as Node3D).visible = false
	Game.player.human.play("pickup")
	await Game.wait(0.8)
	await Game.inspector.open("tut_letter")
	Game.inv.add("tut_letter")
	advance()


func _t_chest() -> void:
	await say("guide", "Мышь двигает отмычку. Зажми D — и замок начнёт поворачиваться. Упёрся — отпусти и ищи другое место.")
	await say("guide", "Каждая ошибка шумит. Где-то в городе тебя за этот шум могут услышать. Здесь — нет.")
	UI.hide_dialog()
	while true:
		var r: Dictionary = await Game.mini.lockpick(6.0)
		if r.ok:
			await say("guide", "Щелчок. Вот так. Внутри пусто — но замок теперь твой.")
			break
		if r.get("cancel", false):
			await say("guide", "Не спеши. Попробуй ещё раз, когда будешь готов.")
			return
		await say("guide", "Отмычки кончились. Возьми новые — и медленнее.")
		UI.hide_dialog()
	advance()


func _t_bag() -> void:
	var lv := Game.level
	var bag: PunchBag = lv.get_meta("bag")
	var pl := Game.player
	await say("guide", "Это драка с подсказками. На экране появится клавиша в кольце. Кольцо тает — успей нажать.")
	await say("guide", "Пробел — удар. A и D — уклон влево и вправо. S — блок. Если просят жать часто — жми быстро.")
	UI.hide_dialog()
	var to := pl.global_position - bag.global_position
	to.y = 0.0
	to = to.normalized() if to.length() > 0.1 else Vector3(1, 0, 0)
	await pl.walk_to(bag.global_position + to * 1.05, 2.4)
	pl.face_pos(bag.global_position)
	Game.focus_two(pl.global_position, bag.global_position)
	var tries := 0
	while true:
		var res: Dictionary = await Game.qte.run(pl.human, bag, bag, QTE.TRAINING, ["Силы", "Груша"])
		if pl.human.pose != "stand" or res.hp <= 0:
			if res.hp <= 0:
				pl.human.play("get_up")
				await Game.wait(1.5)
			pl.human.release()
			pl.human.pose = "stand"
		if res.win:
			await say("guide", "Отлично. Так это и работает: смотри на кольцо и не торопись.")
			break
		tries += 1
		if tries >= 3:
			await say("guide", "Ничего. В настоящей драке проигрыш — тоже часть истории. Иногда даже важная.")
			break
		await say("guide", "Не успел. Ничего страшного — давай ещё раз.")
		UI.hide_dialog()
	advance()


## Абзац письма: дописывается на лист в окне осмотра и звучит голосом мамы.
func _letter(text: String) -> void:
	Game.inspector.paper_append(text)
	await UI.say("mom", text)


## Письмо мамы, спрятанное за фотографией (читается при осмотре рамки).
func mom_letter() -> void:
	await _letter("Сынок. Если ты это нашёл — значит, всё-таки разобрал рамку. Ты всегда всё разбирал, чтобы понять, как оно устроено.")
	await _letter("Пишу, пока ты спишь после выпускного. Ты был самым красивым в зале, хоть пиджак тебе и велик. Ничего, дорастёшь.")
	await _letter("Я знаю, ты хочешь наверх. Туда, где светло и где тебя наконец заметят. Иди. Только запомни: наверху не теплее. Оттуда просто дальше падать.")
	await _letter("Мерь себя не тем, сколько у тебя есть, а тем, кому ты можешь смотреть в глаза.")
	await _letter("А если станет совсем темно — возвращайся. Дверь открыта. Чайник поставлю. Люблю тебя. Всегда. Мама.")


func stage_def() -> Dictionary:
	var st: Array = chapters[Game.chapter].stages
	return st[clampi(Game.stage, 0, st.size() - 1)]


func npc(id: String) -> Human:
	return Game.level.npcs.get(id) as Human


func title(scene: String) -> String:
	if scene == "apartment" and Game.chapter == 5:
		return "Новая квартира"
	return TITLES.get(scene, scene)


func music_for(scene: String) -> String:
	if Weather.override == 6:
		return "epilogue"
	if Game.chapter == 5 and Game.flags.get("revenge", false):
		if scene == "mansion":
			return "ch5_party" if Game.stage <= 1 else "revenge"
		if scene == "cabinet":
			return ""
		return "ch4"
	match Game.chapter:
		0:
			return "menu"
		1:
			return "ch1_restaurant" if scene == "restaurant" else "ch1"
		2:
			return "ch2"
		3:
			return "ch3"
		4:
			return "ch4"
		_:
			if scene == "mansion":
				return "ch5_party"
			if scene == "cabinet":
				return ""
			return "ch5"


func objective_text() -> String:
	if finished:
		return ""
	return stage_def().obj


func target_inter() -> Dictionary:
	if Game.level == null or finished:
		return {}
	var st := stage_def()
	if st.scene == Game.level.id:
		return Game.level.find_inter(st.target)
	return Game.level.find_inter("exit")


func _exit_dest() -> String:
	var st := stage_def()
	var here: String = Game.level.id
	if st.scene != here:
		return st.scene
	if here == "apartment" or st.get("noexit", false):
		return ""
	return "apartment"


func exit_label() -> String:
	var d := _exit_dest()
	if d == "":
		return "Дверь"
	if d == "apartment":
		return "Уйти домой"
	return "Выйти  →  " + title(d)


func table_label() -> String:
	match Game.chapter:
		3, 4:
			return "Записка на столе"
		5:
			return "Приглашение"
	return "Стол"


func advance() -> void:
	Game.stage += 1
	Game.refresh_objective()


func end_chapter() -> void:
	await Game.start_chapter(Game.chapter + 1)


func on_enter() -> void:
	var st := stage_def()
	if st.scene != Game.level.id or not st.has("enter"):
		return
	var key := "%d:%d" % [Game.chapter, Game.stage]
	if Game.entered.has(key):
		return
	Game.entered[key] = true
	UI.cine(true)
	await (st.enter as Callable).call()
	UI.hide_dialog()
	UI.cine(false)
	Game.focus_clear()


func interact(scene: String, iid: String) -> void:
	var st := stage_def()
	if iid == "exit":
		await _use_exit()
		return
	if st.scene == scene and st.target == iid:
		await (st.act as Callable).call()
		return
	await _flavor(scene, iid)


func _use_exit() -> void:
	if Game.chapter == 0:
		await Game.finish_tutorial()
		return
	var d := _exit_dest()
	if d == "":
		var st := stage_def()
		if Game.level.id == "apartment":
			await think("Рано. Сначала нужно закончить здесь.")
		elif Game.chapter == 1:
			await think("Уйти сейчас? Нет. Не сейчас.")
		else:
			await think("Я не могу уйти. Не сейчас.")
		return
	await Game.travel(d)


## Расстановка в локации в зависимости от этапа.
func setup_level(lv: Level) -> void:
	var ch: int = Game.chapter
	var sg: int = Game.stage
	Game.player.human.show_gun(false)
	Game.player.human.pose = "stand"
	match lv.id:
		"restaurant":
			if ch == 1 and sg >= 2:
				_place_bottle(lv)
			if sg == 0:
				Game.player.teleport(Vector3(-2.4, 0, 3.3), -2.2)
			elif sg == 1:
				_spawn_thugs(lv, true)
				var p := lv.npcs["patron"] as Human
				p.pose = "stand"
				p.position = Vector3(5.3, 0, -0.5)
				p.lean_extra = 0.3
				Game.player.teleport(Vector3(-2.4, 0, 3.3), -2.2)
			else:
				var p2 := lv.npcs["patron"] as Human
				p2.position = Vector3(5.3, 0, -4.1)
				p2.rotation.y = 0.0
				p2.home_rot = 0.0
				lv.find_inter("patron")["label"] = "Патрон"
		"apartment":
			if ch == 2 and sg == 0:
				Au.ring(true)
		"reiner":
			if Weather.override == 6:
				_setup_epilogue(lv)
			elif sg >= 3:
				lv.remove_npc("reiner")
		"mansion":
			if ch == 4 and sg >= 3 and lv.has_meta("gun_prop"):
				(lv.get_meta("gun_prop") as Node3D).visible = false
			if ch == 5 and Game.flags.get("revenge", false):
				if sg <= 1:
					# охрана у стен — Марк велел считать именно её
					for gd in [["guard_a", Vector3(-8.8, 0, -1.6), PI / 2.0], ["guard_b", Vector3(0.0, 0, -5.9), 0.0]]:
						var g := Human.new({"skin": 0xc89a78, "shirt": 0x2a2a2e, "coat": 0x141416, "pants": 0x141416, "cap": 0x101012, "hair": 0x1a1410, "scale": 1.1, "fabric": "cloth_wool"})
						g.pose = "behind"
						lv.add_npc(gd[0], g, gd[1], gd[2], "")
				else:
					# после перестрелки: гостей нет, Патрон заперся
					for id in lv.npcs.keys():
						if String(id).begins_with("guest") or id == "patron":
							lv.remove_npc(id)
					for l in _lights(lv):
						(l as Light3D).light_energy *= 0.3
		"pier":
			if ch == 4 and sg >= 7 and Game.flags.get("revenge", false):
				_setup_gathering(lv)
			elif sg >= 3:
				lv.remove_npc("marc")
			if ch == 4 and sg < 3:          # после выстрела рыбаков на пристани больше нет
				_spawn_pair(lv, "fisher", Game.flags.get("pier_done", false))
		"cabinet":
			if ch == 5 and Game.flags.get("revenge", false):
				var pt := Human.new(Levels.patron_style())
				pt.pose = "sit"
				lv.add_npc("patron", pt, Vector3(0.0, 0, -2.2), 0.0, "Патрон", 2.4)
		"police", "sem_home":
			pass
		"gromov":
			if ch == 2 and sg == 2 and not (Game.autoplay or Game.demo or Game.args.has("bot") or Game.shot_mode):
				var w := Watchman.new()
				lv.add_child(w)
				w.setup(Vector3(3.9, 0, 2.3), [Vector3(1.6, 0, 1.6), Vector3(-2.4, 0, 1.4), Vector3(-2.6, 0, -0.4), Vector3(1.4, 0, 0.3)], 7.0)
				w.caught.connect(_watch_caught)
				lv.set_meta("watch", w)
		"shop":
			if ch == 2:
				_spawn_pair(lv, "guard", Game.flags.get("guards_done", false))


## Пристань ночью перед субботой: все, кого собрал герой, и ящики с оружием.
func _setup_gathering(lv: Level) -> void:
	var marc: Human = lv.npcs.get("marc")
	if marc != null:
		marc.pose = "stand"
		marc.position = Vector3(0.0, 0, 3.6)
		marc.rotation.y = 0.0
		marc.home_rot = 0.0
		var it := lv.find_inter("marc")
		it["label"] = "Марк"
		it["pos"] = marc.position
	F.crate(lv, 1.25, 1.4, 0.7, 0x4a3a28, 0.2)
	F.crate(lv, 1.3, 0.5, 0.6, 0x3a2e20, -0.3)
	F.pistol(lv, Vector3(1.25, 0.72, 1.4), 0.6)
	F.pistol(lv, Vector3(1.3, 0.62, 0.5), -0.4)
	_spawn_pair(lv, "fisher", true)
	var rn := Human.new(Levels.reiner_style())
	lv.add_npc("reiner", rn, Vector3(-1.2, 0, 4.6), PI * 0.8, "Рейнер", 1.6)
	var son := Human.new(Levels.son_style())
	lv.add_npc("son", son, Vector3(1.25, 0, 4.4), -PI * 0.8, "Пётр Семёнов", 1.6)
	son.mood = "idle_shift"
	if Game.flags.get("gromov_free", false):
		var gr := Human.new(Levels.gromov_style())
		lv.add_npc("gromov", gr, Vector3(-1.3, 0, 2.6), PI * 0.7, "Громов", 1.6)


## Эпилог: сентябрь в приюте Рейнера — дети, свои, солнце.
func _setup_epilogue(lv: Level) -> void:
	lv.remove_npc("reiner")
	var rn := Human.new(Levels.reiner_style())
	lv.add_npc("reiner", rn, Vector3(0.2, 0, -0.4), 0.0, "Рейнер", 2.2)
	var marc := Human.new(_marc_style())
	lv.add_npc("marc", marc, Vector3(-2.3, 0, 1.6), PI * 0.65, "Марк", 1.8)
	var son := Human.new(Levels.son_style())
	lv.add_npc("son", son, Vector3(2.6, 0, 1.4), -PI * 0.6, "Пётр Семёнов", 1.8)
	son.mood = "idle_shift"
	if Game.flags.get("gromov_free", false):
		var gr := Human.new(Levels.gromov_style())
		lv.add_npc("gromov", gr, Vector3(-3.2, 0, 2.6), PI * 0.8, "Громов", 1.8)
	var kid_cols := [[0xe86a4a, 0x3a4a6a], [0x6ab4e8, 0x4a3a2a], [0xf2c84a, 0x2a3a5a], [0x7ac86a, 0x5a3a2a], [0xe88ac0, 0x2a2a3a]]
	var spots := [Vector3(-1.0, 0, 0.9), Vector3(-0.3, 0, 1.6), Vector3(0.9, 0, 1.0), Vector3(1.5, 0, 0.1), Vector3(-1.6, 0, -0.2)]
	for i in spots.size():
		var kc: Array = kid_cols[i]
		var kid := Human.new({"skin": [0xe8bc9a, 0xdcae8e, 0xc99a7a][i % 3], "shirt": kc[0], "coat": kc[0], "pants": kc[1],
			"hair": [0x5a3a24, 0xc9a45a, 0x2a1e14][i % 3], "long_hair": i % 2 == 1, "scale": 0.6 + 0.04 * float(i % 3), "body": "boy"})
		lv.add_npc("kid%d" % i, kid, spots[i], randf_range(-PI, PI), "")
		kid.mood = "idle_shift"
		_kid_play(kid, spots[i], i)


## Дети не стоят на месте: бегают по комнате от точки к точке.
func _kid_play(kid: Human, home: Vector3, i: int) -> void:
	await get_tree().create_timer(0.5 + float(i) * 0.7, false).timeout
	while is_instance_valid(kid) and kid.is_inside_tree():
		var to := home + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-0.8, 0.8))
		to.x = clampf(to.x, -3.6, 3.6)
		to.z = clampf(to.z, -0.6, 2.4)
		await kid.walk_to(to, randf_range(1.6, 2.6))
		if not is_instance_valid(kid):
			return
		await get_tree().create_timer(randf_range(0.8, 2.4), false).timeout


## Улика: бутылка, которую громила выронил в «Фазане».
func _place_bottle(lv: Level) -> void:
	if lv.has_meta("bottle"):
		return
	var b := F.bottle(lv, Vector3(4.6, 0.0, 0.5), 0x2f5a3a, true)
	lv.set_meta("bottle", b)
	lv.add_inter("bottle", "Бутылка на полу", Vector3(4.6, 0, 0.5), 1.2, 1.0)


## Охрана типографии / рыбаки на пристани: преграждают путь или (после стычки) стоят в стороне.
const PAIRS := {
	"guard": {
		"styles": [{"skin": 0xc89a78, "shirt": 0x2a2a2e, "coat": 0x1e2024, "pants": 0x1e1e22, "cap": 0x1a1a1c, "hair": 0x2a1e14, "scale": 1.12, "fabric": "cloth_tweed"},
			{"skin": 0xb88a68, "shirt": 0x3a3430, "coat": 0x2c2a26, "pants": 0x22201c, "hair": 0x111111, "bald": true, "beard": 0x222222, "scale": 1.08, "fabric": "cloth_tweed"}],
		"block": [Vector3(4.0, 0, 2.1), Vector3(4.0, 0, 3.3)], "block_rot": PI / 2.0,
		"aside": [Vector3(4.8, 0, 0.3), Vector3(4.6, 0, 4.1)], "label": "Охранник",
	},
	"fisher": {
		"styles": [{"skin": 0xc08a68, "shirt": 0x4a4a44, "coat": 0x4f5230, "long_coat": true, "pants": 0x2a2a28, "cap": 0x2a2e36, "hair": 0x6a6a6a, "beard": 0x7a7a7a, "scale": 1.05, "fabric": "cloth_tweed"},
			{"skin": 0xd0a07c, "shirt": 0x3a4048, "coat": 0x2e3a44, "pants": 0x2a2a2e, "cap": 0x4a2a2a, "hair": 0x3a2a1c, "scale": 1.02, "fabric": "cloth_tweed"}],
		"block": [Vector3(-0.6, 0, 7.4), Vector3(0.6, 0, 7.6)], "block_rot": 0.0,
		"aside": [Vector3(-1.45, 0, 6.4), Vector3(1.45, 0, 6.9)], "label": "Рыбак",
	},
}


func _spawn_pair(lv: Level, kind: String, aside: bool) -> void:
	var d: Dictionary = PAIRS[kind]
	for i in 2:
		var id := "%s%d" % [kind, i + 1]
		var hm := Human.new(d.styles[i])
		var pos: Vector3 = d.aside[i] if aside else d.block[i]
		var rot: float = atan2(-pos.x, -pos.z) if aside else float(d.block_rot)
		lv.add_npc(id, hm, pos, rot, d.label if aside else "", 1.9)
		if aside:
			hm.mood = "idle_shift"


## Рыбаки после выстрела: бегут с пристани к берегу и исчезают.
func _fishers_flee(lv: Level) -> void:
	for id in ["fisher1", "fisher2"]:
		var hm: Human = lv.npcs.get(id)
		if hm == null or not is_instance_valid(hm):
			continue
		lv.remove_inter(id)
		hm.release()
		hm.pose = "stand"
		hm.mood = ""
		hm.watch = null
		var x := -0.7 if id == "fisher1" else 0.7
		_flee_one(lv, hm, id, Vector3(x, 0, 13.8), 5.6 if id == "fisher1" else 5.0)


func _flee_one(lv: Level, hm: Human, id: String, to: Vector3, spd: float) -> void:
	await get_tree().create_timer(0.25 if id == "fisher1" else 0.6, false).timeout
	if not is_instance_valid(hm):
		return
	await hm.walk_to(Vector3(to.x, 0, hm.position.z + 0.6), spd)
	if is_instance_valid(hm):
		await hm.walk_to(to, spd)
	if is_instance_valid(lv) and lv.npcs.has(id):
		lv.remove_npc(id)


## Отвести пару в сторону и сделать с ними разговор (после стычки).
func _pair_aside(lv: Level, kind: String) -> void:
	var d: Dictionary = PAIRS[kind]
	for i in 2:
		var id := "%s%d" % [kind, i + 1]
		var hm: Human = lv.npcs.get(id)
		if hm == null:
			continue
		hm.release()
		hm.pose = "stand"
		hm.lean_extra = 0.0
		hm.walk_to(d.aside[i], 1.6)
		var it := lv.add_inter(id, d.label, d.aside[i], 1.9, 2.35, hm)
		it["npc"] = hm
		hm.mood = "idle_shift"


## Стычка у входа: разговор, QTE, победа или поражение. Возвращает true, если герой победил.
func _pair_fight(lv: Level, kind: String, beats: Array, foe_name: String) -> bool:
	var a: Human = lv.npcs.get(kind + "1")
	var b: Human = lv.npcs.get(kind + "2")
	if a == null or b == null:
		return true
	var hero: Human = Game.player.human
	await _fight_positions(a, b)
	Game.focus_two(Game.player.global_position, a.global_position)
	var res: Dictionary = await Game.qte.run(hero, a, b, beats, ["Силы", foe_name])
	return res.win


func _spawn_thugs(lv: Level, in_place: bool) -> void:
	var t1 := Human.new(Levels.thug_style(1))
	var t2 := Human.new(Levels.thug_style(2))
	lv.add_npc("thug1", t1, Vector3(4.2, 0, -0.4) if in_place else Vector3(8.2, 0, 4.4), PI / 2.0 if in_place else -PI / 2.0, "Громила", 2.3)
	lv.add_npc("thug2", t2, Vector3(6.5, 0, -0.4) if in_place else Vector3(8.2, 0, 3.4), -PI / 2.0, "", 2.0)
	if in_place:
		t1.pose = "fight"
		t2.pose = "fight"


# =====================================================================
# ГЛАВА 1 — ШАНС
# =====================================================================

func _c1_intro() -> void:
	Game.focus_on(Vector3(-3.0, 1.2, 2.9), 6.5, 0.3)
	await think("Ресторан «Золотой фазан». Три года без выходных — и вот я впервые трачу на обед недельную получку.")
	await think("Здесь всё сияет. Хрусталь, скатерти, улыбки. На меня никто не смотрит. Я здесь — что-то вроде мебели.")
	await think("Говорят, тут обедают люди, которые решают чужие судьбы. Может быть, сегодня что-то изменится.")


func _c1_waiter() -> void:
	await say("waiter", "Добрый день. Вы уже выбрали?")
	var c: int = await choose(["Что-нибудь попроще.", "То же, что подают господину у окна."])
	if c == 0:
		await me("Что-нибудь... попроще.")
		await say("waiter", "Разумеется. У нас всё просто. Для тех, кто привык.")
		await think("Он сказал это без злобы. Это хуже всего.")
	else:
		await me("То же, что подают тому господину у окна.")
		await say("waiter", "Это блюдо, сэр, обычно не заказывают. Его приносят.")
		await think("Я всё равно киваю. Хотя бы раз в жизни.")
	UI.hide_dialog()
	await Game.wait(0.6)
	# --- скандал ---
	var lv := Game.level
	Au.music("")
	Au.sfx("glass")
	Game.shake(0.5)
	await think("Грохот. Звон стекла. Рояль обрывается на полуноте.")
	_spawn_thugs(lv, false)
	var t1 := npc("thug1")
	var t2 := npc("thug2")
	var patron := npc("patron")
	Game.focus_on(Vector3(5.6, 1.2, 0.2), 10.5, 0.44, 0.15)
	_walk_chain(t2, [Vector3(7.5, 0, 0.6), Vector3(6.5, 0, -0.4)], 3.9)
	await _walk_chain(t1, [Vector3(6.9, 0, 0.9), Vector3(4.2, 0, -0.4)], 3.9)
	t1.face_pos(Vector3(5.3, 0, -0.5))
	t2.face_pos(Vector3(5.3, 0, -0.5))
	await say("thug", "Вот ты где, старик. Думал, мы забудем?")
	patron.pose = "stand"
	await patron.walk_to(Vector3(5.3, 0, -0.5), 1.5)
	patron.face_pos(t1.position)
	await say("patron", "Господа. Здесь люди обедают. Давайте не будем портить им аппетит.")
	t1.pose = "fight"
	t2.pose = "fight"
	await say("thug2", "Аппетит мы тебе сейчас сами испортим.")
	Au.sfx("punch")
	Game.shake(0.35)
	patron.lean_extra = 0.3
	await think("Весь зал смотрит в тарелки. Официант исчез. Никто не встаёт.")
	await think("Я тоже мог бы смотреть в тарелку. Это ведь проще всего.")
	advance()


## Расставить бойцов перед QTE: герой встаёт напротив первого громилы, второй заходит сбоку.
func _fight_positions(t1: Human, t2: Human) -> void:
	var pl := Game.player
	var dir := pl.global_position - t1.global_position
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector3(-1, 0, 0)
	var spot := t1.global_position + dir * 1.1
	var side := Vector3(-dir.z, 0, dir.x)
	t2.walk_to(t1.global_position + side * 0.95 + dir * 0.35, 2.4)
	await pl.walk_to(spot, 2.4)
	pl.face_pos(t1.global_position)
	t1.face_pos(spot)
	await Game.wait(0.3)
	t2.face_pos(spot)


func _walk_chain(hm: Human, pts: Array, spd: float) -> void:
	for p in pts:
		if not is_instance_valid(hm):
			return
		await hm.walk_to(p, spd)


func _c1_fight() -> void:
	var lv := Game.level
	var t1 := npc("thug1")
	var t2 := npc("thug2")
	var patron := npc("patron")
	var c: int = await choose(["Встать между ними.", "Отвернуться. Это не моё дело."])
	if c == 1:
		await think("Я отворачиваюсь. Смотрю в окно. Считаю до трёх.")
		await think("Нет. Не в этот раз.")
	await me("Эй. Отпустите его.")
	await say("thug", "А ты ещё кто такой? Сядь, пока цел.")
	await me("Он вдвое старше вас. Отпустите.")
	await say("thug", "Ну, сам напросился.")
	UI.hide_dialog()
	# --- драка: QTE ---
	var hero: Human = Game.player.human
	patron.lean_extra = 0.0
	await _fight_positions(t1, t2)
	Game.focus_two(Game.player.global_position, t1.global_position)
	var res: Dictionary = await Game.qte.run(hero, t1, t2)
	var won: bool = res.win
	Game.flags["fight_lost"] = not won
	if won:
		t2.pose = "stand"
		await say("thug2", "Уходим! Он бешеный!")
		UI.hide_dialog()
		hero.release()
		hero.pose = "stand"
		t1.play("get_up")
		await Game.wait(1.3)
		t1.release()
		t1.pose = "stand"
		t1.lean_extra = 0.3
		_walk_chain(t2, [Vector3(7.5, 0, 0.8), Vector3(8.4, 0, 4.4)], 5.2)
		await _walk_chain(t1, [Vector3(6.9, 0, 0.9), Vector3(8.4, 0, 4.2)], 3.6)
		lv.remove_npc("thug1")
		lv.remove_npc("thug2")
		Au.sfx("door")
		await think("Костяшки саднят. Я не помню, как это случилось. Помню только, что встал.")
		patron.face_pos(Game.player.global_position)
		Game.focus_two(Game.player.global_position, patron.global_position)
		await say("patron", "Браво. Я давно не видел, чтобы кто-то встал, когда весь зал сидит.")
		await me("Я просто не мог на это смотреть.")
		await say("patron", "Могли. Все могут. Вон их сколько — и все прекрасно смогли.")
	else:
		t1.release()
		t2.release()
		t1.pose = "stand"
		t2.pose = "stand"
		await say("thug", "Лежи, герой. Лежи и не вставай.")
		await say("thug2", "Хватит с него. Пошли, пока легавые не набежали.")
		UI.hide_dialog()
		_walk_chain(t2, [Vector3(7.5, 0, 0.8), Vector3(8.4, 0, 4.4)], 3.4)
		await _walk_chain(t1, [Vector3(6.9, 0, 0.9), Vector3(8.4, 0, 4.2)], 3.0)
		lv.remove_npc("thug1")
		lv.remove_npc("thug2")
		Au.sfx("door")
		await think("Пол холодный. Во рту — вкус меди. Весь зал старательно смотрит в тарелки.")
		hero.play("get_up")
		await Game.wait(1.5)
		hero.release()
		hero.pose = "stand"
		await think("Встаю. Сначала на колено, потом на ноги. Это оказалось труднее, чем драться.")
		patron.face_pos(Game.player.global_position)
		Game.focus_two(Game.player.global_position, patron.global_position)
		await say("patron", "Вы проиграли. Но в этом зале встали только вы. Дважды.")
		await me("Толку-то.")
		await say("patron", "Проигрывать умеют все. Вставать — единицы. Остальное — дело техники.")
	_place_bottle(lv)
	await say("patron", "Как вас зовут?")
	await me("Это неважно. Я никто.")
	await say("patron", "С этого начинают все, кто чего-то стоит. Меня называют Патроном.")
	await say("patron", "Я не люблю оставаться в долгу. А наверху — там, куда вы смотрите снизу вверх, — всегда нужны люди, которым можно доверять.")
	c = await choose(["Мне ничего не нужно.", "Что от меня потребуется?"])
	if c == 0:
		await me("Мне ничего не нужно.")
		await say("patron", "Так говорят те, кому нужно больше всех.")
		await think("Он прав. Мне нужно. Ещё как нужно.")
	else:
		await me("Что от меня потребуется?")
		await say("patron", "Вот это честный вопрос. Мне нравятся честные вопросы.")
	await say("patron", "Пустяк. Северный вокзал, камера хранения, ячейка тринадцать. Там лежит конверт. Принесите его мне сюда. И не вскрывайте.")
	Au.sfx("keys")
	await say("patron", "Вот ключ. Завтра, к полудню. Справитесь — поговорим о том, как вам подняться.")
	Game.inv.add("key")
	UI.hide_dialog()
	await Game.inspector.open("key")
	await think("Он говорит «подняться» так, будто наверх ведёт обычная лестница.")
	await think("Ключ тёплый. В груди тоже тепло. Кажется, это называется надеждой.")
	Au.music(music_for("restaurant"))
	lv.find_inter("patron")["label"] = "Патрон"
	advance()


func _c1_sleep() -> void:
	if Game.flags.get("fight_lost", false):
		await think("Рёбра ноют при каждом вдохе. Зато я помню каждый удар — и то, что встал.")
	await think("Потолок в жёлтых разводах. Сегодня он почти красивый.")
	await think("Завтра всё изменится. Я повторяю это, пока не засыпаю.")
	UI.hide_dialog()
	await UI.fade(true, 1.2)
	await UI.card("", "Утро", 1.0)
	advance()
	await UI.fade(false, 1.2)


func _c1_station() -> void:
	await think("Северный вокзал. Гулкий зал, запах угля и чужих дорог.")
	await think("Солнце режет пыль на ровные полосы. Хороший день, чтобы начать новую жизнь.")


func _c1_locker() -> void:
	var lv := Game.level
	await think("Ключ входит легко. Слишком легко — будто замок смазывали вчера.")
	Au.sfx("locker")
	var hinge := lv.get_meta("locker13") as Node3D
	(lv.get_meta("envelope") as Node3D).visible = true
	var tw := create_tween()
	# дверца на правой стене: петля слева, открывается в зал (к герою), а не в стену
	tw.tween_property(hinge, "rotation:y", -1.7, 0.7).set_trans(Tween.TRANS_SINE)
	await Game.wait(0.8)
	await think("Плотный конверт, запечатанный красным сургучом. Ни имени, ни адреса.")
	await Game.inspector.open("envelope")
	Game.inv.replace("key", "envelope")
	var c: int = await choose(["Убрать в карман, не разглядывая.", "Посмотреть на просвет."])
	if c == 1:
		await think("Ничего не видно. Только тяжесть — как у чужого секрета.")
		await think("Сургуч цел. Хорошо. Пусть так и останется.")
	else:
		await think("Чужие дела — чужие. Моё дело — донести.")
	Au.sfx("paper")
	(lv.get_meta("envelope") as Node3D).visible = false
	await think("Я прячу конверт под куртку. Сердце стучит так, будто я его украл.")
	advance()


func _c1_deliver() -> void:
	await say("patron", "Вы пунктуальны. Это редкое качество — и недешёвое.")
	if Game.flags.get("fight_lost", false):
		await say("patron", "Синяк уже сходит. Хорошо. В моём деле лицо должно быть незаметным.")
	await me("Вот. Я не вскрывал.")
	Au.sfx("paper")
	Game.inv.remove("envelope")
	await say("patron", "Я знаю. Иначе мы бы с вами сейчас не разговаривали.")
	await think("Он убирает конверт во внутренний карман, не взглянув. Как убирают носовой платок.")
	await me("Вы говорили — мы обсудим, как мне...")
	await say("patron", "Подняться. Я помню. Но по ступеням не прыгают — по ним идут. Я позвоню.")
	await think("Ни спасибо, ни рукопожатия. И всё же я выхожу отсюда другим человеком.")
	advance()


func _c1_end() -> void:
	await think("Первый день новой жизни. Я лежу и улыбаюсь в темноту, как мальчишка.")
	await think("Телефон молчит. Но он зазвонит. Теперь — зазвонит.")
	await end_chapter()


# =====================================================================
# ГЛАВА 2 — ГРЯЗНАЯ РАБОТА
# =====================================================================

func _c2_intro() -> void:
	await think("Утро. Серое, мокрое. Дождь стучит по подоконнику, как пальцы по столу.")
	await think("Звонит телефон. Впервые за год — мне.")


func _c2_phone() -> void:
	Au.ring(false)
	Au.sfx("locker", -6.0)
	await say("phone", "Доброе утро. Вы нужны мне сегодня. Адрес на карточке. Жду через час.")
	await me("Да. Я буду.")
	await say("phone", "И наденьте что-нибудь менее заметное.")
	await think("Гудки. Я смотрю на свою единственную куртку.")
	advance()


func _c2_penthouse() -> void:
	await think("Стекло от пола до потолка. Город под ногами — как макет на чужом столе.")
	await think("Отсюда люди выглядят точками. Наверное, к этому быстро привыкаешь.")


func _c2_brief() -> void:
	await say("patron", "Проходите, не стойте в дверях. Вы здесь не гость — вы работаете.")
	await say("patron", "У меня есть партнёр. Громов. Двадцать лет мы строили дело вместе. Теперь он решил, что справится один.")
	await me("Что от меня нужно?")
	await say("patron", "Папка с бумагами. Положить в ящик его стола. Завтра ею заинтересуются люди, которым положено интересоваться.")
	var c: int = await choose(["Это законно?", "А если меня увидят?"])
	if c == 0:
		await me("Это законно?")
		await say("patron", "Закон — инструмент. Как нож. Одни режут им хлеб, другие — горло. Важно лишь, в чьих он руках.")
	else:
		await me("А если меня увидят?")
		await say("patron", "После восьми там никого. Сторож пьёт чай в подвале и слушает радио. Я плачу ему за любовь к музыке.")
	await say("patron", "И второе. Типография Семёнова на Мельничной. Старик должен подписать вот это. Он знает, что должен.")
	await me("А если он откажется?")
	await say("patron", "Он не откажется. Вы умеете убеждать — я видел это в ресторане.")
	await say("patron", "И вот — на расходы. Город любит, когда за него платят.")
	Game.inv.add("money")
	Au.sfx("paper")
	Game.inv.add("folder")
	Game.inv.add("contract")
	await think("Папка лёгкая. Договор — один лист. Странно, что такие вещи почти ничего не весят.")
	advance()


func _c2_gromov() -> void:
	await think("Контора Громова. Темно. На столе забыли погасить зелёную лампу.")
	await think("Пахнет табаком и старой бумагой. Обычная жизнь обычного человека.")
	if Game.level.has_meta("watch"):
		await think("Внизу бормочет радио. Сторож. Но шаги на лестнице — значит, обход он всё-таки делает.")
		UI.hint("Сторож обходит контору с фонарём. Прячься за шкафами и стеллажами, пока он здесь: луч не видит сквозь мебель.")
		get_tree().create_timer(9.0, false).timeout.connect(func(): UI.hint(""))


func _c2_drawer() -> void:
	var lv := Game.level
	var w: Watchman = lv.get_meta("watch") if lv.has_meta("watch") else null
	if w != null and w.in_room():
		await think("Не сейчас. Он здесь.")
		return
	if not Game.flags.get("drawer_open", false):
		if not Game.flags.get("drawer_seen", false):
			Game.flags["drawer_seen"] = true
			await think("Ящик заперт. В кармане отмычки — Патрон подумал и об этом. Он обо всём думает заранее.")
		UI.hide_dialog()
		var r: Dictionary = await Game.mini.lockpick(1.0)
		if not r.ok:
			if r.get("reason", "") == "noise":
				await think("Скрип. Внизу смолкает радио. Шаги на лестнице.")
				if w != null:
					w.alert(Vector3(-0.3, 0, -0.3))
			elif r.get("reason", "") == "picks":
				await think("Последняя отмычка сломалась. В кармане есть ещё — но руки дрожат.")
			return
		Game.flags["drawer_open"] = true
		if w != null and w.in_room():
			await think("Ящик открыт. Но он здесь — нужно переждать.")
			return
	var c: int = await choose(["Положить папку и уйти.", "Сначала заглянуть в папку."])
	if c == 1:
		Au.sfx("paper")
		await think("Счета. Расписки. Подпись Громова — на каждом листе.")
		await think("Бумага пахнет свежей краской. Этим документам не больше двух дней.")
		await think("Громов ничего этого не подписывал.")
		guilt += 1
	Au.sfx("locker")
	Game.inv.remove("folder")
	await think("Ящик закрывается с тихим щелчком. Как крышка.")
	await think("Вот и всё. Десять секунд. Я думал, будет труднее.")
	if w != null:
		w.stop()
		w.hm.visible = false
	advance()


## Сторож увидел героя.
func _watch_caught() -> void:
	var lv := Game.level
	var w: Watchman = lv.get_meta("watch")
	if w == null or Game.busy:
		return
	Game.busy = true
	UI.set_prompt("")
	UI.cine(true)
	Game.focus_two(Game.player.global_position, w.hm.global_position)
	Game.player.face_pos(w.hm.global_position)
	await say("watchman", "Стоять! Ты кто такой? Как сюда попал?")
	var opts: Array = ["Соврать: я от Громова.", "Оттолкнуть его и пробиться."]
	if Game.inv.has("money"):
		opts.push_front("Сунуть ему денег.")
	var c: int = await choose(opts)
	var pick: String = opts[c]
	if pick.begins_with("Сунуть"):
		await me("Ты меня не видел. Держи.")
		Game.inv.remove("money")
		await say("watchman", "...Я ничего не видел. И радио у меня громкое.")
		Game.flags["bribed_watchman"] = true
		w.stop()
		w.hm.walk_to(w.door, 1.4)
	else:
		if pick.begins_with("Соврать"):
			await me("Громов просил забрать бумаги. Срочно.")
			await say("watchman", "Громов ключ от кабинета никому не даёт. Даже жене. А ну иди сюда.")
		UI.hide_dialog()
		w.hm.pose = "fight"
		var res: Dictionary = await Game.qte.run(Game.player.human, w.hm, w.hm, QTE.WATCHMAN, ["Силы", "Сторож"])
		var hero: Human = Game.player.human
		if res.win:
			hero.release()
			hero.pose = "stand"
			await think("Он падает и затихает. Дышит. Полежит до утра — и решит, что ему приснилось.")
			guilt += 1
			w.stop()
		else:
			await say("watchman", "Вон! Вон отсюда, пока я полицию не вызвал!")
			hero.play("get_up")
			await Game.wait(1.5)
			hero.release()
			hero.pose = "stand"
			Game.player.teleport(lv.spawn, lv.spawn_rot)
			await think("Он выталкивает меня за дверь и уходит вниз. Через минуту радио снова бормочет. Попробую ещё раз — тише.")
			w.hm.release()
			w.hm.pose = "stand"
			w.hm.visible = false
			w.meter = 0.0
			w.state = "away"
			w.running = true
			w.set("_timer", 12.0)
	UI.hide_dialog()
	UI.cine(false)
	Game.focus_clear()
	Game.busy = false
	Game.refresh_objective()


func _c2_shop() -> void:
	var lv := Game.level
	await think("Типография. Станок стучит, как большое уставшее сердце.")
	if not Game.flags.get("guards_done", false) and lv.npcs.has("guard1"):
		var g1 := npc("guard1")
		Game.focus_two(Game.player.global_position, g1.global_position)
		await say("guard", "Стой. Закрыто.")
		await me("Я к Семёнову. По делу.")
		await say("guard", "Знаем мы ваши дела. От Патрона, да? Хозяин сказал — никого не пускать.")
		await say("guard2", "Шёл бы ты, парень. По-хорошему.")
		var gopts: Array = ["Отойдите. Я всё равно пройду.", "Мне нужно пять минут. Пропустите."]
		if Game.inv.has("money"):
			gopts.append("Сунуть им денег.")
		var c: int = await choose(gopts)
		var bribed := false
		if c == 0:
			await me("Отойдите. Я всё равно пройду.")
			await say("guard", "Ну, попробуй.")
		elif c == 1:
			await me("Мне нужно пять минут. Пропустите.")
			await say("guard", "Пять минут — и типографии нет. Знаем. Разворачивайся.")
		else:
			await me("Пять минут. Вам — на табак, мне — на разговор.")
			Game.inv.remove("money")
			await say("guard", "Деньги Патрона, да? Пахнут так же, как он. Ладно. Пять минут — и чтоб духу твоего тут не было.")
			guilt += 1
			bribed = true
		UI.hide_dialog()
		var won: bool = true
		if not bribed:
			npc("guard1").pose = "fight"
			npc("guard2").pose = "fight"
			won = await _pair_fight(lv, "guard", QTE.GUARDS, "Охрана")
		Game.flags["guards_done"] = true
		var hero: Human = Game.player.human
		if bribed:
			_pair_aside(lv, "guard")
			await think("Они отходят, не глядя на меня. Деньги решают быстрее кулаков. И гаже.")
		elif won:
			hero.release()
			hero.pose = "stand"
			npc("guard1").play("get_up")
			await Game.wait(1.3)
			await say("guard2", "Ладно, ладно! Проходи. Только старика не трогай.")
			_pair_aside(lv, "guard")
			await think("Они расступаются. Станок не останавливается ни на секунду.")
		else:
			await say("semyonov", "Хватит! Пустите его. Пусть скажет, зачем пришёл.")
			_pair_aside(lv, "guard")
			hero.play("get_up")
			await Game.wait(1.5)
			hero.release()
			hero.pose = "stand"
			await think("Старик сам велел меня впустить. Это хуже, чем если бы не пустили.")
		Game.focus_clear()
	await think("Старик в фартуке даже не поднимает головы.")


func _c2_semyonov() -> void:
	var lv := Game.level
	var sem := npc("semyonov")
	await say("semyonov", "Закрыто. Приходите завтра.")
	await me("Я от Патрона.")
	await say("semyonov", "Я его не звал.")
	await me("Он просил передать вот это. Нужна ваша подпись.")
	await say("semyonov", "Тридцать лет. Тридцать лет я кормил этим станком семью. Вы хоть знаете, что в этой бумаге?")
	var c: int = await choose(["Просто подпишите. Так будет проще.", "Мне жаль. Но выбора у вас нет.", "Подписывайте. Или придут другие."])
	if c == 0:
		await me("Просто подпишите. Так будет проще для всех.")
		await say("semyonov", "Проще. Да. Вам — проще.")
	elif c == 1:
		await me("Мне жаль. Правда. Но выбора у вас нет.")
		await say("semyonov", "Жаль ему. Ты себя пожалей, сынок.")
	else:
		await me("Подписывайте. Или вместо меня придут другие. Они разговаривать не станут.")
		await say("semyonov", "Вот оно что. А ты, значит, добрый.")
		guilt += 1
	await say("semyonov", "У тебя руки рабочего человека. Я такие узнаю. Как же ты к нему попал?")
	await think("Я не отвечаю. Мне нечего ответить.")
	sem.pose = "write"
	Au.sfx("pen")
	await think("Перо скребёт по бумаге. Каждая буква его фамилии — как гвоздь.")
	sem.pose = "stand"
	Au.sfx("paper")
	await say("semyonov", "На. И передай ему: пусть подавится.")
	Game.inv.replace("contract", "contract_signed")
	lv.updaters.clear()
	var wd: Dictionary = Game.W()
	Au.set_scene("quiet", wd.rain, true, wd.wind)
	await think("Станок за моей спиной останавливается. В тишине слышно только дождь.")
	advance()


func _c2_report() -> void:
	await say("patron", "Громов и Семёнов. За один вечер. Вы быстро учитесь.")
	Au.sfx("paper")
	Game.inv.remove("contract_signed")
	Game.inv.add("money")
	await say("patron", "Это вам. Больше, чем вы зарабатывали за полгода.")
	await think("Деньги тяжелее, чем я думал. Или это я стал легче.")
	await me("Что будет с Громовым?")
	await say("patron", "То, что бывает с людьми, у которых в столе находят такие бумаги.")
	await me("А со стариком?")
	await say("patron", "Он свободен. Теперь ему не о чем беспокоиться. Совсем не о чем.")
	await me("Вы говорили — мы обсудим, как мне подняться.")
	await say("patron", "Сначала привыкните к высоте. От неё с непривычки кружится голова.")
	advance()


func _c2_end() -> void:
	await think("Я принёс домой деньги и тишину. Тишина громче.")
	await think("Лампа горит тусклее, чем вчера. Или мне кажется.")
	await think("Он не подавится, старик. Такие не давятся.")
	await end_chapter()


# =====================================================================
# ГЛАВА 3 — У ВСЕГО ЕСТЬ ЦЕНА
# =====================================================================

func _c3_intro() -> void:
	await think("Дождь идёт третью неделю. Я перестал включать свет — в темноте комната выглядит честнее.")
	await think("На столе — записка. Её подсунули под дверь, пока я спал.")


func _c3_note() -> void:
	await Game.inspector.open("note3")
	Game.inv.add("note3")
	Au.sfx("paper")
	await think("«Завтра. Мой офис. Сорок второй этаж. Работа для человека, который не задаёт вопросов».")
	await think("Вместо подписи — одна буква. Ему достаточно одной буквы.")
	advance()


func _c3_tower() -> void:
	await think("Сорок второй этаж. Молнии освещают кабинет, как вспышки фотографа.")
	await think("На стене — карта города. В неё воткнуты красные флажки. Много флажков.")


func _c3_brief() -> void:
	await say("patron", "Рейнер. Слышали это имя?")
	await me("Он строит приют. Для детей с Верфи.")
	await say("patron", "Приют, больницу, школу. Благотворитель. Ненавижу благотворителей — они скупают совесть оптом и сбивают цену.")
	await say("patron", "Приют стоит на земле, которая нужна мне. Рейнер землю не продаст. Значит, Рейнер должен перестать ею владеть.")
	await me("Что нужно сделать?")
	await say("patron", "Вот счета. По ним выходит, что фонд годами переводил деньги самому себе. Положите их в его сейф. Утром придёт проверка.")
	var c: int = await choose(["Но там же дети.", "Он это заслужил?"])
	if c == 0:
		await me("Но там же дети.")
		await say("patron", "Дети вырастут. И половина придёт работать ко мне. Я даю людям будущее, а не суп.")
	else:
		await me("Он это заслужил?")
		await say("patron", "Заслужил? Странное слово. Его придумали те, кому ничего не досталось.")
	await say("patron", "Сейф не заперт. Он никогда его не запирает. Говорит — от своих прятать нечего.")
	Au.sfx("paper")
	Game.inv.add("accounts")
	await think("Папка такая же лёгкая, как первая. Я начинаю ненавидеть лёгкие вещи.")
	advance()


func _c3_reiner() -> void:
	await think("Тёплый свет. Пахнет чаем и клеем. На стене — детские рисунки: дом с трубой, солнце с лучами-палочками.")
	await think("Он ещё здесь. Этого не должно было быть.")


func _c3_talk() -> void:
	var lv := Game.level
	var rn := npc("reiner")
	await say("reiner", "О! Вы ко мне? В такой-то ливень. Проходите, проходите.")
	await me("Я... из банка. Сверка документов. Простите, что так поздно.")
	await say("reiner", "Какое поздно, я всё равно сижу над сметой. Новый корпус, сорок коек. К сентябрю успеем, если не подведут с кровлей.")
	await say("reiner", "Да вы же промокли до нитки. Садитесь. Я принесу чаю — у нас хороший, с чабрецом.")
	var c: int = await choose(["Спасибо.", "Не стоит беспокоиться."])
	if c == 0:
		await me("Спасибо.")
	else:
		await me("Не стоит беспокоиться.")
		await say("reiner", "Беспокоиться — моя работа. Сидите.")
	UI.hide_dialog()
	rn.pose = "stand"
	Game.focus_on(Vector3(1.5, 1.2, -0.5), 8.0, 0.45)
	await _walk_chain(rn, [Vector3(1.3, 0, -2.25), Vector3(1.7, 0, 0.2), Vector3(4.3, 0, 2.3)], 2.3)
	Au.sfx("door")
	rn.visible = false
	lv.remove_inter("reiner")
	Game.focus_clear()
	await think("Он выходит. Просто выходит и оставляет меня одного. С незапертым сейфом.")
	advance()


func _c3_safe() -> void:
	var lv := Game.level
	var rn := npc("reiner")
	if not Game.flags.get("safe_open", false):
		if not Game.flags.get("safe_seen", false):
			Game.flags["safe_seen"] = true
			await think("Заперт. Сегодня — заперт. Наверное, после звонка из «банка».")
			await think("Три числа. От своих прятать нечего, говорил Патрон. Значит, код — что-то своё. Что-то, чем он живёт.")
		UI.hide_dialog()
		var r: Dictionary = await Game.mini.safe([1, 9, 40])
		if not r.ok:
			if not Game.flags.get("clue_code", false):
				await think("Не помню. Может, ответ где-то здесь, на стенах.")
			return
		Game.flags["safe_open"] = true
		await think("Первое. Девятое. Сорок. Первое сентября и сорок коек. Он запирает сейф своим будущим.")
	var c: int = await choose(["Положить бумаги в сейф.", "Забрать бумаги и уйти."])
	if c == 1:
		await think("Я стою. Бумаги жгут руку. Можно ведь просто уйти.")
		await think("А потом? Патрон ничего не забывает. А мне некуда возвращаться — разве что за тот столик, где меня не замечали.")
	else:
		await think("Руки делают всё сами. Быстро. Аккуратно. Я стал хорошо это уметь.")
		guilt += 1
	await think("На последнем листе счетов нет подписи. Образец — на смете, прямо на его столе.")
	UI.hide_dialog()
	var fr: Dictionary = await Game.mini.forge()
	var score: float = fr.get("score", 0.5) if fr.ok else 0.3
	Game.flags["forgery"] = score
	if score >= 0.6:
		await think("Похоже. Слишком похоже. Я и не знал, что умею так.")
	else:
		await think("Криво. Но кто станет вглядываться в подпись благотворителя?")
	guilt += 1
	Au.sfx("locker")
	await think("Между папками — детский рисунок. Человечек держит за руки пятерых поменьше. Печатными буквами: «дядя Рейнер».")
	Au.sfx("paper")
	Game.inv.remove("accounts")
	await think("Я кладу счета поверх рисунка и закрываю дверцу.")
	UI.hide_dialog()
	Au.sfx("door")
	if rn != null and is_instance_valid(rn):
		rn.visible = true
		rn.position = Vector3(4.3, 0, 2.3)
		rn.watch = Game.player
		Game.focus_on(Vector3(3.0, 1.2, -0.5), 7.5, 0.4)
		await rn.walk_to(Vector3(3.0, 0, -1.2), 2.0)
		rn.face_pos(Game.player.global_position)
		Game.player.face_pos(rn.global_position)
		Game.focus_two(Game.player.global_position, rn.global_position)
	await say("reiner", "Вот, горячий. Осторожно, не обожгитесь. А вы... вы уже уходите?")
	await me("Да. Я всё проверил. Всё в порядке.")
	await say("reiner", "Ну и славно. Приходите в сентябре — мы открываем двери. Дети будут петь.")
	await think("Он смотрит мне вслед. Я чувствую это спиной. Я не оборачиваюсь.")
	advance()


func _c3_report() -> void:
	await say("patron", "Утром у него были гости. К обеду — наручники. К вечеру фонд опечатают.")
	if float(Game.flags.get("forgery", 0.5)) >= 0.6:
		await say("patron", "Подпись на последнем листе — ваша работа? Эксперты ахнули: как настоящая. У вас талант.")
	else:
		await say("patron", "Подпись кривовата. Ничего — эксперты у меня свои.")
	await think("Он говорит по телефону и со мной одновременно. Я для него — одно из двух дел.")
	await me("А приют?")
	await say("patron", "Какой приют? Там будет порт. Люди получат работу. В газетах напишут, что я спас район.")
	await me("Вы обещали, что мы поговорим.")
	await say("patron", "Разумеется. Ещё пара дел — и поговорим.")
	Game.strike(1.2)
	await think("«Ещё пара дел». Он говорит это в третий раз. Теми же словами. С той же улыбкой.")
	await think("Он никогда не собирался. Я понимаю это так ясно, будто в комнате включили свет.")
	advance()


func _c3_end() -> void:
	await think("В сентябре дети должны были петь.")
	await think("Я лежу в одежде. Мне кажется, если её снять — под ней никого не окажется.")
	await end_chapter()


# =====================================================================
# ГЛАВА 4 — ПУСТОЙ ТРОН
# =====================================================================

func _c4_intro() -> void:
	if Game.args.has("board"):          # --ch=4 --board --act=table: сразу к доске улик
		return
	await think("Гроза не кончается. В комнате почти ничего не осталось. Я не помню, продал я это или просто перестал замечать.")
	await think("На столе — ещё одна записка.")


func _c4_note() -> void:
	if Game.args.has("board"):
		Game.inv.add("note4")
	else:
		await Game.inspector.open("note4")
		Game.inv.add("note4")
		Au.sfx("paper")
		await think("«Особняк. Сегодня. Последнее дело — и вы наверху».")
		await think("Наверху. Раньше от этого слова теплело в груди.")
		await think("Прежде чем ехать, я раскладываю на столе всё, что видел за эти месяцы. Что-то не даёт мне покоя.")
	UI.hide_dialog()
	var res: Dictionary = await Game.board.run(_board_cards(), BOARD_PAIRS, _board_thought)
	Game.flags["deduced"] = res.deduced
	if not res.deduced:
		await think("Нет. Не складывается. Или я не хочу, чтобы складывалось.")
	advance()


## Доска улик: карточки (есть ли улика — по флагам осмотра) и верные пары.
const BOARD_PAIRS := [
	{"a": "key", "b": "envelope", "title": "Поручение готовили до того, как я встал."},
	{"a": "bottle", "b": "poster", "title": "Громилы — безработные актёры. Им заплатили."},
	{"a": "gent", "b": "photo", "title": "Он делал так и раньше. «Фазан» — его ловушка."},
]


func _board_cards() -> Array:
	var f: Dictionary = Game.flags
	return [
		{"id": "key", "title": "Бирка ключа", "text": "Ячейку оплатили 11 мая — за день до драки.", "have": f.get("clue_key", false)},
		{"id": "bottle", "title": "Бутылка громилы", "text": "«Ребятам — за работу». Почерк счетовода.", "have": f.get("clue_bottle", false)},
		{"id": "gent", "title": "Старик с газетой", "text": "«Опять. Каждый месяц одно и то же».", "have": f.get("clue_gent", false)},
		{"id": "envelope", "title": "Конверт с вокзала", "text": "Ключ лежал у Патрона в кармане. Поручение уже ждало.", "have": true},
		{"id": "poster", "title": "Афиша театра «Луч»", "text": "Двое актёров. Лица знакомые.", "have": f.get("clue_poster", false)},
		{"id": "photo", "title": "Фото у Громова", "text": "«После „Фазана“. Наш первый».", "have": f.get("clue_photo", false)},
	]


func _board_thought(i: int) -> void:
	match i:
		0:
			await think("Ключ лежал у него в кармане ещё до драки. Поручение ждало того, кто встанет.")
		1:
			await think("Афиша. Бутылка. Два безработных актёра — и кто-то им заплатил.")
		2:
			await think("«Опять», — сказал старик. «Наш первый», — написано на фото. Я у него не первый.")
		_:
			await think("Драка была спектаклем. А я — единственный зритель, который поверил.")
			await think("Меня выбрали заранее. Как выбирают костюм.")
			if Game.flags.get("mom_letter", false):
				await think("Мама писала: не лезь туда, где тебе не рады. Она поняла это раньше меня.")


func _c4_mansion() -> void:
	await think("Особняк на холме. Дождь бьёт в окна так, что за стеклом нет ничего. Только отражение огня.")


func _c4_brief() -> void:
	var lv := Game.level
	await say("patron", "Последнее дело. После него — клуб «Вершина». Приглашение уже печатают. С золотым обрезом.")
	await me("Кто?")
	await say("patron", "Марк Вольский. Когда-то он делал для меня то же, что и вы. Потом стал сентиментален. Теперь он слишком много помнит.")
	await say("patron", "Он на старой пристани. Седьмой причал. Он всегда там, когда дождь.")
	await me("Что я должен сделать?")
	await say("patron", "Избавьте меня от него.")
	Game.strike(1.3)
	await think("На столике у камина лежит пистолет. Он лежал там с самого начала. Я просто не хотел его видеть.")
	var c: int = await choose(["Я не убийца.", "Молча взять пистолет."])
	if c == 0:
		await me("Я не убийца.")
		await say("patron", "Пока нет. Но вы и курьером не были. И взломщиком. Человек — существо гибкое.")
	else:
		await think("Я молчу. Он кивает — так кивают официанту, который правильно понял заказ.")
		guilt += 1
	Au.sfx("bolt", -8.0)
	if lv.has_meta("gun_prop"):
		(lv.get_meta("gun_prop") as Node3D).visible = false
	await Game.inspector.open("pistol")
	Game.inv.add("pistol")
	await think("Он тяжёлый и холодный. Первая тяжёлая вещь, которую дал мне Патрон.")
	advance()


func _c4_pier() -> void:
	var lv := Game.level
	await think("Седьмой причал. Доски скользкие, вода чёрная. Город на том берегу — как чужая жизнь за стеклом.")
	if not Game.flags.get("pier_done", false) and lv.npcs.has("fisher1"):
		var f1 := npc("fisher1")
		Game.focus_two(Game.player.global_position, f1.global_position)
		await say("fisher", "Куда собрался, мил человек? Седьмой причал — наш.")
		await me("Мне нужен Марк.")
		await say("fisher2", "Марку никто не нужен. А тем, кто приезжает на таких машинах, — тем более.")
		await say("fisher", "Он нас в голодную зиму кормил. Сети нам чинил, лодки. Не пустим.")
		var fopts: Array = ["Мне нужно с ним поговорить.", "Отойдите. Не хочу никого бить."]
		if Game.inv.has("money"):
			fopts.append("Предложить денег.")
		var c: int = await choose(fopts)
		if c == 0:
			await me("Мне нужно с ним поговорить.")
			await say("fisher2", "Поговорить. Последний, кто к нему так ехал, двенадцать лет назад, разговаривать не стал.")
		elif c == 2:
			await me("Здесь хватит на новую лодку. Просто отойдите.")
			await say("fisher", "Убери. Нам его деньги не нужны. И твои — тоже.")
			await think("Деньги здесь не работают. Впервые за долгое время.")
		else:
			await me("Отойдите. Не хочу никого бить.")
			await say("fisher", "А придётся.")
		UI.hide_dialog()
		npc("fisher1").pose = "fight"
		npc("fisher2").pose = "fight"
		var won: bool = await _pair_fight(lv, "fisher", QTE.FISHERMEN, "Рыбаки")
		Game.flags["pier_done"] = true
		var hero: Human = Game.player.human
		if won:
			hero.release()
			hero.pose = "stand"
			npc("fisher1").play("get_up")
			await Game.wait(1.3)
			await say("fisher2", "Чёрт с тобой. Только знай: тронешь старика — с причала не уйдёшь.")
			_pair_aside(lv, "fisher")
			await think("Они расступаются. И смотрят мне в спину до самого конца пристани.")
		else:
			await say("marc", "Пустите его, ребята. Это ко мне. Я давно его жду.")
			_pair_aside(lv, "fisher")
			hero.play("get_up")
			await Game.wait(1.5)
			hero.release()
			hero.pose = "stand"
			await think("Старик сам позвал меня. Это хуже всего.")
		Game.focus_clear()
	await think("В конце пристани кто-то сидит. С удочкой. В такую погоду.")


func _c4_marc() -> void:
	var lv := Game.level
	var marc := npc("marc")
	var pl := Game.player
	await say("marc", "Подходи, не стой. Я не стреляю. Давно уже не стреляю.")
	await me("Вы Марк?")
	await say("marc", "Был. Теперь — рыбак. Хотя рыбы здесь нет с тех пор, как он построил завод выше по течению.")
	await say("marc", "Я знаю, зачем ты пришёл. Он дал тебе пистолет. Мне он дал точно такой же. Двенадцать лет назад.")
	var knows: bool = Game.flags.get("deduced", false)
	if knows:
		await me("Я знаю про «Фазан». Драка была спектаклем. Двое актёров и бутылка вина.")
		Game.shake(0.08)
		await say("marc", "Сам догадался? Надо же. Я понял это только через пять лет.")
		await say("marc", "Значит, ты ещё не совсем его. Таких он и боится больше всего.")
	else:
		await me("Что?")
		await say("marc", "«Золотой фазан». Солнечный день. Двое громил пристают к седому господину. Весь зал молчит — и только один дурак встаёт.")
		Game.shake(0.12)
		await think("Доски уходят из-под ног.")
		await me("Драка... была подстроена?")
		await say("marc", "Два безработных актёра и бутылка вина. Он так ищет людей. Тех, кто встанет. Таких вести легче всего — они ведь уверены, что хорошие.")
		await think("Тот день. То солнце. То тепло в груди. Всё это стоило ему бутылки вина.")
	await say("marc", "Нет никакой вершины, парень. Есть тот, кто стоит чуть выше и держит тебя за ворот. А над ним — тот, кто держит его. И так без конца.")
	await say("marc", "Ну. Решай. Не выстрелишь ты — он пришлёт следующего. Следующий разговаривать не станет.")
	pl.human.show_gun(true)
	pl.human.pose = "aim"
	Au.sfx("bolt", -4.0)
	Game.focus_on((pl.global_position + marc.global_position) / 2.0 + Vector3(0, 1.3, 0), 4.6, 0.12)
	var mopts: Array = ["Выстрелить.", "Опустить пистолет."]
	if knows:
		mopts.append("Уехать вместе. Сегодня.")
		mopts.append("Предложить объединиться и убрать верхушку.")
	var c: int = await choose(mopts)
	UI.hide_dialog()
	if c == 3:
		await _r_unite(lv, marc)
		return
	if c == 2:
		pl.human.show_gun(false)
		pl.human.pose = "stand"
		await me("Уезжайте. Сегодня. Я скажу ему, что всё сделано.")
		await say("marc", "А ты?")
		await me("А я вернусь. Хочу посмотреть, что там, наверху. Своими глазами.")
		await say("marc", "Лодка у седьмого причала. Удочку оставлю — пусть думает, что я на дне.")
		await say("fisher", "Марк, ты что, уходишь? С ним?")
		await say("marc", "Ухожу, ребята. Сети теперь ваши. Не поминайте лихом.")
		UI.hide_dialog()
		await UI.fade(true, 1.2)
		await think("Лодка уходит без огней. Рыбаки молча стоят на причале, пока она не скрывается в дожде.")
		await think("Я впервые за эти месяцы сделал что-то сам. Не по записке.")
		Game.flags["marc_saved"] = true
		guilt = maxi(0, guilt - 1)
	elif c == 0:
		Game.flags["shot"] = true
		guilt += 2
		await Game.wait(0.5)
		UI.fade_rect.color.a = 1.0
		Au.sfx("gunshot")
		Game.strike(1.5)
		await Game.wait(2.2)
		await think("Выстрел. Гром. Что-то тяжёлое падает в воду.")
		_fishers_flee(lv)
		await say("fisher", "Марк! Он Марка убил! Бежим!")
		await think("Рыбаки бросают сети и бегут к берегу. Никто не оглядывается. Никто не пытается меня остановить.")
		await think("Руки не дрожали. Вот что страшнее всего.")
	else:
		pl.human.pose = "stand"
		await say("marc", "Так я и думал. Ты ещё не до конца его.")
		await say("marc", "Дай сюда. И иди. Скажи ему — сделано. Он не станет проверять. Он никогда не проверяет.")
		UI.hide_dialog()
		await UI.fade(true, 1.2)
		Game.inv.remove("pistol")
		await think("Я отдаю пистолет и иду к берегу. Не оборачиваюсь.")
		UI.hide_dialog()
		await Game.wait(1.0)
		Au.sfx("gunshot", -5.0)
		await Game.wait(2.0)
		await think("За спиной — выстрел. Один. Потом только дождь.")
		_fishers_flee(lv)
		await say("fisher2", "Это он! Это из-за него! Уходим, пока он и нас не...")
		await think("Мимо меня бегут рыбаки. Шарахаются в стороны, будто я сам и стрелял.")
		await think("Я так и не обернулся. Вот что страшнее всего.")
	UI.hide_dialog()
	pl.human.show_gun(false)
	pl.human.pose = "stand"
	lv.remove_npc("marc")
	for id in ["fisher1", "fisher2"]:          # к рассвету на пристани никого
		if lv.npcs.has(id):
			lv.remove_npc(id)
	pl.teleport(Vector3(0, 0, -9.5), 0.0)
	Game.focus_on(Vector3(0, 0.8, -13.2), 6.0, 0.3, 0.3)
	await Game.wait(0.4)
	await UI.fade(false, 2.0)
	await think("На краю пристани остались фонарь и удочка.")
	advance()


func _c4_report() -> void:
	await say("patron", "Сделано?")
	await me("Сделано.")
	await say("patron", "Я не сомневался. Вот, держите. Вы это заслужили.")
	Au.sfx("paper")
	Game.inv.add("invite")
	await think("Плотный картон, золотой обрез. Клуб «Вершина», приём в субботу. Моё имя напечатано без ошибок.")
	await say("patron", "Знаете, Марк тоже был хорош. Но ему всё казалось, что он лучше меня. А вам ведь так не кажется?")
	var c: int = await choose(["Нет.", "Промолчать."])
	if c == 0:
		await me("Нет.")
		await say("patron", "Вот поэтому вы и наверху.")
	else:
		await think("Я молчу.")
		await say("patron", "Молчание. Самый дорогой товар в этом городе. Вы научились.")
	await think("Я получил всё, чего хотел. Стою у камина, в руках приглашение — и не чувствую ничего. Совсем ничего.")
	advance()


func _c4_end() -> void:
	if Game.flags.get("marc_saved", false):
		await think("Где-то по реке плывёт лодка без огней. Хоть одно дело я сделал правильно.")
	await think("Я кладу приглашение на голый матрас. Это единственная красивая вещь в комнате.")
	await think("Говорят, наверху не слышно, как идёт дождь.")
	await end_chapter()


# =====================================================================
# ГЛАВА 5 — НА ВЕРШИНЕ
# =====================================================================

func _c5_intro() -> void:
	await think("Новая квартира. Он прислал ключи с курьером. Мрамор, стекло, рояль, на котором некому играть.")
	await think("Дождь кончился. Город внизу тихий и чистый. Как после уборки.")


func _c5_invite() -> void:
	await Game.inspector.open("invite")
	Game.inv.add("invite")
	Au.sfx("paper")
	await think("«Клуб „Вершина“ имеет честь принять вас в число своих членов. Сегодня. Маска обязательна лишь для тех, кому ещё есть что скрывать».")
	await think("Смокинг сидит безупречно. Его шили по меркам, которых я никому не давал.")
	advance()


func _c5_mansion() -> void:
	await think("Музыка. Свет. Сотня человек — и ни одного лица. Только белые маски.")
	await think("Они расступаются передо мной. Вежливо. Как перед своим.")


func _c5_patron() -> void:
	await say("patron", "А вот и вы. Добро пожаловать наверх.")
	await me("Они все в масках.")
	await say("patron", "Привычка. Здесь не принято смотреть друг другу в лицо. Вы это оцените.")
	await say("patron", "Вот она, вершина, мой мальчик. Вы столько сюда шли. Ну, как вам здешний воздух?")
	var c: int = await choose(["Здесь нечем дышать.", "Я ничего не чувствую."])
	if c == 0:
		await me("Здесь нечем дышать.")
		await say("patron", "Привыкнете. Все привыкают.")
	else:
		await me("Я ничего не чувствую.")
		await say("patron", "Значит, вы наконец один из нас.")
	await say("patron", "В кабинете вас ждут. Небольшая формальность — совет хочет вас принять. Идите. Дверь слева.")
	advance()


func _c5_door() -> void:
	await think("Дверь кабинета. Тяжёлая, тёмная. За спиной стихает музыка.")
	advance()
	await Game.travel("cabinet")


func _c5_cabinet() -> void:
	Au.silence_all()
	await think("Тихо. После зала — так тихо, что слышно собственное сердце.")
	await say("voices", "Мы принимаем вас.")
	await think("Голоса за дверью. Много голосов. Они говорят хором, без выражения.")
	await think("Дверь за моей спиной закрылась. Я не слышал, как.")


func _c5_final() -> void:
	var lv := Game.level
	Game.focus_on(Vector3(0.0, 0.95, -1.0), 3.4, 0.5, 0.0)
	await think("На столе под лампой — три предмета. Папироса. Зажигалка. Пистолет.")
	await think("Я знаю, что это за формальность. Знаю, для чего здесь каждая из этих вещей.")
	await think("Семёнов. Громов. Рейнер и его сентябрь. Марк. И тот человек в ресторане, который однажды встал.")
	await say("voices", "Мы принимаем вас.")
	await think("Я беру папиросу. Потом зажигалку. Потом — пистолет.")
	await think("И долго смотрю на них.")
	UI.hide_dialog()
	finished = true
	Game.refresh_objective()
	Game.focus_on(Vector3(0.0, 0.9, -1.0), 2.2, 0.62, 0.0)
	await Game.wait(3.2)
	await UI.fade(true, 2.6)
	Au.silence_all(true)
	await Game.wait(1.6)
	Au.sfx("lighter", 2.0)
	await Game.wait(2.8)
	Au.sfx("bolt", 3.0)
	await Game.wait(4.0)
	await UI.card("На вершине", "Конец", 4.0)
	Au.music("credits", 0.9)
	await UI.card("", "Он закурил — или нет.\nЭтого не знает никто. Даже те, кто его принял.", 5.0)
	await UI.card("", "Музыка: Kevin MacLeod (incompetech.com)\nлицензия Creative Commons BY 4.0\n\nЗвуки: Joseph Sardin, BigSoundBank.com", 5.0)
	await UI.card("Спасибо за игру", "", 3.0)
	Game.finish_game()


# =====================================================================
# ВЕТКА «МЕСТЬ» (глава 4 после догадки + глава 5)
# =====================================================================

## У Марка: герой предлагает не бежать, а ударить первыми — вместе со всеми, кого подставил Патрон.
func _r_unite(lv: Level, marc: Human) -> void:
	var pl := Game.player
	pl.human.show_gun(false)
	pl.human.pose = "stand"
	await me("Не уезжайте. Он делает это двенадцать лет. С вами, со мной, с Громовым, с Семёновым, с Рейнером. Хватит.")
	await say("marc", "Ты предлагаешь войну? Нас двое, парень. Старик с удочкой и курьер с чужим пистолетом.")
	await me("Нас больше. Каждый, кого он сломал. Он сам собрал нам армию — просто не знает об этом.")
	marc.pose = "stand"
	await Game.wait(0.6)
	if lv.npcs.has("fisher1"):
		Game.focus_two(Game.player.global_position, npc("fisher1").global_position)
	await say("fisher", "Марк, мы с тобой. Он завод поставил выше по реке — у нас рыба ушла. Мы ему тоже кое-что должны.")
	await say("fisher2", "Нас на причале двенадцать. Лодки есть, руки есть. Скажи только, куда грести.")
	Game.focus_two(Game.player.global_position, marc.global_position)
	await say("marc", "Двенадцать лет я ждал, что кто-нибудь это скажет. Думал — не доживу.")
	await say("marc", "Ладно. Тогда слушай. Оружие — моя забота. На Верфи у меня старый склад, ящики ещё с войны.")
	await say("marc", "Твоя забота — люди. Рейнер сидит в Центральном участке. Там служит полковник Зубов — я когда-то вытащил его из реки. Он мне должен.")
	await say("marc", "Зубов отпустит кого угодно, если платит не он. Деньги у тебя есть?")
	if Game.inv.has("money"):
		await me("Деньги Патрона. Пусть хоть раз пойдут на дело.")
	else:
		await me("Нет. Всё ушло.")
		await say("marc", "Держи. Мои за двенадцать лет. На рыбе не разбогатеешь, но на полковника хватит.")
		Game.inv.add("money")
	await say("marc", "Потом — Семёнов. Живёт над своей бывшей типографией, на Мельничной. Упрямый, как его станок. Попробуй.")
	await me("А Патрон?")
	await say("marc", "Скажешь ему: сделано. Он не проверяет. Он даст тебе приглашение наверх — и мы войдём туда вместе.")
	UI.hide_dialog()
	Game.flags["revenge"] = true
	rebuild_chapters()
	await UI.fade(true, 1.2)
	await think("Марк уходит к лодке — в сторону Верфи. Рыбаки сворачивают сети. Впервые за эти месяцы у меня есть план, который писал не он.")
	lv.remove_npc("marc")
	pl.teleport(Vector3(0, 0, 8.5), PI)
	Game.focus_clear()
	await Game.wait(0.4)
	await UI.fade(false, 1.4)
	advance()


func _r_police() -> void:
	await think("Центральный участок. Пахнет мокрыми шинелями и дешёвым табаком.")
	var d := npc("duty")
	if d != null:
		Game.focus_two(Game.player.global_position, d.global_position)
	await say("duty", "Приём граждан окончен. Приходите утром.")
	await me("Я к полковнику Зубову. От Марка Вольского.")
	await say("duty", "От Вольского? Его же... Ладно. Проходите, полковник у себя. Только недолго.")


func _r_colonel() -> void:
	await say("colonel", "Вольский. Я думал, его давно нет. Двенадцать лет ни слуху.")
	await me("Он жив. И просит вернуть долг.")
	await say("colonel", "Долг. Он вытащил меня из реки, когда меня туда сбросили. Я помню. Чего он хочет?")
	await me("Рейнера. Из фонда на Верфи.")
	await say("colonel", "Рейнер — дело Патрона. Бумаги, подпись, эксперты. Таких не отпускают.")
	await me("Бумаги поддельные. Я знаю точно. Я сам положил их в его сейф.")
	Game.shake(0.06)
	await say("colonel", "Вы понимаете, что сейчас сказали? В полицейском участке. Полковнику.")
	var opts: Array = ["Напомнить о долге Марку."]
	if Game.inv.has("money"):
		opts.push_front("Положить на стол деньги.")
	var c: int = await choose(opts)
	if String(opts[c]).begins_with("Положить"):
		await me("Здесь достаточно, чтобы одна папка потерялась.")
		Au.sfx("paper")
		Game.inv.remove("money")
		await say("colonel", "Папки теряются. Особенно поддельные. Особенно когда их ищет не тот, кто их принёс.")
		await say("colonel", "За такие деньги можно потерять две папки. В соседней камере — Громов. Его дело шито теми же нитками. Заберёте?")
		var g: int = await choose(["Заберу. Его тоже подставили.", "Только Рейнера."])
		if g == 0:
			await me("Заберу. Его тоже подставил я. Той же ночью, той же папкой.")
			await say("colonel", "Вы сегодня удивительно разговорчивы. Ладно. Скажете дежурному: обоих.")
			Game.flags["gromov_free"] = true
	else:
		await me("Марк вытащил вас из реки. Теперь в реке — Рейнер.")
		await say("colonel", "Не надо красивых слов. Я двадцать лет в полиции и знаю им цену.")
		await say("colonel", "Но долг есть долг. Святые в этом городе плохо питаются — а я, видите, ещё жив. Значит, не святой. Ладно.")
	await say("colonel", "Камеры в конце коридора. Дежурный откроет. Рейнер свободен с этой минуты — по ошибке следствия.")
	await say("colonel", "И вот что. Когда вы закончите то, что задумали, — меня здесь не было. А потом позвоните. Может быть, я приеду. С наручниками. На нужные руки.")
	advance()


func _r_cells() -> void:
	var lv := Game.level
	var rn := npc("reiner")
	Au.sfx("keys")
	await Game.wait(0.4)
	Au.sfx("locker")
	if lv.has_meta("cell_door"):
		var door := lv.get_meta("cell_door") as Node3D
		create_tween().tween_property(door, "rotation:y", 1.6, 0.8).set_trans(Tween.TRANS_SINE)
	await Game.wait(0.6)
	if rn != null:
		rn.pose = "stand"
		await rn.walk_to(Vector3(1.7, 0, -1.4), 1.6)
		rn.face_pos(Game.player.global_position)
		Game.focus_two(Game.player.global_position, rn.global_position)
	await say("reiner", "Вы? Человек из банка. Сверка документов в ливень.")
	var c: int = await choose(["Признаться.", "Промолчать."])
	if c == 0:
		await me("Я не из банка. Счета в ваш сейф положил я. По приказу Патрона. И подпись подделал тоже я.")
		await Game.wait(0.8)
		await say("reiner", "...Знаете, я так и думал. Вы тогда даже чай не допили.")
		await say("reiner", "Но вы пришли меня выпустить. Значит, вы уже не тот, кто их положил.")
		guilt = maxi(0, guilt - 1)
		Game.flags["reiner_knows"] = true
	else:
		await think("Я молчу. Он смотрит на меня так, будто всё понял, — и решил не спрашивать.")
		await say("reiner", "Не знаю, кто вы. Но спасибо.")
	await say("gromov", "Эй, парень. Ты от Марка? Подойди.")
	if not Game.flags.get("gromov_free", false) and Game.inv.has("money"):
		# денег хватает и на второго: дежурный тоже человек
		var c2: int = await choose(["Дать дежурному денег — и за Громова.", "Оставить его здесь."])
		if c2 == 0:
			await me("Сержант. Этот тоже по ошибке следствия. Вот — за беспокойство.")
			Au.sfx("paper")
			Game.inv.remove("money")
			await say("duty", "Я ничего не видел. И ключ этот я сегодня потерял. Совсем потерял.")
			Game.flags["gromov_free"] = true
	if Game.flags.get("gromov_free", false):
		Au.sfx("keys")
		await Game.wait(0.3)
		Au.sfx("locker")
		if lv.has_meta("cell_door2"):
			var door2 := lv.get_meta("cell_door2") as Node3D
			create_tween().tween_property(door2, "rotation:y", 1.6, 0.8).set_trans(Tween.TRANS_SINE)
		var gr := npc("gromov")
		if gr != null:
			gr.pose = "stand"
			await gr.walk_to(Vector3(4.0, 0, -1.3), 1.4)
			gr.face_pos(Game.player.global_position)
			Game.focus_two(Game.player.global_position, gr.global_position)
		await say("gromov", "Свободен? Я думал, выйду отсюда только на кладбище. Ты кто такой, парень?")
		await me("Тот, кто положил папку в ваш стол. Ночью. Пока сторож слушал радио.")
		await Game.wait(0.6)
		await say("gromov", "Вот как. Честно. Двадцать лет я не слышал в этом городе ничего честного.")
		await say("gromov", "Я строил этот особняк вместе с Патроном. Из кабинета есть второй выход — под лестницей, в сад. Он всегда уходит через него. Я покажу.")
		await say("gromov", "Двадцать лет я помогал ему строить. Пора помочь разобрать.")
	else:
		await say("gromov", "Меня не выпустят — я по их делу главный свидетель, за мной смотрят сверху.")
		await say("gromov", "Передай Марку: я строил этот особняк вместе с Патроном, двадцать лет назад. Из кабинета есть второй выход — под лестницей, в сад. Он всегда уходит через него.")
		await me("Спасибо.")
		await say("gromov", "Не за что. За «Фазан» скажи спасибо ему. Лично.")
	Game.flags["plan"] = true
	await say("reiner", "Фонд опечатан. Дети у тётки в деревне. Что я могу? Я не умею стрелять.")
	await me("Вы умеете говорить с людьми. И с полковниками. Нам нужен кто-то, кто приедет потом — с законом.")
	await say("reiner", "Тогда я с вами. Хотя бы до двери.")
	UI.hide_dialog()
	if rn != null:
		_walk_chain(rn, [Vector3(2.0, 0, 1.6), Vector3(5.2, 0, 2.6)], 1.8)
	var gr2 := npc("gromov")
	if gr2 != null and Game.flags.get("gromov_free", false):
		_walk_chain(gr2, [Vector3(4.6, 0, 1.0), Vector3(5.4, 0, 2.6)], 1.6)
	await Game.wait(1.6)
	lv.remove_npc("reiner")
	if Game.flags.get("gromov_free", false):
		lv.remove_npc("gromov")
	advance()


func _r_sem_enter() -> void:
	await think("Мельничная. Дом над типографией. Станок внизу молчит уже месяц.")
	await think("Старик пьёт чай один. На столе — квитанции. Много квитанций.")


func _r_semyonov() -> void:
	var lv := Game.level
	await say("semyonov", "Ты. Опять ты. Что теперь — подписать, что я сам себя ограбил?")
	await me("Я пришёл не от Патрона. Против него.")
	await say("semyonov", "Против. Я тридцать лет печатал чужие слова, сынок. Своих — ни разу. Не за этим старику приходят.")
	await me("Он забрал у вас типографию. У Громова — свободу. У Рейнера — приют. Мы хотим вернуть.")
	await say("semyonov", "Вернуть. Ничего не возвращается. Ни станок, ни годы. Уходи. И дверь прикрой — сквозит.")
	var c: int = await choose(["Уйти.", "Настаивать."])
	if c == 1:
		await me("Вы ведь не подавились, правда? Вы сказали: пусть он подавится. Вот — его можно заставить.")
		await say("semyonov", "Я сказал — уходи! У меня сын. Я не дам ему лечь с вами в одну яму. Слышишь? Не дам.")
	UI.hide_dialog()
	await think("Я иду к двери. Он прав. Я бы тоже не пустил.")
	var son := npc("son")
	if son != null:
		son.visible = true
		Au.sfx("door", -8.0)
		await son.walk_to(Game.player.global_position + Vector3(-1.3, 0, -0.6), 1.8)
		son.face_pos(Game.player.global_position)
		Game.player.face_pos(son.global_position)
		Game.focus_two(Game.player.global_position, son.global_position)
	await say("son", "Постойте. Я всё слышал. Из кухни.")
	await me("Ты кто?")
	await say("son", "Пётр. Семёнов. Сын.")
	await say("son", "Отец не пойдёт — он своё отвоевал. А я нет. Ребята из цеха без работы с тех пор, как станок встал. Человек пять придут, если я позову.")
	await say("semyonov", "Петя!")
	await say("son", "Батя, ты тридцать лет молчал. Дай мне хоть раз сказать.")
	await Game.wait(0.6)
	await say("semyonov", "...Береги его. Слышишь? Береги.")
	await think("Старик отворачивается к окну. Чай в его стакане давно остыл.")
	UI.hide_dialog()
	if son != null:
		son.walk_to(Vector3(3.4, 0, 1.8), 1.8)
	await Game.wait(1.2)
	lv.remove_npc("son")
	advance()


func _r_report() -> void:
	await say("patron", "Сделано?")
	await me("Сделано.")
	await say("patron", "Я не сомневался. Вот, держите. Вы это заслужили.")
	Au.sfx("paper")
	Game.inv.add("invite")
	await think("Плотный картон, золотой обрез. Клуб «Вершина», приём в субботу. Моё имя напечатано без ошибок.")
	await say("patron", "Знаете, Марк тоже был хорош. Но ему всё казалось, что он лучше меня. А вам ведь так не кажется?")
	var c: int = await choose(["Нет.", "Промолчать."])
	if c == 0:
		await me("Нет.")
		await say("patron", "Вот поэтому вы и наверху.")
	else:
		await think("Я молчу.")
		await say("patron", "Молчание. Самый дорогой товар в этом городе. Вы научились.")
	await think("Он улыбается. Он не знает, что в субботу я приду не один.")
	advance()


func _r_pier_enter() -> void:
	await think("Ночь перед субботой. На седьмом причале горят фонари — впервые за много лет все сразу.")
	await think("Они пришли. Все.")


func _r_gather() -> void:
	await say("marc", "Ящики с Верфи. Старые, но стреляют. Проверял сам.")
	await say("fisher", "Двенадцать наших на лодках. Подойдём с реки, к саду. Там, где второй выход из кабинета.")
	await say("son", "Ребята из цеха перережут свет, когда скажешь. Щиток у них за кухней — я узнавал.")
	await say("reiner", "А я договорился с полковником. Когда всё кончится, он приедет. С наручниками — на нужные руки.")
	if Game.flags.get("gromov_free", false):
		await say("gromov", "А сад — за мной. Я этот дом строил, я знаю, где в нём двери, которых нет на плане.")
	await say("marc", "Ты войдёшь первым, с приглашением. Он ждёт тебя. Дашь знак — и мы войдём.")
	await me("Какой знак?")
	await say("marc", "Подними бокал. За вершину.")
	await think("За вершину. Пусть это будет последний тост в этом доме.")
	UI.hide_dialog()
	await end_chapter()


func _r5_intro() -> void:
	await think("Новая квартира. Он прислал ключи с курьером. Я провёл здесь одну ночь — чтобы он ничего не заподозрил.")
	await think("Дождь кончился. Сегодня суббота.")


func _r5_invite() -> void:
	await Game.inspector.open("invite")
	Game.inv.add("invite")
	Au.sfx("paper")
	await think("«Клуб „Вершина“ имеет честь принять вас в число своих членов. Сегодня. Маска обязательна лишь для тех, кому ещё есть что скрывать».")
	await think("Смокинг сидит безупречно. Под ним — пистолет Марка.")
	Game.inv.add("pistol")
	advance()


func _r5_mansion() -> void:
	await think("Музыка. Свет. Сотня человек — и ни одного лица. Только белые маски.")
	await think("У стен — охрана. Марк говорил: считай не гостей, а охрану. Охраны много.")


func _r5_patron() -> void:
	var lv := Game.level
	await say("patron", "А вот и вы. Добро пожаловать наверх.")
	await me("Они все в масках.")
	await say("patron", "Привычка. Здесь не принято смотреть друг другу в лицо. Вы это оцените.")
	await say("patron", "Вот она, вершина, мой мальчик. Вы столько сюда шли. Ну, как вам здешний воздух?")
	var c: int = await choose(["Поднять бокал. За вершину.", "Здесь нечем дышать."])
	if c == 1:
		await me("Здесь нечем дышать.")
		await say("patron", "Привыкнете. Все привыкают.")
	await me("За вершину.")
	UI.hide_dialog()
	# знак: свет гаснет, бьётся стекло, в дверях — свои
	Au.music("")
	Au.sfx("glass")
	Game.strike(1.6)
	for l in _lights(lv):
		(l as Light3D).light_energy *= 0.5
	Game.shake(0.4)
	await Game.wait(0.6)
	Au.sfx("door", 2.0)
	await think("Свет гаснет. Звон стекла. В дверях — Марк, и за ним все наши.")
	await say("marc", "Всем на пол! Нам нужен только он!")
	await say("patron", "Охрана!")
	UI.hide_dialog()
	var p := npc("patron")
	if p != null:
		p.pose = "stand"
		p.walk_to(Vector3(-9.2, 0, -1.6), 3.6)
	Au.music("revenge")
	var res: Dictionary = await Shooter.new().run_in(self, lv, _fight_cfg(lv))
	Game.log_line("    [перестрелка] итог: убито %d, смертей %d" % [res.kills, res.deaths])
	lv.remove_npc("patron")
	await think("Тихо. Только звон в ушах и запах пороха. Маски лежат на паркете — пустые, как скорлупа.")
	await say("marc", "Он заперся в кабинете. Сад перекрыли рыбаки — второй выход не поможет. Иди. Это твой разговор.")
	advance()


## Все лампы локации (для «гаснет свет»).
func _lights(n: Node) -> Array:
	var out: Array = []
	for c in n.get_children():
		if c is Light3D:
			out.append(c)
		out.append_array(_lights(c))
	return out


## Перестрелка в особняке: кто где стоит, куда прячется, кто прикрывает от входа.
func _fight_cfg(lv: Level) -> Dictionary:
	var guard := {"skin": 0xc89a78, "shirt": 0x2a2a2e, "coat": 0x141416, "pants": 0x141416, "cap": 0x101012, "hair": 0x1a1410, "scale": 1.1, "fabric": "cloth_wool"}
	var guard2 := {"skin": 0xb88a68, "shirt": 0x2a2a2e, "coat": 0x1a1a1e, "pants": 0x141416, "hair": 0x111111, "bald": true, "scale": 1.08, "fabric": "cloth_wool"}
	var elite := {"faceless": true, "faceless_tone": 0xece6da, "coat": 0x0c0c0e, "pants": 0x0c0c0e, "shirt": 0xf2efe6, "tie": 0x0a0a0a, "hair": 0xcfcfcf}
	var elite2 := {"faceless": true, "faceless_tone": 0xece6da, "coat": 0x1a1016, "pants": 0x1a1016, "shirt": 0xf2efe6, "tie": 0x0a0a0a, "hair": 0x1a1410}
	var left_cover := [Vector3(-6.4, 0, -1.4), Vector3(-6.4, 0, 3.6), Vector3(-3.2, 0, -4.4), Vector3(-5.6, 0, -5.2), Vector3(-8.4, 0, 1.0)]
	var mid_cover := [Vector3(0.0, 0, -5.4), Vector3(-1.8, 0, -5.6), Vector3(2.0, 0, -5.6), Vector3(3.2, 0, -4.5)]
	var right_cover := [Vector3(5.6, 0, -2.6), Vector3(4.2, 0, -5.4), Vector3(6.4, 0, -1.4)]
	var flee: Array = []
	var gone: Array = []
	for id in lv.npcs.keys():
		if String(id).begins_with("guest") and id != "guest_m" and id != "guest_f":
			var n: int = int(String(id).trim_prefix("guest"))
			if n % 2 == 1:
				flee.append(id)
			else:
				gone.append(id)
	for id in gone:          # мужчины в масках сейчас достанут оружие — их заменят бойцы
		lv.remove_npc(id)
	if lv.npcs.has("guest_m"):
		lv.npcs.erase("guest_m")
	if lv.npcs.has("guest_f"):
		lv.npcs.erase("guest_f")
	lv.remove_inter("guest_m")
	lv.remove_inter("guest_f")
	for id in ["guard_a", "guard_b"]:
		lv.remove_npc(id)
	return {
		"start": Vector3(8.3, 0, 1.1), "yaw": PI / 2.0, "exit": Vector3(9.6, 0, 4.6), "flee": flee,
		"waves": [
			[{"kind": "guard", "pos": Vector3(-1.5, 0, 2.4), "style": guard, "cover": left_cover},
				{"kind": "guard", "pos": Vector3(2.6, 0, -3.0), "style": guard2, "cover": right_cover},
				{"kind": "elite", "pos": Vector3(-4.6, 0, 0.6), "style": elite, "cover": left_cover},
				{"kind": "elite", "pos": Vector3(4.0, 0, 0.2), "style": elite2, "cover": right_cover},
				{"kind": "guard", "pos": Vector3(-0.5, 0, -2.8), "style": guard, "cover": mid_cover}],
			[{"kind": "guard", "pos": Vector3(-9.0, 0, -1.6), "style": guard2, "cover": left_cover},
				{"kind": "elite", "pos": Vector3(-9.0, 0, -0.8), "style": elite, "cover": mid_cover},
				{"kind": "elite", "pos": Vector3(-9.0, 0, -2.4), "style": elite2, "cover": left_cover},
				{"kind": "guard", "pos": Vector3(-8.6, 0, -1.2), "style": guard, "cover": mid_cover}],
		],
		"wave_bark": ["enemy", "Из кабинета! Охрана, все сюда!"],
		"allies": [
			{"style": _marc_style(), "pos": Vector3(9.2, 0, 5.8), "rot": -PI / 2.0, "spk": "marc"},
			{"style": PAIRS.fisher.styles[0], "pos": Vector3(9.3, 0, 3.2), "rot": -PI / 2.0, "spk": "fisher"},
			{"style": Levels.son_style(), "pos": Vector3(8.8, 0, 6.6), "rot": -PI / 2.0 - 0.3, "spk": "son"},
		] + ([{"style": Levels.gromov_style(), "pos": Vector3(9.4, 0, 2.2), "rot": -PI / 2.0 + 0.3, "spk": "gromov"}] if Game.flags.get("gromov_free", false) else []),
		# укрытия союзников: волна 1 — у колонн возле входа, волна 2 — продвинулись к диванам и центру
		"ally_cover": [
			[Vector3(7.9, 0, -1.4), Vector3(7.9, 0, 3.6), Vector3(8.7, 0, 5.6), Vector3(8.8, 0, 0.2), Vector3(8.4, 0, 2.2)],
			[Vector3(4.0, 0, -3.9), Vector3(5.0, 0, 1.4), Vector3(5.4, 0, 3.6), Vector3(4.4, 0, 5.2), Vector3(6.2, 0, -1.6)],
		],
	}


func _marc_style() -> Dictionary:
	return {"skin": 0xc99a7a, "shirt": 0x6a6458, "coat": 0x4d4a40, "long_coat": true, "pants": 0x33312c, "hat": 0x2e2c28, "hair": 0x9a9a9a, "beard": 0x9a9a9a}


func _r5_door() -> void:
	await think("Дверь кабинета. Та самая. За ней — тот, кто однажды купил меня за бутылку вина.")
	advance()
	await Game.travel("cabinet")


func _r5_cabinet() -> void:
	Au.silence_all()
	var p := npc("patron")
	if p != null:
		Game.focus_two(Game.player.global_position, p.global_position)
	await think("Он сидит за столом, как будто ничего не случилось. Как будто это я пришёл к нему просить.")


func _r5_final() -> void:
	var pl := Game.player
	var p := npc("patron")
	await say("patron", "Садитесь. Нет? Как хотите. Стоя тоже можно разговаривать.")
	await say("patron", "Рыбаки, типограф, благотворитель. Трогательно. Я бы напечатал это в газете — если бы газета не была моей.")
	await me("Всё кончено.")
	await say("patron", "Кончено? Мой мальчик, вы так ничего и не поняли.")
	await say("patron", "Наверху не бывает пусто. Завтра в это кресло сядет другой. Послезавтра — третий. Такие же, как я. Может быть, даже вы.")
	await say("patron", "Я ни о чём не жалею. Я брал то, что лежало плохо. На наше место придут такие же — и вы ничего не изменили. Вы просто освободили кресло.")
	pl.human.show_gun(true)
	pl.human.pose = "aim"
	Au.sfx("bolt", -4.0)
	var c: int = await choose(["Выстрелить.", "Опустить пистолет. Пусть его судят."])
	UI.hide_dialog()
	if c == 0:
		Game.flags["patron_shot"] = true
		await Game.wait(0.4)
		UI.fade_rect.color.a = 1.0
		Au.sfx("gunshot")
		Game.shake(0.3)
		await Game.wait(2.0)
		if p != null:
			Game.level.remove_npc("patron")
		await think("Выстрел. Кресло пустеет.")
		await think("В одном он был прав: пустым оно долго не будет. Но это будет уже не его кресло.")
		pl.human.show_gun(false)
		pl.human.pose = "stand"
		await UI.fade(false, 1.6)
	else:
		pl.human.show_gun(false)
		pl.human.pose = "stand"
		await me("Нет. Вы хотели, чтобы я стал как вы. Не стану. Даже сейчас.")
		Au.sfx("door")
		await say("marc", "Полковник Зубов внизу. С наручниками. Рейнер уговорил.")
		await say("patron", "Зубов? Я плачу ему двенадцать лет.")
		await say("marc", "Платил.")
		UI.hide_dialog()
		if p != null:
			p.pose = "stand"
			p.walk_to(Vector3(2.4, 0, 1.9), 1.2)
		await think("Его уводят. Он не оборачивается. Такие никогда не оборачиваются.")
		if p != null:
			Game.level.remove_npc("patron")
	await think("Он сказал: мы ничего не изменили. Может быть. Но сегодня ночью в этом городе стало на одного меньше тех, кто держит других за ворот.")
	UI.hide_dialog()
	await UI.fade(true, 2.2)
	Au.silence_all(true)
	await UI.card("", "Сентябрь", 2.6)
	Weather.override = 6
	Game.player.restyle(4)
	advance()
	Game.load_level("reiner")
	Au.music("epilogue")
	await Game.wait(0.6)
	await UI.fade(false, 2.4)
	await on_enter()


func _r5_epi_enter() -> void:
	await think("Первое сентября. Солнце — впервые за полгода.")
	await think("Город тот же. Те же улицы, те же окна. Только краски вернулись. Или это я снова их вижу.")


func _r5_epilogue() -> void:
	await say("reiner", "Пришли! А я боялся — не придёте. Сорок коек, и все заняты. Представляете?")
	await me("Вы обещали, что дети будут петь.")
	await say("reiner", "И они поют. Ужасно фальшиво. Прекрасно.")
	await say("son", "Отец запустил станок. Первый тираж — афиши для приюта. Бесплатно, говорит. Ворчит, но печатает.")
	await say("marc", "А я поймал рыбу. Первую за двенадцать лет. Маленькую. Отпустил.")
	if Game.flags.get("gromov_free", false):
		await say("gromov", "А я дал показания. Все. Про двадцать лет. Полковник записывал три дня.")
	await think("Патрон говорил: на его место придут другие. Наверное, уже пришли. Наверху всегда кто-то сидит.")
	await think("Но здесь, внизу, сегодня светло. И я впервые за долгое время не хочу никуда подниматься.")
	if Game.flags.get("mom_letter", false):
		await think("Вечером я поеду к маме. Она обещала поставить чайник.")
	else:
		await think("Вечером я поеду к маме. Давно не был.")
	UI.hide_dialog()
	finished = true
	Game.refresh_objective()
	await Game.wait(2.0)
	await UI.fade(true, 3.0)
	await UI.card("На вершине", "Конец", 4.0)
	await UI.card("", "Наверху всегда кто-то сидит.\nНо жить — здесь, внизу. Среди своих.", 5.0)
	await UI.card("", "Музыка: Kevin MacLeod (incompetech.com)\nлицензия Creative Commons BY 4.0\n\n«Месть» и «Сентябрь» — музыка сгенерирована для игры\n\nЗвуки: Joseph Sardin, BigSoundBank.com", 5.0)
	await UI.card("Спасибо за игру", "", 3.0)
	Weather.override = 0
	Game.finish_game()


# =====================================================================
# Второстепенные взаимодействия
# =====================================================================

func _flavor(scene: String, iid: String) -> void:
	var ch: int = Game.chapter
	match scene + "/" + iid:
		"apartment/bed":
			match ch:
				1:
					await think("Скрипучая, продавленная. Зато своя.")
				2:
					await think("Сейчас не до сна.")
				3:
					await think("Я давно не сплю. Просто лежу и слушаю дождь.")
				4:
					await think("Голый матрас. Простыни куда-то делись. Как и всё остальное.")
				_:
					await think("Слишком широкая для одного. Я сплю на краю.")
		"apartment/phone":
			match ch:
				1:
					await think("Телефон. Он звонит раз в месяц — когда ошибаются номером.")
				2:
					await think("Чёрная трубка. Раньше она молчала. Теперь я вздрагиваю от каждого звука.")
				3:
					await think("Он больше не звонит. Он присылает записки. Так остаётся меньше следов.")
				4:
					await think("Провод перерезан. Не помню, чтобы я это делал.")
				_:
					await think("Новый аппарат. В записной книжке — ни одного номера, по которому хотелось бы позвонить.")
		"apartment/window":
			match ch:
				1:
					await think("Город блестит на солнце. Где-то там, наверху, живут по-другому.")
				2:
					await think("Дождь рисует на стекле реки. Все они текут вниз.")
				3:
					await think("Молния. На секунду весь город — фотография, на которой нет людей.")
				4:
					await think("За стеклом ничего нет. Только вода и чужие фары.")
				_:
					await think("Огни до самого горизонта. Город красив, пока не знаешь, из чего он сделан.")
		"apartment/mirror":
			match ch:
				1:
					await think("Обычный человек в поношенной куртке. Сегодня он почти улыбается.")
				2:
					await think("Тени под глазами. Раньше я их не замечал.")
				3:
					await think("Лицо знакомое. Человека — не узнаю.")
				4:
					await think("Я ищу в нём того, кто встал из-за столика в ресторане. Его там нет.")
				_:
					await think("Смокинг сидит безупречно. Человек в нём — никак.")
			if guilt >= 3:
				await think("Отражение темнее, чем комната. Я не знаю, как такое возможно. Знаю только, что это не лампа.")
			elif guilt == 0 and ch >= 3:
				await think("Глаза пока мои. Пока.")
		"apartment/photo":
			match ch:
				1:
					await Game.inspector.open("photo")
					await think("Мама на моём выпускном. Она бы сказала: только не лезь туда, где тебе не рады.")
				2:
					await Game.inspector.open("photo")
					await think("Мама смотрит с фотографии. Я отвожу глаза первым.")
				_:
					await think("Рамка повёрнута к стене. Не помню, когда я это сделал.")
					await Game.inspector.open("photo")
		"apartment/gamepad":
			await Game.inspector.open("gamepad")
			await think("Не знаю, что это. Похоже на пульт от машины, которую ещё не придумали.")
			await think("Кто-то забыл его здесь. Или оставил нарочно — для того, кто однажды будет играть в мою жизнь.")
		"apartment/table":
			match ch:
				1:
					await think("Стол на двоих. Второй стул — на случай, если кто-нибудь придёт.")
				2:
					await think("Счета. Я могу оплатить их все разом. Странно, что от этого не легче.")
				3, 4:
					await think("Записка. Я уже знаю её наизусть.")
				_:
					await think("Приглашение с золотым обрезом. Оно весит не больше, чем конверт с вокзала.")
		"restaurant/bottle":
			await Game.inspector.open("bottle")
			await think("«Ребятам — за работу». Странная надпись для бутылки в руках громилы.")
		"restaurant/menu":
			await think("Стейк стоит как моя неделя. Вино — как месяц. Воду, кажется, подают бесплатно.")
		"restaurant/window":
			await think("За стеклом — солнце и люди, которые идут мимо. Я всю жизнь был по ту сторону.")
		"restaurant/bar":
			await think("Бутылки на полках блестят, как ордена. Бармен протирает бокал и смотрит сквозь меня.")
		"restaurant/lady":
			await say("lady", "Вы что-то хотели? Нет? Тогда не загораживайте, пожалуйста, свет.")
		"restaurant/gent":
			if Game.stage >= 2:
				await think("Он смотрит в газету. Он не поднял головы даже во время драки.")
				await say("gent", "Опять. Каждый месяц одно и то же. Хоть бы новых нанимали.")
				await think("Что он имел в виду? Кого — новых?")
				Game.flags["clue_gent"] = true
			else:
				await think("Старик читает биржевые сводки. Губы шевелятся, как на молитве.")
		"restaurant/waiter":
			if Game.stage >= 2:
				await say("waiter", "Ваш обед за счёт заведения, сэр. Распоряжение того господина.")
			else:
				await say("waiter", "Одну минуту, сэр.")
		"restaurant/patron":
			if Game.stage == 0:
				await think("Седой господин за столиком у окна. Сидит спиной к залу. Так сидят те, кому нечего бояться.")
			elif Game.stage == 1:
				await think("Ему заламывают руку. Он даже не кричит.")
			else:
				await say("patron", "Ячейка тринадцать, Северный вокзал. Не заставляйте меня повторять дважды.")
		"restaurant/thug1":
			await think("От него пахнет дешёвым вином.")
		"station/clerk":
			await say("clerk", "Ячейки — вон там, у стены. Ключ свой? Ну и идите. Мне за разговоры не платят.")
		"station/traveler":
			await say("traveler", "Поезд на юг отменили. Третий день. Говорят, наверху решают.")
			await think("Здесь всё время что-то решают наверху.")
		"station/lockers":
			await think("Сотни чужих тайн за одинаковыми дверцами. Мне нужна только одна.")
		"station/locker13":
			await think("Ячейка тринадцать. Пустая.")
		"station/window":
			if ch == 1:
				await think("Свет падает сверху, как в церкви. Только молятся здесь расписанию.")
			else:
				await think("Стёкла под потолком залиты дождём.")
		"penthouse/bar":
			await think("Коньяк старше меня. На этикетке — год, когда отец ещё был жив.")
		"penthouse/window":
			await think("Отсюда не видно ни моей улицы, ни типографии. Сверху всё одинаково серое.")
		"penthouse/patron":
			await say("patron", "Вы ещё здесь? Работа сама себя не сделает.")
		"gromov/photo":
			await Game.inspector.open("gromov_photo")
			await think("Двое молодых мужчин на крыльце, в обнимку. Один — Громов. Второго я узнаю не сразу: у Патрона тогда были тёмные волосы.")
		"shop/poster":
			await Game.inspector.open("poster")
			await think("Где-то я их уже видел. Недавно. Только они были без грима.")
		"gromov/window":
			await think("Во дворе темно. Только дождь в свете фонаря.")
		"gromov/drawer":
			await think("Дело сделано. Нечего здесь больше трогать.")
		"shop/press":
			if Game.stage > 3:
				await think("Станок стоит. Краска на валах ещё не высохла.")
			else:
				await think("Сегодняшний тираж — афиши детского праздника. Буквы ровные, одна к одной.")
		"shop/semyonov":
			await think("Он на меня не смотрит. Смотрит на станок.")
		"tower/map":
			await think("Красные флажки: типография на Мельничной, контора на Литейной, приют на Верфи.")
			await think("Три из них поставил я. Интересно, кто воткнул остальные.")
		"tower/window":
			await think("С сорок второго этажа дождь идёт не сверху, а мимо.")
		"tower/patron":
			await say("patron", "Утром придёт проверка. Не опаздывайте к вечеру.")
		"reiner/drawings":
			await think("Дом. Собака. Очень большое солнце. На одном рисунке — человек в очках, выше дома.")
			await think("Под самым большим рисунком печатными буквами: «Первого сентября откроемся! Нас будет сорок!»")
			Game.flags["clue_code"] = true
		"reiner/model":
			await think("Макет из картона. Новый корпус, сорок коек. На крыше — флажок, вырезанный из фантика.")
		"reiner/safe":
			await think("Сейф приоткрыт. Он и правда его не запирает.")
		"reiner/reiner":
			await say("reiner", "Сейчас-сейчас. Только допишу строчку.")
		"mansion/portrait":
			if ch == 5:
				await think("Портрет хозяина. Художник написал глаза последними — и, кажется, не дописал.")
			else:
				await think("Портрет хозяина над камином. На нём он моложе. Улыбка та же.")
		"mansion/window":
			if ch == 5:
				await think("Гроза ушла. В чёрном стекле — только отражения масок.")
			else:
				await think("Молнии. В каждой вспышке сад — как негатив.")
		"mansion/cabinet_door":
			await think("Заперто. Из-под двери не пробивается ни полоски света.")
		"mansion/patron":
			if ch == 5:
				await say("patron", "Идите, идите. Вас ждут.")
			else:
				await say("patron", "Седьмой причал. И не тяните.")
		"mansion/guest_m":
			await say("guest_m", "Новенький? А, тот самый. Про вас говорят, что вы очень исполнительны.")
			await say("guest_m", "Шампанского? Сегодня оно за счёт одного детского фонда. Шутка. Почти.")
		"mansion/guest_f":
			await say("guest_f", "Не снимайте лица, дорогой. Здесь это считается дурным тоном.")
			await think("Она смеётся. Маска при этом не двигается.")
		"shop/guard1", "shop/guard2":
			if iid == "guard1":
				await say("guard", "Проходи уже. Пока я не передумал.")
			else:
				await say("guard2", "Старик нам с войны как отец. Ты это запомни.")
		"pier/fisher1", "pier/fisher2":
			if iid == "fisher1":
				await say("fisher", "Мы тут все у Марка в долгу. Ты, видать, тоже — раз пришёл.")
			else:
				await say("fisher2", "Иди. Он тебя ждёт. Он всех ждёт.")
		"cabinet/door":
			if Game.flags.get("revenge", false):
				await think("За дверью — Марк и остальные. Сначала я договорю с ним.")
			else:
				await think("Ручка не поворачивается. Меня приняли. А значит — не выпустят.")
		"cabinet/table":
			await think("Папироса, зажигалка, пистолет. Он приготовил это для меня. Для нового члена клуба.")
		"police/duty":
			await say("duty", "Полковник в конце коридора, налево. Я вас не видел.")
		"police/colonel":
			await say("colonel", "Идите. Пока я не передумал.")
		"police/cells", "police/reiner":
			await think("Рейнер сидит на нарах, сложив руки. Очки без одного стекла.")
		"police/gromov":
			if Game.flags.get("plan", false):
				await say("gromov", "Под лестницей, в сад. Не забудь.")
			else:
				await think("Громов. Мы встречались — только он об этом не знает. Я был в его конторе ночью, с папкой.")
		"sem_home/radio":
			# пасхалка «Alan Wake 2»: ночное радио Брайт-Фоллс
			await think("Провод перемотан изолентой, бережно, в два слоя. Щёлкаю ручкой. Сквозь треск пробивается голос.")
			Au.sfx("blip", -12.0, 0.4)
			await say("radio", "Вы слушаете ночное радио Брайт-Фоллс. С вами Пэт Мэйн, и это ночь, когда не спится.")
			await say("radio", "Тёмная обитель снова неспокойна. Если услышите в лесу шёпот, не отвечайте. И держите фонарик под рукой.")
			await say("radio", "А писатель, пропавший тринадцать лет назад, так и не найден. Говорят, он всё ещё пишет. Где-то там, в темноте.")
			await think("Я выключаю радио. В этом городе своей темноты хватает.")
		"apartment/campus":
			# пасхалка: новый кампус Бауманки
			await Game.inspector.open("campus_photo")
			if ch <= 2:
				await think("Калужская Бауманка, новый кампус. Три года назад я собирался туда поступать.")
			else:
				await think("Там учатся строить ракеты. А я учусь подбрасывать папки в чужие столы.")
		"mansion/swords":
			# пасхалка «Ведьмак 3»
			await Game.inspector.open("witcher_swords")
			await think("Один для людей, другой для чудовищ. В этом доме хватило бы и одного.")
		"tower/chip":
			# пасхалка «Cyberpunk 2077»
			await Game.inspector.open("relic_chip")
			await think("Я кладу чип обратно. В этом офисе и без него хватает призраков.")
		"police/wanted":
			# пасхалка «Red Dead Redemption 2»
			await Game.inspector.open("wanted_poster")
			await think("Говорят, он тоже пытался вырваться. Ради своих. Ему не дали.")
		"sem_home/photo":
			await think("Старик и мальчишка у станка. Мальчишка держит первый оттиск, как орден.")
		"pier/reiner":
			await say("reiner", "Я впервые на пристани ночью. Здесь красиво. Страшно, но красиво.")
		"pier/son":
			await say("son", "Ребята готовы. Ждут только знака.")
		"reiner/marc":
			await say("marc", "Сорок коек. Двенадцать лет назад я бы над этим посмеялся.")
		"pier/gromov":
			await say("gromov", "Двадцать лет назад я помог ему построить этот дом. Завтра помогу разобрать.")
		"reiner/gromov":
			await say("gromov", "Я теперь свидетель обвинения. Полковник говорит — первый честный свидетель за двадцать лет. Врёт, наверное. Но приятно.")
		"reiner/son":
			await say("son", "Отец передавал привет. Ворчал, правда.")
		_:
			await think("Ничего особенного.")
