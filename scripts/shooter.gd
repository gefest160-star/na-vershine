class_name Shooter
extends Node
## Перестрелка от первого лица — финал ветки «Месть» (особняк Патрона, глава 5).
## Герой с пистолетом против охраны и вооружённой верхушки в масках. Союзники перебегают от укрытия к укрытию,
## продвигаются с каждой волной и стреляют по врагам; враги бьют и по ним. Трассеры, замедление при выстреле
## в голову, ограниченный запас патронов (магазины падают с убитых), штурмовик в каждой волне.
##   var res: Dictionary = await Shooter.new().run(level, cfg)   # {"win": true, "kills": n, "deaths": n}
## cfg: {"start": Vector3, "yaw": float, "waves": [[{"kind", "pos", "cover": [Vector3...], "style"}...]...],
##       "allies": [{"style", "pos"}], "flee": [id гостей, которые убегают], "exit": Vector3 (куда бегут гости)}
## Управление: мышь — смотреть, ЛКМ — выстрел, R — перезарядка, WASD — ходить, Shift — бежать.

const MAG := 8
const RESERVE := 24              # запасные патроны на старте
const PICK_R := 1.3               # радиус подбора магазина
const FIRE_GAP := 0.24
const RELOAD := 1.3
const HP_MAX := 100.0
const WALK := 3.3
const RUN := 5.0
const EYE := 1.6
const SENS := 0.0023
const HEAD_Y := 1.42              # выше этой высоты (× рост) — попадание в голову
const GUN_POS := Vector3(0.17, -0.16, -0.36)

var lv: Level
var cam: Camera3D
var pl: Player
var cfg: Dictionary
var yaw: float = 0.0
var pitch: float = 0.0
var hp: float = HP_MAX
var ammo: int = MAG
var reserve: int = RESERVE
var _pickups: Array = []          # {node, n}
var _slow_t: float = 0.0           # остаток замедления (реальные секунды)
var _bark_cd: float = 0.0
var running: bool = false
var enemies: Array = []           # {hm, body, hp, kind, cover, t, state, alive, lost}
var allies: Array = []            # {hm, t, state, covers, spk, hurt}
var wave: int = -1
var kills: int = 0
var deaths: int = 0
var accuracy: float = 1.0         # после смертей враги стреляют хуже — чтобы не застрять

var _fire_t: float = 0.0
var _reload_t: float = 0.0
var _calm_t: float = 0.0          # время без ранений — потом раны затягиваются
var _kick: float = 0.0
var _bob: float = 0.0
var _hit_t: float = 0.0
var _wave_t: float = -1.0
var _old_near: float = 0.15
var _old_fov: float = 46.0
var _marks: Array = []

# интерфейс
var hud: CanvasLayer
var _cross: Control
var _ammo_l: Label
var _hp_fill: ColorRect
var _left_l: Label
var _hint_l: Label
var _hurt: ColorRect
var _dead_l: Label
var _gun: Node3D
var _flash: OmniLight3D
var _flash_mesh: MeshInstance3D

signal _finished


## Создать бой внутри parent и дождаться итога.
func run_in(parent: Node, p_lv: Level, p_cfg: Dictionary) -> Dictionary:
	parent.add_child(self)
	return await run(p_lv, p_cfg)


func run(p_lv: Level, p_cfg: Dictionary) -> Dictionary:
	lv = p_lv
	cfg = p_cfg
	pl = Game.player
	cam = Game.camera
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.autoplay or Game.demo or Game.args.has("bot"):
		# автопрохождение: бой выигран сразу (механику проверяют отдельно: --shot=mansion --ch=5 --fps)
		var n := 0
		for w in cfg.get("waves", []):
			n += (w as Array).size()
		Game.log_line("    [перестрелка] врагов %d — победа" % n)
		for id in cfg.get("flee", []):
			lv.remove_npc(id)
		await get_tree().process_frame
		queue_free()
		return {"win": true, "kills": n, "deaths": 0}
	_build_hud()
	_enter_fps()
	_spawn_allies()
	_guests_flee()
	_start_fight()
	await _finished
	var res := {"win": true, "kills": kills, "deaths": deaths}
	_leave_fps()
	queue_free()
	return res


# ============================ ВХОД / ВЫХОД ============================

