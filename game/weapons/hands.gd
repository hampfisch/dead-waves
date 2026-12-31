class_name Hands
extends Node3D
## The player's two hands on whatever gun is held: grips worked out by tools/fit_grips.py, blended along a timetable
## for reloads and bolts, with sleeves that follow the wind and the player's movement. A child of the Rifle.

const DIR := "res://assets/models/hands/"
const FINGERS := ["thumb", "index", "middle", "ring", "pinky"]
## Their axes to glTF's, and from there to our guns, which point along -Z.
const AXES := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))
const TURN := Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0))
## Where each elbow hangs, from the camera.
const ELBOW := {"right": Vector3(0.27, -0.44, 0.02), "left": Vector3(-0.23, -0.46, -0.06)}
## Where a hand goes to fetch something: a pouch below the view.
const POUCH := {"right": Vector3(0.16, -0.50, -0.12), "left": Vector3(-0.10, -0.50, -0.16)}
## Who does what in a reload: [share of the reload, grip]. "" = at the pouch, holding on to what it held.
const RELOAD := {
	"mag": {"left": [[0.0, "support"], [0.04, "support"], [0.16, "mag"], [0.64, "mag"], [0.72, "support"], [1.0, "support"]], "right": []},
	"rack": {"left": [[0.0, "support"], [0.04, "support"], [0.16, "mag"], [0.63, "mag"], [0.75, "bolt"], [0.90, "bolt"], [1.0, "support"]], "right": []},
	"pull": {"left": [[0.0, "support"], [0.04, "support"], [0.16, "mag"], [0.64, "mag"], [0.74, "support"], [1.0, "support"]],
		"right": [[0.0, "fire"], [0.66, "fire"], [0.76, "bolt"], [0.90, "bolt"], [1.0, "fire"]]},
	"rounds": {"left": [[0.0, "support"], [1.0, "support"]],
		"right": [[0.0, "fire"], [0.02, "fire"], [0.08, "bolt"], [0.17, "bolt"], [0.24, "mag"], [0.70, "mag"], [0.77, "bolt"], [0.91, "bolt"], [1.0, "fire"]]},
	"shells": {"left": [[0.0, "support"], [0.04, "support"], [0.20, "mag"], [0.70, "mag"], [0.80, "support"], [1.0, "support"]],
		"right": [[0.0, "fire"], [0.68, "fire"], [0.76, "bolt"], [0.91, "bolt"], [1.0, "fire"]]},
}

## How the gun is brought up during a reload so that the hands can be seen at work: [moved, turned].
const SHOWN := {
	"mag": [Vector3(-0.07, 0.085, -0.02), Vector3(0.22, 0.20, -0.36)],
	"rack": [Vector3(-0.08, 0.110, -0.06), Vector3(0.26, 0.24, -0.34)],
	"pull": [Vector3(-0.07, 0.075, -0.02), Vector3(0.18, 0.18, -0.30)],
	"rounds": [Vector3(-0.10, 0.060, -0.05), Vector3(0.10, 0.34, 0.34)],
	"shells": [Vector3(-0.06, 0.070, -0.02), Vector3(0.20, 0.22, -0.40)],
}

## A hand at ease, bent a little more towards the little finger. Degrees, three joints each, in the order of FINGERS.
const EASE := [6, 10, 14, 16, 26, 14, 22, 32, 18, 28, 38, 22, 33, 42, 25]
## Fingers never move as one: the little finger leads, the thumb comes last.
const LATE := [0.20, 0.15, 0.09, 0.04, 0.0]

static var _ease: Array[Quaternion] = []
static var _grips := {}
static var _skin: ShaderMaterial

var sway := Vector3.ZERO  ## where the cloth is blown and thrown, in the camera's space
var style := "mag"
var _sides := {}
var _gun := {}
var _speed := Vector3.ZERO  ## of the cloth, as on a spring
var _was := Vector3.ZERO
var _look := Vector2.ZERO
var _clock := 0.0
var _squeeze := 0.0
var _joined := false  ## both hands on one pistol grip
var _on_trigger := 0.0  ## 0 = the first finger lies along the frame, 1 = on the trigger
var _alert := 0.0  ## seconds the finger stays on the trigger after there was a reason


