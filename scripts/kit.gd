@tool
class_name Kit
extends RefCounted
## Модульный кит зданий из Blender (blender/build_kit.py → models/kit/*.gltf).
## Сетка: пролёт W, этаж H, толщина стены T. Модуль фасада стоит внешней гранью на z = 0 и смотрит в +Z,
## начало координат — низ середины внешней грани, тело стены уходит в −Z.
## Модули рисуются пачками через MultiMesh (Kit.Batch): дом в 20 этажей — несколько десятков вызовов отрисовки.

const DIR := "res://models/kit/"
const TEX := "res://textures/"
const W := 2.7
const H := 3.6
const T := 0.45
const PARAPET_Y := 0.56     # верх карниза над последним этажом
const SKIN := 0.3           # толщина кирпичной обшивки снаружи стен комнаты

static var _scenes: Dictionary = {}
static var _parts: Dictionary = {}
static var _mats: Dictionary = {}
static var _tiles: Dictionary = {}


static func available() -> bool:
	return FileAccess.file_exists(DIR + "kit_manifest.json")


## Имена всех модулей из манифеста экспорта (по алфавиту).
static func names() -> Array:
	var f := FileAccess.open(DIR + "kit_manifest.json", FileAccess.READ)
	if f == null:
		return []
	var keys: Array = (JSON.parse_string(f.get_as_text()) as Dictionary).assets.keys()
	keys.sort()
	return keys


static func scene(n: String) -> PackedScene:
	if not _scenes.has(n):
		_scenes[n] = load(DIR + n + ".gltf") as PackedScene
	return _scenes[n]


## Поставить модуль отдельным узлом (для каталога и подвижных вещей). rot — градусы вокруг вертикали.
static func put(parent: Node, n: String, pos: Vector3, rot: float = 0.0) -> Node3D:
	var ps := scene(n)
	if ps == null:
		push_warning("Kit: нет модуля " + n)
		return null
	var node := ps.instantiate() as Node3D
	node.position = pos
	node.rotation.y = deg_to_rad(rot)
	parent.add_child(node)
	return node


## Меши модуля с их положением внутри модуля: [[Mesh, Transform3D], ...].
static func parts(n: String) -> Array:
	if not _parts.has(n):
		var out: Array = []
		var ps := scene(n)
		if ps:
			var root := ps.instantiate()
			_collect(root, Transform3D.IDENTITY, out)
			root.free()
		_parts[n] = out
	return _parts[n]


static func _collect(node: Node, xf: Transform3D, out: Array) -> void:
	if node is Node3D:
		xf = xf * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out.append([(node as MeshInstance3D).mesh, xf])
	for c in node.get_children():
		_collect(c, xf, out)


## Положение модуля: точка, поворот (градусы), растяжение вдоль фасада sx и по высоте sy.
static func xf(pos: Vector3, rot: float = 0.0, sx: float = 1.0, sy: float = 1.0) -> Transform3D:
	var b := Basis(Vector3.UP, deg_to_rad(rot)) * Basis.from_scale(Vector3(sx, sy, 1.0))
	return Transform3D(b, pos)


## Пачка модулей: копит положения, потом создаёт по одному MultiMeshInstance3D на каждый меш.
class Batch:
	var lists: Dictionary = {}

	func add(n: String, t: Transform3D) -> void:
		for p in Kit.parts(n):
			var m: Mesh = p[0]
			if not lists.has(m):
				lists[m] = []
			lists[m].append(t * (p[1] as Transform3D))

	func build(parent: Node, name: String = "Модули") -> Node3D:
		var root := Node3D.new()
		root.name = name
		parent.add_child(root)
		for m in lists:
			var arr: Array = lists[m]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = m
			mm.instance_count = arr.size()
			for i in arr.size():
				mm.set_instance_transform(i, arr[i])
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			root.add_child(mi)
		return root


