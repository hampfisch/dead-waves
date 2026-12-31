class_name Horde
extends Node3D
## Owns every zombie: spawning from the pool, steering, spacing, hits, dust and groans.

signal struck_player(damage: float, from: Vector3)
signal landed(killed: bool, head: bool)  ## a bullet hit a living zombie
signal killed(zombie: Zombie, head: bool, distance: float)

var gore: Gore
var paths: Paths
var rig: ZombieRig  ## the first model; its material and scraps serve the shared effects
var types := PackedStringArray()
var _rigs := {}  ## model name -> ZombieRig. Types may share a model, and then share its pool
var cost_ms := 0.0  ## time spent in the last frame, for the speed tests
var frozen := false
var _all: Array[Zombie] = []
signal caught_inside  ## one has climbed into the tank
var _live: Array[Zombie] = []  ## alive or falling
var _dead: Array[Zombie] = []
var _turn := 0
var _search := -1  ## running background task
var _asked: Array[Zombie] = []
var _asked_life: PackedInt32Array = []
var _ways: Array[PackedVector2Array] = []
var _tick := 0
var _goals := PackedVector3Array()  ## where each search leads
var _groan := 0.0
var _far_cry := 12.0
var _steps := 0.0  ## how many footsteps may still sound; refills all the time
var _ray := PhysicsRayQueryParameters3D.new()
var _dust: GPUParticles3D
var _game: Game
var humans: Array[Human] = [Human.new()]  ## whom they go for: the player here, and on a host the friends
var news: CrowdNews  ## set on a host: everything the others must hear about
var credit := 0  ## the friend whose hit is being worked out, 0 for this Mac's own
var _far: float
var tank: Tank
var buildings: Buildings
var turrets: Turrets
var _beat := 0.016  ## how long a frame takes lately
var _numbers := {}
var toughness := 1.0  ## health of new zombies, times their type's own. Set each wave


## A type's section of zombies.cfg as a plain table: asking the file itself hundreds of times a frame is slow.
func numbers(type: String) -> Dictionary:
	if type not in _numbers:
		var all := {}
		for key in Data.zombies.get_section_keys(type):
			all[key] = Data.zombies.get_value(type, key)
		_numbers[type] = all
	return _numbers[type]


func setup(game: Game) -> void:
	_game = game
	gore = game.gore
	paths = Paths.new(load("res://world/terrain/walk_grid.res"))
	types = Data.waves.get_section_keys("types")
	for t in types:
		var model: String = Data.zombies.get_value(t, "model")
		if not _rigs.has(model):
			_rigs[model] = ZombieRig.new(model)
	rig = _rigs.values()[0]
	var grain := NoiseTexture2D.new()
	grain.seamless = true
	grain.generate_mipmaps = true
	grain.noise = FastNoiseLite.new()
	(grain.noise as FastNoiseLite).fractal_octaves = 5
	for r: ZombieRig in _rigs.values():
		for p in r.people:
			p.material.set_shader_parameter("grain", grain)
	gore.setup(rig)
	_far = Data.zombies.get_value("dust", "visible_from")
	_dust = Gore.emitter(760, 3.6, Vector2(1.3, 3.0), 0.0, 0.0, Vector2(0.3, 1.7), 0.2, Color(0.93, 0.80, 0.63), 0.85)
	var m := (_dust.draw_pass_1 as QuadMesh).material as ShaderMaterial
	m.set_shader_parameter("fade_near", _far)
	add_child(_dust)
	for r: ZombieRig in _rigs.values():
		for i in int(Data.zombies.get_value("crowd", "most_alive")) + int(Data.zombies.get_value("crowd", "bodies")) + int(Data.zombies.get_value("crowd", "falling")):
			var z := Zombie.new()
			add_child(z)
			z.setup(self, r)
			z.slot = _all.size()
			_all.append(z)


func alive_count() -> int:
	var n := 0
	for z in _live:
		n += 1 if z.alive() else 0
	return n


## How many more could appear this moment. After a big blast many are still falling, and those cannot be used again yet.
func spare() -> int:
	return _all.size() - _live.size()


