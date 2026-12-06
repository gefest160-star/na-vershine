@tool
class_name HumanAnims
extends RefCounted
## Клипы персонажа на ключевых кадрах и машина состояний для AnimationTree (общие для всех людей).
## Каналы — повороты шарниров «скелета» из human.gd. Каждый клип задаёт ВСЕ каналы на каждом ключе:
## тогда смешивание между любыми клипами идёт без рывков (нет «пропавших» дорожек).
## Знаки: руки/ноги rotation.x < 0 — вперёд; колено x > 0 — сгиб назад; локоть x < 0 — сгиб вперёд;
## torso.y > 0 — левое плечо вперёд; torso.z > 0 — наклон влево; root.rotation.x < 0 — падение на спину.

const CH := {
	"rx": "Root:position:x", "ry": "Root:position:y", "rz": "Root:position:z",
	"rrx": "Root:rotation:x", "rrz": "Root:rotation:z",
	"tx": "Root/Torso:rotation:x", "ty": "Root/Torso:rotation:y", "tz": "Root/Torso:rotation:z",
	"hx": "Root/Torso/Head:rotation:x", "hz": "Root/Torso/Head:rotation:z",
	"alx": "Root/Torso/ArmL:rotation:x", "alz": "Root/Torso/ArmL:rotation:z", "elx": "Root/Torso/ArmL/ElbowL:rotation:x",
	"arx": "Root/Torso/ArmR:rotation:x", "arz": "Root/Torso/ArmR:rotation:z", "erx": "Root/Torso/ArmR/ElbowR:rotation:x",
	"hlx": "Root/HipL:rotation:x", "hlz": "Root/HipL:rotation:z", "klx": "Root/HipL/KneeL:rotation:x",
	"hrx": "Root/HipR:rotation:x", "hrz": "Root/HipR:rotation:z", "krx": "Root/HipR/KneeR:rotation:x",
}

const STAND := {"alx": 0.04, "arx": 0.04, "alz": -0.06, "arz": 0.06, "elx": -0.1, "erx": -0.1}
const GUARD := {"alx": -0.75, "elx": -1.85, "alz": 0.18, "arx": -0.55, "erx": -2.0, "arz": -0.18,
	"tx": 0.15, "ty": 0.25, "hx": 0.08, "hlx": -0.25, "hrx": 0.22, "klx": 0.25, "krx": 0.35, "ry": -0.06}
const SIT := {"alx": -0.35, "arx": -0.35, "elx": -0.55, "erx": -0.55, "hlx": -PI / 2.0, "hrx": -PI / 2.0,
	"klx": PI / 2.0, "krx": PI / 2.0, "ry": -0.32}
const HOLD := {"arx": -0.95, "erx": -1.75, "arz": -0.12, "alx": -0.8, "elx": -1.7, "alz": 0.12, "hx": 0.25, "tx": 0.05}
const LYING := {"rrx": -1.5, "rz": -0.45, "ry": 0.15, "tx": -0.1, "hx": 0.05, "alz": -1.3, "arz": 1.3, "alx": -0.3,
	"arx": -0.3, "elx": -0.3, "erx": -0.3, "klx": 0.3, "krx": 0.6, "hlx": -0.2, "hrx": -0.55}
const KNEEL := {"ry": -0.47, "hlx": -1.4, "klx": 1.45, "hrx": 0.2, "krx": 1.55, "tx": 0.45, "hx": 0.6,
	"alx": 0.1, "arx": -0.35, "erx": -0.45, "alz": -0.05, "arz": 0.1}