## Материал из набора textures/<set>_*.png, наложенный в мировых координатах (без швов на любых коробках).
static func surface(tset: String, tint: Color = Color.WHITE, rough: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%.2f" % [tset, tint.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX + tset + "_albedo.png")
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(TEX + tset + "_normal.png")
	m.roughness_texture = load(TEX + tset + "_rough.png")
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE / _tile(tset)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mats[key] = m
	return m


static var _avgs: Dictionary = {}

static func _tile(tset: String) -> float:
	if _tiles.is_empty():
		var f := FileAccess.open(TEX + "manifest.json", FileAccess.READ)
		if f:
			var d: Dictionary = JSON.parse_string(f.get_as_text())
			for k in d:
				_tiles[k] = float(d[k].tile_m)
				if d[k].has("avg"):
					var a: Array = d[k].avg
					_avgs[k] = Color(a[0], a[1], a[2])
	return _tiles.get(tset, 1.0)


## Средний цвет текстур (линейное усреднение): нужен, чтобы окрасить текстуру в заданный цвет.
const AVG := {
	"plaster_int": Color(0.837, 0.826, 0.8), "wood_floor": Color(0.452, 0.302, 0.174),
	"wood_floor_dark": Color(0.232, 0.165, 0.132), "marble_check": Color(0.632, 0.621, 0.599),
	"marble_white": Color(0.867, 0.852, 0.822), "wallpaper_cream": Color(0.792, 0.724, 0.578),
	"wallpaper_green": Color(0.127, 0.189, 0.163), "wallpaper_beige": Color(0.778, 0.734, 0.638),
	"stucco_beige": Color(0.735, 0.666, 0.534), "wood_dark": Color(0.222, 0.13, 0.081),
}


## Текстура, перекрашенная так, что её средний цвет ≈ target (рисунок и рельеф остаются).
static func tinted(tset: String, target: Color, rough: float = 1.0) -> StandardMaterial3D:
	_tile(tset)
	var avg: Color = _avgs.get(tset, AVG.get(tset, Color(0.5, 0.5, 0.5)))
	var tint := Color(target.r / maxf(avg.r, 0.01), target.g / maxf(avg.g, 0.01), target.b / maxf(avg.b, 0.01))
	var hi := maxf(tint.r, maxf(tint.g, tint.b))
	var lo := maxf(minf(tint.r, minf(tint.g, tint.b)), 0.001)
	if hi / lo > 3.0:
		# цвет текстуры слишком далёк от нужного (зелёная дверь из красного дерева) — берём только рельеф
		return relief(tset, target, rough)
	tint = Color(minf(tint.r, 4.0), minf(tint.g, 4.0), minf(tint.b, 4.0))
	return surface(tset, tint, rough)


## Однотонный цвет с рельефом и шероховатостью набора (без рисунка текстуры).
static func relief(tset: String, col: Color, rough: float = 1.0) -> StandardMaterial3D:
	var key := "rel|%s|%s|%.2f" % [tset, col.to_html(), rough]
	if _mats.has(key):
		return _mats[key]
	var m := surface(tset, Color.WHITE, rough).duplicate() as StandardMaterial3D
	m.albedo_texture = null
	m.albedo_color = col
	_mats[key] = m
	return m


## Коробка между двумя углами.
static func slab(parent: Node, a: Vector3, b: Vector3, mat: Material, name: String = "") -> MeshInstance3D:
	var lo := a.min(b)
	var hi := a.max(b)
	var bm := BoxMesh.new()
	bm.size = hi - lo
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (lo + hi) * 0.5
	if name != "":
		mi.name = name
	parent.add_child(mi)
	return mi


# ============================ ЭТАЖИ ============================

## Стороны прямоугольника lx × ly с передним левым углом в (x0, z0): фасад смотрит в +Z, дом уходит в −Z.
## Элемент: [начало (x, z), направление вдоль фасада, поворот модуля, число пролётов, растяжение пролёта].
static func _sides(x0: float, z0: float, lx: float, ly: float, bf: int, bs: int, sx: float, sz: float) -> Array:
	return [
		[Vector2(x0 + T, z0), Vector2(1, 0), 0.0, bf, sx],                 # фасад, +Z
		[Vector2(x0 + lx, z0 - T), Vector2(0, -1), 90.0, bs, sz],          # правый торец, +X
		[Vector2(x0 + lx - T, z0 - ly), Vector2(-1, 0), 180.0, bf, sx],    # двор, −Z
		[Vector2(x0, z0 - ly + T), Vector2(0, 1), 270.0, bs, sz],          # левый торец, −X
	]


static func _corners(x0: float, z0: float, lx: float, ly: float) -> Array:
	return [[Vector2(x0, z0), 0.0], [Vector2(x0 + lx, z0), 90.0], [Vector2(x0 + lx, z0 - ly), 180.0], [Vector2(x0, z0 - ly), 270.0]]


## Ряд этажей. levels: [[y низа этажа, растяжение по высоте], ...]; street — нижний из них выходит на улицу.
static func _floors(bt: Batch, sides: Array, corners: Array, levels: Array, sfx: String, ground: String, street: bool) -> void:
	for li in levels.size():
		var y: float = levels[li][0]
		var sy: float = levels[li][1]
		var at_street := street and li == 0
		for si in sides.size():
			var s: Array = sides[si]
			var n: int = s[3]
			var k: float = s[4]
			for i in n:
				var c: Vector2 = s[0] + s[1] * (i + 0.5) * W * k
				var kind: String
				if at_street and si == 0:
					if ground == "shop":
						kind = "facade_entrance" if i == n / 2 else "facade_storefront"
					else:
						kind = "facade_entrance" if i == n / 2 else "facade_window" + sfx
				elif at_street:
					kind = "facade_window" + sfx if i % 2 == 0 else "facade_blank" + sfx
				else:
					kind = "facade_window" + sfx if (si % 2 == 0 or i % 2 == 0) else "facade_blank" + sfx
				bt.add(kind, xf(Vector3(c.x, y, c.y), s[2], k, sy))
				if at_street:
					bt.add("plinth", xf(Vector3(c.x, y, c.y), s[2], k))
				else:
					bt.add("belt", xf(Vector3(c.x, y - 0.08, c.y), s[2], k))
		for cr in corners:
			var p: Vector2 = cr[0]
			bt.add("corner" + sfx, xf(Vector3(p.x, y, p.y), cr[1], 1.0, sy))
			if at_street:
				bt.add("plinth_corner", xf(Vector3(p.x, y, p.y), cr[1]))
			else:
				bt.add("belt_corner", xf(Vector3(p.x, y - 0.08, p.y), cr[1]))


## Карниз, парапет, кровля и всё, что на крыше.
static func _crown(bt: Batch, root: Node3D, sides: Array, corners: Array, x0: float, z0: float, lx: float, ly: float, top: float, items: bool) -> void:
	for s in sides:
		for i in int(s[3]):
			var c: Vector2 = s[0] + s[1] * (i + 0.5) * W * float(s[4])
			bt.add("cornice", xf(Vector3(c.x, top, c.y), s[2], s[4]))
			bt.add("parapet", xf(Vector3(c.x, top + PARAPET_Y, c.y), s[2], s[4]))
	for cr in corners:
		var p: Vector2 = cr[0]
		bt.add("cornice_corner", xf(Vector3(p.x, top, p.y), cr[1]))
		bt.add("parapet_corner", xf(Vector3(p.x, top + PARAPET_Y, p.y), cr[1]))
	slab(root, Vector3(x0 + 0.05, top - 0.3, z0 - ly + 0.05), Vector3(x0 + lx - 0.05, top + PARAPET_Y, z0 - 0.05), surface("roof_tar"), "Кровля")
	if items:
		bt.add("water_tower", xf(Vector3(x0 + lx * 0.7, top + PARAPET_Y, z0 - ly * 0.55)))
		bt.add("chimney", xf(Vector3(x0 + lx * 0.25, top + PARAPET_Y, z0 - ly * 0.35)))
		bt.add("chimney", xf(Vector3(x0 + lx * 0.4, top + PARAPET_Y, z0 - ly * 0.75)))


## Отдельное здание. Параметры (все необязательны):
##   bays_front=4, bays_side=3, floors=5 — пролёты по фасаду и торцу, этажи;
##   variant="" | "_yellow" — красный или жёлтый кирпич;
##   ground="shop" | "house" — витрины с входом или жилой первый этаж с подъездом;
##   roof_items=true — водонапорный бак и трубы; fire_escape=true — пожарные лестницы на правом торце;
##   core=true — тёмный объём внутри, чтобы сквозь окна не просвечивала пустота.
## Передний левый угол в (0, 0, 0), дом занимает x ∈ [0, Lx], z ∈ [−Ly, 0]. В meta "size" — (Lx, высота, Ly).
static func building(o: Dictionary = {}) -> Node3D:
	var bf: int = o.get("bays_front", 4)
	var bs: int = o.get("bays_side", 3)
	var floors: int = o.get("floors", 5)
	var sfx: String = o.get("variant", "")
	var lx := 2.0 * T + bf * W
	var ly := 2.0 * T + bs * W
	var root := Node3D.new()
	root.name = "Здание %d×%d×%d" % [bf, bs, floors]
	var bt := Batch.new()
	var sides := _sides(0.0, 0.0, lx, ly, bf, bs, 1.0, 1.0)
	var corners := _corners(0.0, 0.0, lx, ly)
	var levels: Array = []
	for f in floors:
		levels.append([f * H, 1.0])
	_floors(bt, sides, corners, levels, sfx, o.get("ground", "shop"), true)
	var top := floors * H
	_crown(bt, root, sides, corners, 0.0, 0.0, lx, ly, top, o.get("roof_items", true))
	if o.get("core", true):
		var dark := surface("plaster_int", Color(0.16, 0.14, 0.12), 1.0)
		slab(root, Vector3(T + 0.6, 0.2, -ly + T + 0.6), Vector3(lx - T - 0.6, top - 0.3, -T - 0.6), dark, "Внутренний объём")
	if o.get("fire_escape", true) and bs >= 2:
		for f in range(2, floors):
			bt.add("fire_escape", xf(Vector3(lx, f * H, -(T + 1.5 * W)), 90.0))
	bt.build(root)
	root.set_meta("size", Vector3(lx, top + PARAPET_Y + 0.44, ly))
	return root


## Улица вдоль оси X перед фасадами, стоящими на z = z_front:
## тротуар 3,5 м, бордюр, проезжая часть 10,3 м, дальний тротуар, фонари через 12 м, гидрант.
## lights=true добавляет к фонарям источники света (для ночи); shadows — тени от них (дорого).
## clear — участок по X без фонарей (перед зданием игрока, чтобы столбы не лезли в кадр).
static func street(x0: float, x1: float, z_front: float = 0.0, lights: bool = false, shadows: bool = true, clear: Vector2 = Vector2(1, -1)) -> Node3D:
	var root := Node3D.new()
	root.name = "Улица"
	var walk := surface("sidewalk")
	slab(root, Vector3(x0, -0.15, z_front), Vector3(x1, 0.0, z_front + 3.5), walk, "Тротуар")
	slab(root, Vector3(x0, -0.32, z_front + 3.5), Vector3(x1, -0.15, z_front + 13.8), surface("asphalt", Color(0.8, 0.8, 0.82), 0.55), "Проезжая часть")   # мокрый асфальт: блики фонарей
	slab(root, Vector3(x0, -0.15, z_front + 13.8), Vector3(x1, 0.0, z_front + 17.3), walk, "Тротуар напротив")
	var bt := Batch.new()
	var x := x0 + W * 0.5
	while x < x1:
		bt.add("curb", xf(Vector3(x, -0.15, z_front + 3.5), 180.0))
		bt.add("curb", xf(Vector3(x, -0.15, z_front + 13.8)))
		x += W
	var real_lamp := P.has("street_lamp_01")
	var lamp_h := 4.4
	x = x0 + 4.0
	while x < x1 - 1.0:
		var opp := x > clear.x and x < clear.y      # перед зданием игрока — фонарь на той стороне улицы
		if opp and not real_lamp:
			x += 12.0
			continue
		var lz := z_front + (15.6 if opp else 3.0)
		if real_lamp:
			# чугунный фонарь (Poly Haven); фонарь смотрит на дорогу
			P.put(root, "street_lamp_01", Vector3(x, 0.0, lz), PI if opp else 0.0, Vector3(0, lamp_h, 0))
			if lights:
				var bulb := MeshInstance3D.new()
				var bm := SphereMesh.new()
				bm.radius = 0.09
				bm.height = 0.18
				bulb.mesh = bm
				bulb.material_override = B.glow_mat(0xffc98a, 5.0)
				bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				bulb.position = Vector3(x, lamp_h - 0.48, lz)
				root.add_child(bulb)
		else:
			bt.add("streetlamp", xf(Vector3(x, 0.0, z_front + 3.0)))
		if lights:
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.78, 0.5)
			l.light_energy = 2.2
			l.omni_range = 11.0
			l.omni_attenuation = 1.3
			l.shadow_enabled = shadows
			l.position = Vector3(x, (lamp_h - 0.6) if real_lamp else 4.45, lz)
			l.name = "Свет фонаря"
			root.add_child(l)
		x += 12.0
	_street_props(root, x0, x1, z_front, clear)
	bt.add("hydrant", xf(Vector3(x0 + 9.5, 0.0, z_front + 2.8)))
	bt.build(root)
	return root