func spawn(at: Vector3, type := "shambler") -> Zombie:
	if alive_count() >= int(Data.zombies.get_value("crowd", "most_alive")):
		return null
	var model: ZombieRig = _rigs[Data.zombies.get_value(type, "model")]
	var z: Zombie = null
	for c in _all:
		if c.state == Zombie.OFF and c.rig == model:
			z = c
			break
	if not z:
		for c in _dead:
			if c.rig == model:
				z = c
				break
	if not z:
		return null
	_dead.erase(z)  # a body that sank this very frame is still listed, and would be cleaned up while walking
	z.human = _nearest_human(at)
	var to := z.human.at - at
	z.spawn(at, atan2(to.x, to.z), type)
	_live.append(z)
	return z


## A guest's side of spawn: the host has said which body it is.
func enter(z: Zombie, at: Vector3, yaw: float, type: String) -> void:
	_dead.erase(z)
	z.human = humans[0]
	z.spawn(at, yaw, type)
	if z not in _live:
		_live.append(z)


func _look_at_humans() -> void:
	var me := humans[0]
	me.at = _game.player.global_position
	me.eye = _game.player.camera.global_position
	me.alive = not _game.player.health.is_dead()


func _nearest_human(at: Vector3) -> Human:
	if humans.size() == 1:
		humans[0].at = _game.player.global_position
		return humans[0]
	var best: Human = null
	for h in humans:
		if h.alive and (not best or h.at.distance_squared_to(at) < best.at.distance_squared_to(at)):
			best = h
	return best if best else humans[0]


## A friend has gone: whoever was after them looks for somebody else.
func forget(h: Human) -> void:
	humans.erase(h)
	for z in _live:
		if z.human == h:
			z.human = humans[0]
			z.path.clear()


## Everybody goes for whatever is nearest: the player or a standing turret. On another floor the walk up the stairs counts.
func _choose(z: Zombie) -> void:
	if z.state == Zombie.ATTACK and (not z.quarry or z.quarry.up) and z.human.alive:
		return
	var at := z.global_position
	var before := z.quarry
	var home := buildings.at(at.x, at.z)
	var nearest := INF
	var whom := z.human
	for h in humans:
		if not h.alive and humans.size() > 1:
			continue
		var player := h.at
		var gap := Vector2(at.x - player.x, at.z - player.z).length()
		var house := buildings.at(player.x, player.z) if absf(at.y - player.y) > 1.0 else null
		if house:
			gap = buildings.walk_length(at, home, house, house._local(player), house.footing(player))
		gap *= 0.85 if not before and h == whom else 1.0  # a little loyal, so nobody dithers in the middle
		if gap < nearest:
			nearest = gap
			z.human = h
	z.quarry = null
	for t in turrets.up_now:
		var loyal := 0.85 if t == before else 1.0
		var p := t.node.position
		var d := Vector2(at.x - p.x, at.z - p.z).length() * loyal
		if d < nearest and t.house and absf(at.y - p.y) > 1.0:
			d = maxf(d, buildings.walk_length(at, home, t.house, t.local, t.foot) * loyal)
		if d < nearest:
			nearest = d
			z.quarry = t
	if z.quarry != before or z.human != whom:
		z.path.clear()
		z.measure()


## What a zombie is after, on the ground.
func goal_of(z: Zombie) -> Vector2:
	return Vector2(z.quarry.node.position.x, z.quarry.node.position.z) if z.quarry else z.human.flat()


func living() -> Array[Zombie]:
	return _live.filter(func(z: Zombie) -> bool: return z.alive())


func target_flat() -> Vector2:
	return Vector2(_game.player.global_position.x, _game.player.global_position.z)


## Sends `n` zombies in together from cover on one side. `side` is a compass angle in radians.
func send_group(type: String, n: int, side: float, width: float) -> void:
	var reach: Array = Data.zombies.get_value(type, "spawn_distance")
	_look_at_humans()
	var there := humans.filter(func(h: Human) -> bool: return h.alive)  # each group picks one of the players
	var at := find_cover(side, width, reach[0], reach[1], (there.pick_random() as Human).flat() if there.size() > 1 else target_flat())
	for i in n:
		var p := at
		for attempt in 12:
			var q := at + Vector2.from_angle(randf() * TAU) * randf_range(1.0, 7.0)
			if not paths.blocked(q.x, q.y) and (unseen(q) or attempt > 9):
				p = q
				break
		spawn(Vector3(p.x, 0, p.y), type)


