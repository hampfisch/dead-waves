class_name Zombie
extends Node3D
## One pooled zombie. The Horde calls tick(); nothing here runs by itself.

enum {OFF, WALK, ATTACK, STAGGER, DYING, CORPSE, SINKING}

var horde: Horde
var rig: ZombieRig
var wounds: Wounds
var state := OFF
var life := 0  ## counts reuses, so late answers for the previous owner are ignored
var push := Vector2.ZERO  ## away from neighbours, set by the horde
var path := PackedVector2Array()
var tint := Vector3.ONE
var dust := 0.0
var step := 0.0  ## metres walked since the last dust puff
var type := "shambler"
var hurry := 1.0  ## set for the last few of a wave
var _yaw := 0.0
var _pace := 1.0
var _walk := 0
var _runs := false
var _t := 0.0
var _length := 1.0
var _struck := false
var _clip := ""
var _debt := 0.0  ## animation time not shown yet
var _tilt := 0.0
var _up := Vector3.UP
var _knock := Vector2.ZERO

var _sk: Skeleton3D
var _body: MeshInstance3D
var _ap: AnimationPlayer


func setup(h: Horde, r: ZombieRig, kind := "shambler") -> void:
	horde = h
	rig = r
	type = kind
	wounds = Wounds.new(Data.zombies, kind)
	var m := rig.template.duplicate() as Node3D
	add_child(m)
	_sk = m.find_child("Skeleton3D", true, false)
	_body = _sk.get_child(0)
	_ap = m.find_child("AnimationPlayer", true, false)
	visible = false


func voice() -> float:
	return _v("voice")


func _v(key: String) -> float:
	return Data.zombies.get_value(type, key)


func spawn(at: Vector3, yaw: float, kind := "shambler") -> void:
	type = kind
	wounds.reset(kind)
	if wounds.crawling:  # these lost their legs long ago
		wounds.gone |= [1 << Wounds.SHIN_L, 1 << Wounds.SHIN_R, 1 << Wounds.SHIN_L | 1 << Wounds.SHIN_R].pick_random()
	_runs = Data.zombies.get_value(type, "gait") == "run"
	life += 1
	_pace = 1.0 + randf_range(-1.0, 1.0) * _v("speed_variation")
	_walk = randi() % rig.clip("runs" if _runs else "walks").size()
	var shade := randf_range(0.72, 1.15)
	var dye: Array = Data.zombies.get_value(type, "tint")
	tint = Vector3(shade * randf_range(0.92, 1.08) * dye[0], shade * dye[1], shade * randf_range(0.88, 1.06) * dye[2])
	_body.set_instance_shader_parameter("tint", tint)
	_body.set_instance_shader_parameter("gone", wounds.gone)
	scale = Vector3.ONE * randf_range(0.94, 1.07) * _v("size")
	_yaw = yaw
	hurry = 1.0
	_tilt = 1.0 if wounds.crawling else 0.0
	_up = Ground.normal(at.x, at.z) if wounds.crawling else Vector3.UP
	_knock = Vector2.ZERO
	path.clear()
	state = WALK
	visible = true
	_ap.stop()
	_clip = ""
	_play_walk()
	_ap.advance(randf() * 1.4)
	_place(Vector2(at.x, at.z))


func retire() -> void:
	state = OFF
	visible = false
	_ap.stop()


func move_to(p: Vector2) -> void:
	global_position = Vector3(p.x, 0, p.y)
	path.clear()
	life += 1
	_place(p)


## Dies on its own, for one that is stuck. No points, no blood.
func collapse() -> void:
	wounds.dead = true
	_play(rig.clip("crawl_death" if wounds.crawling else "death_front"), 1.0, 0.2)
	state = DYING


func alive() -> bool:
	return state == WALK or state == ATTACK or state == STAGGER


func flat() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func _play(clip: String, speed := 1.0, blend := 0.2) -> void:
	_flush()
	_clip = clip
	_ap.speed_scale = 1.0
	_ap.play(clip, blend, speed)
	_length = _ap.get_animation(clip).length / speed
	_t = 0.0