## One hand with its sleeve.
class Arm:
	var name := ""
	var wrist: Node3D
	var bones: Skeleton3D
	var index := PackedInt32Array()
	var rest: Array[Quaternion] = []
	var sleeve: Node3D
	var cloth: ShaderMaterial
	var held := Transform3D()
	var fingers: Array[Quaternion] = []
	var elbow := Vector3.INF  ## hangs from the shoulder and swings
	var swing := Vector3.ZERO
	var was := Vector3.ZERO
	var bent := 0.0  ## radians between the hand and where its elbow is
	var drift := Vector3.ZERO  ## how the wrist travels, smoothed


func setup() -> void:
	if not _skin:
		_skin = ShaderMaterial.new()
		_skin.shader = load("res://world/shaders/skin.gdshader")
		for m: String in ["albedo", "normal", "orm"]:
			_skin.set_shader_parameter(m + "_map", load(DIR + "skin_%s.png" % m))
		_read()
		for d: float in EASE:
			_ease.append(Quaternion(Vector3.RIGHT, deg_to_rad(d)))
	for side: String in ["right", "left"]:
		var a := Arm.new()
		a.name = side
		a.wrist = load(DIR + "hand_%s.glb" % side).instantiate()
		add_child(a.wrist)
		a.bones = a.wrist.find_children("*", "Skeleton3D", true, false)[0]
		for f: String in FINGERS:
			for i in 3:
				var b := a.bones.find_bone(f + str(i + 1))
				a.index.append(b)
				a.rest.append(a.bones.get_bone_rest(b).basis.get_rotation_quaternion())
				a.fingers.append(Quaternion.IDENTITY)
		a.sleeve = load(DIR + "sleeve_%s.glb" % side).instantiate()
		add_child(a.sleeve)
		a.cloth = ShaderMaterial.new()
		a.cloth.shader = load("res://world/shaders/sleeve.gdshader")
		a.cloth.set_shader_parameter("grime", load("res://assets/textures/gun_grime.png"))
		var button := StandardMaterial3D.new()
		button.albedo_color = Color(0.16, 0.12, 0.075)
		button.roughness = 0.45
		for m: MeshInstance3D in a.wrist.find_children("*", "MeshInstance3D", true, false):
			m.material_override = _skin
			_plain(m)
		for m: MeshInstance3D in a.sleeve.find_children("*", "MeshInstance3D", true, false):
			m.material_override = button if m.name.begins_with("Button") else a.cloth
			_plain(m)
		_sides[side] = a


func _plain(m: MeshInstance3D) -> void:
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.extra_cull_margin = 1.2


## Reads the grips: where each wrist is against the part it holds, and how every finger bends.
static func _read() -> void:
	var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "grips.json"))
	for id: String in raw:
		_grips[id] = {}
		for n: String in raw[id]:
			var g: Dictionary = raw[id][n]
			var a: Array = g.at
			var theirs := Transform3D(Basis(Vector3(a[0][0], a[1][0], a[2][0]), Vector3(a[0][1], a[1][1], a[2][1]), Vector3(a[0][2], a[1][2], a[2][2])),
				Vector3(a[0][3], a[1][3], a[2][3]))
			var axes := Transform3D(AXES, Vector3.ZERO)
			var bends: Array[Quaternion] = []
			for f: String in FINGERS:
				for i in 3:
					var t: Array = g.turns.get(f + str(i + 1), [0, 0, 0])
					bends.append(Quaternion(Vector3.BACK, deg_to_rad(t[1])) * Quaternion(Vector3.UP, deg_to_rad(t[2])) * Quaternion(Vector3.RIGHT, deg_to_rad(t[0])))
			_grips[id][n] = {"hand": g.hand, "part": g.part, "at": Transform3D(TURN, Vector3.ZERO) * axes * theirs * axes.inverse(), "hold": TURN * AXES * Vector3(g.hold[0], g.hold[1], g.hold[2]), "bends": bends, "ready": _rest_finger(g)}


## The first finger off the trigger, straight along the frame, as anybody who shoots keeps it.
static func _rest_finger(g: Dictionary) -> Array[Quaternion]:
	var out: Array[Quaternion] = []
	if g.has("ready"):
		for i in 3:
			var t: Array = g.ready["index" + str(i + 1)]
			out.append(Quaternion(Vector3.BACK, deg_to_rad(t[1])) * Quaternion(Vector3.RIGHT, deg_to_rad(t[0])))
	return out