## A place the player cannot see: behind ground or rock first, then outside the view, then far off.
func find_cover(side: float, width: float, near: float, far: float, c := target_flat()) -> Vector2:
	var outside := Vector2.INF
	var farthest := Vector2.INF
	for i in 90:
		if i == 60:  # nothing on that side, for example at the edge of the map
			width = TAU
		var a := side + randf_range(-0.5, 0.5) * width
		var p := c + Vector2(sin(a), -cos(a)) * randf_range(near, far)
		if paths.blocked(p.x, p.y) or maxf(absf(p.x), absf(p.y)) > Ground.EDGE or _too_close(p, near):
			continue
		if hidden(p):
			return p
		if outside == Vector2.INF and unseen(p):
			outside = p
		if farthest == Vector2.INF or p.distance_squared_to(c) > farthest.distance_squared_to(c):
			farthest = p
	if outside != Vector2.INF:
		return outside
	return farthest if farthest != Vector2.INF else c + Vector2(0, -near)


## Nobody appears beside one player because the other is far away.
func _too_close(p: Vector2, near: float) -> bool:
	for i in range(1, humans.size()):
		if humans[i].alive and humans[i].flat().distance_to(p) < near or humans[0].flat().distance_to(p) < near:
			return true
	return false


## True when ground or rock blocks everybody's view of a standing zombie here.
func hidden(p: Vector2) -> bool:
	return not _seen(Vector3(p.x, Ground.height(p.x, p.y) + 1.95, p.y), false)


## Whether anybody can see this point. With `looking`, only those who have it on screen count.
func _seen(at: Vector3, looking: bool, body := Vector3.INF) -> bool:
	_ray.collision_mask = 1
	_ray.to = at
	for h in humans:
		if looking and not (_game.player.camera.is_position_in_frustum(body) if h.peer == 0 else h.faces(body)):
			continue
		_ray.from = _game.player.camera.global_position if h.peer == 0 else h.eye
		if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
			return true
	return false


func unseen(p: Vector2) -> bool:
	var y := Ground.height(p.x, p.y)
	return not _seen(Vector3(p.x, y + 1.95, p.y), true, Vector3(p.x, y + 1.0, p.y))


## The same for a zombie, which may be upstairs.
func out_of_sight(z: Zombie) -> bool:
	return not _seen(z.global_position + Vector3.UP * 1.6, true, z.global_position + Vector3.UP)


## True where a zombie at height y cannot go.
func stops(x: float, z: float, y: float) -> bool:
	var b := buildings.at(x, z)
	return b.stops(x, z, y) if b else paths.blocked(x, z)


## No wall between a zombie and somebody it wants to hit.
func open_between(a: Vector3, b: Vector3) -> bool:
	if not buildings.at(a.x, a.z):
		return true
	_ray.from = a + Vector3.UP * 1.1
	_ray.collision_mask = 1
	_ray.to = b + Vector3.UP * 0.9
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## Puts a stuck zombie into cover nearer the player, but only while nobody is looking at it.
func move_closer(z: Zombie) -> bool:
	if not out_of_sight(z):
		return false
	var to := z.flat() - z.human.flat()
	var p := find_cover(atan2(to.x, -to.y), 2.5, 35.0, 90.0, z.human.flat())
	if not unseen(p):
		return false
	z.move_to(p)
	return true


## Somewhere open, `near` to `far` metres away. `spread` is half the arc in radians around `yaw`.
func spawn_around(near: float, far: float, yaw := 0.0, spread := PI, type := "shambler") -> Zombie:
	var c := _game.player.global_position
	for i in 30:
		var a := yaw + randf_range(-spread, spread)
		var p := c + Vector3(-sin(a), 0, -cos(a)) * randf_range(near, far)
		if not paths.blocked(p.x, p.z) and maxf(absf(p.x), absf(p.z)) < Ground.EDGE:
			return spawn(Vector3(p.x, 0, p.z), type)
	return null


func clear_all() -> void:
	for z in _all:
		z.retire()
		z.human = humans[0]
	if news:
		news.clear()
	_live.clear()
	_dead.clear()
	if tank:
		tank.boarders.clear()