func _play_walk() -> void:
	if wounds.crawling:
		_play(rig.clip("crawl"), _v("crawl_speed") * _pace / float(rig.clip("crawl_metres_per_second")), 0.35)
	else:
		_play(rig.clip("runs" if _runs else "walks")[_walk], _v("walk_speed") * _pace / float(rig.clip("run_metres_per_second" if _runs else "walk_metres_per_second")[_walk]) / _v("size"), 0.25)


func tick(delta: float, target: Vector3, interval: float) -> void:
	_t += delta
	var at := flat()
	var to := Vector2(target.x, target.z) - at
	var gap := to.length()
	match state:
		WALK:
			while path.size() > 1 and at.distance_squared_to(path[0]) < 1.4:
				path.remove_at(0)
			var goal := to if path.size() <= 1 else path[0] - at
			var off := _turn_to(goal, delta)
			var speed := _v("crawl_speed" if wounds.crawling else "walk_speed") * _pace * clampf(cos(off), 0.2, 1.0)
			var far := _v("far_distance")
			var rush := hurry * lerpf(1.0, _v("far_pace"), smoothstep(far * 0.8, far * 1.2, gap))
			speed *= rush
			_ap.speed_scale = rush
			if gap < _v("attack_range") and absf(off) < 0.7:
				speed = 0.0
				if _can_reach(gap, target):
					state = ATTACK
					_struck = false
					_play(rig.clip("crawl_attack" if wounds.crawling else "attack"), _v("attack_tempo"), 0.15)
					horde.attack_started(self)
			at += (Vector2(sin(_yaw), cos(_yaw)) * speed + push) * delta
			step += speed * delta
		ATTACK:
			_turn_to(to, delta * 0.6)
			if not _struck and _t >= _length * float(rig.clip("attack_hits_at")):
				_struck = true
				if _can_reach(gap, target):
					horde.player_struck(wounds.attack_damage(), global_position)
			if _t >= _length + _v("attack_pause"):
				state = WALK
				_play_walk()
			at += push * delta * 0.5
		STAGGER:
			if _t >= _length:
				state = WALK
				_play_walk()
		DYING:
			if _t >= _length:
				_flush()
				_ap.pause()
				state = CORPSE
				_t = 0.0
		CORPSE:
			return
		SINKING:
			global_position.y -= delta * 0.16
			if _t > 3.0:
				retire()
			return
	if alive() and gap < 0.85:
		at -= to.normalized() * (0.85 - gap)
	_knock *= exp(-delta * 6.0)
	at += _knock * delta
	_place(at)
	_debt += delta
	if _debt >= interval:
		_flush()


func sink() -> void:
	state = SINKING
	_t = 0.0


func _can_reach(gap: float, target: Vector3) -> bool:
	return gap < _v("attack_reach") and absf(target.y - global_position.y) < (1.3 if wounds.crawling else 2.2)


func _turn_to(dir: Vector2, delta: float) -> float:
	var want := atan2(dir.x, dir.y)
	_yaw = rotate_toward(_yaw, want, deg_to_rad(_v("turn_degrees")) * delta)
	return angle_difference(_yaw, want)


func _place(at: Vector2) -> void:
	var now := flat()
	if alive() and horde.paths.blocked(at.x, at.y) and not horde.paths.blocked(now.x, now.y):
		if not horde.paths.blocked(at.x, now.y):
			at.y = now.y
		elif not horde.paths.blocked(now.x, at.y):
			at.x = now.x
		else:
			at = now
	var s := scale.x
	var lying := wounds.crawling or wounds.dead
	_tilt = move_toward(_tilt, 1.0 if lying else 0.0, 0.03)
	var up := Vector3.UP
	if _tilt > 0.0:
		_up = _up.lerp(Ground.normal(at.x, at.y), 0.15).normalized()
		up = Vector3.UP.slerp(_up, _tilt)
	var side := up.cross(Vector3(sin(_yaw), 0, cos(_yaw))).normalized()
	global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled_local(Vector3.ONE * s), Vector3(at.x, Ground.height(at.x, at.y), at.y))


func _flush() -> void:
	if _debt > 0.0:
		_ap.advance(_debt)
		_debt = 0.0


