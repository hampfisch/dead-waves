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
var _live: Array[Zombie] = []  ## alive or falling
var _dead: Array[Zombie] = []
var _turn := 0
var _search := -1  ## running background task
var _asked: Array[Zombie] = []
var _asked_life: PackedInt32Array = []
var _ways: Array[PackedVector2Array] = []
var _tick := 0
var _groan := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _dust: GPUParticles3D
var _game: Game
var _far: float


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
		r.material.set_shader_parameter("grain", grain)
	gore.setup(rig)
	_far = Data.zombies.get_value("dust", "visible_from")
	_dust = Gore.emitter(760, 3.6, Vector2(1.3, 3.0), 0.0, 0.0, Vector2(0.3, 1.7), 0.2, Color(0.93, 0.80, 0.63), 0.85)
	var m := (_dust.draw_pass_1 as QuadMesh).material as ShaderMaterial
	m.set_shader_parameter("fade_near", _far)
	add_child(_dust)
	for r: ZombieRig in _rigs.values():
		for i in int(Data.zombies.get_value("crowd", "most_alive")) + int(Data.zombies.get_value("crowd", "bodies")):
			var z := Zombie.new()
			add_child(z)
			z.setup(self, r)
			_all.append(z)


func alive_count() -> int:
	var n := 0
	for z in _live:
		n += 1 if z.alive() else 0
	return n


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
	var to := _game.player.global_position - at
	z.spawn(at, atan2(to.x, to.z), type)
	_live.append(z)
	return z


func living() -> Array[Zombie]:
	return _live.filter(func(z: Zombie) -> bool: return z.alive())


func target_flat() -> Vector2:
	return Vector2(_game.player.global_position.x, _game.player.global_position.z)


## Sends `n` zombies in together from cover on one side. `side` is a compass angle in radians.
func send_group(type: String, n: int, side: float, width: float) -> void:
	var reach: Array = Data.zombies.get_value(type, "spawn_distance")
	var at := find_cover(side, width, reach[0], reach[1])
	for i in n:
		var p := at
		for attempt in 12:
			var q := at + Vector2.from_angle(randf() * TAU) * randf_range(1.0, 7.0)
			if not paths.blocked(q.x, q.y) and (unseen(q) or attempt > 9):
				p = q
				break
		spawn(Vector3(p.x, 0, p.y), type)


## A place the player cannot see: behind ground or rock first, then outside the view, then far off.
func find_cover(side: float, width: float, near: float, far: float) -> Vector2:
	var c := target_flat()
	var outside := Vector2.INF
	var farthest := Vector2.INF
	for i in 90:
		if i == 60:  # nothing on that side, for example at the edge of the map
			width = TAU
		var a := side + randf_range(-0.5, 0.5) * width
		var p := c + Vector2(sin(a), -cos(a)) * randf_range(near, far)
		if paths.blocked(p.x, p.y) or maxf(absf(p.x), absf(p.y)) > 405.0:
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


## True when ground or rock blocks the view of a standing zombie here.
func hidden(p: Vector2) -> bool:
	_ray.from = _game.player.camera.global_position
	_ray.collision_mask = 1
	_ray.to = Vector3(p.x, Ground.height(p.x, p.y) + 1.95, p.y)
	return not get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


func unseen(p: Vector2) -> bool:
	return hidden(p) or not _game.player.camera.is_position_in_frustum(Vector3(p.x, Ground.height(p.x, p.y) + 1.0, p.y))


## Puts a stuck zombie into cover nearer the player, but only while nobody is looking at it.
func move_closer(z: Zombie) -> bool:
	if not unseen(z.flat()):
		return false
	var to := z.flat() - target_flat()
	var p := find_cover(atan2(to.x, -to.y), 2.5, 35.0, 90.0)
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
		if not paths.blocked(p.x, p.z) and maxf(absf(p.x), absf(p.z)) < 420.0:
			return spawn(Vector3(p.x, 0, p.z), type)
	return null