func _process(delta: float) -> void:
	if frozen or not _game:
		return
	var began := Time.get_ticks_usec()
	_tick += 1
	_beat = lerpf(_beat, clampf(delta, 0.004, 0.034), 0.05)
	_look_at_humans()
	var guest := Coop.is_guest()  # the host's zombies are only shown here
	if not guest:
		_find_ways()
		if _tick % 3 == 0:
			_spread_out()
	var cam := _game.player.camera
	var eye := cam.global_position
	var zoom := 0.6 / tan(deg_to_rad(cam.fov) * 0.5)
	var puffs: float = Data.zombies.get_value("dust", "puffs_per_metre")
	var think_far: float = Data.zombies.get_value("crowd", "think_far")
	var think_scoped: float = Data.zombies.get_value("crowd", "think_scoped")
	var think_unseen: float = Data.zombies.get_value("crowd", "think_unseen")
	for i in range(_live.size() - 1, -1, -1):
		var z := _live[i]
		var p := z.global_position
		var d := eye.distance_to(p)
		var target := z.human.at
		var near := d  # to whichever player is closest: what a friend sees well must think as often as what is seen here
		for h in range(1, humans.size()):
			near = minf(near, humans[h].eye.distance_to(p))
		# animate at full rate only where it can be seen
		var interval := 0.0
		if d > 7.0:
			var apparent := d / zoom
			if not cam.is_position_in_frustum(p + Vector3.UP * 0.8):
				interval = 0.2
			elif apparent > 110.0:
				interval = 0.09
			elif apparent > 45.0:
				interval = 0.045
			elif apparent > 22.0:
				interval = 0.03
		# everyone has a turn of their own: a whole crowd moving its bones in one frame would be felt
		var think := true
		if interval > 0.0:
			var due := (_tick + z.slot) % maxi(roundi(interval / _beat), 1) == 0
			think = (_tick + z.slot) % maxi(roundi((think_unseen if interval >= 0.2 else think_far) / _beat), 1) == 0 or near < 45.0 and near < d
			interval = 0.0 if due else 1e6
		elif d > 25.0:  # large in the scope: every movement of the body shows, but gliding between two thoughts does not
			think = (_tick + z.slot) % maxi(roundi(think_scoped / _beat), 1) == 0
		if guest:
			z.mirror(delta, interval)
		elif tank and z.alive() and absf(p.x - tank.global_position.x) < 3.4 and absf(p.z - tank.global_position.z) < 3.4 and z.state != Zombie.BOARD and tank.runs_over(p):
			run_over(z)
		if z.state == Zombie.BOARD and not guest:
			z.climb_in(delta, interval)
			continue
		if z.state == Zombie.LADDER and not guest:
			z.climb_ladder(delta, interval, target)
			continue
		if not guest and turrets and z.alive() and ((i + _tick) % 8 == 0 or (z.quarry and not z.quarry.up)):
			_choose(z)
			target = z.human.at
		if guest:
			pass
		elif not think and near > 25.0 and not buildings.at(p.x, p.z) \
				and not (tank and absf(p.x - tank.global_position.x) < 14.0 and absf(p.z - tank.global_position.z) < 14.0) \
				and z.coast(delta, interval):
			pass  # far off: it glides on and thinks again in a moment
		elif z.quarry:
			z.tick(delta, z.quarry.node.position, interval)
		elif tank and tank.rides(z.human):  # they go for the nearest place to climb the tank; those with no room up there beat on it, and nobody dodges a charging one
			var side := tank.foothold(p) if tank.may_climb() else tank.nearest(p)
			z.tick(delta, Vector3(side.x, p.y if absf(p.y - target.y) < 2.6 else target.y, side.z), interval)
		else:
			z.tick(delta, target, interval)
		if z.tread > 0.75:
			z.tread = 0.0
			if d < 22.0 and _steps >= 1.0 and z.alive():
				_steps -= 1.0
				Sfx.play_at("zombie_step", p, -8.0, 0.12, 1.25 if z.type == "runner" else 1.0)
		if not z.screamed and d < 45.0 and z.type == "runner" and z.alive():
			z.screamed = true
			Sfx.play_at("runner_scream", p + Vector3.UP * 1.5, 7.0, 0.1)
		if z.state == Zombie.CORPSE:
			_live.remove_at(i)
			_dead.append(z)
		elif z.step > 1.0 / puffs:
			z.step = randf() * 0.4
			if d > _far * 0.5:
				_dust.emit_particle(Transform3D(Basis(), p + Vector3(randfn(0, 0.2), 0.3, randfn(0, 0.2))),
					_game.wind.velocity * randf_range(0.35, 0.55) + Vector3.UP * randf_range(0.25, 0.8), Color.WHITE, Color.WHITE, Gore.FLAGS)
	_tidy(delta)
	_groan -= delta
	if _groan <= 0.0:
		_groan = randf_range(0.7, 2.4) / (1.0 + _live.size() * 0.03)  # a big crowd is never quiet
		var z: Zombie = _live.pick_random() if _live else null
		if z and randf() < 0.5:  # the near ones talk most
			var other: Zombie = _live.pick_random()
			z = other if eye.distance_squared_to(other.global_position) < eye.distance_squared_to(z.global_position) else z
		if z and z.alive():
			var d := z.global_position.distance_to(eye)
			if d < 260.0:
				Sfx.play_at("zombie_near" if d < 16.0 else "zombie_groan", z.global_position + Vector3.UP * 1.5, 2.0, 0.12, z.voice())
	_steps = minf(_steps + delta * 9.0, 3.0)
	_far_cry -= delta
	if _far_cry <= 0.0:  # something out there, more often in the dark
		_far_cry = randf_range(14.0, 30.0) * lerpf(0.5, 1.0, _game.day.day)
		var a := randf() * TAU
		Sfx.play_at("zombie_far", eye + Vector3(cos(a), 0.0, sin(a)) * randf_range(120.0, 200.0), 4.0, 0.1)
	cost_ms = (Time.get_ticks_usec() - began) / 1000.0


