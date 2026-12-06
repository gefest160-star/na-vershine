@tool
class_name BodyRig
extends Node3D
## Реалистичное тело (MPFB, models/people/<id>.glb) на «шарнирах» Human.
## Анимации по-прежнему крутят шарниры Human (Torso, Head, ArmL/ElbowL, HipL/KneeL);
## каждый кадр их повороты переносятся на кости скелета (upperarm, lowerarm, thigh, calf, spine, head).
## Ставится дочерним узлом Human.root, так что сдвиги и повороты Root (сел, упал) тело получает само.

const DIR := "res://models/people/"

var human: Node3D
var skel: Skeleton3D
var model: Node3D
## [кость, шарнир, базис «нейтрали» в пространстве root]
var _map: Array = []
var _rest_g: Array = []          # глобальные (в пространстве скелета) позы покоя
var _order: PackedInt32Array
var _sk_basis: Basis             # поворот скелета относительно root
var _sk_basis_inv: Basis
var parts: Dictionary = {}       # имя части (fedora01, short02 …) → MeshInstance3D
## Кулак: 0 — ладонь раскрыта, 1 — пальцы сжаты. Задаёт Human (стойка, удары, прицел).
var fist: float = 0.0
var _curl: Dictionary = {}        # кость пальца → угол сгиба при полном кулаке
## Знак сгиба пальцев (ось X кости); при неверном знаке пальцы выгнутся назад.
const CURL_SIGN := 1.0


static func available(id: String) -> bool:
	return ResourceLoader.exists(DIR + id + ".glb")


func setup(p_human: Node3D, id: String, hip_height: float) -> bool:
	human = p_human
	var ps: PackedScene = load(DIR + id + ".glb")
	if ps == null:
		return false
	model = ps.instantiate()
	add_child(model)
	skel = _find_skel(model)
	if skel == null:
		return false
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		# при импорте Godot меняет точки в именах на «_»: man_suit.fedora01 → man_suit_fedora01
		var nm := String(mi.name).trim_prefix(id + ".").trim_prefix(id + "_")
		parts[nm] = mi
		if nm == "mask":
			mi.visible = false        # маска только у безликих
	# масштаб: высота бедра модели = высоте бедра шарниров
	var th := _bone_any(["thigh_l", "thigh_r"])
	var sk_xf := _xf_to_self(skel)
	var thigh_y: float = (sk_xf * skel.get_bone_global_rest(th).origin).y if th >= 0 else 0.9
	var k := hip_height / maxf(thigh_y, 0.1)
	model.scale = Vector3.ONE * k
	sk_xf = _xf_to_self(skel)
	_sk_basis = sk_xf.basis.orthonormalized()
	_sk_basis_inv = _sk_basis.inverse()
	# порядок обхода — родители раньше детей
	var n := skel.get_bone_count()
	_rest_g.resize(n)
	var order: Array = []
	var seen := {}
	for i in n:
		_push_order(i, order, seen)
	_order = PackedInt32Array(order)
	for i in n:
		_rest_g[i] = skel.get_bone_global_rest(i)
		var bn := skel.get_bone_name(i)
		for f in ["index", "middle", "ring", "pinky"]:
			if bn.begins_with(f + "_0"):
				_curl[i] = [1.35, 1.6, 1.15][clampi(int(bn.substr(f.length() + 2, 1)) - 1, 0, 2)]
		if bn.begins_with("thumb_0"):
			_curl[i] = [0.35, 0.75, 0.65][clampi(int(bn.substr(7, 1)) - 1, 0, 2)]
	_bind()
	return true


func _push_order(i: int, order: Array, seen: Dictionary) -> void:
	if seen.has(i):
		return
	var p := skel.get_bone_parent(i)
	if p >= 0:
		_push_order(p, order, seen)
	seen[i] = true
	order.append(i)


func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var s := _find_skel(c)
		if s:
			return s
	return null


func _bone_any(names: Array) -> int:
	for nm in names:
		var i := skel.find_bone(nm)
		if i >= 0:
			return i
	return -1