## A gun comes into these hands. `rests` are the parts' places when nothing moves.
func take(id: String, how: String, bolt_rest: Transform3D, mag_rest: Transform3D) -> void:
	visible = _grips.has(id)
	style = how
	_joined = id == "m9"
	_gun = _grips.get(id, {})
	for n: String in _gun:
		var g: Dictionary = _gun[n]
		g["local"] = {"bolt": bolt_rest, "mag": mag_rest}.get(g.part, Transform3D()).affine_inverse() * g.at if g.part != "body" else g.at


func has(grip: String) -> bool:
	return _gun.has(grip)


## Called after the gun has moved. `model` is the gun, `parts` its bolt and magazine as they stand now, `reload` and `bolting` 0 to 1, or -1.
func follow(delta: float, model: Transform3D, bolt: Transform3D, mag: Transform3D, reload: float, bolting: float, since_shot: float, aiming := false) -> void:
	if _gun.is_empty():
		return
	var parts := {"body": Transform3D(), "bolt": bolt, "mag": mag}
	_squeeze = lerpf(_squeeze, 1.0 if since_shot < 0.07 else 0.0, 1.0 - exp(-delta * 45.0))
	_alert = 1.6 if (aiming or since_shot < 0.1) and reload < 0.0 else maxf(_alert - delta, 0.0) if reload < 0.0 else 0.0
	_on_trigger = 1.0 if since_shot < 0.1 else move_toward(_on_trigger, 1.0 if _alert > 0.0 else 0.0, delta * (9.0 if _alert > 0.0 else 4.0))
	for side: String in _sides:
		var a: Arm = _sides[side]
		var home := "fire" if side == "right" else "support"
		var from := home
		var to := home
		var t := 0.0
		if reload >= 0.0:
			var keys: Array = RELOAD[style][side]
			for i in keys.size() - 1:
				if reload >= keys[i][0] and reload <= keys[i + 1][0]:
					from = keys[i][1]
					to = keys[i + 1][1]
					t = (reload - keys[i][0]) / maxf(keys[i + 1][0] - keys[i][0], 0.001)
		elif bolting >= 0.0 and side == "right" and has("bolt"):
			to = "bolt"
			t = smoothstep(0.0, 0.14, bolting) * (1.0 - smoothstep(0.86, 1.0, bolting))
		from = from if has(from) else home
		to = to if has(to) else home
		if not has(home):
			a.wrist.visible = false
			a.sleeve.visible = false
			continue
		var raw := pow(t, 0.88)  # off quickly, arriving gently
		t = raw * raw * raw * (raw * (raw * 6.0 - 15.0) + 10.0)
		var one := model * _held(_gun[from], parts)
		var two := model * _held(_gun[to], parts)
		var moving := sin(raw * PI) if from != to else 0.0
		var at := one.interpolate_with(two, t)
		# the wrist turns later than it moves, and the way leads around the gun, not through it
		var late := clampf((raw - 0.12) / 0.88, 0.0, 1.0)
		at.basis = Basis(one.basis.get_rotation_quaternion().slerp(two.basis.get_rotation_quaternion(), late * late * (3.0 - 2.0 * late))) if from != to else at.basis
		at.origin += Vector3(0.035 if side == "right" else -0.03, -0.022, 0.012) * moving
		# at the magazine the wrist rolls: it rocks it out, turns it over on the way and leans on it as it goes home
		if reload >= 0.0 and side == "left" and from == "mag" and to == "mag":
			var roll := sin(clampf((reload - 0.17) / 0.46, 0.0, 1.0) * PI)
			at.basis = at.basis * Basis(Vector3.RIGHT, 0.16 * roll) * Basis(Vector3.BACK, 0.10 * sin(roll * PI) - 0.12 * _dip(reload, 0.61))
		# both wrists give a little when the gun kicks
		if _squeeze > 0.001 and not _joined:  # not when one lies in the other: they would cut into each other
			at.basis = at.basis * Basis(Vector3.BACK, (0.035 if side == "right" else -0.05) * _squeeze)
		# a loose hand trails behind the arm that carries it
		a.drift = a.drift.lerp((at.origin - a.was) / maxf(delta, 0.001), 1.0 - exp(-delta * 11.0))
		a.was = at.origin
		var pace := a.drift.length()
		if moving > 0.0 and pace > 0.02 and pace < 20.0:
			var trail := at.basis.x.normalized().cross(-a.drift)
			if trail.length() > 0.01:
				at.basis = Basis(trail.normalized(), minf(pace * 0.16, 0.34) * moving) * at.basis
		a.held = at
		a.wrist.transform = at
		var x: Array = _gun[from].bends
		var y: Array = _gun[to].bends
		for i in 15:
			var finger := i / 3
			var q: Quaternion = x[i]
			if from != to:
				var k := clampf((raw - LATE[finger]) / 0.80, 0.0, 1.0)
				q = q.slerp(_ease[i], smoothstep(0.0, 0.38, k)).slerp(y[i], smoothstep(0.52, 1.0, k))
			elif not (side == "right" and finger == 1):
				q *= Quaternion(Vector3.RIGHT, _fidget(side, finger) - (_loose(reload) * 0.05 * (1.0 + finger * 0.35) if finger > 0 else 0.0))
			var off: Array = _gun[to].get("ready", [])
			if side == "right" and finger == 1 and to == "fire" and from == "fire" and not off.is_empty():
				var joint := i - 3  # the knuckle leads, the tip follows
				q = (off[joint] as Quaternion).slerp(q, smoothstep(0.0, 1.0, clampf(_on_trigger * 1.5 - (2 - joint) * 0.22, 0.0, 1.0)))
			if side == "right" and finger == 0 and from == "fire" and to == "fire" and reload >= 0.0 and style in ["rack", "mag"]:
				q *= Quaternion(Vector3.RIGHT, _dip(reload, 0.115) * [0.10, 0.22, 0.16][i])  # the thumb presses the catch that lets the magazine go
			if side == "right" and i in [3, 4, 5] and to == "fire":
				q *= Quaternion(Vector3.RIGHT, _squeeze * [0.03, 0.16, 0.10][i - 3])
			a.bones.set_bone_pose_rotation(a.index[i], a.rest[i] * q)
		_swing_elbow(a, delta)
		_place_sleeve(a)


