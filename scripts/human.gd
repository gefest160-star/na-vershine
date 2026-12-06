@tool
class_name Human
extends Node3D
## Low-poly человек из примитивов. Лицом смотрит в локальную +Z.
## Анимация: «скелет» из шарниров (Node3D) + клипы на ключевых кадрах (HumanAnims) + AnimationTree:
##   машина состояний: «move» (BlendSpace1D idle → walk → run по скорости), позы (sit, fight, sad...),
##   действия (удары, блоки, уклоны, падение, подъём предмета...) с плавными переходами.
## Поверх дерева — процедурные добавки: наклон lean_extra и поворот головы к watch.

signal arrived

var cfg: Dictionary = {}
var root: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var elbow_l: Node3D
var elbow_r: Node3D
var hip_l: Node3D
var hip_r: Node3D
var knee_l: Node3D
var knee_r: Node3D
var gun: Node3D
var tree: AnimationTree
var _pb: AnimationNodeStateMachinePlayback

## Базовая поза: "stand" (ходьба/стойка) или имя позы из HumanAnims.POSES.
var pose: String = "stand":
	set(v):
		pose = v
		if not _acting:
			_travel(_base_state())
var speed_now: float = 0.0
var tt: float = 0.0
var home_rot: float = 0.0
var watch: Node3D = null         # на кого поворачивать голову
var lean_extra: float = 0.0
var _target: Variant = null
var _walk_speed: float = 2.2
var _face: Variant = null
## Стойка без дела в базовой позе "stand": "" — обычное дыхание, "idle_shift" — переминается, "sad" — голова опущена.
var mood: String = ""
var _acting: bool = false
var _act_id: int = 0
## Реалистичное тело на шарнирах (null — старое тело из примитивов).
var body: BodyRig = null
## Действия и позы, в которых кулаки сжаты.
const FIST := ["punch_l", "punch_r", "hook_l", "hook_r", "block", "dodge_l", "dodge_r", "duck", "win", "fight", "aim"]
var _cur_action: String = ""
## Включить реалистичные тела, где есть модель.
static var realistic: bool = true
## Масштаб человека с реалистичным телом (рост ~1,8 м).
const REAL_SCALE := 1.03
## Кто сейчас говорит (ставит Story.say) и громкость голоса 0..1 (ставит Game каждый кадр).
static var speaker: Node3D = null
static var voice_level: float = 0.0


func _init(p_cfg: Dictionary = {}) -> void:
	tt = randf() * 10.0
	restyle(p_cfg)


func restyle(p_cfg: Dictionary) -> void:
	cfg = {"skin": 0xd9a47c, "shirt": 0x4a5d73, "pants": 0x2b2f3a, "hair": 0x3a2a1c, "shoes": 0x15151a,
		"coat": -1, "tie": -1, "hat": -1, "cap": -1, "mask": false, "bald": false, "beard": -1,
		"apron": -1, "glasses": false, "long_hair": false, "dress": -1, "scale": 1.0, "sleeves": -1,
		"faceless": false, "fabric": "cloth_wool"}
	for k in p_cfg:
		cfg[k] = p_cfg[k]
	if root != null:
		remove_child(root)
		root.queue_free()
	_build()
	_attach_body()
	if tree == null:
		_make_tree()
	else:
		tree.clear_caches()
	_travel(_base_state(), true)