## Позы — зацикленные клипы: [база, [время, отличия от базы]...], длина — по последнему ключу.
const POSES := {
	"sit": [SIT, [[0.0, {}], [2.0, {"tx": 0.02}], [4.0, {}]]],
	"behind": [{"alx": 0.35, "arx": 0.35, "elx": -1.0, "erx": -1.0, "alz": 0.15, "arz": -0.15, "tx": -0.03}, [[0.0, {}], [2.5, {"tx": -0.01}], [5.0, {}]]],
	"aim": [{"alx": 0.04, "arx": -1.5, "erx": -0.05, "elx": -0.1, "ty": -0.2, "hlx": -0.15, "hrx": 0.12}, [[0.0, {}], [1.5, {"arx": -1.47}], [3.0, {}]]],
	"fight": [GUARD, [[0.0, {}], [0.45, {"ry": -0.1, "klx": 0.32, "krx": 0.42}], [0.9, {}]]],
	"fish": [SIT, [[0.0, {"alx": -0.95, "arx": -0.95, "elx": -0.4, "erx": -0.4, "tx": 0.22}], [3.0, {"alx": -1.0, "arx": -1.0, "elx": -0.4, "erx": -0.4, "tx": 0.25}], [6.0, {"alx": -0.95, "arx": -0.95, "elx": -0.4, "erx": -0.4, "tx": 0.22}]]],
	"slump": [{"alx": 0.1, "arx": 0.1, "tx": 0.3, "hx": 0.3, "elx": -0.1, "erx": -0.1}, [[0.0, {}], [2.0, {"tx": 0.33}], [4.0, {}]]],
	"cower": [{"alx": -2.3, "arx": -2.3, "elx": -1.5, "erx": -1.5, "klx": 0.25, "krx": 0.25, "hlx": -0.15, "hrx": -0.15, "ry": -0.06, "tx": 0.3, "hx": 0.35}, [[0.0, {}], [0.25, {"tz": 0.03}], [0.5, {}]]],
	"write": [{"alx": -0.25, "arx": -1.1, "erx": -0.7, "elx": -0.6, "tx": 0.42, "hx": 0.3}, [[0.0, {}], [0.3, {"arz": -0.06}], [0.6, {"arz": 0.04}], [0.9, {}]]],
	"sad": [{"alx": 0.03, "arx": 0.03, "alz": -0.02, "arz": 0.02, "elx": -0.05, "erx": -0.05, "tx": 0.22, "hx": 0.55, "ry": -0.01}, [[0.0, {}], [2.2, {"tx": 0.25, "hx": 0.6}], [4.4, {}]]],
	"idle_shift": [STAND, [[0.0, {"rx": -0.03, "tz": 0.03, "hlz": 0.03, "hrz": 0.03, "klx": 0.05}], [2.0, {"rx": 0.03, "tz": -0.03, "hlz": -0.03, "hrz": -0.03, "krx": 0.05, "hz": 0.04}], [4.0, {"rx": -0.03, "tz": 0.03, "hlz": 0.03, "hrz": 0.03, "klx": 0.05}]]],
	"lying": [LYING, [[0.0, {}], [2.0, {"tx": -0.08}], [4.0, {}]]],
	"kneel": [KNEEL, [[0.0, {}], [2.0, {"tx": 0.5}], [4.0, {}]]],
	"hold": [HOLD, [[0.0, {}], [2.0, {"hx": 0.28}], [4.0, {}]]],
}

