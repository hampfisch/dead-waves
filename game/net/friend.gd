class_name Friend
extends Node3D
## Another player as this Mac shows them: a soldier who walks, crouches, climbs and holds the gun they really hold.
## Legs come from recorded movements, back, head and arms are bent here so that the gun points where they look.

const DIR := "res://assets/models/soldier/"
const LATE := 0.10  ## seconds this Mac shows them behind, to bridge the time between two messages
## How fast the feet really went in each recording, and the slowest pace it is used for.
const PACE := {"s_walk": 0.69, "s_run": 2.11, "s_crouch_walk": 0.69, "crawl": 0.88}

var human := Human.new()
var title := "Player 2":
	set(v):
		title = v
		_name.text = v
var body_yaw := 0.0  ## where the legs point
var shots := 0  ## heard so far, for the tests
var _game: Game
var _goal := Vector3.ZERO
var _going := Vector3.ZERO
var _since := 0.0
var _yaw := 0.0
var _pitch := 0.0
var _to_yaw := 0.0
var _to_pitch := 0.0
var _tall := 1.8
var _is := 0
var left := 0  ## seconds they can still be helped up
var _gun := ""
var _guns := {}
var _sk: Skeleton3D
var _ap: AnimationPlayer
var _clip := ""
var _name := Label3D.new()
var _light: OmniLight3D
var _burst: GPUParticles3D
var _flare := 0.0
var _aim := 0.0
var _up := Vector3.UP
var _lift := 0.0
var _busy := 0.0
var _step := 0.0
var _bones := {}
var _arm := Vector2.ZERO  ## length of upper and lower arm
var _hold := {}  ## for each gun: where both wrists are and which way they point


func setup(game: Game, id: int) -> void:
	_game = game
	human.peer = id
	var moves: Node3D = load(DIR + "moves.glb").instantiate()
	add_child(moves)
	_sk = moves.find_child("Skeleton3D", true, false)
	_ap = moves.find_child("AnimationPlayer", true, false)
	_ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_ap.deterministic = true
	var him: Node3D = load(DIR + "soldier.glb").instantiate()
	var his: Skeleton3D = him.find_child("Skeleton3D", true, false)
	for i in _sk.get_bone_count():
		var rest := his.get_bone_rest(his.find_bone(_sk.get_bone_name(i)))
		_sk.set_bone_rest(i, rest)
		_sk.set_bone_pose_position(i, rest.origin)
		_bones[_sk.get_bone_name(i).replace("_", ".")] = i
	for c in _sk.get_children():
		if c is MeshInstance3D:
			c.visible = false
	for m: MeshInstance3D in his.find_children("*", "MeshInstance3D", true, false):
		m.owner = null
		m.reparent(_sk, false)
		m.skeleton = NodePath("..")
		m.extra_cull_margin = 0.6
	him.free()
	_arm = Vector2(_sk.get_bone_rest(_bones["LowerArm.L"]).origin.length(), _sk.get_bone_rest(_bones["Hand.L"]).origin.length())
	for g in BoxGuns.ids():
		var m := BoxGuns.build(g, 0, false)
		m.visible = false
		for part: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(m)
		m.top_level = true
		_guns[g] = m
		var grips: Dictionary = Hands._grips[g]
		_hold[g] = {"right": grips.fire.at, "left": grips.support.at if grips.has("support") else grips.fire.at}
	_name.text = title
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name.fixed_size = true
	_name.pixel_size = 0.0011
	_name.font_size = 34
	_name.outline_size = 12
	_name.no_depth_test = true  # to find each other from far away and through walls
	_name.modulate = Color(0.62, 0.86, 1.0, 0.85)
	_name.outline_modulate = Color(0, 0, 0, 0.6)
	add_child(_name)
	_light = Effects.flash_light(Data.player.get_value("muzzle_flash", "reach"))
	add_child(_light)
	_light.top_level = true
	_burst = game.effects._muzzle.duplicate()
	add_child(_burst)
	_burst.top_level = true
	_take("m9")
	process_priority = 5  # after the horde and the player have moved


