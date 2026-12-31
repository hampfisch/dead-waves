class_name Zombie
extends Node3D
## One pooled zombie. The Horde calls tick(); nothing here runs by itself.

enum {OFF, WALK, ATTACK, STAGGER, DYING, CORPSE, SINKING, BOARD, LADDER}  ## the last two are moved by climb_in and climb_ladder
enum {BULLET, HEAVY, CANNON}  ## how a hit tears: a rifle, the .50 cal, the 20 mm
const WOUNDS := ["wound_a", "wound_b", "wound_c", "wound_d"]
enum {CLIMBING, CRAWLING, PRYING, FALLING_IN}  ## stages of climbing into the tank

var harmed := false  ## has done damage since `WaveLoop` last looked
var last_shot := 0  ## the shell whose pellet hit it last
var horde: Horde
var rig: ZombieRig
var wounds: Wounds
var state := OFF
var life := 0  ## counts reuses, so late answers for the previous owner are ignored
var push := Vector2.ZERO  ## away from neighbours, set by the horde
var path := PackedVector2Array()
var tint := Vector3.ONE
var dust := 0.0
var tread := 0.0  ## metres walked since its last footstep
var screamed := false  ## a runner screams once, when it closes in
var aboard := CLIMBING
var rung := 0.0  ## height on the ladder it is climbing
var queuing := false  ## waiting for its turn on one
var _ladder: RoofWay.Ladder
var _house: Building
var _which := 0
var _going_up := true
var _held := 0.0  ## seconds on it
var _over := 0.0  ## 0 on the rungs, 1 on the roof
var _blow := 0.0  ## seconds until it can strike again from there
var _drop := 0.0  ## falling off one alive, metres a second
var _spot := Vector3.ZERO  ## on the tank, relative to it
var _leap := Vector3.ZERO  ## where it stood when it got hold
var _face := 0.0  ## which way it looks, relative to the tank
var _side := 1.0  ## behind the hatch or in front of it
var step := 0.0  ## metres walked since the last dust puff
var type := "shambler"
var who: ZombieRig.Person
var hurry := 1.0  ## set for the last few of a wave
var _yaw := 0.0
var _pace := 1.0
var _walk := 0
var _runs := false
var _hurrying := false  ## far off, breaking into a stumbling jog
var _t := 0.0
var _length := 1.0
var _struck := false
var _clip := ""
var _debt := 0.0  ## animation time not shown yet
var _tilt := 0.0
var _up := Vector3.UP
var _knock := Vector2.ZERO
var _air := 0.0  ## metres above the ground, thrown by a blast
var _fly := Vector3.ZERO
var _spin := 0.0
var _thrown := false  ## in the air, or sliding to rest after it
var _free := Vector3.ZERO  ## where the thrown body is, apart from its turning over: never read this back from the pose
var _spin_v := 0.0
var _squash := 1.0  ## 1 whole, less once a tank has been over it
var _squash_to := 1.0
var _stand := 0.0  ## height of what it stands on
var quarry: Turrets.Turret  ## the turret it is after, or null for the player. Set by the horde: whichever is nearer
var _prey: Turrets.Turret  ## the turret it is beating right now, or null for the player
var slot := 0  ## its place in the queue, so that the work of a crowd spreads evenly over the frames
var _missed := 0.0  ## seconds since its last full tick, gliding on
var _vel := Vector3.ZERO  ## how it moved in that tick
var _sound := Vector3.ZERO  ## and where that left it, surely not inside anything
var _nums := {}  ## its type's numbers from zombies.cfg
var _way := 0.0  ## metres of path beyond its first corner
var by_turret := false  ## the hit now being worked out comes from a small turret: hundreds a second, so it bleeds more simply
var _holes := 0  ## wounds shown on the skin so far
var human: Human  ## the player it is after when it is not after a turret
var _hush := false  ## a movement that the others need not be told about
# on a guest's Mac: where the host last said it was, and how it gets there
var _told := Vector3.ZERO
var _told_yaw := 0.0
var _told_pace := 1.0
var _due := 0.0  ## seconds left to get there
var _quiet := 0.0  ## seconds since it was last told
var _drift := Vector3.ZERO

var _sk: Skeleton3D
var _body: MeshInstance3D
var _ap: AnimationPlayer


func setup(h: Horde, r: ZombieRig, kind := "shambler") -> void:
	horde = h
	rig = r
	type = kind
	_nums = h.numbers(kind)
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
	return _nums[key]


func spawn(at: Vector3, yaw: float, kind := "shambler") -> void:
	_hush = true
	type = kind
	_nums = horde.numbers(kind)
	_missed = 0.0
	wounds.reset(kind)
	wounds.health *= horde.toughness
	if wounds.crawling:  # these lost their legs long ago
		wounds.gone |= [1 << Wounds.SHIN_L, 1 << Wounds.SHIN_R, 1 << Wounds.SHIN_L | 1 << Wounds.SHIN_R].pick_random()
	_runs = Data.zombies.get_value(type, "gait") == "run"
	life += 1
	_walk = randi() % rig.clip("runs" if _runs else "walks").size()
	_hurrying = false
	# a slow limp suits a slow zombie: most of the difference in speed comes from the walk itself
	_pace = 1.0 + _v("speed_variation") * (float(rig.clip("runs_pace" if _runs else "walks_pace")[_walk]) + randf_range(-0.35, 0.35))
	_wear(rig.anyone(Data.zombies.get_value(type, "people", [])))
	var shade := randf_range(0.84, 1.12)
	var dye: Array = Data.zombies.get_value(type, "tint")
	tint = Vector3(shade * randf_range(0.96, 1.04) * dye[0], shade * dye[1], shade * randf_range(0.94, 1.03) * dye[2])
	_body.set_instance_shader_parameter("tint", tint)
	_body.set_instance_shader_parameter("gone", wounds.gone)
	_body.visible = true
	if _holes > 0:
		_holes = 0
		for w in WOUNDS:
			_body.set_instance_shader_parameter(w, Vector4.ZERO)
		soak(0.0)
	scale = Vector3.ONE * randf_range(0.94, 1.07) * _v("size")
	_yaw = yaw
	hurry = 1.0
	_tilt = 1.0 if wounds.crawling else 0.0
	_up = Ground.up(at.x, at.z) if wounds.crawling else Vector3.UP
	_knock = Vector2.ZERO
	_air = 0.0
	_fly = Vector3.ZERO
	_spin = 0.0
	_thrown = false
	_spin_v = 0.0
	_squash = 1.0
	_squash_to = 1.0
	path.clear()
	_way = 0.0
	queuing = false
	_prey = null
	quarry = null
	tread = randf()
	screamed = false
	_stand = at.y
	state = WALK
	visible = true
	_ap.stop()
	_clip = ""
	_play_walk()
	_ap.advance(randf() * 1.4)
	_hush = false
	_told = at
	_told_yaw = yaw
	_told_pace = 1.0
	_due = 0.0
	_quiet = 0.0
	_drift = Vector3.ZERO
	if horde.news:
		horde.news.spawn(self, at, yaw)
	global_position = at  # else a blocked spot would leave it where its last owner fell
	_place(Vector2(at.x, at.z))
	_sound = global_position