## Действия — одиночные клипы: [база, [время, отличия]...].
const ACTIONS := {
	# --- бой ---
	"punch_l": [GUARD, [[0.0, {}], [0.08, {"alx": -0.95, "elx": -1.5, "ty": 0.35}],
		[0.18, {"alx": -1.55, "elx": -0.05, "alz": 0.1, "ty": 0.45, "rz": 0.08, "hlx": -0.35}], [0.42, {}]]],
	"punch_r": [GUARD, [[0.0, {}], [0.1, {"arx": -0.7, "erx": -1.6, "ty": 0.4}],
		[0.22, {"arx": -1.55, "erx": -0.05, "arz": -0.1, "ty": -0.45, "rz": 0.12, "tx": 0.2, "krx": 0.45, "hrx": 0.35}], [0.5, {}]]],
	"hook_l": [GUARD, [[0.0, {}], [0.16, {"alx": -1.1, "alz": -0.75, "elx": -1.3, "ty": -0.45}],
		[0.32, {"alx": -1.45, "alz": 0.35, "elx": -1.4, "ty": 0.6, "rz": 0.06}], [0.62, {}]]],
	"hook_r": [GUARD, [[0.0, {}], [0.18, {"arx": -1.1, "arz": 0.75, "erx": -1.3, "ty": 0.45}],
		[0.34, {"arx": -1.45, "arz": -0.35, "erx": -1.4, "ty": -0.6, "rz": 0.08}], [0.65, {}]]],
	"shove": [GUARD, [[0.0, {}], [0.15, {"alx": -1.4, "arx": -1.4, "elx": -0.3, "erx": -0.3, "alz": 0.15, "arz": -0.15, "rz": 0.15, "tx": 0.2, "ty": 0.0}], [0.45, {}]]],
	"block": [GUARD, [[0.0, {}], [0.1, {"alx": -0.95, "elx": -2.4, "alz": 0.3, "arx": -0.95, "erx": -2.4, "arz": -0.3, "tx": 0.3, "ty": 0.0, "hx": 0.35, "ry": -0.1, "klx": 0.45, "krx": 0.45, "hlx": -0.3, "hrx": -0.1}],
		[0.55, {"alx": -0.95, "elx": -2.4, "alz": 0.3, "arx": -0.95, "erx": -2.4, "arz": -0.3, "tx": 0.32, "ty": 0.0, "hx": 0.35, "ry": -0.12, "klx": 0.48, "krx": 0.48, "hlx": -0.3, "hrx": -0.1, "rz": -0.06}], [0.75, {}]]],
	"dodge_l": [GUARD, [[0.0, {}], [0.12, {"tz": 0.45, "rx": -0.18, "ry": -0.14, "klx": 0.55, "krx": 0.55, "hlx": -0.35, "hrx": -0.15, "hx": 0.1}],
		[0.38, {"tz": 0.4, "rx": -0.2, "ry": -0.12, "klx": 0.5, "krx": 0.5, "hlx": -0.35, "hrx": -0.15}], [0.6, {}]]],
	"dodge_r": [GUARD, [[0.0, {}], [0.12, {"tz": -0.45, "rx": 0.18, "ry": -0.14, "klx": 0.55, "krx": 0.55, "hlx": -0.15, "hrx": -0.35, "hx": 0.1}],
		[0.38, {"tz": -0.4, "rx": 0.2, "ry": -0.12, "klx": 0.5, "krx": 0.5, "hlx": -0.15, "hrx": -0.35}], [0.6, {}]]],
	"duck": [GUARD, [[0.0, {}], [0.12, {"tx": 0.65, "ry": -0.3, "klx": 0.95, "krx": 0.95, "hlx": -0.75, "hrx": -0.5}], [0.4, {"tx": 0.6, "ry": -0.28, "klx": 0.9, "krx": 0.9, "hlx": -0.7, "hrx": -0.5}], [0.62, {}]]],
	"hit_head": [GUARD, [[0.0, {}], [0.06, {"hx": -0.55, "tx": -0.35, "rz": -0.12, "alz": -0.5, "arz": 0.5, "alx": -0.3, "arx": -0.3, "elx": -0.6, "erx": -0.6, "hz": 0.2}],
		[0.25, {"hx": -0.3, "tx": -0.2, "rz": -0.18, "alx": -0.5, "arx": -0.5, "elx": -1.2, "erx": -1.2}], [0.6, {}]]],
	"hit_body": [GUARD, [[0.0, {}], [0.06, {"tx": 0.55, "hx": 0.3, "rz": -0.1, "alx": -0.2, "arx": -0.4, "elx": -1.4, "erx": -1.6, "ry": -0.08, "klx": 0.3, "krx": 0.3}],
		[0.3, {"tx": 0.42, "hx": 0.25, "rz": -0.12, "elx": -1.6, "erx": -1.7}], [0.6, {}]]],
	"stagger": [GUARD, [[0.0, {}], [0.08, {"tx": -0.4, "hx": -0.4, "rz": -0.15, "alz": -0.6, "arz": 0.6, "alx": -0.4, "arx": -0.4, "elx": -0.6, "erx": -0.6}],
		[0.3, {"tx": -0.25, "rz": -0.35, "hrx": 0.4, "krx": 0.3, "alz": -0.4, "arz": 0.4}], [0.55, {"tx": -0.1, "rz": -0.45, "hlx": 0.35, "klx": 0.3}],
		[0.8, {"rz": -0.25}], [1.05, {}]]],
	"fall": [GUARD, [[0.0, {}], [0.1, {"hx": -0.5, "tx": -0.4, "alz": -0.8, "arz": 0.8, "alx": -0.6, "arx": -0.6}],
		[0.35, {"rrx": -0.5, "rz": -0.2, "klx": 0.6, "krx": 0.6, "hlx": -0.3, "hrx": -0.3, "tx": -0.3, "alz": -1.0, "arz": 1.0}],
		[0.75, LYING], [0.9, {"rrx": -1.45, "rz": -0.45, "ry": 0.17, "tx": -0.1, "hx": -0.1, "alz": -1.3, "arz": 1.3, "alx": -0.3, "arx": -0.3, "elx": -0.3, "erx": -0.3, "klx": 0.3, "krx": 0.6, "hlx": -0.2, "hrx": -0.55}], [1.15, LYING]]],
	"get_up": [STAND, [[0.0, LYING], [0.45, {"rrx": -0.9, "ry": 0.08, "rz": -0.3, "tx": 0.7, "alx": -0.8, "arx": -0.8, "klx": 1.6, "krx": 1.6, "hlx": -1.4, "hrx": -1.4}],
		[0.95, {"rrx": -0.1, "ry": -0.38, "rz": -0.12, "tx": 0.65, "hx": 0.2, "klx": 1.5, "krx": 1.5, "hlx": -1.25, "hrx": -1.25, "alx": -0.4, "arx": -0.4}], [1.45, {}]]],
	"win": [STAND, [[0.0, {}], [0.3, {"tx": -0.06, "hx": -0.2, "arx": -0.5, "erx": -1.2}], [0.6, {"tx": -0.06, "hx": -0.2, "arx": -0.5, "erx": -0.8}],
		[0.9, {"tx": -0.06, "hx": -0.2, "arx": -0.5, "erx": -1.2}], [1.2, {"arx": -0.2, "erx": -0.5, "hx": -0.15}], [1.6, {}]]],
	"lose": [STAND, [[0.0, {}], [0.3, {"tx": 0.5, "hx": 0.4, "ry": -0.1, "klx": 0.4, "krx": 0.4, "alx": -0.4, "arx": -0.6, "elx": -1.2, "erx": -1.4}],
		[0.8, {"ry": -0.4, "hlx": -1.3, "klx": 1.4, "hrx": 0.1, "krx": 1.4, "tx": 0.55, "hx": 0.5, "alx": -0.2, "arx": -0.5, "erx": -0.6}], [1.4, KNEEL]]],
	# --- предметы ---
	"pickup": [STAND, [[0.0, {}], [0.45, {"tx": 1.05, "hx": -0.3, "ry": -0.35, "hlx": -0.75, "hrx": -0.75, "klx": 1.0, "krx": 1.0, "arx": -1.0, "erx": -0.1, "alx": -0.3}],
		[0.65, {"tx": 1.05, "hx": -0.3, "ry": -0.35, "hlx": -0.75, "hrx": -0.75, "klx": 1.0, "krx": 1.0, "arx": -1.05, "erx": -0.15, "alx": -0.3}],
		[1.0, {"tx": 0.25, "ry": -0.05, "arx": -0.9, "erx": -1.4}], [1.3, {"arx": -0.85, "erx": -1.5, "hx": 0.25}]]],
	"raise_face": [STAND, [[0.0, {}], [0.9, HOLD]]],
	"turn_frame": [HOLD, [[0.0, {}], [0.35, {"arz": 0.15, "alz": -0.15, "erx": -1.5, "elx": -1.9}], [0.7, {"arz": -0.25, "alz": 0.25, "erx": -1.9, "elx": -1.5}],
		[1.05, {"arz": 0.05, "alz": -0.05}], [1.4, {}]]],
	"unfold_note": [HOLD, [[0.0, {}], [0.5, {"alz": -0.35, "arz": 0.35, "elx": -1.6, "erx": -1.6}], [1.1, {"alz": -0.45, "arz": 0.45, "elx": -1.55, "erx": -1.55, "hx": 0.3}]]],
	"lower_item": [HOLD, [[0.0, {}], [0.8, STAND]]],
}

