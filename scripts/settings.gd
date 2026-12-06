class_name Settings
extends RefCounted
## Настройки экрана и графики. Звук хранится в Au (vol_*), всё вместе сохраняет Game.save_settings().
## В полноэкранном режиме «разрешение» — это разрешение 3D-картинки (интерфейс остаётся чётким),
## в оконном — размер окна.

const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440),
	Vector2i(3440, 1440), Vector2i(3840, 2160)]
const MODES := ["Полный экран", "Окно", "Окно без рамки"]
const QUALITY := ["Низкое", "Среднее", "Высокое", "Ультра"]

static var res_idx: int = -1         # -1 — как у монитора
static var mode: int = 0
static var quality: int = 2
## Глобальное освещение можно выключить для отдельной сцены (например, улица в дождь).
static var gi_allowed: bool = true
static var gi_energy: float = 1.0


static func to_dict() -> Dictionary:
	return {"res": res_idx, "mode": mode, "quality": quality}


static func from_dict(d: Dictionary) -> void:
	res_idx = int(d.get("res", -1))
	mode = int(d.get("mode", 0))
	quality = int(d.get("quality", 2))


static func resolution_names() -> Array:
	var out: Array = ["Как у монитора"]
	for r in RESOLUTIONS:
		out.append("%d × %d" % [r.x, r.y])
	return out


static func apply_display(tree: SceneTree) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := tree.root
	var screen := DisplayServer.screen_get_size(win.current_screen)
	var want: Vector2i = screen if res_idx < 0 or res_idx >= RESOLUTIONS.size() else RESOLUTIONS[res_idx]
	match mode:
		0:
			win.borderless = false
			win.mode = Window.MODE_FULLSCREEN
		1, 2:
			if win.mode != Window.MODE_WINDOWED:
				win.mode = Window.MODE_WINDOWED
				# Windows после выхода из полного экрана сам возвращает окну старый размер —
				# ставим свой только через пару кадров, иначе он затирается
				await tree.process_frame
				await tree.process_frame
			win.borderless = mode == 2
			# окно не больше экрана (с запасом под рамку и панель задач), пропорции выбранного разрешения
			var room := Vector2(screen) - (Vector2(0, 0) if mode == 2 else Vector2(16, 80))
			var k := minf(1.0, minf(room.x / float(want.x), room.y / float(want.y)))
			var size := Vector2i(roundi(want.x * k), roundi(want.y * k))
			win.size = size
			win.position = DisplayServer.screen_get_position(win.current_screen) + (screen - size) / 2
	# в полном экране выбранное разрешение — это разрешение, в котором рисуется 3D-картинка
	# (интерфейс остаётся чётким); в окне — размер окна
	if mode == 0 and res_idx >= 0:
		win.scaling_3d_scale = clampf(float(want.y) / float(screen.y), 0.25, 2.0)
	else:
		win.scaling_3d_scale = 1.0 if quality > 0 else 0.8
	win.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR


## Что сейчас на самом деле: размер окна и разрешение 3D (для подписи в настройках и проверки).
static func describe(tree: SceneTree) -> String:
	var win := tree.root
	var r3 := Vector2(win.size) * win.scaling_3d_scale
	return "окно %d × %d, картинка %d × %d" % [win.size.x, win.size.y, roundi(r3.x), roundi(r3.y)]


## Качество: тени, сглаживание (MSAA/TAA), затенение углов (SSAO), непрямой свет (SSIL),
## отражения (SSR), глобальное освещение (SDFGI), свечение, объёмный туман.
static func apply_quality(tree: SceneTree, env: Environment, lights: Array) -> void:
	var vp := tree.root
	var q := quality
	vp.msaa_3d = [Viewport.MSAA_DISABLED, Viewport.MSAA_2X, Viewport.MSAA_2X, Viewport.MSAA_4X][q]
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if q < 3 else Viewport.SCREEN_SPACE_AA_FXAA
	RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 4096, 8192][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,
		RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])
	vp.positional_shadow_atlas_size = [1024, 2048, 4096, 8192][q]
	vp.use_taa = q >= 2
	if env:
		env.ssao_enabled = q >= 1
		env.ssil_enabled = q >= 2
		env.ssr_enabled = q >= 2
		env.ssr_max_steps = 48 if q < 3 else 96
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 2.0
		env.ssr_depth_tolerance = 0.25
		# глобальное освещение (свет отражается от стен и пола) — на «Высоком» и выше
		env.sdfgi_enabled = q >= 2 and gi_allowed
		env.sdfgi_cascades = 4 if q < 3 else 6
		env.sdfgi_use_occlusion = true
		env.sdfgi_energy = gi_energy
		env.glow_enabled = q >= 1
		env.volumetric_fog_enabled = q >= 2
	for l in lights:
		if l is Light3D and is_instance_valid(l):
			(l as Light3D).shadow_enabled = q >= 1 or l is DirectionalLight3D
	if mode != 0 or res_idx < 0:
		vp.scaling_3d_scale = 0.8 if q == 0 else 1.0