## Puts on another body: shape, skin and proportions. Nothing is loaded or created.
func _wear(person: ZombieRig.Person) -> void:
	if who == person:
		return
	who = person
	_body.mesh = person.mesh
	_body.skin = person.skin
	_body.material_override = person.material
	for b in person.rest.size():
		_sk.set_bone_rest(b, person.rest[b])
		_sk.set_bone_pose_position(b, person.rest[b].origin)


func retire() -> void:
	state = OFF
	visible = false
	_ap.stop()


func move_to(p: Vector2) -> void:
	global_position = Vector3(p.x, 0, p.y)
	path.clear()
	_way = 0.0
	_stand = 0.0
	_missed = 0.0
	life += 1
	_place(p)
	_sound = global_position
	if horde.news:
		horde.news.moved(self)


## Dies on its own, for one that is stuck. No points, no blood.
func collapse() -> void:
	wounds.dead = true
	_play(rig.one_of("crawl_death" if wounds.crawling else "death_front"), 1.0, 0.2)
	state = DYING


func alive() -> bool:
	return state == WALK or state == ATTACK or state == STAGGER or state >= BOARD


func measure() -> void:
	_way = 0.0
	for i in path.size() - 1:
		_way += path[i].distance_to(path[i + 1])


## Metres still to walk to the player: along the path when there is one.
func way_left(player: Vector2) -> float:
	return flat().distance_to(player) if path.size() < 2 else flat().distance_to(path[0]) + _way


func flat() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func _play(clip: String, speed := 1.0, blend := 0.2) -> void:
	_flush()
	_clip = clip
	_ap.speed_scale = 1.0
	_ap.play(clip, blend, speed)
	_length = _ap.get_animation(clip).length / speed
	_t = 0.0
	if horde.news and not _hush:
		horde.news.play(self, clip, speed, blend)


func _play_walk() -> void:
	if wounds.crawling:
		_play(rig.clip("crawl"), _v("crawl_speed") * _pace / float(rig.clip("crawl_metres_per_second")), 0.35)
	else:
		var jog := _hurrying and not _runs
		var set_ := "jog" if jog else ("run" if _runs else "walk")
		var i := _walk % (rig.clip(set_ + "s") as Array).size()
		_play(rig.clip(set_ + "s")[i], _v("walk_speed") * _pace / float(rig.clip(set_ + "s_metres_per_second")[i]) / scale.x, 0.45 if jog else 0.25)


## Between two full ticks somebody far away just glides on the way it was going. Returns false when it is time to think
## at once: it does something else, or was knocked aside.
func coast(delta: float, interval: float) -> bool:
	if state != WALK or _knock.length_squared() > 0.01:
		return false
	var way := _vel * delta
	var to := global_position + way
	if horde.paths.blocked(to.x, to.z):
		return false
	_missed += delta
	_t += delta
	global_position = to
	var far := Vector2(way.x, way.z).length()
	step += far
	tread += far
	_debt += delta
	if _debt >= interval:
		_flush()
	return true


