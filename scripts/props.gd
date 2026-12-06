@tool
class_name P
extends RefCounted
## Готовые модели (Poly Haven, CC0) из assets/ph/models/<id>/<id>.gltf.
## Локальная +Z — «лицо» предмета (как у мебели в F). Поправки поворота моделей — в YAW.
## Из наборов (два пистолета, четыре бутылки…) берётся часть: keep — имена узлов, которые оставить.

const ROOT := "res://assets/ph/models/"

## Поворот модели, чтобы её лицо смотрело в +Z (радианы).
const YAW := {}

static var enabled: bool = true
static var _scenes: Dictionary = {}
static var _boxes: Dictionary = {}


static func path(id: String) -> String:
	return ROOT + id + "/" + id + ".gltf"


static func has(id: String) -> bool:
	return enabled and ResourceLoader.exists(path(id))


static func scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load(path(id)) if ResourceLoader.exists(path(id)) else null
	return _scenes[id]


## Экземпляр модели; узлы не из keep скрыты (и не попадают в габарит).
static func make(id: String, keep: Array = []) -> Node3D:
	var ps := scene(id)
	if ps == null:
		return null
	var inst: Node3D = ps.instantiate()
	if not keep.is_empty():
		_filter(inst, keep, false)
	return inst


static func _filter(n: Node, keep: Array, kept: bool) -> void:
	var k := kept or keep.has(String(n.name))
	if n is MeshInstance3D and not k:
		(n as MeshInstance3D).visible = false
	for c in n.get_children():
		_filter(c, keep, k)


## Габарит модели в её собственных координатах (с учётом YAW).
static func box(id: String, keep: Array = []) -> AABB:
	var key := id + "|" + ",".join(keep)
	if _boxes.has(key):
		return _boxes[key]
	var inst := make(id, keep)
	if inst == null:
		return AABB()
	var bb := _collect(inst, Transform3D.IDENTITY)
	inst.free()
	var rot := Transform3D(Basis(Vector3.UP, YAW.get(id, 0.0)), Vector3.ZERO)
	bb = rot * bb
	_boxes[key] = bb
	return bb


static func _collect(n: Node, xf: Transform3D) -> AABB:
	var t := xf
	if n is Node3D:
		t = xf * (n as Node3D).transform
	var out := AABB()
	var first := true
	if n is MeshInstance3D and (n as MeshInstance3D).mesh and (n as MeshInstance3D).visible:
		out = t * (n as MeshInstance3D).mesh.get_aabb()
		first = false
	for c in n.get_children():
		var b := _collect(c, t)
		if b.size == Vector3.ZERO:
			continue
		if first:
			out = b
			first = false
		else:
			out = out.merge(b)
	return out


## Ставит модель: дно на y = pos.y, центр по X/Z в pos. fit — нужный габарит (ш, в, г);
## нулевые компоненты не учитываются. stretch = true — подгонка по каждой оси отдельно
## (в пределах ±35 % от равномерной), иначе равномерный масштаб по самой «тесной» оси.
static func put(parent: Node, id: String, pos: Vector3, rot_y: float = 0.0, fit: Vector3 = Vector3.ZERO, stretch: bool = false, keep: Array = []) -> Node3D:
	var inst := make(id, keep)
	if inst == null:
		return null
	var bb := box(id, keep)
	var holder := Node3D.new()
	holder.name = id
	holder.position = pos
	holder.rotation.y = rot_y
	parent.add_child(holder)
	var sc := Vector3.ONE
	if fit != Vector3.ZERO and bb.size.x > 0.0:
		var k := Vector3(fit.x / bb.size.x if fit.x > 0.0 else 0.0, fit.y / bb.size.y if fit.y > 0.0 else 0.0, fit.z / maxf(bb.size.z, 0.001) if fit.z > 0.0 else 0.0)
		var ks: Array = []
		for v in [k.x, k.y, k.z]:
			if v > 0.0:
				ks.append(v)
		var u: float = ks.min() if not ks.is_empty() else 1.0
		if stretch:
			sc = Vector3(clampf(k.x if k.x > 0.0 else u, u * 0.65, u * 1.35), clampf(k.y if k.y > 0.0 else u, u * 0.65, u * 1.35), clampf(k.z if k.z > 0.0 else u, u * 0.65, u * 1.35))
		else:
			sc = Vector3(u, u, u)
	var inner := Node3D.new()
	inner.scale = sc
	var c := bb.get_center()
	inner.position = Vector3(-c.x * sc.x, -bb.position.y * sc.y, -c.z * sc.z)
	holder.add_child(inner)
	var turn := Node3D.new()
	turn.rotation.y = YAW.get(id, 0.0)
	inner.add_child(turn)
	turn.add_child(inst)
	return holder


## Первая доступная модель из списка (для запасных вариантов).
static func first(ids: Array) -> String:
	for id in ids:
		if has(id):
			return id
	return ""