func put(at: Vector3, yaw: float) -> void:
	_goal = at
	_going = Vector3.ZERO
	_since = 0.0
	_to_yaw = yaw
	_yaw = yaw
	_to_pitch = 0.0
	_pitch = 0.0
	_is = GROUND_ONLY
	body_yaw = yaw + PI
	global_position = at
	_tell()

const GROUND_ONLY := 32


## News from their Mac.
func hear(at: Vector3, yaw: float, pitch: float, going: Vector3, tall: float, flags: int, gun: int, seconds := 0) -> void:
	left = seconds
	if at.distance_to(_goal) > 6.0:  # got up again somewhere else
		global_position = at
	_goal = at
	_going = going
	_since = 0.0
	_to_yaw = yaw
	_to_pitch = clampf(pitch, -1.5, 1.5)
	_tall = clampf(tall, 0.4, 2.0)
	_is = flags
	if gun < BoxGuns.ids().size():
		_take(BoxGuns.ids()[gun])
	_tell()


## What the zombies know: where this friend really is now, not where this screen shows them.
func _tell() -> void:
	human.at = _goal
	human.eye = _goal + Vector3.UP * (_tall - 0.12)
	human.look = -Basis.from_euler(Vector3(_to_pitch, _to_yaw, 0)).z
	human.alive = _is & Coop.DEAD == 0


func _take(id: String) -> void:
	if id == _gun:
		return
	if _gun:
		_guns[_gun].visible = false
	_gun = id


## They have fired: flash, sound, and a bullet that does no harm here. Whom it hit, their own Mac decides.
func shoot(from: Vector3, dir: Vector3, id: String) -> void:
	shots += 1
	_take(id)
	var built: Dictionary = _game.rifle._built[id]
	var cfg: ConfigFile = built.cfg
	var muzzle := (_guns[id].get_node("Muzzle") as Node3D).global_position
	var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.RIGHT
	var ray: bool = cfg.get_value("box", "ray", false)
	_game.bullets.fire(from, Basis.looking_at(dir, up), 0.0, built.flight, 1, false, null, ray, muzzle - from, {"ghost": true, "quiet": true})
	Sfx.play_at(cfg.get_value("sound", "shot", "rifle_shot"), muzzle, float(cfg.get_value("sound", "gain", 0.0)) + 3.0, 0.02)
	var size: float = cfg.get_value("model", "flash", 1.0)
	_light.light_color = cfg.get_value("model", "flash_colour", Effects.WARM)
	_light.global_position = muzzle + dir * 0.35 + Vector3.UP * 0.1
	_flare = maxf(_flare, clampf(size, 0.55, 1.7))
	_burst.scale = Vector3.ONE * size
	_game.effects._fire_burst(_burst, muzzle, dir)


func _process(delta: float) -> void:
	_since += delta
	_light.visible = _flare > 0.0
	_light.light_energy = float(Data.player.get_value("muzzle_flash", "light")) * _flare
	_flare = maxf(0.0, _flare - delta * 15.0)
	# glide towards where they must be by now
	var k := 1.0 - exp(-delta / LATE)
	var goal := _goal + _going * minf(_since, 0.25)
	global_position = global_position.lerp(goal, k) if global_position.distance_to(goal) < 6.0 else goal
	_yaw = lerp_angle(_yaw, _to_yaw, 1.0 - exp(-delta * 22.0))
	_pitch = lerpf(_pitch, _to_pitch, 1.0 - exp(-delta * 22.0))
	_pose(delta)


func is_(what: int) -> bool:
	return _is & what != 0