func _enter_fps() -> void:
	Game.fps_mode = true
	Game.busy = true
	UI.set_prompt("")
	UI.hide_dialog()
	UI.cine(false)
	pl.teleport(cfg.get("start", pl.global_position), 0.0)
	pl.human.visible = false
	yaw = float(cfg.get("yaw", 0.0))
	pitch = -0.05
	_old_near = cam.near
	_old_fov = cam.fov
	cam.near = 0.04
	cam.fov = 70.0
	# пистолет в руке перед камерой
	_gun = Node3D.new()
	cam.add_child(_gun)
	_gun.position = GUN_POS
	_gun.rotation.y = 0.06
	# рука: реалистичная (модель героя, видна только правая рука) или запасная из брусков
	if not _real_arm():
		B.box(_gun, Vector3(0.075, 0.075, 0.26), Vector3(0.015, -0.075, 0.17), 0x2c2e36, {"rough": 0.9})
		B.box(_gun, Vector3(0.012, 0.03, 0.03), Vector3(0.015, -0.03, 0.045), 0xf2efe6, {"rough": 0.8})
		B.box(_gun, Vector3(0.06, 0.055, 0.075), Vector3(0.0, -0.055, 0.035), 0xd2a88a, {"rough": 0.7})
	if P.has("service_pistol"):
		# настоящий пистолет: ствол модели смотрит в +X — поворачиваем стволом вперёд (−Z)
		var g := P.put(_gun, "service_pistol", Vector3(0, -0.12, -0.05), PI / 2.0, Vector3(0.2, 0, 0), false, F.PISTOL_B)
		g.name = "PistolModel"
	else:
		B.box(_gun, Vector3(0.036, 0.042, 0.16), Vector3(0, 0, -0.055), 0x4a4c54, {"rough": 0.3, "metal": 0.7})
		B.box(_gun, Vector3(0.03, 0.012, 0.15), Vector3(0, 0.026, -0.055), 0x6a6c74, {"rough": 0.25, "metal": 0.8})
		B.box(_gun, Vector3(0.008, 0.012, 0.01), Vector3(0, 0.037, -0.125), 0x9a9ca4, {"metal": 0.8})
		var grip := B.box(_gun, Vector3(0.032, 0.1, 0.05), Vector3(0, -0.055, 0.005), 0x6a4226, {"rough": 0.55})
		grip.rotation.x = 0.25
	var vm_light := OmniLight3D.new()
	vm_light.light_color = Color(1.0, 0.92, 0.8)
	vm_light.light_energy = 0.5
	vm_light.omni_range = 0.6
	vm_light.position = Vector3(-0.1, 0.12, 0.05)
	vm_light.light_cull_mask = 1
	_gun.add_child(vm_light)
	for c in _gun.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash = OmniLight3D.new()
	_flash.light_color = Color(1.0, 0.8, 0.45)
	_flash.omni_range = 6.0
	_flash.light_energy = 0.0
	_flash.position = Vector3(0, 0.02, -0.2)
	_gun.add_child(_flash)
	_flash_mesh = B.box(_gun, Vector3(0.022, 0.022, 0.04), Vector3(0, 0.0, -0.16), 0xffd08a, {"mat": B.glow_mat(0xffc060, 3.0), "noshadow": true})
	_flash_mesh.rotation.z = PI / 4.0
	_flash_mesh.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_place_cam(0.0)


func _leave_fps() -> void:
	Engine.time_scale = 1.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_gun):
		_gun.queue_free()
	cam.near = _old_near
	cam.fov = _old_fov
	pl.human.visible = true
	Game.fps_mode = false

	if is_instance_valid(hud):
		hud.queue_free()
	for m in _marks:
		if is_instance_valid(m):
			(m as Node).queue_free()


func _place_cam(delta: float) -> void:
	var moving := pl.velocity.length() > 0.3
	_bob += delta * (9.0 if pl.velocity.length() > 4.0 else 6.5) if moving else 0.0
	var bob := Vector3(sin(_bob) * 0.025, absf(cos(_bob)) * 0.03, 0) if moving else Vector3.ZERO
	cam.global_position = pl.global_position + Vector3(0, EYE, 0)
	cam.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch + _kick * 0.05)
	cam.global_position += cam.global_basis * bob
	if is_instance_valid(_gun):
		_gun.position = GUN_POS + Vector3(0, -_kick * 0.02, _kick * 0.06) + Vector3(sin(_bob * 0.5) * 0.01, 0, 0)
		_gun.rotation.x = _kick * 0.35
		_gun.rotation.y = 0.06
		var reload_k := 0.0
		if _reload_t > 0.0:
			reload_k = sin(clampf(1.0 - _reload_t / RELOAD, 0.0, 1.0) * PI)
		_gun.rotation.z = reload_k * 0.9
		_gun.position.y -= reload_k * 0.08


# ============================ ИНТЕРФЕЙС ============================

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 11
	add_child(hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)
	_hurt = ColorRect.new()
	_hurt.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt.color = Color(0.6, 0.0, 0.0, 0.0)
	_hurt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_hurt)
	_cross = Control.new()
	_cross.set_anchors_preset(Control.PRESET_CENTER)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	root.add_child(_cross)
	_ammo_l = _lbl(30, HORIZONTAL_ALIGNMENT_RIGHT)
	_ammo_l.anchor_left = 1.0
	_ammo_l.anchor_right = 1.0
	_ammo_l.anchor_top = 1.0
	_ammo_l.anchor_bottom = 1.0
	_ammo_l.offset_left = -320
	_ammo_l.offset_right = -40
	_ammo_l.offset_top = -80
	_ammo_l.offset_bottom = -30
	root.add_child(_ammo_l)
	var hp_bg := ColorRect.new()
	hp_bg.color = Color(0, 0, 0, 0.55)
	hp_bg.anchor_top = 1.0
	hp_bg.anchor_bottom = 1.0
	hp_bg.offset_left = 40
	hp_bg.offset_right = 340
	hp_bg.offset_top = -58
	hp_bg.offset_bottom = -40
	hp_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hp_bg)
	_hp_fill = ColorRect.new()
	_hp_fill.color = Color(0.78, 0.2, 0.16)
	_hp_fill.position = Vector2(2, 2)
	_hp_fill.size = Vector2(296, 14)
	hp_bg.add_child(_hp_fill)
	var hpl := _lbl(15, HORIZONTAL_ALIGNMENT_LEFT)
	hpl.text = "Здоровье"
	hpl.anchor_top = 1.0
	hpl.anchor_bottom = 1.0
	hpl.offset_left = 40
	hpl.offset_right = 340
	hpl.offset_top = -84
	hpl.offset_bottom = -60
	root.add_child(hpl)
	_left_l = _lbl(22, HORIZONTAL_ALIGNMENT_CENTER)
	_left_l.anchor_left = 0.3
	_left_l.anchor_right = 0.7
	_left_l.offset_top = 22
	_left_l.offset_bottom = 60
	root.add_child(_left_l)
	_hint_l = _lbl(16, HORIZONTAL_ALIGNMENT_CENTER)
	_hint_l.anchor_left = 0.15
	_hint_l.anchor_right = 0.85
	_hint_l.anchor_top = 1.0
	_hint_l.anchor_bottom = 1.0
	_hint_l.offset_top = -34
	_hint_l.offset_bottom = -10
	_hint_l.text = "Мышь — целиться   ·   ЛКМ — выстрел   ·   R — перезарядка   ·   WASD, Shift — бегом   ·   магазины с убитых подбираются сами"
	_hint_l.modulate.a = 0.75
	root.add_child(_hint_l)
	_dead_l = _lbl(46, HORIZONTAL_ALIGNMENT_CENTER)
	_dead_l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dead_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dead_l.visible = false
	root.add_child(_dead_l)