## On a ladder: both hands put where they belong, closed 0 to 1 round a bar. `body` is where the climber's shoulders are, seen from the camera.
func climb(delta: float, poses: Dictionary, closed: Dictionary, fist: Array, open: Array, body: Transform3D) -> void:
	for side: String in _sides:
		var a: Arm = _sides[side]
		var s := 1.0 if side == "right" else -1.0
		a.held = poses[side]
		a.wrist.transform = a.held
		for i in 15:
			var bend := deg_to_rad(lerpf(open[i], fist[i], clampf(closed[side] * 1.25 - LATE[i / 3], 0.0, 1.0)))
			a.bones.set_bone_pose_rotation(a.index[i], a.rest[i] * Quaternion(Vector3.RIGHT, bend))
		var lifted := (body.affine_inverse() * a.held.origin).y
		a.elbow = body * Vector3(s * 0.33, minf(-0.42 + lifted * 0.55, -0.2), -0.02)
		_place_sleeve(a)


## A quick movement there and back around `at`.
static func _dip(p: float, at: float) -> float:
	var d := (p - at) / 0.032
	return exp(-d * d)


## The firing hand eases its hold while the other one works.
static func _loose(reload: float) -> float:
	return smoothstep(0.08, 0.25, reload) * (1.0 - smoothstep(0.82, 0.97, reload)) if reload >= 0.0 else 0.0


## Nobody holds a gun perfectly still: fingers loosen by a hair, and every few seconds they take a fresh hold one after another.
## Only ever opens, so no finger is pushed into the gun.
func _fidget(side: String, finger: int) -> float:
	var c := _clock + (3.1 if side == "left" else 0.0)
	var tremble := 0.012 * (0.5 + 0.5 * sin(c * (0.9 + finger * 0.13) + finger * 1.9))
	var again := fposmod(c, 6.7 if side == "left" else 9.3) - (4 - finger) * 0.07
	var fresh := sin(clampf(again / 0.42, 0.0, 1.0) * PI) if again > 0.0 else 0.0
	return -(tremble + fresh * (0.10 if side == "left" else 0.05) * (0.5 if finger == 0 else 1.0)) * (1.0 - _squeeze)