static var _lib: AnimationLibrary
static var _sm: AnimationNodeStateMachine


## Значение канала в кадре: отличия кадра поверх базы, иначе 0.
static func _val(base: Dictionary, frame: Dictionary, ch: String) -> float:
	return float(frame.get(ch, base.get(ch, 0.0)))


static func _clip(base: Dictionary, frames: Array, loop: bool) -> Animation:
	var a := Animation.new()
	var last: Array = frames[frames.size() - 1]
	a.length = float(last[0])
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for ch in CH:
		var ti := a.add_track(Animation.TYPE_VALUE)
		a.track_set_path(ti, NodePath(CH[ch]))
		a.track_set_interpolation_type(ti, Animation.INTERPOLATION_CUBIC)
		a.value_track_set_update_mode(ti, Animation.UPDATE_CONTINUOUS)
		for f in frames:
			a.track_insert_key(ti, float(f[0]), _val(base, f[1], ch))
	return a


## Цикл шага: период 1 (скорость задаёт TimeScale), формулы прежней процедурной ходьбы.
static func _gait(amp: float, elbow: float, lean: float, arm_k: float) -> Animation:
	var frames: Array = []
	var n := 12
	for i in n + 1:
		var ph := TAU * float(i) / float(n)
		var s := sin(ph)
		frames.append([float(i) / float(n), {
			"hlx": s * 0.7 * amp, "hrx": -s * 0.7 * amp,
			"klx": maxf(0.0, -cos(ph)) * 0.95 * amp, "krx": maxf(0.0, cos(ph)) * 0.95 * amp,
			"alx": -s * 0.55 * amp * arm_k, "arx": s * 0.55 * amp * arm_k,
			"elx": elbow, "erx": elbow, "alz": -0.06, "arz": 0.06,
			"ry": absf(cos(ph)) * 0.035 * amp, "tx": lean, "ty": s * 0.06 * amp, "hx": -lean * 0.5,
		}])
	return _clip({}, frames, true)