func _joint(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = n
	j.position = pos
	parent.add_child(j)
	return j


## Материалы тела: ткани с текстурой (шерсть, твид, хлопок, кожа), кожа лица гладкая.
## Текстура ложится в осях самой детали (триплан в локальных координатах) — не «плывёт», когда человек двигается.
const CLOTH_AVG := {"cloth_wool": 0.5, "cloth_tweed": 0.484, "cloth_cotton": 0.629, "leather": 0.474}
static var _mat_cache: Dictionary = {}


static func cloth(tset: String, hex: int, rough_k: float = 1.0) -> Material:
	var key := "%s|%d|%.2f" % [tset, hex, rough_k]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	var base := B.C(hex)
	var path := "res://textures/%s_albedo.png" % tset
	if ResourceLoader.exists(path):
		var avg: float = CLOTH_AVG.get(tset, 0.5)
		m.albedo_texture = load(path)
		m.albedo_color = Color(minf(base.r / avg, 2.0), minf(base.g / avg, 2.0), minf(base.b / avg, 2.0))
		m.normal_enabled = true
		m.normal_texture = load("res://textures/%s_normal.png" % tset)
		m.roughness_texture = load("res://textures/%s_rough.png" % tset)
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * {"cloth_wool": 8.0, "cloth_tweed": 6.0, "cloth_cotton": 12.0, "leather": 5.0}.get(tset, 6.0)
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	else:
		m.albedo_color = base
	m.roughness = rough_k
	_mat_cache[key] = m
	return m


static func skin_mat(hex: int, glossy: bool = false) -> Material:
	var key := "skin|%d|%s" % [hex, glossy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = B.C(hex)
	m.roughness = 0.32 if glossy else 0.62
	if not glossy:
		m.rim_enabled = true
		m.rim = 0.25
		m.rim_tint = 0.6
	else:
		m.clearcoat_enabled = true
		m.clearcoat = 0.5
	_mat_cache[key] = m
	return m


func _mesh(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _cap(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = maxf(h, r * 2.0)
	cm.radial_segments = 12
	cm.rings = 4
	return _mesh(parent, cm, pos, mat, rot, scl)


## Овальный усечённый цилиндр: rx — полуширина низа, top_k — во сколько раз шире верх, zk — сплющенность.
func _oval(parent: Node3D, rx: float, top_k: float, zk: float, h: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var cy := CylinderMesh.new()
	cy.bottom_radius = rx
	cy.top_radius = rx * top_k
	cy.height = h
	cy.radial_segments = 16
	cy.rings = 1
	return _mesh(parent, cy, pos, mat, Vector3.ZERO, Vector3(1.0, 1.0, zk))


func _ball(parent: Node3D, r: float, pos: Vector3, mat: Material, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 20
	sm.rings = 12
	return _mesh(parent, sm, pos, mat, Vector3.ZERO, scl)


func _build() -> void:
	root = _joint(self, "Root", Vector3.ZERO)
	var sc: float = cfg.scale
	scale = Vector3(sc, sc, sc) * 0.92
	var faceless: bool = cfg.get("faceless", false)
	var skin_hex: int = cfg.get("faceless_tone", cfg.skin) if faceless else cfg.skin
	var skin := skin_mat(skin_hex, faceless)
	var hand_skin := skin_mat(cfg.skin)
	var dress: int = cfg.dress
	var suit_set: String = cfg.get("fabric", "cloth_wool")
	var shirt := cloth("cloth_cotton", cfg.shirt, 0.85)
	var pants := cloth(suit_set, cfg.pants, 0.95)
	var outer_hex: int = cfg.coat if cfg.coat >= 0 else cfg.shirt
	var outer := cloth(suit_set if cfg.coat >= 0 else "cloth_cotton", outer_hex, 0.95)
	var sleeve := cloth(suit_set if (cfg.sleeves >= 0 or cfg.coat >= 0) else "cloth_cotton", cfg.sleeves if cfg.sleeves >= 0 else outer_hex, 0.95)
	var dress_mat := cloth("cloth_wool", dress, 0.7) if dress >= 0 else pants
	var shoes := cloth("leather", cfg.shoes, 0.45)

	# таз и ноги
	_oval(root, 0.2, 1.08, 0.66, 0.24, Vector3(0, 0.9, 0), dress_mat if dress >= 0 else pants)
	hip_l = _leg("L", -0.11, pants, shoes)
	hip_r = _leg("R", 0.11, pants, shoes)
	if dress >= 0:
		var skirt := CylinderMesh.new()
		skirt.top_radius = 0.25
		skirt.bottom_radius = 0.4
		skirt.height = 0.8
		skirt.radial_segments = 18
		_mesh(root, skirt, Vector3(0, 0.58, 0), dress_mat, Vector3.ZERO, Vector3(1, 1, 0.8))

	# корпус: к плечам шире
	torso = _joint(root, "Torso", Vector3(0, 0.98, 0))
	_oval(torso, 0.2, 1.3, 0.62, 0.6, Vector3(0, 0.3, 0), dress_mat if dress >= 0 else shirt)
	# покатые плечи: поперечная капсула по верху корпуса
	_cap(torso, 0.09, 0.58, Vector3(0, 0.57, 0), outer if cfg.coat >= 0 else (dress_mat if dress >= 0 else shirt), Vector3(0, 0, PI / 2.0), Vector3(1.0, 1.0, 0.82))
	if cfg.coat >= 0:
		_oval(torso, 0.225, 1.28, 0.64, 0.62, Vector3(0, 0.3, -0.005), outer)
		# вырез пиджака: рубашка и лацканы
		B.box(torso, Vector3(0.13, 0.36, 0.02), Vector3(0, 0.4, 0.17), 0, {"mat": shirt})
		for s in [-1.0, 1.0]:
			B.box(torso, Vector3(0.07, 0.3, 0.02), Vector3(s * 0.075, 0.42, 0.172), 0, {"mat": cloth(suit_set, outer_hex, 0.6), "rot": Vector3(0, 0, s * 0.32)})
		if cfg.get("long_coat", false):
			var skirt2 := CylinderMesh.new()
			skirt2.top_radius = 0.26
			skirt2.bottom_radius = 0.31
			skirt2.height = 0.52
			skirt2.radial_segments = 16
			_mesh(root, skirt2, Vector3(0, 0.72, 0), outer, Vector3.ZERO, Vector3(1, 1, 0.66))
	if cfg.tie >= 0:
		B.box(torso, Vector3(0.055, 0.32, 0.02), Vector3(0, 0.38, 0.183), 0, {"mat": cloth("cloth_cotton", cfg.tie, 0.5)})
	if cfg.apron >= 0:
		B.box(torso, Vector3(0.42, 0.46, 0.03), Vector3(0, 0.22, 0.16), 0, {"mat": cloth("cloth_cotton", cfg.apron, 0.9)})
		B.box(root, Vector3(0.42, 0.42, 0.03), Vector3(0, 0.76, 0.16), 0, {"mat": cloth("cloth_cotton", cfg.apron, 0.9)})
	var neck := CylinderMesh.new()
	neck.top_radius = 0.06
	neck.bottom_radius = 0.07
	neck.height = 0.14
	neck.radial_segments = 12
	_mesh(torso, neck, Vector3(0, 0.64, 0), hand_skin)

	# голова
	head = _joint(torso, "Head", Vector3(0, 0.84, 0))
	_ball(head, 0.19, Vector3(0, 0.0, 0.0), skin, Vector3(0.95, 1.08, 1.0))
	if faceless:
		pass                     # у тех, кто наверху, лица нет
	elif cfg.mask:
		B.box(head, Vector3(0.3, 0.2, 0.05), Vector3(0, 0.03, 0.17), 0xf2efe6, {"rough": 0.4})
		B.box(head, Vector3(0.07, 0.035, 0.02), Vector3(-0.075, 0.04, 0.2), 0x050505)
		B.box(head, Vector3(0.07, 0.035, 0.02), Vector3(0.075, 0.04, 0.2), 0x050505)
	else:
		var eye := skin_mat(0x15120f, true)
		var white := skin_mat(0xe8e2d6)
		for s in [-1.0, 1.0]:
			_ball(head, 0.026, Vector3(s * 0.068, 0.035, 0.16), white, Vector3(1.0, 0.75, 0.6))
			_ball(head, 0.016, Vector3(s * 0.068, 0.033, 0.176), eye)
			B.box(head, Vector3(0.06, 0.012, 0.02), Vector3(s * 0.07, 0.078, 0.168), 0, {"mat": cloth("cloth_cotton", cfg.hair, 0.9), "rot": Vector3(0, 0, -s * 0.12)})
			_ball(head, 0.035, Vector3(s * 0.182, 0.0, 0.0), hand_skin, Vector3(0.45, 1.0, 0.8))     # уши
		_cap(head, 0.022, 0.08, Vector3(0, -0.01, 0.185), hand_skin, Vector3(0.25, 0, 0))             # нос
		B.box(head, Vector3(0.06, 0.009, 0.01), Vector3(0, -0.085, 0.172), 0, {"mat": skin_mat(0x7a3a34)})  # рот
	if cfg.beard >= 0:
		_ball(head, 0.14, Vector3(0, -0.11, 0.07), cloth("cloth_tweed", cfg.beard, 1.0), Vector3(1.05, 0.75, 0.8))
	var hair_m := cloth("cloth_tweed", cfg.hair, 0.8)
	if not cfg.bald:
		_ball(head, 0.2, Vector3(0, 0.055, -0.03), hair_m, Vector3(1.0, 0.84, 1.03))
		if cfg.long_hair:
			_cap(head, 0.17, 0.46, Vector3(0, -0.14, -0.1), hair_m, Vector3.ZERO, Vector3(1.05, 1.0, 0.55))
	else:
		_ball(head, 0.195, Vector3(0, -0.02, -0.05), hair_m, Vector3(1.0, 0.55, 0.95))
	if cfg.hat >= 0:
		var hm := cloth("cloth_wool", cfg.hat, 0.7)
		var brim := CylinderMesh.new()
		brim.top_radius = 0.32
		brim.bottom_radius = 0.33
		brim.height = 0.025
		brim.radial_segments = 24
		_mesh(head, brim, Vector3(0, 0.135, 0), hm)
		var crown := CylinderMesh.new()
		crown.top_radius = 0.16
		crown.bottom_radius = 0.2
		crown.height = 0.17
		crown.radial_segments = 20
		_mesh(head, crown, Vector3(0, 0.225, 0), hm)
		var band := CylinderMesh.new()
		band.top_radius = 0.196
		band.bottom_radius = 0.201
		band.height = 0.035
		band.radial_segments = 20
		_mesh(head, band, Vector3(0, 0.16, 0), skin_mat(0x0a0a0a))
	if cfg.cap >= 0:
		var cm := cloth("cloth_tweed", cfg.cap, 0.95)
		var cap := CylinderMesh.new()
		cap.top_radius = 0.2
		cap.bottom_radius = 0.215
		cap.height = 0.1
		cap.radial_segments = 18
		_mesh(head, cap, Vector3(0, 0.17, 0), cm)
		B.box(head, Vector3(0.26, 0.02, 0.16), Vector3(0, 0.13, 0.2), 0, {"mat": cm})
	if cfg.glasses and not faceless:
		B.box(head, Vector3(0.3, 0.02, 0.02), Vector3(0, 0.04, 0.2), 0x111111)
		B.box(head, Vector3(0.1, 0.08, 0.015), Vector3(-0.072, 0.035, 0.2), 0, {"mat": B.glass_mat(0xcfe6ff, 0.35), "noshadow": true})
		B.box(head, Vector3(0.1, 0.08, 0.015), Vector3(0.072, 0.035, 0.2), 0, {"mat": B.glass_mat(0xcfe6ff, 0.35), "noshadow": true})

	# руки: плечо → локоть → кисть
	arm_l = _arm("L", -0.31, sleeve, hand_skin)
	arm_r = _arm("R", 0.31, sleeve, hand_skin)
	elbow_l = arm_l.get_node("ElbowL")
	elbow_r = arm_r.get_node("ElbowR")

	# пистолет в правой руке (скрыт)
	gun = _joint(elbow_r, "Gun", Vector3(0, -0.36, 0.02))
	if realistic and P.has("service_pistol"):
		# настоящий пистолет: ствол модели (+X) — вдоль предплечья (−Y), рукоять — в ладонь
		var turn := Node3D.new()
		turn.rotation = Vector3(0, PI / 2.0, -PI / 2.0)
		turn.position = Vector3(0, -0.02, 0.03)
		gun.add_child(turn)
		P.put(turn, "service_pistol", Vector3(0, -0.07, 0), 0.0, Vector3(0.2, 0, 0), false, F.PISTOL_B)
	else:
		B.box(gun, Vector3(0.045, 0.24, 0.09), Vector3(0, -0.1, 0.02), 0x1b1b1f, {"rough": 0.4, "metal": 0.7})
		B.box(gun, Vector3(0.04, 0.09, 0.14), Vector3(0, 0.0, -0.03), 0x151517, {"rough": 0.5, "metal": 0.5})
	gun.visible = false


func _leg(side: String, x: float, pants: Material, shoes: Material) -> Node3D:
	var hip := _joint(root, "Hip" + side, Vector3(x, 0.88, 0))
	_cap(hip, 0.092, 0.5, Vector3(0, -0.22, 0), pants)
	var knee := _joint(hip, "Knee" + side, Vector3(0, -0.44, 0))
	_cap(knee, 0.078, 0.46, Vector3(0, -0.2, 0), pants)
	_cap(knee, 0.062, 0.27, Vector3(0, -0.405, 0.05), shoes, Vector3(PI / 2.0, 0, 0), Vector3(1.15, 1.0, 0.72))
	if side == "L":
		knee_l = knee
	else:
		knee_r = knee
	return hip


func _arm(side: String, x: float, sleeve: Material, skin: Material) -> Node3D:
	var sh := _joint(torso, "Arm" + side, Vector3(x, 0.54, 0))
	_ball(sh, 0.085, Vector3(0, -0.01, 0), sleeve)                      # плечо
	_cap(sh, 0.07, 0.36, Vector3(0, -0.15, 0), sleeve)
	var el := _joint(sh, "Elbow" + side, Vector3(0, -0.3, 0))
	_cap(el, 0.062, 0.32, Vector3(0, -0.14, 0), sleeve)
	_cap(el, 0.048, 0.13, Vector3(0, -0.33, 0.005), skin, Vector3.ZERO, Vector3(0.9, 1.0, 0.75))   # кисть
	return sh


# ============================ РЕАЛИСТИЧНОЕ ТЕЛО ============================

## Части моделей тел: основная одежда и причёска (имена мешей из MPFB).
const BODY_PARTS := {
	"hero": ["male_elegantsuit01", "short02"], "man_suit": ["male_elegantsuit01", "short01"], "man_suit_b": ["mindfront_m_suit_01", "short03"],
	"man_old_work": ["elvs_male_coveralls_1", ""], "man_old_casual": ["male_casualsuit03", "short01"], "man_work": ["male_worksuit01", "short04"],
	"man_casual": ["male_casualsuit03", "short01"], "man_heavy": ["male_casualsuit05", "short03"],
	"man_old": ["male_elegantsuit01", "short01"], "woman": ["female_elegantsuit01", "bob02"],
	"boy": ["male_casualsuit01", "short02"],
}


## Какая модель тела подходит под настройки персонажа (cfg.body задаёт явно).
func _body_id() -> String:
	var id: String = cfg.get("body", "")
	if id == "":
		var hair_l := B.C(cfg.hair).get_luminance()
		if cfg.dress >= 0 or cfg.long_hair:
			id = "woman"
		elif cfg.get("kid", false):
			id = "boy"
		elif cfg.beard >= 0 or (hair_l > 0.5 and not cfg.bald):
			id = "man_old"
		elif cfg.cap >= 0 and float(cfg.scale) >= 1.08:
			id = "man_heavy"
		elif cfg.cap >= 0:
			id = "man_work"
		elif cfg.coat >= 0 or cfg.tie >= 0 or cfg.apron >= 0:
			# два разных лица/кроя костюма — по цветам персонажа, чтобы один и тот же NPC всегда был тем же
			id = "man_suit" if (int(cfg.coat) + int(cfg.shirt) * 3 + int(cfg.hair)) % 2 == 0 else "man_suit_b"
		else:
			id = "man_casual"
	if id == "hero" and not cfg.get("body", "") == "hero":
		id = "man_suit"           # лицо героя — только у героя
	return id if BodyRig.available(id) else ("man_suit" if BodyRig.available("man_suit") else "")

func _attach_body() -> void:
	body = null
	if not realistic:
		return
	var id := _body_id()
	if id == "":
		return
	var br := BodyRig.new()
	br.name = "Body"
	root.add_child(br)
	if not br.setup(self, id, 0.88 * (0.84 if id == "boy" else 1.0)):
		br.queue_free()
		return
	body = br
	# реалистичное тело в натуральный рост (~1,8 м): старое тело было уменьшено до 0,92
	scale = Vector3.ONE * float(cfg.scale) * REAL_SCALE
	var bid := id
	# примитивы прячем (шарниры остаются — их крутят анимации), пистолет остаётся
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		if not br.is_ancestor_of(mi) and not gun.is_ancestor_of(mi):
			(mi as MeshInstance3D).visible = false
	_dress_body(bid)


## Одежда и аксессуары по cfg: шляпа, кепка, очки, цвета костюма и волос.
func _dress_body(id: String) -> void:
	var faceless: bool = cfg.get("faceless", false)
	var pp: Array = BODY_PARTS.get(id, ["", ""])
	body.show_part("fedora01", cfg.hat >= 0)
	body.show_part("jujube_newsboy_cap", cfg.cap >= 0)
	body.show_part("kwnet_at_optical_glasses", cfg.glasses and not faceless)
	body.show_part(pp[1], not cfg.bald)
	var suit_hex: int = cfg.coat if cfg.coat >= 0 else cfg.shirt
	if cfg.dress >= 0:
		suit_hex = cfg.dress
	body.tint(pp[0], B.C(suit_hex).lightened(0.12))
	if cfg.hat >= 0:
		body.tint("fedora01", B.C(cfg.hat).lightened(0.2))
	if cfg.cap >= 0:
		body.tint("jujube_newsboy_cap", B.C(cfg.cap).lightened(0.25))
	body.tint(pp[1], B.C(cfg.hair).lightened(0.1))
	if faceless:
		# гладкая голова без лица (и её шляпа) из старого тела — на кость головы модели
		body.faceless(head)
		if body.parts.has("mask"):
			body.tint("mask", B.C(cfg.get("faceless_tone", 0xe6e0d4)))

# ============================ ДЕРЕВО АНИМАЦИЙ ============================

func _make_tree() -> void:
	tree = AnimationTree.new()
	tree.name = "AnimationTree"
	tree.add_animation_library("", HumanAnims.library())
	tree.tree_root = HumanAnims.machine()
	tree.root_node = NodePath("..")
	tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	add_child(tree)
	tree.active = true
	_pb = tree.get("parameters/playback")


func _base_state() -> String:
	if pose == "stand" or not HumanAnims.POSES.has(pose):
		if mood != "" and speed_now < 0.05 and _target == null:
			return mood
		return "move"
	return pose


func _travel(state: String, snap: bool = false) -> void:
	if _pb == null:
		return
	if snap or not _pb.is_playing():
		_pb.start(state, true)
	elif _pb.get_current_node() == state:
		if HumanAnims.ACTIONS.has(state):
			_pb.start(state, true)      # повтор того же удара — с начала
	else:
		_pb.travel(state)


## Сыграть действие (удар, уклон, подъём предмета...) и вернуться в базовую позу.
## hold=true — остаться в последнем кадре (упал, встал на колено), пока не задана новая поза.
func play(action: String, hold: bool = false) -> void:
	if not HumanAnims.ACTIONS.has(action):
		push_warning("Human: нет действия " + action)
		return
	_act_id += 1
	var my := _act_id
	_acting = true
	_cur_action = action
	_travel(action)
	await get_tree().create_timer(HumanAnims.length(action), false).timeout
	if my != _act_id:
		return          # уже играет следующее действие
	if hold:
		return
	_acting = false
	_travel(_base_state())


## Снять «удержание» после play(..., true) и вернуться в базовую позу.
func release() -> void:
	_act_id += 1
	_acting = false
	_travel(_base_state())


func action_length(action: String) -> float:
	return HumanAnims.length(action)


# ============================ ЦИКЛ ============================

func _process(delta: float) -> void:
	tt += delta
	if _target != null:
		var to: Vector3 = (_target as Vector3) - position
		to.y = 0.0
		var dist := to.length()
		if dist < 0.07:
			_target = null
			arrived.emit()
		else:
			var step := minf(dist, _walk_speed * delta)
			position += to / dist * step
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), minf(1.0, delta * 10.0))
			speed_now = _walk_speed
	elif _face != null:
		rotation.y = lerp_angle(rotation.y, float(_face), minf(1.0, delta * 7.0))

	if tree != null:
		if not _acting and _pb != null and _pb.is_playing():
			var want_state := _base_state()
			if _pb.get_current_node() != want_state and _pb.get_travel_path().is_empty():
				_travel(want_state)
		tree.set("parameters/move/bs/blend_position", speed_now)
		# клипы шага длиной в один цикл; частота шагов растёт со скоростью (как в прежней ходьбе)
		tree.set("parameters/move/ts/scale", (3.6 + speed_now * 1.7) / TAU)
		tree.advance(delta)
	speed_now = move_toward(speed_now, 0.0, delta * 30.0)

	# процедурные добавки поверх клипов
	torso.rotation.x += lean_extra
	var want := 0.0
	if watch != null and is_instance_valid(watch):
		var to_w := watch.global_position - global_position
		to_w.y = 0.0
		if to_w.length() < 6.0 and to_w.length() > 0.3:
			want = clampf(wrapf(atan2(to_w.x, to_w.z) - global_rotation.y, -PI, PI), -1.1, 1.1)
	head.rotation.y = lerp_angle(head.rotation.y, want, minf(1.0, delta * 4.0))
	if body != null:
		var want_fist := 1.0 if (FIST.has(pose) or (_acting and FIST.has(_cur_action)) or (gun != null and gun.visible)) else 0.0
		body.fist = move_toward(body.fist, want_fist, delta * 6.0)
		body.sync()
		body.face_update(delta, speaker == self, voice_level)


## Идти к точке (корутина — можно await).
func walk_to(target: Vector3, spd: float = 2.2) -> void:
	_target = Vector3(target.x, position.y, target.z)
	_walk_speed = spd
	_face = null
	await arrived


func face_pos(p: Vector3) -> void:
	var to := p - global_position
	if Vector2(to.x, to.z).length() > 0.05:
		_face = atan2(to.x, to.z)


func face_angle(a: float) -> void:
	_face = a


func snap_face(p: Vector3) -> void:
	var to := p - global_position
	rotation.y = atan2(to.x, to.z)
	_face = null


func show_gun(v: bool) -> void:
	gun.visible = v