func tick(delta: float, target: Vector3, interval: float) -> void:
	_t += delta
	var at := flat()
	if _missed > 0.0 and state == WALK and horde.stops(at.x, at.y, _stand) and _sound.distance_squared_to(global_position) < 1.0:
		global_position = _sound  # it glided into something
		at = flat()
	var to := Vector2(target.x, target.z) - at
	var gap := to.length()
	match state:
		WALK:
			var house := horde.buildings.at(at.x, at.y)
			var indoors: bool = house != null
			while path.size() > 1 and at.distance_squared_to(path[0]) < (0.3 if indoors else 1.4):
				_way -= path[0].distance_to(path[1])
				path.remove_at(0)
			var waits := false  # for its turn on a ladder
			if house and house.up_top and path and not wounds.crawling:
				var l := house.up_top.ladder_from(at, _stand, path[0])
				if l >= 0:
					var up := path[0] == house.up_top.ladders[l].top_w
					if house.up_top.take_hold(l, self, up):
						_take_ladder(house, l, up)
						return
					waits = true
					queuing = true
			var goal := to if path.size() <= 1 else path[0] - at
			var lost := false  # after something on another floor with no way there: never gather underneath it
			if path.size() <= 1 and indoors and absf(target.y - _stand) > 1.5:
				goal = path[0] - at if path else Vector2.ZERO
				if goal.length() < 0.6:
					lost = true
					goal = Vector2(sin(_yaw), cos(_yaw))
			if horde.tank:
				goal = horde.tank.detour(at, at + goal) - at
			var off := _turn_to(goal, delta + _missed)
			var speed := _v("crawl_speed" if wounds.crawling else "walk_speed") * _pace * clampf(cos(off), 0.2, 1.0)
			var far := _v("far_distance")
			var rush := hurry * lerpf(1.0, _v("far_pace"), smoothstep(far * 0.8, far * 1.2, maxf(gap, way_left(Vector2(target.x, target.z)))))
			speed *= rush if not lost and not waits else 0.0
			var jog := rush > (1.25 if _hurrying else 1.45)
			if jog != _hurrying:
				_hurrying = jog
				if not wounds.crawling and not _runs:
					_play_walk()
			_ap.speed_scale = rush
			if quarry and quarry.up and gap < horde.turrets.notice and horde.open_between(global_position, target):
				_prey = quarry
				speed = 0.0
				state = ATTACK
				_struck = false
				_play(rig.one_of("crawl_attack" if wounds.crawling else "attack"), _v("attack_tempo"), 0.15)
				horde.attack_started(self)
			elif not quarry and gap < _v("attack_range") and horde.tank and horde.tank.rides(human) and absf(off) < 0.9 and horde.tank.let_aboard(self):
				_get_hold()
				return
			elif not quarry and gap < _v("attack_range") and (absf(off) < 0.7 or indoors):
				var reach := _can_reach(gap, target)
				if reach or not indoors:
					speed = 0.0
				if reach:
					_prey = null
					state = ATTACK
					_struck = false
					_play(rig.one_of("crawl_attack" if wounds.crawling else "attack"), _v("attack_tempo"), 0.15)
					horde.attack_started(self)
			at += (Vector2(sin(_yaw), cos(_yaw)) * speed + push) * delta
			step += speed * delta
			tread += speed * delta
		ATTACK:
			_turn_to(Vector2(_prey.node.position.x, _prey.node.position.z) - at if _prey else to, delta * (1.5 if _prey else 0.6))
			if not _struck and _t >= _length * float(rig.clip("attack_hits_at")):
				_struck = true
				if _prey:
					var before := _prey.health
					horde.turrets.hurt(_prey, wounds.attack_damage(), global_position)
					harmed = harmed or _prey.health < before
				elif _can_reach(gap, target):
					horde.player_struck(wounds.attack_damage(), global_position, human)
					harmed = true
			if _t >= _length + _v("attack_pause"):
				state = WALK
				_play_walk()
			at += push * delta * 0.5
		STAGGER:
			if _t >= _length:
				state = WALK
				_play_walk()
		DYING:
			_tumble(delta)
			if _thrown:
				at = Vector2(_free.x, _free.z)
			if _t >= _length and not _thrown and _squash == _squash_to:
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
	if alive() and gap < 0.85 and absf(target.y - _stand) < 2.0 and not (horde.tank and horde.tank.crushing()):
		at -= to.normalized() * (0.85 - gap)
	_knock *= exp(-delta * 6.0)
	at += _knock * delta
	_place(at)
	# measured from one thought to the next, never from the glide itself: that would make every small correction grow
	_vel = ((global_position - _sound) / maxf(_missed + delta, 0.001)).limit_length(8.0) if state == WALK else Vector3.ZERO
	_missed = 0.0
	_sound = global_position
	_debt += delta
	if _debt >= interval:
		_flush()


## Thrown through the air on a true parabola, turning over on the way and coming down on its back or front.
func fling(velocity: Vector3) -> void:
	if horde.news:
		horde.news.fling(self, velocity)
	_fly = velocity
	_knock = Vector2.ZERO
	_free = Vector3(global_position.x, _stand + 0.01, global_position.z)
	_thrown = true
	_air = 0.01
	_spin = 0.0
	# how long until it meets the ground, which may lie higher or lower over there
	var t := 0.1
	while t < 6.0 and _free.y + velocity.y * t - 4.9 * t * t > Ground.height(_free.x + velocity.x * t, _free.z + velocity.z * t):
		t += 0.05
	_spin_v = TAU * (2.0 if t > 2.2 else 1.0) / t * (1.0 if Vector2(velocity.x, velocity.z).dot(Vector2(sin(_yaw), cos(_yaw))) > 0.0 else -1.0)


func flatten() -> void:
	if horde.news:
		horde.news.flat(self)
	_squash_to = 0.32


# ---------------------------------------------------------------- climbing into the tank

const DECK := 1.98  ## metres from the ground; the clips in tools/make_moves.py are made for it

func _get_hold() -> void:
	state = BOARD
	aboard = CLIMBING
	step = 0.0
	_t = 0.0
	path.clear()
	var tank := horde.tank
	var inv := tank.global_transform.affine_inverse()
	_leap = inv * global_position
	var edge := inv * tank.nearest(global_position)
	var inward := Vector3(-signf(edge.x), 0, 0) if absf(edge.x) > Tank.HALF.x - 0.05 else Vector3(0, 0, -signf(edge.z))
	edge.x = clampf(edge.x, -0.95, 0.95) if inward.x == 0.0 else edge.x
	_spot = Vector3(edge.x, 0, edge.z) - inward * 0.5
	_face = atan2(inward.x, inward.z)
	_side = 1.0 if tank.boarders.size() == 1 and _leap.z > -0.4 or tank.boarders.size() == 3 else -1.0
	if tank.boarders.size() == 2:
		_side = -tank.boarders[0]._side
	_clip_in(rig.clip("tank_climb"), tank.board_v("climb_seconds"), 0.16)
	Sfx.play_at("zombie_attack", global_position + Vector3.UP, 4.0, 0.1, voice())


## Share of the movement -> sound, loudness, how much the tank rocks. Timed to the clips.
const CLIMB_NOISES := [[0.115, "hull_bang", -4.0, 0.04], [0.17, "hull_bang", -6.0, 0.03], [0.35, "hull_scrape", 2.0, 0.05], [0.47, "hull_scrape", -3.0, 0.02],
	[0.56, "hull_bang", -8.0, 0.02], [0.70, "zombie_attack", 2.0, 0.0], [0.82, "hull_bang", -2.0, 0.07], [0.93, "hull_bang", -6.0, 0.03]]
const HATCH_NOISES := [[0.19, "hull_bang", 5.0, 0.08], [0.30, "hull_bang", 6.0, 0.08], [0.37, "metal_creak", 0.0, 0.0], [0.47, "hull_bang", 7.0, 0.10],
	[0.53, "zombie_attack", 6.0, 0.0], [0.56, "metal_creak", 5.0, 0.0], [0.70, "tank_hatch", 8.0, 0.06]]