## Преобразование из пространства узла n в пространство этого узла (root человека).
func _xf_to_self(n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


## Кость стороны, где лежит шарнир (по знаку X в покое): имена _l/_r у модели и L/R у шарниров могут не совпадать.
func _side_bone(base: String, joint_x: float) -> int:
	var a := skel.find_bone(base + "_l")
	var b := skel.find_bone(base + "_r")
	if a < 0 or b < 0:
		return maxi(a, b)
	var xa := (_sk_basis * skel.get_bone_global_rest(a).origin).x
	return a if signf(xa) == signf(joint_x) else b


func _bind() -> void:
	var h = human
	var pairs: Array = [
		[skel.find_bone("spine_01"), h.torso, Vector3.UP],
		[skel.find_bone("head"), h.head, Vector3.UP],
		[_side_bone("upperarm", h.arm_l.position.x), h.arm_l, Vector3.DOWN],
		[_side_bone("upperarm", h.arm_r.position.x), h.arm_r, Vector3.DOWN],
		[_side_bone("lowerarm", h.arm_l.position.x), h.elbow_l, Vector3.DOWN],
		[_side_bone("lowerarm", h.arm_r.position.x), h.elbow_r, Vector3.DOWN],
		[_side_bone("thigh", h.hip_l.position.x), h.hip_l, Vector3.DOWN],
		[_side_bone("thigh", h.hip_r.position.x), h.hip_r, Vector3.DOWN],
		[_side_bone("calf", h.hip_l.position.x), h.knee_l, Vector3.DOWN],
		[_side_bone("calf", h.hip_r.position.x), h.knee_r, Vector3.DOWN],
	]
	_map.clear()
	for p in pairs:
		var bi: int = p[0]
		if bi < 0 or p[1] == null:
			continue
		# нейтраль: кость покоя, довёрнутая так, чтобы смотреть вдоль сегмента шарнира в покое
		var b_rest: Basis = (_sk_basis * skel.get_bone_global_rest(bi).basis).orthonormalized()
		var along: Vector3 = b_rest.y.normalized()
		var want: Vector3 = p[2]
		var q := Quaternion(along, want) if along.dot(want) > -0.999 else Quaternion(b_rest.x.normalized(), PI)
		var neutral := Basis(q) * b_rest
		_map.append([bi, p[1], neutral])


func _joint_basis(j: Node3D) -> Basis:
	var t := Transform3D.IDENTITY
	var cur: Node = j
	while cur != null and cur != get_parent():
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t.basis.orthonormalized()


## Перенос позы шарниров на кости. Вызывает Human после продвижения дерева анимаций.
func sync() -> void:
	if skel == null:
		return
	var want := {}
	for m in _map:
		var jb := _joint_basis(m[1])
		# шарниры в покое без поворота: поза = поворот шарнира, применённый к нейтрали
		want[m[0]] = (_sk_basis_inv * (jb * m[2])).orthonormalized()
	var g: Array = []
	g.resize(_order.size())
	var gl := {}
	for i in _order:
		var p := skel.get_bone_parent(i)
		var rest_local := skel.get_bone_rest(i)
		if fist > 0.001 and _curl.has(i):
			rest_local.basis = rest_local.basis * Basis(Vector3.RIGHT, CURL_SIGN * float(_curl[i]) * fist)
		var gp: Transform3D = gl[p] if p >= 0 else Transform3D.IDENTITY
		var gi := gp * rest_local
		if want.has(i):
			gi.basis = (want[i] as Basis).scaled(gi.basis.get_scale())
		gl[i] = gi
		var loc := gp.affine_inverse() * gi
		skel.set_bone_pose_rotation(i, loc.basis.get_rotation_quaternion())
	if _no_head:
		var hb := skel.find_bone("head")
		if hb >= 0:
			skel.set_bone_pose_scale(hb, Vector3.ONE * 0.02)
			if _head_holder != null and gl.has(hb):
				var hb_g: Transform3D = gl[hb]
				var sk_xf := _xf_to_self(skel)
				var jb := _joint_basis(_head_joint)
				# старая голова центром на шарнире; у модели кость головы — от шеи: поднимаем на ~0.1
				_head_holder.transform = Transform3D(jb.scaled(Vector3.ONE * 0.86), sk_xf * hb_g.origin + jb * Vector3(0, 0.08, 0.02))


## Окраска части одежды/волос: умножение цвета текстуры.
func tint(part: String, col: Color) -> void:
	var mi: MeshInstance3D = parts.get(part)
	if mi == null:
		return
	for s in mi.get_surface_override_material_count():
		var m := mi.get_active_material(s)
		if m is StandardMaterial3D:
			var mm := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
			mm.albedo_color = col
			mi.set_surface_override_material(s, mm)


## Без лица: голова модели схлопывается (её заменит гладкая «безликая» голова шарниров).
var _no_head: bool = false


var _head_holder: Node3D = null
var _head_joint: Node3D = null


## head_joint — шарнир головы Human: его меши (гладкая голова, шляпа) переезжают на кость головы модели.
func faceless(head_joint: Node3D = null) -> void:
	if parts.has("mask"):
		# своя маска модели: гладкое фарфоровое лицо, голова и волосы остаются
		(parts["mask"] as MeshInstance3D).visible = true
		for p in parts:
			var s := String(p)
			if s.begins_with("eyebrow") or s.begins_with("eyelashes") or s.contains("glasses"):
				(parts[p] as MeshInstance3D).visible = false
		return
	_no_head = true
	if head_joint != null and _head_holder == null:
		_head_joint = head_joint
		_head_holder = Node3D.new()
		_head_holder.name = "FacelessHead"
		add_child(_head_holder)
		for c in head_joint.get_children():
			if c is MeshInstance3D:
				var xf := (c as Node3D).transform
				head_joint.remove_child(c)
				_head_holder.add_child(c)
				(c as Node3D).transform = xf
				(c as MeshInstance3D).visible = true
	for p in parts:
		var s := String(p)
		if s.begins_with("eye") or s.begins_with("teeth") or s.begins_with("low-poly") or s.begins_with("short") or s.begins_with("bob") or s == "fedora01" or s == "jujube_newsboy_cap" or s.contains("glasses"):
			(parts[p] as MeshInstance3D).visible = false


func show_part(part: String, v: bool) -> void:
	if _no_head and v and (part.begins_with("short") or part.begins_with("bob") or part == "fedora01" or part == "jujube_newsboy_cap" or part.contains("glasses")):
		return
	var mi: MeshInstance3D = parts.get(part)
	if mi:
		mi.visible = v


# ============================ ЛИЦО: МОРГАНИЕ И РЕЧЬ ============================

const VISEMES := ["aa_ah_ax_01", "ey_eh_uh_04", "ow_08", "aa_ah_ax_01", "d_t_n_19", "p_b_m_21", "f_v_18", "sh_ch_jh_zh_16", "l_14", "ey_eh_uh_04"]
var _faces: Array = []            # [MeshInstance3D, {имя формы: индекс}]
var _blink_t: float = randf_range(0.5, 3.5)
var _blink: float = -1.0
var _vis: String = ""
var _vis_t: float = 0.0
var _w: Dictionary = {}           # текущие веса форм (сглаживаются)
var _faces_ready: bool = false


func _collect_faces() -> void:
	_faces.clear()
	for mi in parts.values():
		var m: MeshInstance3D = mi
		if m.mesh is ArrayMesh and (m.mesh as ArrayMesh).get_blend_shape_count() > 0:
			var names := {}
			for i in (m.mesh as ArrayMesh).get_blend_shape_count():
				names[String((m.mesh as ArrayMesh).get_blend_shape_name(i))] = i
			_faces.append([m, names])


func _set_face(shape: String, v: float) -> void:
	for f in _faces:
		var i: int = (f[1] as Dictionary).get(shape, -1)
		if i >= 0:
			(f[0] as MeshInstance3D).set_blend_shape_value(i, v)


## Каждый кадр: моргание раз в 2–6 с; если человек говорит — губы по виземам, раскрытие по громкости голоса.
func face_update(delta: float, speaking: bool, level: float) -> void:
	if not _faces_ready:
		_faces_ready = true
		_collect_faces()
	if _faces.is_empty():
		return                       # у модели нет форм лица
	var want := {}
	# моргание
	_blink_t -= delta
	if _blink_t <= 0.0:
		_blink = 0.0
		_blink_t = randf_range(2.0, 6.0) if randf() > 0.15 else 0.25     # иногда двойное
	if _blink >= 0.0:
		_blink += delta
		var b := 1.0 - absf(_blink / 0.075 - 1.0)
		if _blink > 0.15:
			_blink = -1.0
			b = 0.0
		want["eyeBlinkLeft"] = clampf(b, 0.0, 1.0)
		want["eyeBlinkRight"] = clampf(b, 0.0, 1.0)
	# речь
	if speaking:
		_vis_t -= delta
		if _vis_t <= 0.0:
			_vis = VISEMES[randi() % VISEMES.size()]
			_vis_t = randf_range(0.07, 0.13)
		var open := clampf(level, 0.0, 1.0)
		want[_vis] = 0.25 + 0.75 * open
		want["jawOpen"] = 0.28 * open
	for k in _w.keys():
		if not want.has(k):
			want[k] = 0.0
	for k in want:
		var cur: float = _w.get(k, 0.0)
		var target: float = want[k]
		var speed := 40.0 if k.begins_with("eyeBlink") else 18.0
		cur = move_toward(cur, target, delta * speed * maxf(absf(target - cur), 0.05) * 2.0) if not k.begins_with("eyeBlink") else target
		_w[k] = cur
		_set_face(k, cur)