## Path searches can take many milliseconds, so they run on another core, a few zombies at a time.
func _find_ways() -> void:
	if _search >= 0:
		if not WorkerThreadPool.is_task_completed(_search):
			return
		WorkerThreadPool.wait_for_task_completion(_search)
		_search = -1
		for i in _asked.size():
			var z := _asked[i]
			if z.alive() and z.life == _asked_life[i]:
				z.path = _ways[i]
				z.measure()
	buildings.settle()
	if _tick % 32 == 0:
		for b in buildings.all:
			if b.up_top:
				b.up_top.count(_live)
	_asked.clear()
	_asked_life.clear()
	var from := PackedVector3Array()
	_goals = PackedVector3Array()
	for z in _live:  # first those who have just changed their mind and know no way yet
		if _asked.size() >= 3:
			break
		if z.path.is_empty() and z.alive() and z.state < Zombie.BOARD:
			_asked.append(z)
			_asked_life.append(z.life)
			from.append(z.global_position)
			_goals.append(z.quarry.node.position if z.quarry else z.human.at)
	for n in mini(4 - _asked.size(), _live.size()):
		_turn = (_turn + 1) % _live.size()
		var z := _live[_turn]
		if z.alive() and z.state < Zombie.BOARD and z not in _asked:
			_asked.append(z)
			_asked_life.append(z.life)
			from.append(z.global_position)
			_goals.append(z.quarry.node.position if z.quarry else z.human.at)
	if from:
		_ways.resize(from.size())
		var who := PackedInt32Array()  # crawlers take no ladder, and whoever queues for one stays there
		for z in _asked:
			var house := buildings.at(z.global_position.x, z.global_position.z)
			who.append(RoofWay.CRAWLER if z.wounds.crawling else house.up_top.queue_of(z) if house and house.up_top else -1)
		_search = WorkerThreadPool.add_task(_search_ways.bind(from, _goals, who), true)


func _search_ways(from: PackedVector3Array, goals: PackedVector3Array, who: PackedInt32Array) -> void:
	for i in from.size():
		var to := goals[i]
		_ways[i] = buildings.route(paths, from[i], to, who[i])


func _exit_tree() -> void:
	if _search >= 0:
		WorkerThreadPool.wait_for_task_completion(_search)
	for r: ZombieRig in _rigs.values():
		r.template.free()


func _spread_out() -> void:
	var space: float = Data.zombies.get_value("crowd", "personal_space")
	var n := _live.size()
	# sorted from west to east, so each only has to look at the few right beside it
	var row := PackedVector3Array()
	var push := PackedVector2Array()
	push.resize(n)
	for i in n:
		var z := _live[i]
		if z.alive() and z.state < Zombie.BOARD:
			row.append(Vector3(z.global_position.x, z.global_position.z, i))
	row.sort()
	for a in row.size():
		var one := row[a]
		var i := int(one.z)
		for b in range(a + 1, row.size()):
			var two := row[b]
			if two.x - one.x >= space:
				break
			var d := Vector2(one.x - two.x, one.y - two.y)
			var j := int(two.z)
			if absf(d.y) < space and absf(_live[i].global_position.y - _live[j].global_position.y) < 1.5:
				var l := d.length()
				if l < space:
					var f := (d / l if l > 0.01 else Vector2.RIGHT.rotated(i)) * (space - l) * 2.2
					push[i] += f
					push[j] -= f
	for i in n:
		_live[i].push = push[i].limit_length(1.6)