const FALL_NOISES := [[0.02, "zombie_attack", 6.0, 0.0], [0.30, "hull_bang", -2.0, 0.04], [0.45, "hull_scrape", 0.0, 0.03], [0.62, "hull_bang", -3.0, 0.03], [0.86, "hull_bang", 4.0, 0.08]]


func _noises(k: float, list: Array) -> void:
	while int(step) < list.size() and k >= list[int(step)][0]:
		var n: Array = list[int(step)]
		step += 1.0
		Sfx.play_at(n[1], global_position + Vector3.UP * (1.8 if aboard == CLIMBING else 0.3), n[2], 0.1, voice() if n[1] == "zombie_attack" else 1.0)
		horde.tank.rock(n[3])


## How far open the lids are during tank_heave: a pull that fails, then one that does it. Same curve as in tools/make_moves.py.
static func lids(k: float) -> float:
	return 0.17 * smoothstep(0.36, 0.43, k) * (1.0 - smoothstep(0.45, 0.475, k)) + 0.28 * smoothstep(0.54, 0.66, k) + 0.72 * smoothstep(0.68, 0.80, k)


# ---------------------------------------------------------------- ladders

func _take_ladder(house: Building, l: int, up: bool) -> void:
	state = LADDER
	_house = house
	_which = l
	_ladder = house.up_top.ladders[l]
	_going_up = up
	rung = 0.0 if up else _ladder.height
	_over = 0.0 if up else 1.0
	_blow = 0.4
	_drop = 0.0
	_held = 0.0
	step = 0.0
	queuing = false
	_knock = Vector2.ZERO
	_leap = house.to_local(global_position)
	_t = 0.0
	if up:
		_play(rig.clip("ladder"), _climb_speed() / 0.6, 0.2)


func _climb_speed() -> float:
	return float(Data.zombies.get_value("ladder", "speed")) * (float(Data.zombies.get_value("ladder", "runner")) if _runs else 1.0)


## Stepping over the edge at the end of the climb: no longer in the way of those behind.
func over_the_top(up: bool) -> bool:
	return up and _going_up and _over > 0.35


## Called instead of tick() while on a ladder: hand over hand, one behind the other, then over the edge of the roof.
func climb_ladder(delta: float, interval: float, player: Vector3) -> void:
	_t += delta
	_held += delta
	var way := _house.up_top
	var here := Vector3(_ladder.foot.x, rung, _ladder.foot.y)
	var over: float = delta / float(Data.zombies.get_value("ladder", "over_seconds"))
	if _drop > 0.0:  # lost a leg up there
		_drop += 9.8 * delta
		rung -= _drop * delta
		here.y = rung
		if rung <= 0.0:
			Sfx.play_at("flesh_hit", global_position, 2.0)
			_step_off(_ladder.foot)
			return
	elif _going_up and rung >= _ladder.height:
		if _over == 0.0:
			_play_walk()
		_over = minf(_over + over, 1.0)
		if _over >= 1.0:
			_step_off(_ladder.top)
			return
	elif not _going_up and _over > 0.0:
		if _over == 1.0:
			_play_walk()
		_over = maxf(_over - over, 0.0)
		if _over == 0.0:
			_play(rig.clip("ladder"), -_climb_speed() / 0.6, 0.2)
	else:
		var free := way.room(_which, self, _going_up)
		var p := _house.to_local(player)
		var near := absf(p.x - here.x) < 0.7 and absf(p.z - here.z) < 0.7
		if near:
			var off := p.y - rung if _going_up else rung - p.y
			if off > 0.0:
				free = minf(free, off - 1.3)
			_blow -= delta
			if _blow <= 0.0 and absf(p.y - rung) < 1.9 and player.distance_squared_to(global_position) < 4.0:
				_blow = Data.zombies.get_value("ladder", "strike_seconds")
				horde.attack_started(self)
				horde.player_struck(wounds.attack_damage(), global_position, human)
				harmed = true
		var go := clampf(free, 0.0, _climb_speed() * delta)
		_ap.speed_scale = go / maxf(_climb_speed() * delta, 1e-5)
		rung += go if _going_up else -go
		step += go
		if step > 0.6:
			step -= 0.6
			if player.distance_squared_to(global_position) < 500.0:
				Sfx.play_at("hull_scrape", global_position + Vector3.UP * 1.5, -14.0, 0.2, 1.5)
		if not _going_up and rung <= 0.0:
			_step_off(_ladder.foot)
			return
		rung = clampf(rung, 0.0, _ladder.height)
		here.y = rung
	if _over > 0.0:
		var top := way.height(_ladder.top)
		here = Vector3(lerpf(_ladder.foot.x, _ladder.top.x, _over), lerpf(_ladder.height, top, smoothstep(0.2, 1.0, _over)), _ladder.foot.y)
	if _held < 0.25 and _going_up and _drop == 0.0:
		here = _leap.lerp(here, _held / 0.25)
	var s := scale.x
	var face := atan2(_ladder.inward, 0.0)
	global_transform = _house.global_transform * Transform3D(Basis(Vector3.UP, face).scaled_local(Vector3.ONE * s), here - Vector3.UP * who.low * s)
	_yaw = _house.rotation.y + face
	_stand = _house.position.y + here.y
	_debt += delta
	if _debt >= interval:
		_flush()


func _step_off(at: Vector2) -> void:
	var p := _house._world(at)
	_stand = _house.position.y + (rung if _over < 0.5 else _house.up_top.height(at)) + 0.1
	_ap.speed_scale = 1.0
	state = WALK
	_missed = 0.0
	while path and path[0] != p:
		path.remove_at(0)
	if path:
		path.remove_at(0)
	measure()
	_place(p)
	_sound = global_position
	_play_walk()


## Shot dead on a ladder: away from the wall and down.
func _off_ladder() -> void:
	_stand = global_position.y
	fling(_house.basis * Vector3(-_ladder.inward * randf_range(1.0, 2.0), 0.6, randf_range(-0.7, 0.7)))


