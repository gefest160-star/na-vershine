class_name PunchBag
extends Node3D
## Боксёрская груша для обучения QTE. Понимает те же команды, что и человек-противник
## (play, release, pose), поэтому её можно передать в Game.qte.run вместо громилы.
## Качается как маятник: удары отбрасывают её от героя, «атака» — раскачивает на героя.

var pose: String = "fight"
var target: Node3D = null          # герой: от него считается направление ударов
var _pivot: Node3D
var _ang := Vector2.ZERO           # наклон (x — вперёд/назад, y — вбок), рад
var _vel := Vector2.ZERO
var _push_dir := Vector2(0, 1)


func _init() -> void:
	var leather := StandardMaterial3D.new()
	leather.albedo_color = Color(0.36, 0.08, 0.07)
	leather.roughness = 0.45
	leather.clearcoat_enabled = true
	leather.clearcoat = 0.4
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.25, 0.25, 0.27)
	metal.metallic = 0.8
	metal.roughness = 0.4
	B.box(self, Vector3(0.5, 0.06, 0.5), Vector3(0, 3.7, 0), 0, {"mat": metal})       # крепление к потолку
	_pivot = Node3D.new()
	_pivot.position = Vector3(0, 3.66, 0)
	add_child(_pivot)
	var chain := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.012
	cm.bottom_radius = 0.012
	cm.height = 1.1
	chain.mesh = cm
	chain.material_override = metal
	chain.position = Vector3(0, -0.55, 0)
	_pivot.add_child(chain)
	var bag := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.2
	bm.bottom_radius = 0.22
	bm.height = 1.15
	bm.radial_segments = 20
	bag.mesh = bm
	bag.material_override = leather
	bag.position = Vector3(0, -1.72, 0)
	_pivot.add_child(bag)
	for y in [-1.18, -2.26]:            # кожаные кольца-швы
		var ring := MeshInstance3D.new()
		var rm := CylinderMesh.new()
		rm.top_radius = 0.225
		rm.bottom_radius = 0.225
		rm.height = 0.04
		rm.radial_segments = 20
		ring.mesh = rm
		ring.material_override = metal
		ring.position = Vector3(0, y, 0)
		_pivot.add_child(ring)


func _process(delta: float) -> void:
	# затухающий маятник
	var k := 9.0
	_vel += (-_ang * k - _vel * 1.6) * delta
	_ang += _vel * delta
	_pivot.rotation = Vector3(_ang.x, 0, _ang.y)


## Направление «от героя» в осях груши (x — вбок, y — вперёд по Z).
func _away() -> Vector2:
	if target == null or not is_instance_valid(target):
		return Vector2(0, -1)
	var d := global_position - target.global_position
	d.y = 0.0
	if d.length() < 0.01:
		return Vector2(0, -1)
	d = d.normalized()
	return Vector2(d.x, d.z)


func _kick(amount: float) -> void:
	var a := _away() * amount
	# rotation.x наклоняет низ к +Z при отрицательном угле, rotation.z — низ к −X при положительном
	_vel += Vector2(-a.y, a.x) * 3.0


func play(anim: String, hold: bool = false) -> void:
	match anim:
		"hit_head", "hit_body":
			_kick(0.35)
		"stagger":
			_kick(0.55)
		"fall", "big":
			_kick(0.9)
		"block":
			_kick(0.12)
		"punch_l", "punch_r", "hook_l", "hook_r", "shove", "swing":
			_kick(-0.6)          # летит на героя
		_:
			pass


func release() -> void:
	pass


func face_pos(_p: Vector3) -> void:
	pass