func _lbl(size: int, align: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", UI.serif)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(0.93, 0.91, 0.86))
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _draw_cross() -> void:
	var col := Color(1.0, 0.35, 0.3) if _hit_t > 0.0 else Color(0.95, 0.93, 0.88, 0.85)
	var gap := 6.0 + _kick * 10.0 + (4.0 if pl.velocity.length() > 0.5 else 0.0)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		_cross.draw_line(d * gap, d * (gap + 9.0), Color(0, 0, 0, 0.6), 4.0)
		_cross.draw_line(d * gap, d * (gap + 9.0), col, 2.0)
	_cross.draw_circle(Vector2.ZERO, 1.6, col)


func _update_hud() -> void:
	if _reload_t > 0.0:
		_ammo_l.text = "перезарядка…"
	else:
		_ammo_l.text = "%d / %d" % [ammo, reserve] if (ammo > 0 or reserve > 0) else "нет патронов — подбери магазин"
	_hp_fill.size.x = 296.0 * clampf(hp / HP_MAX, 0.0, 1.0)
	var left := 0
	for e in enemies:
		if e.alive:
			left += 1
	_left_l.text = "Противников: %d" % left if left > 0 else ""
	_hurt.color.a = maxf(_hurt.color.a - get_process_delta_time() * 0.9, (1.0 - hp / HP_MAX) * 0.28)
	_cross.queue_redraw()


# ============================ БОЙ ============================

func _start_fight() -> void:
	for e in enemies:
		if is_instance_valid(e.hm):
			e.hm.queue_free()
	enemies.clear()
	hp = HP_MAX
	ammo = MAG
	reserve = RESERVE
	for p in _pickups:
		if is_instance_valid(p.node):
			(p.node as Node).queue_free()
	_pickups.clear()
	_reset_allies()
	_reload_t = 0.0
	wave = -1
	pl.teleport(cfg.get("start", pl.global_position), 0.0)
	yaw = float(cfg.get("yaw", 0.0))
	pitch = -0.05
	_next_wave()
	running = true


func _next_wave() -> void:
	wave += 1
	var waves: Array = cfg.get("waves", [])
	if wave >= waves.size():
		_win()
		return
	for i in (waves[wave] as Array).size():
		var d: Dictionary = waves[wave][i]
		_spawn_enemy(d, i == 0 and d.get("kind", "") == "guard")
	_allies_advance()
	if wave > 0:
		Au.sfx("door", -2.0)
		_bark(cfg.get("wave_bark", ["enemy", "Наверх! Их там немного!"]))


func _spawn_enemy(d: Dictionary, rusher: bool = false) -> void:
	var hm := Human.new(d.get("style", {}))
	lv.add_child(hm)
	hm.position = d.pos
	hm.pose = "aim"
	hm.show_gun(true)
	hm.face_pos(pl.global_position)
	var body := StaticBody3D.new()
	body.collision_layer = 2
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	var sc: float = float(d.get("style", {}).get("scale", 1.0))
	cap.radius = 0.3 * sc
	cap.height = 1.82 * sc
	cs.shape = cap
	cs.position.y = 0.91 * sc
	body.add_child(cs)
	hm.add_child(body)
	var e := {"hm": hm, "body": body, "hp": 3 if d.get("kind", "") == "elite" else 2, "kind": d.get("kind", "guard"),
		"cover": d.get("cover", [d.pos]), "t": randf_range(0.3, 1.1) + float(enemies.size() % 3) * 0.25,
		"state": "wait", "alive": true, "lost": 0.0, "scale": sc, "relocate": randf_range(7.0, 11.0), "rush": rusher, "aim_ally": null}
	body.set_meta("enemy", enemies.size())
	enemies.append(e)


func _spawn_allies() -> void:
	var i := 0
	for a in cfg.get("allies", []):
		var hm := Human.new(a.get("style", {}))
		lv.add_child(hm)
		hm.position = a.pos
		hm.pose = "aim"
		hm.show_gun(true)
		hm.rotation.y = float(a.get("rot", -PI / 2.0))
		allies.append({"hm": hm, "t": randf_range(0.6, 1.6), "state": "fight", "spk": a.get("spk", ""), "hurt": 0.0,
			"home": a.pos, "slot": i, "rot": float(a.get("rot", -PI / 2.0))})
		i += 1


## После гибели героя союзники возвращаются к входу.
func _reset_allies() -> void:
	for a in allies:
		var hm: Human = a.hm
		if not is_instance_valid(hm):
			continue
		hm._target = null
		hm.position = a.home
		hm.rotation.y = a.rot
		hm.pose = "aim"
		hm.show_gun(true)
		a.state = "fight"
		a.t = randf_range(0.6, 1.6)
		a.hurt = 0.0


## Укрытия союзников на волну: cfg.ally_cover[волна] — список точек; каждый берёт свою.
func _ally_cover_for(a: Dictionary) -> Variant:
	var sets: Array = cfg.get("ally_cover", [])
	if sets.is_empty():
		return null
	var pts: Array = sets[clampi(wave, 0, sets.size() - 1)]
	if pts.is_empty():
		return null
	return pts[(int(a.slot) + (1 if a.hurt > 0.0 else 0)) % pts.size()]


## Новая волна: союзники перебегают на рубеж волны.
func _allies_advance() -> void:
	for a in allies:
		var to: Variant = _ally_cover_for(a)
		if to != null and is_instance_valid(a.hm):
			_ally_move(a, to, randf_range(0.2, 1.2))


func _ally_move(a: Dictionary, to: Vector3, delay: float) -> void:
	a.state = "move"
	await get_tree().create_timer(delay, false).timeout
	if not running or not is_instance_valid(a.hm):
		return
	var hm: Human = a.hm
	hm.pose = "stand"
	await hm.walk_to(to, 3.4)
	if is_instance_valid(hm):
		hm.pose = "aim"
		a.state = "fight"
		a.t = randf_range(0.3, 0.9)


func _ally_think(a: Dictionary, delta: float) -> void:
	var hm: Human = a.hm
	if not is_instance_valid(hm):
		return
	a.hurt = maxf(0.0, a.hurt - delta)
	if a.state != "fight":
		return
	a.t -= delta
	var tgt: Variant = _nearest_visible_enemy(hm)
	if tgt != null:
		hm.face_pos((tgt.hm as Human).global_position)
	if a.t > 0.0:
		return
	a.t = randf_range(0.9, 1.7)
	if tgt == null:
		return
	var to_pos: Vector3 = (tgt.hm as Human).global_position + Vector3(0, 1.2, 0)
	var dist := hm.global_position.distance_to(to_pos)
	_muzzle(hm, -11.0)
	var hit := randf() < clampf(0.5 - dist * 0.02, 0.18, 0.42)
	var miss := Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.5), randf_range(-0.6, 0.6))
	_tracer(hm.gun.global_position + hm.global_basis.z * 0.25, to_pos + (Vector3.ZERO if hit else miss))
	if hit:
		_blood(to_pos, (to_pos - hm.global_position).normalized())
		_damage(tgt, 1, false)
		if not tgt.alive:
			_ally_bark(a, "kill")