static func library() -> AnimationLibrary:
	if _lib != null:
		return _lib
	_lib = AnimationLibrary.new()
	_lib.add_animation("idle", _clip(STAND, [[0.0, {}], [0.5, {"tx": 0.018, "alx": 0.06, "arx": 0.06, "hx": -0.01}], [1.0, {}]], true))
	_lib.add_animation("walk", _gait(0.69, -0.3, 0.04, 1.0))
	_lib.add_animation("run", _gait(1.15, -1.25, 0.16, 1.25))
	for p in POSES:
		_lib.add_animation(p, _clip(POSES[p][0], POSES[p][1], true))
	for a in ACTIONS:
		_lib.add_animation(a, _clip(ACTIONS[a][0], ACTIONS[a][1], false))
	return _lib


static func length(action: String) -> float:
	if ACTIONS.has(action):
		var fr: Array = ACTIONS[action][1]
		return float(fr[fr.size() - 1][0])
	return 0.0


## Машина состояний: «move» (BlendSpace1D idle/walk/run + TimeScale), все позы и действия,
## переходы каждый-с-каждым с плавным смешиванием.
static func machine() -> AnimationNodeStateMachine:
	if _sm != null:
		return _sm
	_sm = AnimationNodeStateMachine.new()
	var move := AnimationNodeBlendTree.new()
	var bs := AnimationNodeBlendSpace1D.new()
	bs.min_space = 0.0
	bs.max_space = 6.0
	bs.sync = true
	for pt in [["idle", 0.0], ["walk", 2.6], ["run", 5.4]]:
		var an := AnimationNodeAnimation.new()
		an.animation = pt[0]
		bs.add_blend_point(an, pt[1], -1, pt[0])
	move.add_node("bs", bs, Vector2(0, 0))
	var ts := AnimationNodeTimeScale.new()
	move.add_node("ts", ts, Vector2(200, 0))
	move.connect_node("ts", 0, "bs")
	move.connect_node("output", 0, "ts")
	_sm.add_node("move", move, Vector2(0, 0))
	var names: Array = ["move"]
	var i := 0
	for p in POSES.keys() + ACTIONS.keys():
		var an := AnimationNodeAnimation.new()
		an.animation = p
		_sm.add_node(p, an, Vector2(220 * (1 + i % 6), 120 * (i / 6)))
		names.append(p)
		i += 1
	for a in names:
		for b in names:
			if a == b:
				continue
			var tr := AnimationNodeStateMachineTransition.new()
			tr.switch_mode = AnimationNodeStateMachineTransition.SWITCH_MODE_IMMEDIATE
			tr.xfade_time = _xfade(a, b)
			_sm.add_transition(a, b, tr)
	return _sm


static func _xfade(a: String, b: String) -> float:
	if a in ["fall", "lying", "kneel", "lose"] or b in ["get_up"]:
		return 0.35
	if ACTIONS.has(b):
		return 0.07 if b in ["punch_l", "punch_r", "hook_l", "hook_r", "hit_head", "hit_body", "block", "dodge_l", "dodge_r", "duck", "shove"] else 0.18
	return 0.22