func _fall_in() -> void:
	step = 0.0
	_t = 0.0
	aboard = FALLING_IN
	_clip_in(rig.clip("tank_topple"), horde.tank.board_v("fall_in_seconds"), 0.1)


func _clip_in(clip: String, seconds: float, blend: float) -> void:
	_play(clip, _ap.get_animation(clip).length / seconds, blend)


## Called instead of tick() while on the tank. Everything is relative to it, so they ride along.
func climb_in(delta: float, interval: float) -> void:
	_t += delta
	var tank := horde.tank
	var here := _spot
	var face := _face
	var pitch := 0.0
	var s := scale.x
	match aboard:
		CLIMBING:
			var k := _t / tank.board_v("climb_seconds")
			here = _leap.lerp(_spot, smoothstep(0.0, 0.22, _t))
			here.y = lerpf(_leap.y, 2.0 * (1.0 - s), smoothstep(0.0, 0.2, k))  # tall or short, the hands meet the edge
			_noises(k, CLIMB_NOISES)
			if k >= 1.0:
				step = 0.0
				_spot += Vector3(sin(_face), 0, cos(_face)) * 1.10 * s
				_spot.y = DECK
				here = _spot
				aboard = CRAWLING
				_play(rig.clip("tank_fours"), tank.board_v("crawl_speed") / float(rig.clip("tank_fours_metres_per_second")), 0.12)
				tank.rock(0.06)
		CRAWLING:
			var goal := tank.beside_hatch(_side, 0.62 * s)
			var turned := true
			var way := Vector2(goal.x - _spot.x, goal.z - _spot.z)
			var open_ := tank.may_prise(self)
			var left := way.length() - (0.0 if open_ else 0.75)
			var to_hatch := tank.hatch() - _spot
			var want := atan2(way.x, way.y) if left > 0.30 else atan2(to_hatch.x, to_hatch.z)
			_face = rotate_toward(_face, want, delta * 3.2)
			turned = absf(angle_difference(_face, want)) < 0.06
			var go := clampf(left, 0.0, tank.board_v("crawl_speed") * delta) * (0.35 if absf(angle_difference(_face, want)) > 0.8 else 1.0)
			_ap.speed_scale = 1.0 if go > 0.0 or not turned else 0.0
			if way.length() > 0.001:
				var n := way.normalized() * go
				_spot += Vector3(n.x, 0, n.y)
			# up the turret's side
			var r := Vector2(_spot.x, _spot.z).length()
			var before := _spot.y
			_spot.y = lerpf(DECK, goal.y, smoothstep(1.5, 1.0, r)) if way.length() > 0.12 else move_toward(_spot.y, goal.y, delta)
			_tilt = lerpf(_tilt, atan2(_spot.y - before, maxf(go, 0.004)) if go > 0.0 else 0.0, 1.0 - exp(-delta * 9.0))
			pitch = -clampf(_tilt, -0.9, 0.9) * 0.8
			here = _spot
			face = _face
			if left < 0.02 and turned and open_ and absf(_spot.y - goal.y) < 0.02:
				_t = 0.0
				step = 0.0
				_tilt = 1.0 if wounds.crawling else 0.0
				_ap.speed_scale = 1.0
				if tank.prised > 0.9:
					_fall_in()  # the one before it had them open already
				else:
					aboard = PRYING
					_clip_in(rig.clip("tank_heave"), tank.board_v("open_seconds"), 0.2)
		PRYING:
			var k := _t / tank.board_v("open_seconds")
			_face = lerp_angle(_face, atan2(tank.hatch().x - _spot.x, tank.hatch().z - _spot.z), 0.2)
			tank.prised = lids(k)
			_noises(k, HATCH_NOISES)
			if k >= 1.0:
				_fall_in()
		FALLING_IN:
			tank.prised = 1.0
			_noises(_t / tank.board_v("fall_in_seconds"), FALL_NOISES)
			if _t >= tank.board_v("fall_in_seconds"):
				tank.boarders.erase(self)
				horde.caught_inside.emit()
				if horde.news:
					horde.news.off(self)
				retire()
				return
	var turn := Basis(Vector3.UP, face) * Basis(Vector3.RIGHT, pitch)
	global_transform = tank.global_transform * Transform3D(turn.scaled_local(Vector3.ONE * s), here - Vector3.UP * who.low * s)
	_yaw = tank.global_rotation.y + face
	_stand = global_position.y + who.low * s
	_debt += delta
	if _debt >= interval:
		_flush()


## Shaken off, or the driver got out: back on its feet beside the tank.
func fall_off() -> void:
	var side := horde.tank.nearest(global_position)
	state = WALK
	_stand = Ground.height(side.x, side.z)
	_place(Vector2(side.x, side.z))
	state = STAGGER
	_play(rig.one_of("stagger") if not wounds.crawling else rig.clip("crawl"), 1.0, 0.1)


## Shot dead up there: rolls off the side.
func _tumble_off() -> void:
	var out := global_position - horde.tank.global_position
	out.y = 0.0
	_stand = global_position.y
	fling((out.normalized() if out.length() > 0.2 else horde.tank.global_basis.x) * 2.6 + Vector3.UP * 1.5)


func _tumble(delta: float) -> void:
	_squash = move_toward(_squash, _squash_to, delta * 3.0)
	if not _thrown:
		return
	if _air <= 0.0:  # down: slides a little and settles flat
		_fly *= exp(-delta * 7.0)
		_spin = move_toward(_spin, 0.0, delta * 9.0)
		_slide(delta)
		_thrown = _spin != 0.0 or _fly.length_squared() > 0.01
		return
	_slide(delta)
	_free.y += _fly.y * delta - 4.9 * delta * delta
	_fly.y -= 9.8 * delta
	_spin += _spin_v * delta
	_stand = Ground.below(_free.x, _free.z, _free.y + 0.4)
	_air = _free.y - _stand
	if _air <= 0.0:
		_air = 0.0
		_spin = wrapf(_spin, -PI, PI)
		horde.gore.stain(Vector3(_free.x, _stand, _free.z), randf_range(0.6, 1.1))
		if _fly.y < -4.0:
			Sfx.play_at("flesh_hit", _free, 2.0)
		_fly = Vector3(_fly.x, 0.0, _fly.z) * 0.35