## Ближайший враг, которого видно из точки человека (стены, колонны, мебель на слое 1 закрывают).
func _nearest_visible_enemy(hm: Human) -> Variant:
	var best: Variant = null
	var bd := 1e9
	var eye := hm.global_position + Vector3(0, 1.5, 0)
	for e in enemies:
		if not e.alive or not is_instance_valid(e.hm):
			continue
		var p: Vector3 = (e.hm as Human).global_position + Vector3(0, 1.3, 0)
		var d := eye.distance_to(p)
		if d >= bd:
			continue
		if _clear(eye, p):
			bd = d
			best = e
	return best


func _clear(a: Vector3, b: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collision_mask = 1
	q.exclude = [pl.get_rid()]
	return pl.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Короткие реплики союзников (озвучка собирается gen_voice из вызовов _bark).
func _ally_bark(a: Dictionary, what: String) -> void:
	if _bark_cd > 0.0:
		return
	_bark_cd = 6.0
	match [a.spk, what]:
		["marc", "kill"]:
			_bark(["marc", "Один готов. Не высовывайся."])
		["marc", "hurt"]:
			_bark(["marc", "Задело! Ничего, держусь."])
		["fisher", "kill"]:
			_bark(["fisher", "Есть! Лёг, голубчик."])
		["fisher", "hurt"]:
			_bark(["fisher", "Прижали меня! Прикрой!"])
		["son", "kill"]:
			_bark(["son", "Попал! Я попал!"])
		["son", "hurt"]:
			_bark(["son", "Они по мне бьют! Отхожу!"])
		["gromov", "kill"]:
			_bark(["gromov", "Минус один. Работаем дальше."])
		["gromov", "hurt"]:
			_bark(["gromov", "Царапина. Слева их двое!"])
		_:
			_bark_cd = 0.0


func _guests_flee() -> void:
	var exit: Vector3 = cfg.get("exit", Vector3(10, 0, 4.6))
	var i := 0
	for id in cfg.get("flee", []):
		var hm: Human = lv.npcs.get(id)
		if hm == null or not is_instance_valid(hm):
			continue
		lv.remove_inter(id)
		hm.pose = "stand"
		hm.mood = ""
		i += 1
		_flee(id, hm, exit + Vector3(0, 0, randf_range(-0.8, 0.8)), 0.1 * i)


func _flee(id: String, hm: Human, to: Vector3, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	if not is_instance_valid(hm):
		return
	await hm.walk_to(to, 4.6)
	if is_instance_valid(lv):
		lv.remove_npc(id)


func _bark(line: Array) -> void:
	if line.size() < 2:
		return
	var spk: String = line[0]
	var text: String = line[1]
	var name: String = UI.SPEAKERS.get(spk, {}).get("name", "")
	UI.hint(("%s: %s" % [name, text]) if name != "" else text)
	var dur: float = Au.voice(spk, text)
	await get_tree().create_timer(maxf(dur, 1.8) + 0.6, false).timeout
	if running:
		UI.hint("")


# ============================ ЦИКЛ ============================

func _process(delta: float) -> void:
	if not running:
		return
	if Game.paused or get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_fire_t -= delta
	_hit_t -= delta
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	_flash.light_energy = move_toward(_flash.light_energy, 0.0, delta * 60.0)
	_flash_mesh.visible = _flash.light_energy > 2.0
	if _reload_t > 0.0:
		_reload_t -= delta
		if _reload_t <= 0.0:
			var take := mini(MAG - ammo, reserve)
			ammo += take
			reserve -= take
	_bark_cd -= delta
	# замедление времени после выстрела в голову (считаем в реальном времени)
	if _slow_t > 0.0:
		_slow_t -= delta / maxf(Engine.time_scale, 0.05)
		if _slow_t <= 0.0:
			Engine.time_scale = 1.0
	_calm_t += delta
	if _calm_t > 4.0 and hp < HP_MAX:
		hp = minf(HP_MAX, hp + delta * 12.0)
	_place_cam(delta)
	_update_hud()
	if _wave_t > 0.0:
		_wave_t -= delta
		if _wave_t <= 0.0:
			_next_wave()


func _physics_process(delta: float) -> void:
	if not running or Game.paused or get_tree().paused:
		return
	# ходьба
	var f := float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S))
	var r := float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A))
	var dir := Vector3(-sin(yaw), 0, -cos(yaw)) * f + Vector3(cos(yaw), 0, -sin(yaw)) * r
	if dir.length() > 0.01:
		dir = dir.normalized()
	pl.velocity = dir * (RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK)
	if dir != Vector3.ZERO:
		pl.move_and_slide()
		pl.global_position.y = 0.0
		pl._steps(pl.get_real_velocity().length() * delta)
	else:
		pl.velocity = Vector3.ZERO
	if Game.args.has("fps_bot"):
		_bot_aim()
	# враги
	for e in enemies:
		if e.alive:
			_enemy_think(e, delta)
	# союзники: укрытия, цели, огонь
	for a in allies:
		_ally_think(a, delta)
	# магазины с убитых
	for p in _pickups.duplicate():
		if not is_instance_valid(p.node):
			_pickups.erase(p)
			continue
		var pn: Node3D = p.node
		pn.rotation.y += delta * 2.0
		if Vector2(pn.global_position.x - pl.global_position.x, pn.global_position.z - pl.global_position.z).length() < PICK_R:
			reserve += int(p.n)
			Au.sfx("bolt", -10.0, 1.5)
			UI.hint("+%d патронов" % int(p.n))
			pn.queue_free()
			_pickups.erase(p)