func _tidy(_delta: float) -> void:
	for z in _dead:
		if z.state == Zombie.CORPSE:
			z._t += _delta
	var keep: int = Data.zombies.get_value("crowd", "bodies")
	for i in range(_dead.size() - 1, -1, -1):
		var z := _dead[i]
		if z.state == Zombie.OFF:
			_dead.remove_at(i)
		elif z.state == Zombie.SINKING:
			z.tick(_delta, Vector3.ZERO, 1.0)
		elif z._t > float(Data.zombies.get_value("crowd", "body_seconds")) or i < _dead.size() - keep:
			z.sink()


## First zombie a bullet from `a` to `b` meets: {collider, part, position, normal}, or {}.
func sweep(a: Vector3, b: Vector3, skip := []) -> Dictionary:
	var best := []
	var who: Zombie = null
	for z in _live:
		if not z.alive() or z in skip:
			continue
		var c := z.global_position + Vector3(0, 0.9, 0)
		if Geometry3D.get_closest_point_to_segment(c, a, b).distance_squared_to(c) > 2.6:
			continue
		var h := z.sweep(a, b)
		if h and (best.is_empty() or h[0] < best[0]):
			best = h
			who = z
	if not who:
		return {}
	return {"collider": who, "part": best[1], "position": best[2], "normal": (a - b).normalized()}


func hit(info: Dictionary, by := 0) -> Dictionary:
	var z: Zombie = info.collider
	if Coop.is_guest():  # shown at once, but what it did to the zombie the host works out
		Coop.report_hit(z, info)
		Sfx.play_at("flesh_hit", info.position, 8.0)
		z._bleed(info.position, (info.velocity as Vector3).normalized(), info.damage > 60.0, _force(info), info.part)
		return {"lost": -1, "killed": false}
	credit = by
	var r := _hit(info, z)
	credit = 0
	return r


func _landed(did_kill: bool, head: bool) -> void:
	if credit:
		Coop.credit_hit(credit, did_kill, head)
	else:
		landed.emit(did_kill, head)


func _killed(z: Zombie, head: bool, distance: float) -> void:
	if credit:
		Coop.credit_kill(credit, z, head, distance)
		_game.drops.consider(z)
	else:
		killed.emit(z, head, distance)


func _hit(info: Dictionary, z: Zombie) -> Dictionary:
	var living := z.alive()
	z.by_turret = info.get("by") != null and info.by.kind != "heavy"
	var r := z.take_hit(info.part, info.damage if not _game.cheats_menu.on.strong else 1e5, info.position, info.velocity.normalized(), _force(info))
	z.by_turret = false
	var again: bool = info.has("shot") and z.last_shot == info.shot  # another pellet of the same shell
	z.last_shot = info.get("shot", 0)
	if not again or r.lost == Wounds.HEAD:
		Sfx.play_at("head_burst" if r.lost == Wounds.HEAD else "flesh_hit", info.position, 8.0)
	var gun: Turrets.Turret = info.get("by")
	if gun:
		if living and r.killed:
			turrets.scored(gun)
			credit = gun.book.owner if gun.book else 0
	elif living and (r.killed or not again):  # one shell pays for one hit
		_landed(r.killed, info.part == Wounds.HEAD)
	if r.killed:
		_killed(z, info.part == Wounds.HEAD, info.get("distance", 0.0))
		gore.stain(z.global_position, randf_range(1.0, 1.7), 9.0)
		if r.lost != Wounds.HEAD:
			Sfx.play_at("zombie_death", info.position, 4.0, 0.1, z.voice())
	return r


## What tears it: the 20 mm turret, something as heavy as the .50 cal, or an ordinary bullet.
func _force(info: Dictionary) -> int:
	var gun: Turrets.Turret = info.get("by")
	if gun and gun.kind == "heavy":
		return Zombie.CANNON
	return Zombie.HEAVY if not info.get("ray", false) and info.damage >= gore._v("heavy_from") else Zombie.BULLET