## Nothing slows it sideways but a wall or a rock.
func _slide(delta: float) -> void:
	var to := _free + Vector3(_fly.x, 0.0, _fly.z) * delta
	if horde.stops(to.x, to.z, _free.y) and not horde.stops(_free.x, _free.z, _free.y):
		_fly.x *= -0.2
		_fly.z *= -0.2
		return
	_free.x = to.x
	_free.z = to.z


func sink() -> void:
	state = SINKING
	_t = 0.0


func _can_reach(gap: float, target: Vector3) -> bool:
	return gap < _v("attack_reach") and absf(target.y - global_position.y) < (1.3 if wounds.crawling else 2.2) and horde.open_between(global_position, target)


func _turn_to(dir: Vector2, delta: float) -> float:
	var want := atan2(dir.x, dir.y)
	_yaw = rotate_toward(_yaw, want, deg_to_rad(_v("turn_degrees")) * delta)
	return angle_difference(_yaw, want)


func _place(at: Vector2) -> void:
	var now := flat()
	if alive() and horde.stops(at.x, at.y, _stand) and not horde.stops(now.x, now.y, _stand):
		var house := horde.buildings.at(at.x, at.y)
		if house:
			at = house.slide(now, at, _stand)
		elif not horde.stops(at.x, now.y, _stand):
			at.y = now.y
		elif not horde.stops(now.x, at.y, _stand):
			at.x = now.x
		else:
			at = now
	if alive() and at != now and Ground.below(at.x, at.y, _stand) < _stand - 1.5 and horde.buildings.at(at.x, at.y):
		at = now  # nobody is shoved off an edge
	if alive() and horde.tank:
		at = horde.tank.keep_out(at)
	if alive() and horde.turrets:
		at = horde.turrets.keep_out(at, _stand)
	_stand = Ground.below(at.x, at.y, _stand)
	_settle(at)


## Stands or lies there, at the height of `_stand`.
func _settle(at: Vector2) -> void:
	var s := scale.x
	var lying := wounds.crawling or wounds.dead
	_tilt = move_toward(_tilt, 1.0 if lying else 0.0, 0.03)
	var up := Vector3.UP
	if _tilt > 0.0:
		_up = _up.lerp(Ground.up(at.x, at.y, _stand + 0.1), 0.15).normalized()
		up = Vector3.UP.lerp(_up, _tilt).normalized()
	var side := up.cross(Vector3(sin(_yaw), 0, cos(_yaw))).normalized()
	var stand := Basis(side, up, side.cross(up)).scaled_local(Vector3(s, s * _squash, s))
	var foot := Vector3(at.x, _stand - who.low * s * (1.0 - _tilt) + _air, at.y)
	if _thrown:  # turns about its middle
		var turn := Basis(side, _spin)
		foot += up * 0.9 - turn * (up * 0.9)
		stand = turn * stand
	global_transform = Transform3D(stand, foot)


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


func take_hit(part: int, damage: float, at: Vector3, direction: Vector3, force := BULLET) -> Dictionary:
	_flush()
	var on_tank := state == BOARD
	var on_ladder := state == LADDER
	var r := wounds.hit(part, damage)
	var big := damage > 60.0
	_bleed(at, direction, big, force, part)
	if r.lost >= 0:
		_lose(r.lost, direction, big)
	if r.killed:
		if force == CANNON and part == Wounds.TORSO:
			_burst_open(direction)
		elif force == HEAVY and part == Wounds.TORSO:
			_open_up(at, direction)
		var from_front := Vector2(direction.x, direction.z).dot(Vector2(sin(_yaw), cos(_yaw))) < 0.0
		_play(rig.one_of("crawl_death" if wounds.crawling else ("death_back" if from_front else "death_front")), randf_range(0.92, 1.12), 0.12)
		state = DYING
		_knock = Vector2(direction.x, direction.z) * [1.6 if big else 0.5, 4.5, 6.0][force]
		if on_tank:
			_tumble_off()
		elif on_ladder:
			_off_ladder()
	elif on_ladder:
		if r.began_crawling and _over == 0.0:
			_drop = 0.5  # nothing to stand on: down it goes
			_play(rig.one_of("stagger"), 1.0, 0.1)
	elif on_tank:
		pass  # hangs on
	elif r.began_crawling:
		state = WALK
		_play_walk()
	elif r.staggered and state != STAGGER and not wounds.crawling:
		state = STAGGER
		_play(rig.one_of("stagger"), 1.0, 0.06)
		_knock = Vector2(direction.x, direction.z) * 1.8
	if horde.news:
		horde.news.hit(self, part, at, direction, big, force, r.killed, horde.credit)
	return r


func _bleed(at: Vector3, direction: Vector3, big: bool, force: int, part: int) -> void:
	var gore := horde.gore
	if by_turret:
		gore.spray(at + direction * 0.2, (direction * 0.8 + Vector3.UP * 0.15).normalized(), 0.5)
		if _holes < 4:
			_wound(part, at, 0.045)
			gore.leak(self, part, 0.7)
		return
	var limb := part != Wounds.TORSO
	var out := at + direction * (0.12 if limb else 0.24)
	if force != BULLET:
		gore.spray(out, (direction + Vector3.UP * 0.12).normalized(), 3.4)
		gore.spray(at, (-direction + Vector3.UP * 0.35).normalized(), 1.2)
		gore.bits(out, direction, 10, 7.0)
		gore.splash_behind(out, direction, 1.5, 8.0)
		_wound(part, at, 0.055)
		_wound(part, out, -0.10 if limb else -0.17)
	else:
		gore.spray(out, (direction * 0.8 + Vector3.UP * 0.15).normalized(), 2.3 if big else 1.3)
		gore.splash_behind(out, direction, 0.9 if big else 0.45)
		_wound(part, at, 0.045 if big else 0.032)
		if big:
			gore.spray(at, (-direction + Vector3.UP * 0.4).normalized(), 1.0)
			gore.bits(out, direction, 2, 4.0)
			_wound(part, out, -0.085)
	if big:
		for i in 3 if force != BULLET else 1:
			gore.stain(at + Vector3(direction.x, 0, direction.z).normalized() * randf_range(0.8, 2.4 + force) + Vector3(randfn(0, 0.3), 0, randfn(0, 0.3)), randf_range(0.5, 1.0), 0.0, randf_range(0.3, 0.5))
	gore.leak(self, part, 3.0 if big else 1.0)