## Проверка боя без человека (--fps_bot): целится в ближайшего видимого врага и стреляет.
func _bot_aim() -> void:
	var best: Variant = null
	var bd := 1e9
	for e in enemies:
		if not e.alive:
			continue
		var p: Vector3 = (e.hm as Human).global_position + Vector3(0, 1.2, 0)
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, p)
		q.collision_mask = 1
		q.exclude = [pl.get_rid()]
		if not pl.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			continue
		var d := cam.global_position.distance_to(p)
		if d < bd:
			bd = d
			best = p
	if best == null:
		yaw += 0.02
		return
	var to: Vector3 = (best as Vector3) - cam.global_position
	yaw = atan2(-to.x, -to.z)
	pitch = atan2(to.y, Vector2(to.x, to.z).length())
	if _fire_t <= 0.0:
		_shoot()


func _random_enemy() -> Variant:
	var alive: Array = enemies.filter(func(e): return e.alive)
	return null if alive.is_empty() else alive[randi() % alive.size()]


func _unhandled_input(event: InputEvent) -> void:
	if not running or Game.paused:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		yaw -= mm.relative.x * SENS
		pitch = clampf(pitch - mm.relative.y * SENS, -1.2, 1.2)
	elif event is InputEventMouseButton and event.pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_shoot()
	elif event is InputEventKey and event.pressed and not event.echo:
		var k: int = (event as InputEventKey).physical_keycode
		if k == KEY_R:
			_start_reload()
		elif k == KEY_SPACE:
			_shoot()


func _start_reload() -> void:
	if _reload_t > 0.0 or ammo == MAG or reserve <= 0:
		return
	_reload_t = RELOAD
	Au.sfx("bolt", -8.0, 1.2)