## Жизнь улицы (Poly Haven): машины под брезентом у бордюра, щитки, бочки и коробки у стен.
## Перед зданием игрока (clear) ничего не ставим — чтобы не лезло в кадр.
static func _street_props(root: Node3D, x0: float, x1: float, z_front: float, clear: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(absf(x0) * 7.0 + absf(z_front) * 13.0) + 5
	var x := x0 + rng.randf_range(3.0, 9.0)
	while x < x1 - 3.0:
		var front := x > clear.x - 3.0 and x < clear.y + 3.0
		var r := rng.randf()
		if front:
			x += 5.0      # перед зданием игрока тротуар пуст (вход, камера); машины ставим ниже
			continue
		if r < 0.45 and P.has("covered_car"):
			# машина у бордюра вдоль дороги, иногда на дальней стороне
			var far := rng.randf() < 0.35
			var cz := z_front + (12.6 if far else 4.7)
			P.put(root, "covered_car", Vector3(x, -0.15, cz), PI / 2.0 + rng.randf_range(-0.05, 0.05) + (PI if far else 0.0), Vector3(0, 0, 4.4))
			x += rng.randf_range(7.0, 14.0)
			continue
		if r < 0.6 and P.has("utility_box_01"):
			P.put(root, "utility_box_01", Vector3(x, 0.0, z_front + 0.45), 0.0, Vector3(0, 1.15, 0))
		elif r < 0.75 and P.has("Barrel_01"):
			P.put(root, "Barrel_01", Vector3(x, 0.0, z_front + 0.6), rng.randf() * TAU, Vector3(0, 0.88, 0))
			if rng.randf() < 0.5:
				P.put(root, "Barrel_01", Vector3(x + 0.65, 0.0, z_front + 0.5), rng.randf() * TAU, Vector3(0, 0.88, 0))
		elif r < 0.9 and P.has("cardboard_box_01"):
			for i in rng.randi_range(1, 3):
				P.put(root, "cardboard_box_01", Vector3(x + float(i) * 0.5, 0.0, z_front + 0.45 + rng.randf() * 0.3), rng.randf() * TAU, Vector3(0, 0.34, 0))
		x += rng.randf_range(5.0, 11.0)
	# перед зданием: машина у ближнего бордюра сбоку от входа и одна напротив
	if P.has("covered_car") and clear.y > clear.x:
		P.put(root, "covered_car", Vector3(clear.x + 3.5, -0.15, z_front + 4.7), PI / 2.0 + 0.03, Vector3(0, 0, 4.4))
		P.put(root, "covered_car", Vector3(clear.y - 4.0, -0.15, z_front + 12.6), -PI / 2.0 - 0.04, Vector3(0, 0, 4.4))


# ============================ КОМНАТА ВНУТРИ ЗДАНИЯ ============================

## Встроить комнату в здание, чтобы она не висела коробкой в воздухе:
##  - кирпичная обшивка снаружи стен комнаты с проёмами ровно под её окна (прячется вместе со стеной,
##    когда камера снаружи — «кукольный домик» продолжает работать);
##  - этажи из модулей под комнатой до самой улицы (высота берётся из lv.city_elev);
##  - этажи над комнатой с карнизом и крышей — группа lv.upper, она гаснет, когда камера выше потолка;
##  - улица перед фасадом и соседние дома по бокам (дальше, чем может отъехать камера).
## Параметры: variant ("" | "_yellow"), above (этажей над комнатой), ground ("shop" | "house"),
##            neighbors (true), street (true), lights (фонари светят), roof_items (true).
static func wrap(lv: Level, o: Dictionary = {}) -> void:
	if not available() or lv.outdoor:
		return
	var t: float = B.WALL_T
	var sfx: String = o.get("variant", "")
	var hx := lv.w / 2.0 + t + SKIN
	var hz := lv.d / 2.0 + t + SKIN
	var lx := 2.0 * hx
	var ly := 2.0 * hz
	var ground_y := -lv.city_elev - 0.42 + 0.32     # верх тротуара (улица стоит на земле города)
	var room_bottom := -0.32                         # низ плиты пола комнаты
	var band_top := lv.h + 0.3                       # верх обшивки (над невидимым потолком)
	var holder := Node3D.new()
	holder.name = "Здание вокруг комнаты"
	lv.add_child(holder)
	var bt := Batch.new()
	# Пролёты растягиваются, чтобы фасад точно лёг на обшивку комнаты.
	var bf := maxi(1, roundi((lx - 2.0 * T) / W))
	var bs := maxi(1, roundi((ly - 2.0 * T) / W))
	var sx := (lx - 2.0 * T) / (bf * W)
	var sz := (ly - 2.0 * T) / (bs * W)
	var sides := _sides(-hx, hz, lx, ly, bf, bs, sx, sz)
	var corners := _corners(-hx, hz, lx, ly)

	# Этажи под комнатой. Нижний растягивается по высоте, чтобы ровно встать на тротуар.
	var span := room_bottom - ground_y
	var skin_bottom := room_bottom
	if span > 0.6 * H:
		var n := maxi(1, roundi(span / H))
		var first := span - (n - 1) * H
		if first > 1.5 * H:
			n += 1
			first -= H
		var levels: Array = [[ground_y, first / H]]
		for k in range(1, n):
			levels.append([ground_y + first + (k - 1) * H, 1.0])
		_floors(bt, sides, corners, levels, sfx, o.get("ground", "shop"), true)
		var dark := surface("plaster_int", Color(0.16, 0.14, 0.12), 1.0)
		slab(holder, Vector3(-hx + T + 0.6, ground_y + 0.2, -hz + T + 0.6), Vector3(hx - T - 0.6, room_bottom - 0.05, hz - T - 0.6), dark, "Внутренний объём")
	else:
		skin_bottom = minf(room_bottom, ground_y)
	_skin(lv, skin_bottom, band_top, sfx)

	# Этажи над комнатой и крыша — отдельная группа, гаснет при взгляде сверху.
	var upper := Node3D.new()
	upper.name = "Верхние этажи"
	holder.add_child(upper)
	var ub := Batch.new()
	var above: int = o.get("above", 2)
	var lv_up: Array = []
	for k in above:
		lv_up.append([band_top + k * H, 1.0])
	_floors(ub, sides, corners, lv_up, sfx, "", false)
	var top := band_top + above * H
	slab(upper, Vector3(-hx + 0.05, band_top - 0.05, -hz + 0.05), Vector3(hx - 0.05, band_top + 0.25, hz - 0.05), surface("concrete", Color(0.5, 0.5, 0.5)), "Перекрытие")
	_crown(ub, upper, sides, corners, -hx, hz, lx, ly, top, o.get("roof_items", true))
	ub.build(upper)
	for mmi in upper.find_children("*", "GeometryInstance3D", true, false):
		(mmi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lv.upper = upper
	bt.build(holder)

	if o.get("street", true):
		var st := street(-70.0, 70.0, hz, o.get("lights", false), false, Vector2(-hx - 4.0, hx + 4.0))
		st.position.y = ground_y
		holder.add_child(st)
	if o.get("neighbors", true):
		_neighbors(holder, hx, hz, ground_y, absi(lv.id.hash()), lv.city_elev + lv.h)


## Обшивка: кирпич снаружи стен комнаты, проёмы под окна, каменные подоконники и перемычки, цоколь-пояс.
## Лежит внутри lv.walls[сторона] — прячется вместе со стеной, когда камера снаружи.
static func _skin(lv: Level, y0: float, y1: float, sfx: String) -> void:
	var t: float = B.WALL_T
	var brick := surface("brick_yellow" if sfx == "_yellow" else "brick_red")
	var trim := surface("concrete", Color(1.0, 0.95, 0.86))
	for side in ["back", "front", "left", "right"]:
		var horiz := B._horiz(side)
		var s := B._sign(side)
		var half: float = (lv.w if horiz else lv.d) / 2.0
		var ext: float = t + SKIN if horiz else t       # передняя и задняя обшивки закрывают углы
		var n0: float = (lv.d if horiz else lv.w) / 2.0 + t   # наружная грань стены комнаты
		var parent: Node3D = lv.walls[side]
		var ops: Array = lv.get_meta("ops_" + side, [])
		ops = ops.duplicate()
		ops.sort_custom(func(a, b): return a.x < b.x)
		var segs: Array = []
		var cur := -half - ext
		for op in ops:
			var a: float = op.x - op.w / 2.0
			var b: float = op.x + op.w / 2.0
			segs.append([cur, a, y0, y1])
			segs.append([a, b, y0, op.y0])
			segs.append([a, b, op.y1, y1])
			cur = b
		segs.append([cur, half + ext, y0, y1])
		for sg in segs:
			if sg[1] - sg[0] < 0.01 or sg[3] - sg[2] < 0.01:
				continue
			_wall_box(parent, horiz, s, n0, n0 + SKIN, sg[0], sg[1], sg[2], sg[3], brick)
		for op in ops:
			# подоконник с выносом и перемычка
			_wall_box(parent, horiz, s, n0 + SKIN - 0.05, n0 + SKIN + 0.07, op.x - op.w / 2.0 - 0.1, op.x + op.w / 2.0 + 0.1, op.y0 - 0.1, op.y0, trim)
			_wall_box(parent, horiz, s, n0 + SKIN - 0.02, n0 + SKIN + 0.03, op.x - op.w / 2.0 - 0.14, op.x + op.w / 2.0 + 0.14, op.y1, op.y1 + 0.24, trim)
		# пояса по низу и верху обшивки
		_wall_box(parent, horiz, s, n0 + SKIN - 0.02, n0 + SKIN + 0.07, -half - ext - 0.07, half + ext + 0.07, y0, y0 + 0.16, trim)
		_wall_box(parent, horiz, s, n0 + SKIN - 0.02, n0 + SKIN + 0.07, -half - ext - 0.07, half + ext + 0.07, y1 - 0.16, y1, trim)


## Коробка у стены: n — расстояния от центра комнаты по нормали стены, u — вдоль стены, y — высота.
static func _wall_box(parent: Node3D, horiz: bool, s: float, n0: float, n1: float, u0: float, u1: float, y0: float, y1: float, mat: Material) -> void:
	var a: Vector3
	var b: Vector3
	if horiz:
		a = Vector3(u0, y0, s * n0)
		b = Vector3(u1, y1, s * n1)
	else:
		a = Vector3(s * n0, y0, u0)
		b = Vector3(s * n1, y1, u1)
	slab(parent, a, b, mat)


## Соседние дома слева и справа — за пределами, куда может отъехать камера (12 м от героя).
static func _neighbors(parent: Node3D, hx: float, hz: float, ground_y: float, seed_v: int, top_y: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var gap := maxf(2.5, 14.5 - hx)
	var max_floors := clampi(int((top_y - ground_y) / H) + 2, 3, 9)
	for side in [-1, 1]:
		var bf := rng.randi_range(3, 5)
		var bs := rng.randi_range(3, 4)
		var b := building({
			"bays_front": bf, "bays_side": bs, "floors": rng.randi_range(3, max_floors),
			"variant": "_yellow" if rng.randf() < 0.4 else "", "ground": "shop" if rng.randf() < 0.6 else "house",
			"fire_escape": rng.randf() < 0.5})
		var size: Vector3 = b.get_meta("size")
		var x0: float = hx + gap if side > 0 else -hx - gap - size.x
		b.position = Vector3(x0, ground_y, hz)
		parent.add_child(b)