## Opens the skin at a place in the world. The spot is kept as it was on the body when it was modelled, so it moves with it.
func _wound(part: int, at: Vector3, radius: float) -> void:
	var bone := -1
	var best := INF
	var pose: Transform3D
	for z in rig.zones:
		if z[0] == part:
			var p := _sk.global_transform * _sk.get_bone_global_pose(z[1])
			var d := (p.origin + p.basis.y.normalized() * float(z[2]) * 0.5).distance_squared_to(at)
			if d < best:
				best = d
				bone = z[1]
				pose = p
	if bone < 0:
		return
	var home := _sk.get_bone_global_rest(bone) * (pose.affine_inverse() * at)
	if _holes == 0:
		horde.gore.soak(self)
	_body.set_instance_shader_parameter(WOUNDS[_holes % 4], Vector4(home.x, home.y, home.z, radius))
	_holes += 1


## How far down the blood has run, in metres.
func soak(metres: float) -> void:
	_body.set_instance_shader_parameter("soaked", metres)


func _bone_of(part: int) -> int:
	for z in rig.zones:
		if z[0] == part:
			return z[1]
	return 0


## The way a piece modelled in place now lies in the world.
func _pose_of(bone: int) -> Transform3D:
	return _sk.global_transform * _sk.get_bone_global_pose(bone) * _sk.get_bone_global_rest(bone).affine_inverse()


func _lose(part: int, direction: Vector3, big: bool) -> void:
	var at := part_position(part)
	var bone := _bone_of(part)
	_body.set_instance_shader_parameter("gone", wounds.gone)
	var gore := horde.gore
	var fling := direction * randf_range(1.5, 4.5 if big else 2.0) + Vector3.UP * randf_range(1.2, 3.4)
	if part == Wounds.HEAD:
		gore.spray(at, (Vector3.UP + direction * 0.5).normalized(), 3.0 if big else 1.8)
		gore.spray(at, direction, 1.8 if big else 1.0)
		gore.bits(at, (direction + Vector3.UP * 0.4).normalized(), 13 if big else 8, 5.0 if big else 3.2)
		gore.splash_behind(at, direction, 1.1)
		for i in 4:
			gore.throw(rig.chunks[i % rig.chunks.size()], who.material, Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU).scaled(Vector3.ONE * randf_range(0.6, 1.3)), at),
				fling * randf_range(0.4, 1.2) + Vector3(randfn(0, 1.2), randfn(0.6, 0.8), randfn(0, 1.2)), Vector3.ONE, 0.03, 0.5)
	else:
		gore.throw(who.gibs[part], who.material, Transform3D(_pose_of(bone).basis, at), fling, tint)
		gore.spray(at, direction, 1.5 if big else 1.0)
		gore.bits(at, direction, 4 if big else 2, 3.5)
	gore.bleed(_sk, bone, gore._v("stump_seconds"))
	gore.leak(self, part, 5.0)


## The .50 cal through the body: it hangs open, often an arm goes with it.
func _open_up(at: Vector3, direction: Vector3) -> void:
	_spill(at, direction)
	var arm := Wounds.ARM_L if part_position(Wounds.ARM_L).distance_squared_to(at) < part_position(Wounds.ARM_R).distance_squared_to(at) else Wounds.ARM_R
	if wounds.has(arm) and randf() < 0.55:
		wounds.sever(arm)
		_lose(arm, direction, true)


func _spill(at: Vector3, direction: Vector3) -> void:
	var gore := horde.gore
	gore.throw(rig.innards[["Guts_0", "Guts_1", "Liver", "Lung"].pick_random()], who.material, Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), at + direction * 0.3),
		direction * randf_range(2.0, 5.0) + Vector3.UP * randf_range(0.5, 2.5), Vector3.ONE, 0.03)


## The 20 mm: everything above the hips comes apart, and the legs fall over by themselves.
func _burst_open(direction: Vector3) -> void:
	_scatter_parts([Wounds.HEAD, Wounds.ARM_L, Wounds.ARM_R], direction * 4.0 + Vector3.UP * 3.0, 2.6, 16)
	for leg: int in [Wounds.LEG_L, Wounds.LEG_R]:
		if wounds.has(leg):
			horde.gore.bleed(_sk, _bone_of(leg), horde.gore._v("stump_seconds"))


## A shell close by: nothing holds together.
func tear_apart(push: Vector3, wild: float) -> void:
	if horde.news:
		horde.news.tear(self, push, wild)
	_flush()
	_scatter_parts([Wounds.HEAD, Wounds.ARM_L, Wounds.ARM_R, Wounds.LEG_L, Wounds.LEG_R], push, wild, int(20 * horde.gore._v("bits_in_reach")))
	_body.visible = false