func _pose(delta: float) -> void:
	var facing := wrapf(_yaw + PI, -PI, PI)  # the model looks along +Z, a player along -Z
	var flat := Vector2(_going.x, _going.z)
	var speed := flat.length()
	var clip := "s_idle"
	var rate := 1.0
	var legs := facing
	var low := _tall < 1.45
	var prone := _tall < 0.85
	var gone := is_(Coop.DEAD) and not is_(Coop.DOWN)  # out of it. Who is only down crawls and still holds a pistol
	if gone:
		clip = "death_back_a"
		legs = body_yaw
	elif is_(Coop.CLIMB):
		clip = "ladder"
		rate = _going.y / 0.6
	elif speed > 0.35:
		clip = "crawl" if prone else "s_crouch_walk" if low else "s_run" if speed > 2.4 else "s_walk"
		rate = speed / float(PACE[clip])
		var way := atan2(flat.x, flat.y)
		var off := angle_difference(facing, way)
		if absf(off) > 1.9:  # backwards
			off = angle_difference(facing, way + PI)
			rate = -rate
		legs = facing + clampf(off, -1.25, 1.25) * (0.35 if prone else 1.0)
	elif prone:
		clip = "crawl"
		rate = 0.0
	elif low:
		clip = "s_crouch"
	if speed <= 0.35 and not is_(Coop.CLIMB) and not gone and absf(angle_difference(body_yaw, facing)) < 0.7 and not prone:
		legs = body_yaw  # the feet stay put for small turns
	body_yaw = lerp_angle(body_yaw, legs, 1.0 - exp(-delta * 9.0))
	if clip != _clip or clip != "death_back_a":  # asking again for the one that plays only sets its pace
		_clip = clip
		_ap.play(clip, 0.22, rate if absf(rate) > 0.001 else 0.001)
	for i in _sk.get_bone_count():  # what the movement leaves alone must not keep yesterday's bend
		_sk.set_bone_pose_rotation(i, _sk.get_bone_rest(i).basis.get_rotation_quaternion())
	_ap.advance(delta)
	# flat on the ground, they lie along the slope
	var lying := prone or gone
	var ground := Ground.up(global_position.x, global_position.z, global_position.y + 0.1) if lying else Vector3.UP
	_up = _up.lerp(ground, 1.0 - exp(-delta * 8.0)).normalized()
	var side := _up.cross(Vector3(sin(body_yaw), 0, cos(body_yaw))).normalized()
	global_basis = Basis(side, _up, side.cross(_up))
	var want := 0.04 if gone else 0.0
	if prone and not gone:  # the zombies' crawl lets the legs hang: lay them flat
		var feet := (_sk.get_bone_global_pose(_bones["Foot.L"]).origin + _sk.get_bone_global_pose(_bones["Foot.R"]).origin) * 0.5
		var legs_up := _sk.get_bone_global_pose(_bones["Hips"]).origin - feet
		_turn("Hips", Quaternion(global_basis.x, atan2(legs_up.y, legs_up.z)))
		want = 0.13 - _sk.get_bone_global_pose(_bones["Hips"]).origin.y
	_lift = lerpf(_lift, want, 1.0 - exp(-delta * 8.0))
	_sk.position.y = _lift
	_sk.set_bone_pose_rotation(_bones["Jaw"], _sk.get_bone_rest(_bones["Jaw"]).basis.get_rotation_quaternion())
	_steps(delta, speed)
	var inside := is_(Coop.RIDES)  # the tank: only the name is seen
	_sk.visible = not inside
	var armed := not gone and not inside and not is_(Coop.CLIMB) and not is_(Coop.HANDS_FULL)
	_guns[_gun].visible = armed
	if armed:
		_hold_gun(delta, facing, prone)
	_name.position.y = 3.6 if inside else 0.6 if gone else _tall + 0.32
	_name.text = title + ("  is out" if gone else "  is down  %d" % left if is_(Coop.DOWN) else "")
	_name.modulate = Color(1.0, 0.45, 0.35, 0.95) if is_(Coop.DEAD) else Color(0.62, 0.86, 1.0, 0.85)


func _steps(delta: float, speed: float) -> void:
	if speed > 0.6 and is_(Coop.GROUND) and _tall > 1.45:
		_step += speed * delta
		if _step > 1.45:
			_step = 0.0
			if global_position.distance_squared_to(_game.player.global_position) < 900.0:
				Sfx.play_at(_game.player.ground.call(global_position), global_position, -8.0, 0.12)


## Turns a bone, and all that hangs from it, in the world's directions.
func _turn(bone: String, q: Quaternion) -> void:
	var i: int = _bones[bone]
	var inv := _sk.global_basis.get_rotation_quaternion()
	var parent := _sk.get_bone_parent(i)
	var above := _sk.get_bone_global_pose(parent).basis.get_rotation_quaternion() if parent >= 0 else Quaternion.IDENTITY
	var now := _sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	_sk.set_bone_pose_rotation(i, (above.inverse() * inv.inverse() * q * inv * now).normalized())