func _shoot() -> void:
	if _reload_t > 0.0 or _fire_t > 0.0:
		return
	if ammo <= 0:
		Au.sfx("blip", -10.0, 0.6)
		_start_reload()
		return
	ammo -= 1
	_fire_t = FIRE_GAP
	_kick = 1.0
	_flash.light_energy = 4.0
	Au.sfx("gunshot", -5.0, randf_range(0.96, 1.06))
	Game.shake(0.05)
	var from := cam.global_position
	var spread := 0.004 + (0.014 if pl.velocity.length() > 0.5 else 0.0)
	var dir := (-cam.global_basis.z + cam.global_basis.x * randf_range(-spread, spread) + cam.global_basis.y * randf_range(-spread, spread)).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 60.0)
	q.collision_mask = 1 | 2
	q.exclude = [pl.get_rid()]
	var hit := pl.get_world_3d().direct_space_state.intersect_ray(q)
	var muzzle_p := _gun.global_position + (-cam.global_basis.z) * 0.22 + cam.global_basis.y * 0.03
	if hit.is_empty():
		_tracer(muzzle_p, from + dir * 40.0)
		return
	_tracer(muzzle_p, hit.position)
	var col: Object = hit.collider
	if col != null and col.has_meta("enemy"):
		var e: Dictionary = enemies[int(col.get_meta("enemy"))]
		var head: bool = (hit.position as Vector3).y > (e.hm as Human).global_position.y + HEAD_Y * float(e.scale)
		_blood(hit.position, dir)
		_damage(e, 3 if head else 1, true)
		if head and not e.alive:
			_slowmo()
	else:
		_bullet_mark(hit.position, hit.normal)
	if ammo == 0:
		_start_reload()


## Выстрел в голову насмерть — на миг замедляем время.
func _slowmo() -> void:
	Engine.time_scale = 0.3
	_slow_t = 0.55
	UI.hint("В голову.")


func _damage(e: Dictionary, dmg: int, by_player: bool) -> void:
	if not e.alive:
		return
	e.hp -= dmg
	var hm: Human = e.hm
	if by_player:
		_hit_t = 0.18
		Au.sfx("punch", -10.0, 1.3)
	if e.hp <= 0:
		e.alive = false
		if is_instance_valid(e.body):
			e.body.queue_free()
		hm._target = null
		hm.show_gun(false)
		hm.play("fall", true)
		Au.sfx("fall", -6.0)
		kills += 1
		_drop_mag(hm.global_position + hm.global_basis.z * 0.6)
		var left := 0
		for o in enemies:
			if o.alive:
				left += 1
		if left == 0 and _wave_t <= 0.0:
			_wave_t = 1.6
	else:
		hm.play("hit_body")
		if e.state == "fight":
			e.t = maxf(e.t, 0.5)


func _bullet_mark(p: Vector3, n: Vector3) -> void:
	if p.distance_to(cam.global_position) < 0.6:
		return          # в упор след не рисуем — он заслонил бы полэкрана
	# плоская тёмная отметина на поверхности (не шарик)
	var m := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(0.045, 0.045)
	m.mesh = qm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.04, 0.035)
	mat.roughness = 1.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lv.add_child(m)
	m.global_position = p + n * 0.004
	var up := Vector3.UP if absf(n.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	m.look_at(m.global_position + n, up)
	m.rotate_object_local(Vector3.UP, PI)
	_marks.append(m)
	if _marks.size() > 40:
		var old: Node = _marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()


## Вспышка у ствола персонажа и звук выстрела.
func _muzzle(hm: Human, vol: float) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.45)
	l.omni_range = 5.0
	l.light_energy = 6.0
	lv.add_child(l)
	l.global_position = hm.gun.global_position + hm.global_basis.z * 0.25
	var tw := l.create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.09)
	tw.tween_callback(l.queue_free)
	Au.sfx("gunshot", vol, randf_range(0.9, 1.08))


# ============================ ИИ ВРАГОВ ============================

func _enemy_think(e: Dictionary, delta: float) -> void:
	var hm: Human = e.hm
	if not is_instance_valid(hm):
		e.alive = false
		return
	e.t -= delta
	e.relocate -= delta
	match e.state:
		"wait":
			if e.t <= 0.0:
				var covers: Array = e.cover
				var to: Vector3 = covers[randi() % covers.size()]
				if e.rush and randf() < 0.6:
					# штурмовик: рывок к герою, останавливается в паре метров
					var away: Vector3 = hm.global_position - pl.global_position
					away.y = 0.0
					to = pl.global_position + away.normalized() * 2.6
					if randf() < 0.4:
						_bark(["enemy", "Он один! Дави его!"])
				hm.walk_to(to, 3.6 if e.rush else (2.9 if e.kind == "guard" else 2.4))
				e.state = "move"
		"move":
			if hm._target == null:
				e.state = "fight"
				e.t = randf_range(0.5, 1.1)
				e.relocate = randf_range(7.0, 11.0)
		"fight":
			# цель: герой, если его видно; иначе (или иногда) — ближайший видимый союзник
			if e.t <= 0.0:
				e.t = randf_range(1.2, 2.1) if e.kind == "guard" else randf_range(0.95, 1.7)
				if e.rush:
					e.t *= 0.7
				var ally: Variant = _visible_ally(hm)
				var see_pl := _sees_player(hm)
				e.aim_ally = ally if (ally != null and (not see_pl or randf() < 0.3)) else null
				if e.aim_ally != null:
					e.lost = 0.0
					_enemy_fire_ally(e, e.aim_ally)
				elif see_pl:
					e.lost = 0.0
					_enemy_fire(e)
				else:
					e.lost += 1.0
			var aim_a: Variant = e.get("aim_ally")
			hm.face_pos((aim_a.hm as Human).global_position if aim_a != null and is_instance_valid(aim_a.hm) else pl.global_position)
			if e.lost >= 3.0 or e.relocate <= 0.0:
				e.lost = 0.0
				e.state = "wait"
				e.t = 0.0