func _scatter_parts(limbs: Array, push: Vector3, wild: float, small: int) -> void:
	var gore := horde.gore
	var middle := part_position(Wounds.TORSO)
	var any := func() -> Vector3: return push * randf_range(0.45, 1.15) + Vector3(randfn(0, wild), absf(randfn(0, wild)) * 0.7, randfn(0, wild))
	for limb: int in limbs:
		if not wounds.has(limb):
			continue
		var piece := limb
		if limb != Wounds.HEAD and (not wounds.has(limb + 1) or randf() < 0.4):
			piece = limb + 1  # only the lower half is left whole
			gore.bits(part_position(limb), push.normalized(), 3, push.length() * 0.6)
		if limb != Wounds.HEAD and piece == limb + 1 and not wounds.has(piece):
			continue
		gore.throw(who.gibs[piece], who.material, Transform3D(_pose_of(_bone_of(piece)).basis, part_position(piece)), any.call(), tint)
	if wounds.has(Wounds.TORSO):
		for i in 3:
			var bone := _bone_of(Wounds.TORSO) if i == 2 else _sk.find_bone("Chest")
			var pose := _pose_of(bone)
			gore.throw(who.torn[i], who.material, Transform3D(pose.basis, pose * who.torn_at[i]), any.call() * 0.85, tint, 0.09, 1.4)
		for name: String in [["Guts_0", "Guts_1"].pick_random(), ["Ribs", "Spine"].pick_random(), ["Liver", "Lung", "Meat_wall"].pick_random()]:
			gore.throw(rig.innards[name], who.material, Transform3D(Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU), middle), any.call(), Vector3.ONE, 0.035, 0.8)
	for limb: int in limbs + [Wounds.TORSO]:
		wounds.sever(limb)
	_body.set_instance_shader_parameter("gone", wounds.gone)
	gore.spray(middle, (push.normalized() + Vector3.UP * 0.5).normalized(), 4.0)
	gore.spray(middle, Vector3.UP, 2.5)
	gore.bits(middle, push.normalized(), small, maxf(5.0, push.length() * 0.9), 0.7)
	for i in 3:
		gore.stain(global_position + Vector3(randfn(0, 0.7), 0, randfn(0, 0.7)), randf_range(0.9, 1.5), 0.0, randf_range(0.35, 0.65))
	gore.splash_behind(middle, push, 1.6, 9.0)


# ---------------------------------------------------------------- on a guest's Mac: it only acts out what the host's zombies do

## Everything the host rolled dice for when this one appeared.
func look_like(its_life: int, person: ZombieRig.Person, walk: int, gone: int, colour: Vector3, size: float, pace: float) -> void:
	life = its_life
	_wear(person)
	_walk = walk
	_pace = pace
	wounds.gone = gone
	tint = colour
	scale = Vector3.ONE * size
	_body.set_instance_shader_parameter("tint", tint)
	_body.set_instance_shader_parameter("gone", gone)
	_play_walk()
	_settle(flat())


## A movement begins. It says by itself what the zombie is doing.
func act(clip: String, speed: float, blend: float) -> void:
	if state == OFF:
		return
	_play(clip, clampf(speed, -20.0, 20.0) if absf(speed) > 0.01 else 0.01, blend)
	_length = absf(_length)
	if clip.begins_with("crawl"):
		wounds.crawling = true
	if "death" in clip:
		wounds.dead = true
		state = DYING
	elif "attack" in clip:
		state = ATTACK
		horde.attack_started(self)
	elif clip.begins_with("stagger"):
		state = STAGGER
	elif clip.begins_with("ladder"):
		state = LADDER
	elif clip.begins_with("tank"):
		state = BOARD
	else:
		state = WALK


func hear(at: Vector3, yaw: float, pace: float) -> void:
	var gap := clampf(_quiet, 0.03, 0.4)
	_drift = ((at - _told) / maxf(_quiet, 0.03)).limit_length(8.0) if _quiet < 0.6 else Vector3.ZERO
	_told = at
	_told_yaw = yaw
	_told_pace = pace
	_due = gap * 1.3  # a little late on purpose, so that it never has to stop and wait for the next word
	_quiet = 0.0
	if absf(at.x - global_position.x) + absf(at.z - global_position.z) > 9.0:
		global_position = at


## Instead of tick().
func mirror(delta: float, interval: float) -> void:
	if state == DYING:
		tick(delta, global_position, interval)
		return
	if not alive():
		return
	_t += delta
	_quiet += delta
	var at := Vector3(global_position.x, _stand, global_position.z)
	var before := at
	if _due > 0.0:
		at = at.lerp(_told, minf(delta / _due, 1.0))
		_due -= delta
	elif _quiet < 0.7:
		at += _drift * delta
	_yaw = lerp_angle(_yaw, _told_yaw, 1.0 - exp(-delta * 10.0))
	_ap.speed_scale = _told_pace
	_stand = at.y
	_settle(Vector2(at.x, at.z))
	var far := Vector2(at.x - before.x, at.z - before.z).length()
	if state == WALK:
		step += far
		tread += far
	_debt += delta
	if _debt >= interval:
		_flush()


## A hit, on the host's word. This player's own were shown the moment they landed.
func show_hit(part: int, off: Vector3, dir: Vector3, big: bool, force: int, killed: bool, small: bool, gone: int, mine: bool) -> void:
	if state == OFF:
		return
	_flush()
	var at := part_position(part) + off
	if not mine:
		by_turret = small
		_bleed(at, dir, big, force, part)
		by_turret = false
		Sfx.play_at("flesh_hit", at, 8.0)
	var burst := killed and force == CANNON and part == Wounds.TORSO
	if burst:
		_burst_open(dir)
	elif killed and force == HEAVY and part == Wounds.TORSO:
		_spill(at, dir)
	var lost := gone & ~wounds.gone
	wounds.gone = gone
	_body.set_instance_shader_parameter("gone", gone)
	for p: int in Wounds.PARTS:
		if lost & (1 << p) and p != Wounds.TORSO and not (p in [Wounds.FOREARM_L, Wounds.FOREARM_R, Wounds.SHIN_L, Wounds.SHIN_R] and lost & (1 << (p - 1))):
			_lose(p, dir, big)
			if p == Wounds.HEAD:
				Sfx.play_at("head_burst", at, 8.0)
	if killed:
		wounds.dead = true
		_knock = Vector2(dir.x, dir.z) * [1.6 if big else 0.5, 4.5, 6.0][force]
		horde.gore.stain(global_position, randf_range(1.0, 1.7), 9.0)
		if gone & (1 << Wounds.HEAD) == 0:
			Sfx.play_at("zombie_death", at, 4.0, 0.1, voice())