## The arm has weight: the elbow follows the hand, overshoots a little, breathes, and is thrown back by a shot.
func _swing_elbow(a: Arm, delta: float) -> void:
	var goal: Vector3 = ELBOW[a.name]
	goal += Vector3(a.held.origin.x * 0.35, minf(a.held.origin.y + 0.2, 0.1) * 0.7, (a.held.origin.z + 0.4) * 0.45)
	var p := 0.0 if a.name == "right" else 1.7
	goal += Vector3(sin(_clock * 0.83 + p) * 0.007, sin(_clock * 1.55 + p) * 0.006, sin(_clock * 0.61 + p) * 0.004) - sway * 2.2
	goal += Vector3(0.02 if a.name == "right" else -0.02, -0.012, 0.05) * _squeeze
	if a.elbow == Vector3.INF or a.elbow.distance_to(goal) > 0.6:
		a.elbow = goal
	var step := minf(delta, 0.02)
	for i in 2:
		a.swing += ((goal - a.elbow) * 150.0 - a.swing * 15.0) * step * 0.5
		a.elbow += a.swing * step * 0.5


func _held(g: Dictionary, parts: Dictionary) -> Transform3D:
	if g.part == "body":
		return g.at
	var now: Transform3D = parts[g.part] * (g.local as Transform3D)
	if g.part == "bolt":  # the fingers stay on the handle, the wrist turns with it only part of the way
		var at: Transform3D = g.at
		var handle: Vector3 = now * (at.affine_inverse() * (g.hold as Vector3))
		now.basis = Basis(at.basis.get_rotation_quaternion().slerp(now.basis.get_rotation_quaternion(), 0.4))
		now.origin = handle - now.basis * (at.basis.inverse() * ((g.hold as Vector3) - at.origin))
	return now


## The forearm runs from the wrist to an elbow that follows the hand lazily.
func _place_sleeve(a: Arm) -> void:
	var elbow := a.elbow
	var back := -a.held.basis.x.normalized()
	var want := (elbow - a.held.origin).normalized()
	var bend := back.angle_to(want)
	if bend > 0.18:  # nobody shoots with a cranked wrist (user, 29 Dec 2026): past ten degrees the elbow gives way, and 25 is the most
		want = back.slerp(want, (0.18 + 0.26 * (1.0 - exp((0.18 - bend) / 0.26))) / bend)
	a.bent = back.angle_to(want)
	var turn := Quaternion(back, want)
	a.sleeve.transform = Transform3D(Basis(turn) * a.held.basis, a.held.origin)
	var b := a.bones.find_bone("forearm")
	# the same turn in the bone's own frame
	var rest := a.bones.get_bone_global_rest(b).basis.get_rotation_quaternion()
	var skin := (a.held.basis.get_rotation_quaternion().inverse() * turn * a.held.basis.get_rotation_quaternion())
	var parent := a.bones.get_bone_global_rest(a.bones.get_bone_parent(b)).basis.get_rotation_quaternion()
	a.bones.set_bone_pose_rotation(b, parent.inverse() * skin * rest)


## Wind, running, turning and recoil push the cloth; it swings back like cloth, not like a spring.
func blow(delta: float, wind: Vector3, going: Vector3, look: Vector2, view: Basis, kick: float) -> void:
	_clock += delta
	var air := view.inverse() * (wind - going)
	var turned := Vector2(wrapf(look.x - _look.x, -PI, PI), look.y - _look.y) / maxf(delta, 0.001)
	_look = look
	var sped := view.inverse() * (going - _was) / maxf(delta, 0.001)
	_was = going
	var goal := (air * 0.0016).limit_length(0.012) + (Vector3(turned.x, -turned.y, 0.0) * 0.0032).limit_length(0.013) - (sped * 0.0005).limit_length(0.008)
	goal += Vector3(0, 0.004, 0.006) * kick
	var step := minf(delta, 0.033)
	_speed += ((goal - sway) * 260.0 - _speed * 15.0) * step
	sway += _speed * step
	sway = sway.limit_length(0.02)
	var shake := 0.00035 + clampf(air.length() - 1.0, 0.0, 9.0) * 0.00026 + minf(_speed.length() * 0.012, 0.0018)
	for a: Arm in _sides.values():
		a.cloth.set_shader_parameter("sway", a.sleeve.transform.basis.inverse() * sway)
		a.cloth.set_shader_parameter("flutter", shake)
		a.cloth.set_shader_parameter("clock", _clock)
