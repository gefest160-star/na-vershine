@tool
extends Node3D
## Просмотр локаций прямо во вкладке «3D» редактора.
## Откройте preview/level_preview.tscn, выберите узел «Просмотр локаций» и меняйте параметры справа в «Инспекторе».
## Постройка не сохраняется в сцену: дети создаются без владельца и живут только в редакторе.

const LOCATIONS := "apartment,restaurant,station,penthouse,gromov,shop,tower,reiner,mansion,pier,cabinet"

@export_enum("apartment", "restaurant", "station", "penthouse", "gromov", "shop", "tower", "reiner", "mansion", "pier", "cabinet") var location: String = "restaurant":
	set(v):
		location = v
		_queue()
@export_range(1, 5) var chapter: int = 1:
	set(v):
		chapter = v
		_queue()
@export_group("Стены (убрать, чтобы заглянуть внутрь)")
@export var hide_front: bool = true:
	set(v):
		hide_front = v
		_queue()
@export var hide_back: bool = false:
	set(v):
		hide_back = v
		_queue()
@export var hide_left: bool = false:
	set(v):
		hide_left = v
		_queue()
@export var hide_right: bool = false:
	set(v):
		hide_right = v
		_queue()
@export_group("")
## Дождь за окнами не показывается; здесь меняется только свет и туман главы.
@export var weather_light: bool = true:
	set(v):
		weather_light = v
		_queue()
## Точки взаимодействия (двери, предметы) — жёлтые шарики с подписью.
@export var show_interactions: bool = true:
	set(v):
		show_interactions = v
		_queue()
## Нажмите, чтобы пересобрать локацию (после правки кода в levels.gd).
@export var rebuild: bool = false:
	set(v):
		rebuild = false
		_queue()

var _holder: Node3D
var _pending: bool = false


func _ready() -> void:
	if not Engine.is_editor_hint():
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--loc="):
				location = a.substr(6)
			elif a.begins_with("--ch="):
				chapter = int(a.substr(5))
	if "--sweep" in OS.get_cmdline_user_args():
		_sweep.call_deferred()
		return
	_queue()


## Проверка: построить каждую локацию в каждой главе (запуск: godot --editor ... -- --sweep).
func _sweep() -> void:
	var n := 0
	for ch in range(1, 6):
		for loc in LOCATIONS.split(","):
			chapter = ch
			location = loc
			_build()
			n += 1
	print("[превью] прогон завершён: %d построек" % n)


func _queue() -> void:
	if not is_inside_tree() or _pending:
		return
	_pending = true
	_build.call_deferred()


func _build() -> void:
	_pending = false
	if is_instance_valid(_holder):
		remove_child(_holder)
		_holder.free()
	_holder = Node3D.new()
	_holder.name = "Построено кодом"
	add_child(_holder)

	Levels.chapter = chapter
	B.light_mul = Weather.LIGHT_MUL[chapter]
	var lv: Level = Levels.build(location)
	_holder.add_child(lv)
	for pair in [["front", hide_front], ["back", hide_back], ["left", hide_left], ["right", hide_right]]:
		if pair[1] and not lv.outdoor:
			lv._set_wall(pair[0], true)

	_environment(lv)
	if show_interactions:
		_markers(lv)
	print("[превью] %s, глава %d: %d точек, %d персонажей" % [location, chapter, lv.inter.size(), lv.npcs.size()])
	if not Engine.is_editor_hint():
		_run_camera(lv)


## При запуске сцены клавишей F6 в игре нужна своя камера: смотрим на комнату спереди сверху.
func _run_camera(lv: Level) -> void:
	UI.hide_menu()                       # автозагрузки игры работают и здесь: прячем меню и затемнение
	UI.fade_rect.color.a = 0.0
	Au.music_stop_now()
	var cam := Camera3D.new()
	cam.fov = 50.0
	cam.far = 400.0
	_holder.add_child(cam)
	if lv.outdoor:
		cam.position = Vector3(6.0, 7.0, 6.0)
		cam.look_at(Vector3(0, 1.0, -6.0))
	else:
		cam.position = Vector3(0, lv.h * 1.2 + lv.d * 0.3, lv.d * 0.72 + 3.0)
		cam.look_at(Vector3(0, 1.0, -lv.d * 0.05))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--far="):        # вид снаружи издалека: --far=угол_в_градусах
			var ang := deg_to_rad(float(a.substr(6)))
			var r := maxf(lv.w, lv.d) * 2.2 + 10.0
			cam.position = Vector3(sin(ang) * r, lv.h + r * 0.45, cos(ang) * r)
			cam.look_at(Vector3(0, -lv.city_elev * 0.4, 0))
	cam.make_current()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			var path := a.substr(6)
			await get_tree().create_timer(2.0).timeout
			get_viewport().get_texture().get_image().save_png(path)
			get_tree().quit()


func _environment(lv: Level) -> void:
	var wd: Dictionary = Weather.at(chapter)
	var ls: float = lv.light_scale
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = B.C(wd.sky).lerp(Color.BLACK, 1.0 - ls) if ls < 1.0 else B.C(wd.sky)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = B.C(wd.amb)
	env.ambient_light_energy = wd.amb_e * lerpf(0.55, 1.0, ls)
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.2
	env.ssao_intensity = 2.2
	if weather_light:
		env.fog_enabled = true
		env.fog_light_color = B.C(wd.fog).lerp(Color.BLACK, (1.0 - ls) * 0.7)
		env.fog_density = wd.fog_d
	env.adjustment_enabled = true
	env.adjustment_saturation = wd.sat
	env.adjustment_contrast = wd.con
	env.adjustment_brightness = wd.bri
	var we := WorldEnvironment.new()
	we.name = "Погода главы"
	we.environment = env
	_holder.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Солнце"
	sun.light_color = B.C(wd.sun)
	sun.light_energy = wd.sun_e * ls
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.basis = Basis.looking_at(Vector3(0.42, -0.72, 0.62).normalized())
	_holder.add_child(sun)


func _markers(lv: Level) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.8, 0.3)
	for it in lv.inter:
		var pos: Vector3 = lv.inter_pos(it)
		var m := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.12
		sm.height = 0.24
		sm.radial_segments = 8
		sm.rings = 4
		m.mesh = sm
		m.material_override = mat
		m.position = Vector3(pos.x, float(it.y), pos.z)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holder.add_child(m)
		var lab := Label3D.new()
		lab.text = "%s  [%s]" % [lv.inter_label(it), it.id]
		lab.font_size = 28
		lab.pixel_size = 0.006
		lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lab.no_depth_test = true
		lab.modulate = Color(1.0, 0.9, 0.5)
		lab.outline_size = 8
		lab.position = Vector3(pos.x, float(it.y) + 0.35, pos.z)
		_holder.add_child(lab)