## Caught by an exploding shell `d` metres away. Close ones lose limbs and fly. Returns true if it died.
func maul(z: Zombie, damage: float, at: Vector3, d: float, distance: float, reach := 0.0, throw := 0.0, by := 0) -> bool:
	if Coop.is_guest():
		Coop.report_maul(z, damage, at, d, distance, reach, throw)
		return false
	credit = by
	var dead := _maul(z, damage, at, d, distance, reach, throw)
	credit = 0
	return dead


func _maul(z: Zombie, damage: float, at: Vector3, d: float, distance: float, reach: float, throw: float) -> bool:
	var shell := reach <= 0.0
	reach = reach if reach > 0.0 else float(Data.tank.get_value("blast", "hurt_radius"))
	throw = throw if throw > 0.0 else float(Data.tank.get_value("blast", "throw_speed"))
	var away := z.global_position - at
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU)
	var close := clampf(1.0 - d / reach, 0.0, 1.0)
	var r := {"killed": false}
	var torn: bool = shell and damage >= z.wounds.health and d < float(Data.tank.get_value("blast", "tears_radius"))
	for part: int in [] if torn else [[Wounds.LEG_L, Wounds.SHIN_L].pick_random(), [Wounds.LEG_R, Wounds.SHIN_R].pick_random(), [Wounds.ARM_L, Wounds.FOREARM_L].pick_random(), [Wounds.ARM_R, Wounds.FOREARM_R].pick_random()]:
		if z.alive() and randf() < close * 0.85:
			r = z.take_hit(part, minf(damage, 60.0), z.part_position(part), away)
	if z.alive():
		r = z.take_hit(Wounds.TORSO, damage, z.part_position(Wounds.TORSO), away)
	_landed(r.killed, false)
	if r.killed:
		var speed := throw
		if torn:
			z.tear_apart(away * speed * randf_range(0.35, 0.95) * close + Vector3.UP * speed * randf_range(0.35, 0.9) * close, 1.5 + 3.5 * close)
			_killed(z, false, distance)
			Sfx.play_at("head_burst", z.global_position, 9.0)
			return true
		z.fling(away * speed * randf_range(0.25, 0.6) * close + Vector3.UP * maxf(1.8, speed * randf_range(0.65, 1.0) * close))
		_killed(z, false, distance)
		Sfx.play_at("flesh_hit", z.global_position, 8.0)
	return r.killed


## Under the tracks.
func run_over(z: Zombie) -> void:
	var at := z.global_position + Vector3.UP * 0.5
	var ahead := tank.run_over_dir()
	if randf() < 0.6:
		z.take_hit([Wounds.LEG_L, Wounds.LEG_R, Wounds.ARM_L, Wounds.ARM_R].pick_random(), 100.0, at, ahead)
	var r := z.take_hit(Wounds.TORSO, 9999.0, at, ahead) if z.alive() else {"killed": true}
	z.flatten()
	credit = tank.taken
	_landed(r.killed, false)
	_killed(z, false, 0.0)
	credit = 0
	gore.stain(z.global_position, randf_range(1.6, 2.4), 1.5)
	gore.spray(at, (ahead + Vector3.UP).normalized(), 3.0)
	gore.bits(at, (ahead + Vector3.UP * 0.6).normalized(), 9, 4.0)
	gore.throw(rig.innards[["Guts_0", "Guts_1"].pick_random()], z.who.material, Transform3D(Basis(), at), ahead * 2.0 + Vector3.UP * 1.5, Vector3.ONE, 0.03)
	Sfx.play_at("head_burst", at, 9.0)
	Sfx.play_at("flesh_hit", at, 6.0)


func attack_started(z: Zombie) -> void:
	Sfx.play_at("zombie_attack", z.global_position + Vector3.UP * 1.5, 5.0, 0.12, z.voice())


func player_struck(damage: float, from: Vector3, who: Human) -> void:
	if who.peer:
		Coop.strike(who.peer, damage, from)
	else:
		struck_player.emit(damage, from)


## The player cannot walk through a standing zombie.
func shove(at: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for z in _live:
		var d := at - z.global_position
		if absf(d.x) < 0.6 and absf(d.z) < 0.6 and absf(d.y) < 1.7 and z.alive() and not z.wounds.crawling:
			d.y = 0.0
			var l := d.length()
			if l < 0.6 and l > 0.01:
				out += d / l * (0.6 - l)
	return out