## Where a bullet from `a` to `b` first meets this body, as [distance, part, point], or [].
func sweep(a: Vector3, b: Vector3) -> Array:
	var best := []
	var length := a.distance_to(b)
	var dir := (b - a) / length
	var world := _sk.global_transform
	var s := scale.x
	for z in rig.zones:
		if not wounds.has(z[0]):
			continue
		var pose := world * _sk.get_bone_global_pose(z[1])
		var pts := Geometry3D.get_closest_points_between_segments(a, b, pose.origin, pose.origin + pose.basis.y.normalized() * float(z[2]) * s)
		var miss := pts[0].distance_squared_to(pts[1])
		var r: float = z[3] * s
		if miss > r * r:
			continue
		var along := maxf(0.0, (pts[0] - a).dot(dir) - sqrt(r * r - miss))
		if best.is_empty() or along < best[0]:
			best = [along, z[0], a + dir * along]
	return best


## Middle of a part's hit zone in the world, for aiming tests and for placing severed pieces.
func part_position(part: int) -> Vector3:
	for z in rig.zones:
		if z[0] == part:
			var pose := _sk.global_transform * _sk.get_bone_global_pose(z[1])
			return pose.origin + pose.basis.y.normalized() * float(z[2]) * 0.5
	return global_position


func take_hit(part: int, damage: float, at: Vector3, direction: Vector3) -> Dictionary:
	_flush()
	var r := wounds.hit(part, damage)
	var big := damage > 60.0
	_bleed(at, direction, big)
	if r.lost >= 0:
		_lose(r.lost, direction, big)
	if r.killed:
		var from_front := Vector2(direction.x, direction.z).dot(Vector2(sin(_yaw), cos(_yaw))) < 0.0
		_play(rig.clip("crawl_death" if wounds.crawling else ("death_back" if from_front else "death_front")), randf_range(0.92, 1.12), 0.12)
		state = DYING
		_knock = Vector2(direction.x, direction.z) * (1.6 if big else 0.5)
	elif r.began_crawling:
		state = WALK
		_play_walk()
	elif r.staggered and state != STAGGER and not wounds.crawling:
		state = STAGGER
		_play(rig.clip("stagger"), 1.0, 0.06)
		_knock = Vector2(direction.x, direction.z) * 1.8
	return r


func _bleed(at: Vector3, direction: Vector3, big: bool) -> void:
	var gore := horde.gore
	gore.spray(at, (direction * 0.8 + Vector3.UP * 0.15).normalized(), 1.5 if big else 0.7)
	if big:
		gore.spray(at, (-direction + Vector3.UP * 0.4).normalized() * 0.5, 0.5)
		var behind := at + Vector3(direction.x, 0, direction.z).normalized() * randf_range(0.8, 2.2)
		gore.stain(behind, randf_range(0.5, 1.0))


func _lose(part: int, direction: Vector3, big: bool) -> void:
	var at := part_position(part)
	var bone := 0
	for z in rig.zones:
		if z[0] == part:
			bone = z[1]
			break
	_body.set_instance_shader_parameter("gone", wounds.gone)
	var gore := horde.gore
	var fling := direction * randf_range(1.5, 3.5 if big else 2.0) + Vector3.UP * randf_range(1.2, 3.0)
	if part == Wounds.HEAD:
		gore.spray(at, Vector3.UP, 2.4 if big else 1.4)
		for i in 7:
			gore.throw(rig.chunks[i % rig.chunks.size()], Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled(Vector3.ONE * randf_range(0.6, 1.3)), at),
				fling * randf_range(0.4, 1.2) + Vector3(randfn(0, 1.2), randfn(0.6, 0.8), randfn(0, 1.2)), Vector3.ONE, 0.03)
	else:
		var b := (_sk.global_transform * _sk.get_bone_global_pose(bone) * _sk.get_bone_global_rest(bone).affine_inverse()).basis
		gore.throw(rig.gibs[part], Transform3D(b, at), fling, tint)
		gore.spray(at, direction, 1.0)
	gore.bleed(_sk, bone, 1.6)