func _joint(bone: String) -> Vector3:
	return _sk.global_transform * _sk.get_bone_global_pose(_bones[bone]).origin


func _hold_gun(delta: float, facing: float, prone: bool) -> void:
	var look := Basis.from_euler(Vector3(_pitch, _yaw, 0))
	if not prone:  # the back turns to where they look, a third in each joint
		var twist := angle_difference(body_yaw, facing) + 0.28  # and the left shoulder comes forward
		for b: String in ["Spine", "Spine1", "Chest"]:
			_turn(b, Quaternion(look.x, _pitch * 0.17) * Quaternion(Vector3.UP, twist / 3.0))
	var head := (look * Basis(Vector3.UP, PI)).get_rotation_quaternion() * _sk.get_bone_global_rest(_bones["Head"]).basis.get_rotation_quaternion()
	var now := (_sk.global_basis * _sk.get_bone_global_pose(_bones["Head"]).basis).get_rotation_quaternion()
	_turn("Neck", Quaternion.IDENTITY.slerp(head * now.inverse(), 0.4))
	now = (_sk.global_basis * _sk.get_bone_global_pose(_bones["Head"]).basis).get_rotation_quaternion()
	_turn("Head", head * now.inverse())
	var eye := _joint("Head") + look * Vector3(0, 0.09, -0.08)
	_aim = move_toward(_aim, 1.0 if is_(Coop.AIM) else 0.0, delta * 5.0)
	var small := _gun == "m9"
	var hip := Vector3(0.10, -0.27, -0.40) if small else Vector3(0.13, -0.27, -0.27)
	var up := Vector3(0.02, -0.10, -0.52) if small else Vector3(0.05, -0.12, -0.32)
	var at := hip.lerp(up, smoothstep(0.0, 1.0, _aim))
	var tilt := Basis.IDENTITY
	if is_(Coop.SPRINT):  # across the chest
		at = Vector3(0.10, -0.40, -0.26)
		tilt = Basis.from_euler(Vector3(0.35, 0.85, 0.0))
	_busy = move_toward(_busy, 1.0 if is_(Coop.RELOAD) else 0.0, delta * 4.0)
	tilt = tilt * Basis.from_euler(Vector3(0.25, 0.15, -0.3) * _busy)
	var gun: Node3D = _guns[_gun]
	var goal := Transform3D(look * tilt, eye + look * at)
	gun.global_transform = goal
	var hold: Dictionary = _hold[_gun]
	_reach("R", goal * (hold.right as Transform3D), look)
	var left: Transform3D = goal * (hold.left as Transform3D)
	if _busy > 0.0:  # down to a pouch and back again, as long as it lasts
		var there := 0.5 - 0.5 * cos(Time.get_ticks_msec() * 0.005)
		left.origin = left.origin.lerp(_joint("Hips") + look * Vector3(-0.16, 0.0, -0.18), there * _busy)
	_reach("L", left, look)


## Bends shoulder and elbow so that the wrist gets where it belongs, and turns the hand along the grip.
func _reach(side: String, wrist: Transform3D, look: Basis) -> void:
	var s := 1.0 if side == "R" else -1.0
	var from := _joint("UpperArm." + side)
	var way := wrist.origin - from
	var d := clampf(way.length(), 0.12, _arm.x + _arm.y - 0.004)
	way = way.normalized()
	var k := acos(clampf((_arm.x * _arm.x + d * d - _arm.y * _arm.y) / (2.0 * _arm.x * d), -1.0, 1.0))
	var pole := look * Vector3(s * 0.55, -0.9, 0.15)
	var axis := way.cross(pole).normalized()
	var upper := Quaternion(axis, k) * way
	var elbow := from + upper * _arm.x
	var lower := (from + way * d - elbow).normalized()
	_point("UpperArm." + side, upper)
	_point("LowerArm." + side, lower)
	_point("Hand." + side, wrist.basis.x.normalized())


func _point(bone: String, dir: Vector3) -> void:
	var along := (_sk.global_basis * _sk.get_bone_global_pose(_bones[bone]).basis.y).normalized()
	_turn(bone, Quaternion(along, dir))
