class_name Watchman
extends Node3D
## Сторож с фонарём (гл. 2, контора Громова). Время от времени поднимается из подвала и обходит комнату.
## Видит героя в луче фонаря, если между ними нет шкафов (луч проверяется физикой — мебель закрывает).
## Подозрение копится: над головой «?», потом «!» — и сигнал caught. Шум (взлом) зовёт его сразу.

signal caught

const RANGE := 7.5
const HALF_ANGLE := 0.48

var hm: Human
var light: SpotLight3D
var mark: Label3D
var door: Vector3
var path: Array = []
var state: String = "away"        # away / patrol / done
var meter: float = 0.0
var running: bool = true
var _timer: float = 9.0
var _walk_id: int = 0


func setup(p_door: Vector3, p_path: Array, first_delay: float = 9.0) -> void:
	door = p_door
	path = p_path
	_timer = first_delay
	hm = Human.new({"skin": 0xc8a080, "shirt": 0x4a4a40, "coat": 0x3a3e46, "pants": 0x2a2c30, "cap": 0x2a2e36,
		"hair": 0x8a8a8a, "beard": 0x8a8a8a, "scale": 1.05, "fabric": "cloth_tweed"})
	add_child(hm)
	hm.position = door
	hm.visible = false
	# фонарь в руке: тёплый луч, тени
	light = SpotLight3D.new()
	light.light_color = Color(1.0, 0.9, 0.7)
	light.light_energy = 14.0
	light.spot_range = RANGE + 1.0
	light.spot_angle = rad_to_deg(HALF_ANGLE) + 4.0
	light.spot_attenuation = 0.8
	light.shadow_enabled = true
	light.position = Vector3(0.3, 1.25, 0.25)
	light.rotation = Vector3(-0.22, PI, 0)         # луч вперёд (+Z) и чуть вниз
	hm.add_child(light)
	var torch := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.03
	cm.height = 0.22
	torch.mesh = cm
	torch.rotation.x = PI / 2.0
	torch.position = Vector3(0.3, 1.2, 0.2)
	hm.add_child(torch)
	mark = Label3D.new()
	mark.text = ""
	mark.font_size = 96
	mark.pixel_size = 0.006
	mark.outline_size = 18
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.position = Vector3(0, 2.35, 0)
	hm.add_child(mark)


func in_room() -> bool:
	return state == "patrol"


## Шум: сторож поднимается сразу и идёт к источнику.
func alert(at: Vector3) -> void:
	if state == "done":
		return
	meter = maxf(meter, 0.35)
	if state == "away":
		_timer = 0.0
		_start([at + Vector3(0.9, 0, 0.9)] + path)


func stop() -> void:
	state = "done"
	running = false
	mark.text = ""
	_walk_id += 1


func _process(delta: float) -> void:
	if not running or hm == null:
		return
	match state:
		"away":
			if not Game.busy:          # пока идут реплики — не торопиться с обходом
				_timer -= delta
			if _timer <= 0.0:
				_start(path)
		"patrol":
			_detect(delta)
	mark.text = "" if meter < 0.08 else ("!" if meter > 0.75 else "?")
	mark.modulate = Color(1.0, 0.85, 0.3).lerp(Color(1.0, 0.25, 0.2), meter)


func _start(pts: Array) -> void:
	state = "patrol"
	hm.position = door
	hm.visible = true
	Au.sfx("door", -6.0)
	_walk(pts)


func _walk(pts: Array) -> void:
	_walk_id += 1
	var my := _walk_id
	for p in pts:
		if my != _walk_id or not running:
			return
		await hm.walk_to(p, 1.25)
		# постоять и посветить по сторонам
		if my != _walk_id:
			return
		var base := hm.rotation.y
		for k in 3:
			hm.face_angle(base + [0.7, -0.7, 0.0][k])
			await get_tree().create_timer(0.55, false).timeout
			if my != _walk_id:
				return
	await hm.walk_to(door, 1.4)
	if my != _walk_id:
		return
	hm.visible = false
	Au.sfx("door", -8.0)
	state = "away"
	meter = 0.0
	_timer = randf_range(14.0, 20.0)


func _detect(delta: float) -> void:
	var pl := Game.player
	if pl == null or Game.busy:          # во время разговоров и мини-игр не «видит» — только слышит шум
		return
	var eye := light.global_position
	var target := pl.global_position + Vector3(0, 1.2, 0)
	var to := target - eye
	var dist := to.length()
	var fwd := -light.global_basis.z
	var seen := false
	if dist < RANGE and fwd.angle_to(to) < HALF_ANGLE:
		var q := PhysicsRayQueryParameters3D.create(eye, target)
		q.exclude = []
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		seen = hit.is_empty() or hit.collider == pl
	if seen:
		meter += delta * (1.5 - dist / RANGE) * 0.9
	else:
		meter = maxf(0.0, meter - delta * 0.35)
	if meter >= 1.0:
		meter = 1.0
		running = false
		_walk_id += 1
		hm.face_pos(pl.global_position)
		caught.emit()