func _sees_player(hm: Human) -> bool:
	var eye := hm.global_position + Vector3(0, 1.5, 0)
	var target := pl.global_position + Vector3(0, 1.35, 0)
	var q := PhysicsRayQueryParameters3D.create(eye, target)
	q.collision_mask = 1
	q.exclude = [pl.get_rid()]
	return pl.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _enemy_fire(e: Dictionary) -> void:
	var hm: Human = e.hm
	_muzzle(hm, -3.0)
	var dist := hm.global_position.distance_to(pl.global_position)
	# трассер проходит рядом с камерой — видно, откуда стреляют
	var near := cam.global_position + Vector3(randf_range(-0.5, 0.5), randf_range(-0.35, 0.2), randf_range(-0.5, 0.5))
	_tracer(hm.gun.global_position + hm.global_basis.z * 0.25, near)
	var chance := clampf(0.6 - dist * 0.04, 0.14, 0.52) * accuracy
	if pl.velocity.length() > 0.5:
		chance *= 0.6
	if e.kind == "elite":
		chance *= 1.1
	if randf() < chance:
		hp -= randf_range(9.0, 15.0)
		_calm_t = 0.0
		_hurt.color.a = 0.45
		Game.shake(0.12)
		Au.sfx("punch", -4.0, 0.7)
		if hp <= 0.0:
			_die()
	else:
		Au.sfx("whoosh1", -14.0, randf_range(1.3, 1.7))


func _die() -> void:
	running = false
	Engine.time_scale = 1.0
	_slow_t = 0.0
	deaths += 1
	accuracy = maxf(0.45, accuracy * 0.8)
	pl.velocity = Vector3.ZERO
	_dead_l.text = "Ранен. Ещё раз — осторожнее."
	_dead_l.visible = true
	var tw := create_tween()
	tw.tween_property(_hurt, "color:a", 0.85, 0.5)
	await get_tree().create_timer(2.2, false).timeout
	_dead_l.visible = false
	for m in _marks:
		if is_instance_valid(m):
			(m as Node).queue_free()
	_marks.clear()
	_start_fight()
	_hurt.color.a = 0.0
	if deaths >= 2:
		_bark(["think", "Не стоять на месте. Колонны. Диваны. Стрелять из-за укрытия."])


func _win() -> void:
	running = false
	for a in allies:
		if is_instance_valid(a.hm):
			(a.hm as Human).show_gun(false)
			(a.hm as Human).pose = "stand"
	Game.log_line("    [перестрелка] победа: убито %d, смертей %d" % [kills, deaths])
	if Game.args.has("fps_bot"):
		print("FPS DONE kills=%d deaths=%d" % [kills, deaths])
	UI.hint("")
	await get_tree().create_timer(0.8, false).timeout
	_finished.emit()


# ============================ СОЮЗНИКИ ПОД ОГНЁМ, ЭФФЕКТЫ ============================

func _visible_ally(hm: Human) -> Variant:
	var eye := hm.global_position + Vector3(0, 1.5, 0)
	var best: Variant = null
	var bd := 1e9
	for a in allies:
		if not is_instance_valid(a.hm) or a.state != "fight":
			continue
		var p: Vector3 = (a.hm as Human).global_position + Vector3(0, 1.3, 0)
		var d := eye.distance_to(p)
		if d < bd and _clear(eye, p):
			bd = d
			best = a
	return best


## Враг стреляет по союзнику: попадание не убивает (союзники нужны в финале), но гонит в другое укрытие.
func _enemy_fire_ally(e: Dictionary, a: Dictionary) -> void:
	var hm: Human = e.hm
	var ah: Human = a.hm
	_muzzle(hm, -6.0)
	var to_pos := ah.global_position + Vector3(0, 1.25, 0)
	var hit := randf() < 0.3
	_tracer(hm.gun.global_position + hm.global_basis.z * 0.25, to_pos + (Vector3.ZERO if hit else Vector3(randf_range(-0.7, 0.7), randf_range(-0.3, 0.6), randf_range(-0.7, 0.7))))
	if not hit:
		return
	_blood(to_pos, (to_pos - hm.global_position).normalized())
	ah.play("hit_body")
	_ally_bark(a, "hurt")
	if a.hurt <= 0.0:
		a.hurt = 6.0
		var to: Variant = _ally_cover_for(a)
		if to != null:
			_ally_move(a, to, 0.3)


## Светящийся след пули.
func _tracer(a: Vector3, b: Vector3) -> void:
	var len := a.distance_to(b)
	if len < 0.3:
		return
	var m := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.006
	cm.bottom_radius = 0.006
	cm.height = len
	cm.radial_segments = 4
	cm.rings = 1
	m.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.85, 0.55, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.75, 0.4)
	mat.emission_energy_multiplier = 4.0
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lv.add_child(m)
	var mid := (a + b) * 0.5
	var dir := (b - a).normalized()
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x := dir.cross(up).normalized()
	m.global_transform = Transform3D(Basis(x, dir, x.cross(dir)), mid)
	var tw := m.create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.09)
	tw.tween_callback(m.queue_free)


## Тёмно-красные брызги при попадании.
func _blood(p: Vector3, dir: Vector3) -> void:
	var ps := CPUParticles3D.new()
	ps.one_shot = true
	ps.emitting = false
	ps.amount = 14
	ps.lifetime = 0.45
	ps.explosiveness = 1.0
	ps.direction = dir
	ps.spread = 35.0
	ps.initial_velocity_min = 1.2
	ps.initial_velocity_max = 3.0
	ps.gravity = Vector3(0, -9.0, 0)
	ps.scale_amount_min = 0.5
	ps.scale_amount_max = 1.0
	var sm := SphereMesh.new()
	sm.radius = 0.018
	sm.height = 0.036
	sm.radial_segments = 6
	sm.rings = 3
	ps.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.02, 0.02)
	mat.roughness = 0.4
	ps.material_override = mat
	lv.add_child(ps)
	ps.global_position = p
	ps.emitting = true
	get_tree().create_timer(1.2, false).timeout.connect(ps.queue_free)