func clear_all() -> void:
	for z in _all:
		z.retire()
	_live.clear()
	_dead.clear()


func _process(delta: float) -> void:
	if frozen or not _game:
		return
	var began := Time.get_ticks_usec()
	_tick += 1
	_find_ways()
	if _tick % 3 == 0:
		_spread_out()
	var cam := _game.player.camera
	var eye := cam.global_position
	var target := _game.player.global_position
	var zoom := 0.6 / tan(deg_to_rad(cam.fov) * 0.5)
	for i in range(_live.size() - 1, -1, -1):
		var z := _live[i]
		var p := z.global_position
		var d := eye.distance_to(p)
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
		z.tick(delta, target, interval)
		if z.state == Zombie.CORPSE:
			_live.remove_at(i)
			_dead.append(z)
		elif z.step > 1.0 / float(Data.zombies.get_value("dust", "puffs_per_metre")):
			z.step = randf() * 0.4
			if d > _far * 0.5:
				_dust.emit_particle(Transform3D(Basis(), p + Vector3(randfn(0, 0.2), 0.3, randfn(0, 0.2))),
					_game.wind.velocity * randf_range(0.35, 0.55) + Vector3.UP * randf_range(0.25, 0.8), Color.WHITE, Color.WHITE, Gore.FLAGS)
	_tidy(delta)
	_groan -= delta
	if _groan <= 0.0:
		_groan = randf_range(0.7, 2.4)
		var z: Zombie = _live.pick_random() if _live else null
		if z and z.alive() and z.global_position.distance_to(eye) < 260.0:
			Sfx.play_at("zombie_groan", z.global_position + Vector3.UP * 1.5, 2.0, 0.12, z.voice())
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
	_asked.clear()
	_asked_life.clear()
	var from := PackedVector2Array()
	for n in mini(4, _live.size()):
		_turn = (_turn + 1) % _live.size()
		var z := _live[_turn]
		if z.alive():
			_asked.append(z)
			_asked_life.append(z.life)
			from.append(z.flat())
	if from:
		var to := Vector2(_game.player.global_position.x, _game.player.global_position.z)
		_ways.resize(from.size())
		_search = WorkerThreadPool.add_task(_search_ways.bind(from, to), true)


func _search_ways(from: PackedVector2Array, to: Vector2) -> void:
	for i in from.size():
		_ways[i] = paths.find(from[i], to)


func _exit_tree() -> void:
	if _search >= 0:
		WorkerThreadPool.wait_for_task_completion(_search)
	for r: ZombieRig in _rigs.values():
		r.template.free()


func _spread_out() -> void:
	var space: float = Data.zombies.get_value("crowd", "personal_space")
	var n := _live.size()
	var at := PackedVector2Array()
	var push := PackedVector2Array()
	at.resize(n)
	push.resize(n)
	for i in n:
		at[i] = _live[i].flat()
	for i in n:
		if not _live[i].alive():
			continue
		for j in range(i + 1, n):
			var d := at[i] - at[j]
			if absf(d.x) < space and absf(d.y) < space and _live[j].alive():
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


func hit(info: Dictionary) -> Dictionary:
	var z: Zombie = info.collider
	var living := z.alive()
	var r := z.take_hit(info.part, info.damage, info.position, info.velocity.normalized())
	Sfx.play_at("head_burst" if r.lost == Wounds.HEAD else "flesh_hit", info.position, 8.0)
	if living:
		landed.emit(r.killed, info.part == Wounds.HEAD)
	if r.killed:
		killed.emit(z, info.part == Wounds.HEAD, info.get("distance", 0.0))
		gore.stain(z.global_position, randf_range(1.0, 1.7), 9.0)
		if r.lost != Wounds.HEAD:
			Sfx.play_at("zombie_death", info.position, 4.0, 0.1, z.voice())
	return r


func attack_started(z: Zombie) -> void:
	Sfx.play_at("zombie_attack", z.global_position + Vector3.UP * 1.5, 5.0, 0.12, z.voice())


func player_struck(damage: float, from: Vector3) -> void:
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