## Магазин, выпавший у убитого: подбирается, если пройти рядом.
func _drop_mag(at: Vector3) -> void:
	var n := Node3D.new()
	lv.add_child(n)
	n.global_position = Vector3(at.x, 0.03, at.z)
	B.box(n, Vector3(0.05, 0.03, 0.13), Vector3.ZERO, 0x2a2a2e, {"metal": 0.8, "rough": 0.35})
	B.box(n, Vector3(0.02, 0.012, 0.03), Vector3(0, 0.02, -0.05), 0xc9a45a, {"metal": 0.9, "rough": 0.3})
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.85, 0.5)
	glow.light_energy = 0.6
	glow.omni_range = 0.9
	glow.position = Vector3(0, 0.2, 0)
	n.add_child(glow)
	_pickups.append({"node": n, "n": 8})


# ============================ РУКА ОТ ПЕРВОГО ЛИЦА ============================

## Модель героя у камеры: всё, кроме правой руки, схлопнуто; рука вытянута вперёд, пальцы на рукояти.
func _real_arm() -> bool:
	var id := "hero" if BodyRig.available("hero") else "man_suit"
	if not BodyRig.available(id):
		return false
	var model: Node3D = (load(BodyRig.DIR + id + ".glb") as PackedScene).instantiate()
	var skel: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0] if not model.find_children("*", "Skeleton3D", true, false).is_empty() else null
	if skel == null:
		model.free()
		return false
	_gun.add_child(model)
	model.rotation.y = PI                    # модель смотрит в +Z, камера — в −Z
	# правая рука героя — та, что в покое лежит по −X модели (после разворота — справа на экране)
	var side := "_r"
	var ua := skel.find_bone("upperarm_r")
	if ua >= 0 and skel.get_bone_global_rest(ua).origin.x > 0.0:
		side = "_l"
	var keep := {}
	for nm in ["Root", "pelvis", "spine_01", "spine_02", "spine_03", "clavicle" + side, "upperarm" + side, "lowerarm" + side, "hand" + side]:
		keep[nm] = true
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		var finger := bn.ends_with(side) and (bn.begins_with("index") or bn.begins_with("middle") or bn.begins_with("ring") or bn.begins_with("pinky") or bn.begins_with("thumb"))
		if not keep.has(bn) and not finger:
			skel.set_bone_pose_scale(i, Vector3.ONE * 0.001)
	# корпус не трогаем: масштаб наследуют дочерние кости (рука сплющилась бы), а изнутри его и так не видно
	for part in model.find_children("*", "MeshInstance3D", true, false):
		var pn := String(part.name)
		if pn.contains("fedora") or pn.contains("cap") or pn.contains("glasses") or pn.contains("mask") or pn.contains("short") or pn.contains("eye") or pn.contains("teeth"):
			(part as MeshInstance3D).visible = false
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# рука вперёд (в пространстве скелета модели «вперёд» — это +Z), чуть внутрь и вверх
	var fwd := Vector3(0.12, 0.06, 1.0).normalized()
	for nm in ["upperarm" + side, "lowerarm" + side, "hand" + side]:
		_aim_bone(skel, skel.find_bone(nm), fwd if nm != "upperarm" + side else Vector3(0.05, -0.25, 1.0).normalized())
	# пальцы обхватывают рукоять
	for i in skel.get_bone_count():
		var bn := skel.get_bone_name(i)
		if not bn.ends_with(side):
			continue
		var curl := 0.0
		for f in ["index", "middle", "ring", "pinky"]:
			if bn.begins_with(f + "_0"):
				curl = [1.2, 1.5, 1.1][clampi(int(bn.substr(f.length() + 2, 1)) - 1, 0, 2)]
		if bn.begins_with("thumb_0"):
			curl = [0.3, 0.6, 0.5][clampi(int(bn.substr(7, 1)) - 1, 0, 2)]
		if curl > 0.0:
			skel.set_bone_pose_rotation(i, skel.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.RIGHT, curl))
	skel.force_update_all_bone_transforms()
	# запястье — сразу за рукоятью пистолета
	var hb := skel.find_bone("hand" + side)
	var wrist_m: Vector3 = skel.get_bone_global_pose(hb).origin
	var to_gun := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * (skel.transform * wrist_m)
	model.position = Vector3(0.0, -0.08, 0.065) - to_gun
	return true


## Повернуть кость так, чтобы её ось (Y) смотрела вдоль dir (в пространстве скелета).
func _aim_bone(skel: Skeleton3D, bi: int, dir: Vector3) -> void:
	if bi < 0:
		return
	skel.force_update_all_bone_transforms()
	var p := skel.get_bone_parent(bi)
	var pg: Transform3D = skel.get_bone_global_pose(p) if p >= 0 else Transform3D.IDENTITY
	var rest_g: Basis = (pg * skel.get_bone_rest(bi)).basis.orthonormalized()
	var q := Quaternion(rest_g.y.normalized(), dir.normalized())
	var want := Basis(q) * rest_g
	var loc := pg.basis.orthonormalized().inverse() * want
	skel.set_bone_pose_rotation(bi, loc.get_rotation_quaternion())