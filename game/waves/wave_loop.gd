class_name WaveLoop
extends Node
## Runs the waves: countdown, sending groups in from cover, hurrying stragglers, ending the run.

enum {IDLE, BREAK, FIGHT, OVER}

var state := IDLE
var wave := 0
var clock := 0.0
var plan := WavePlan.new(Data.waves)
var score := Score.new(Data.score)
var tested := false  ## debug keys were used, so this run sets no records
var _queue := []
var _rng := RandomNumberGenerator.new()
var _game: Game
var _watch := {}  ## zombie -> Watch
var _check := 0.0


## What a zombie has managed lately, to tell a stuck one from a slow one.
class Watch:
	var life := -1
	var closest := 0.0
	var at := Vector2.ZERO
	var player_at := Vector2.ZERO
	var still := 0.0  ## seconds since it last covered some ground
	var lost := 0.0  ## seconds since it last got closer
	var moved := false


func setup(game: Game) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.trim_prefix("--").get_slice("=", 0) in ["playtest", "wavetest", "bench", "shots", "waveshots"]:
			score = Score.new(Data.score, "user://test_best.cfg")  # tests never touch the real records
	_game = game
	game.horde.killed.connect(_on_killed)


func reset() -> void:
	state = IDLE
	wave = 0
	tested = false
	_queue.clear()
	_watch.clear()
	score.reset()


func begin() -> void:
	if state == IDLE:
		_rest(float(Data.waves.get_value("timing", "first_countdown")))


func over() -> void:
	state = OVER
	_save()


## Debug: jump straight to a wave.
func skip_to(n: int) -> void:
	tested = true
	_game.horde.clear_all()
	_queue.clear()
	wave = maxi(n, 1) - 1
	_rest(2.0)


## The number to show: the coming wave during a countdown.
func shown() -> int:
	return maxi(1, wave + 1 if state == BREAK else wave)


func left() -> int:
	var n := _game.horde.alive_count()
	for g: Array in _queue:
		n += g[1]
	return n


func _rest(seconds: float) -> void:
	state = BREAK
	clock = seconds
	var s := _game.rifle.state
	_game.crates.restock(plan, wave + 1, s.magazine + s.reserve)


func _start() -> void:
	wave += 1
	state = FIGHT
	clock = 0.0
	_watch.clear()
	_queue = plan.groups(wave, _rng)


func _save() -> void:
	if not tested:
		score.record(wave)


func _process(delta: float) -> void:
	if state == BREAK:
		clock -= delta
		if clock <= 0.0:
			_start()
	elif state == FIGHT:
		clock -= delta
		_check += delta
		if _check >= 0.5:
			_free_stuck(_check)
			_check = 0.0
		var alive := _game.horde.alive_count()
		if _queue:
			var room: int = int(Data.zombies.get_value("crowd", "most_alive")) - alive
			if clock <= 0.0 and room >= mini(_queue[0][1], 6):
				_send(room)
			elif alive == 0:
				clock = minf(clock, 1.0)  # no waiting around with nobody to shoot
		elif alive == 0:
			_save()
			_rest(Data.waves.get_value("timing", "countdown"))
		elif alive <= int(Data.waves.get_value("stragglers", "few")):
			for z in _game.horde.living():
				z.hurry = Data.waves.get_value("stragglers", "hurry")


func _send(room: int) -> void:
	var g: Array = _queue[0]
	var n := mini(g[1], room)
	g[1] -= n
	if g[1] <= 0:
		_queue.pop_front()
	clock = plan.gap(wave)
	var side := deg_to_rad(plan.direction(wave, _rng))
	_game.horde.send_group(g[0], n, side, deg_to_rad(30.0))


func _rule(key: String) -> float:
	return Data.waves.get_value("stragglers", key)


## No zombie may hold up a wave: one that makes no headway is respawned nearer once, then dies on its own.
func _free_stuck(delta: float) -> void:
	var player := _game.horde.target_flat()
	for z in _game.horde.living():
		var at := z.flat()
		var gap := at.distance_to(player)
		var w: Watch = _watch.get_or_add(z, Watch.new())
		if w.life != z.life:
			w.moved = false
			_note(w, z, at, player, gap)
			continue
		if z.state == Zombie.ATTACK:
			w.still = 0.0
			w.lost = 0.0
			continue
		# next to the player it may just be waiting its turn, so be patient
		var passed := delta * (0.5 if gap < 12.0 else 1.0)
		w.still += passed
		w.lost += passed
		if at.distance_to(w.at) > 5.0:
			w.at = at
			w.still = 0.0
			if player.distance_to(w.player_at) > 8.0:  # chasing somebody who runs is not being lost
				w.player_at = player
				w.closest = gap
				w.lost = 0.0
		if gap < w.closest - 2.0:
			w.closest = gap
			w.lost = 0.0
		if w.still > _rule("give_up_seconds") or w.lost > _rule("lost_give_up_seconds"):
			z.collapse()
		elif not w.moved and gap > 12.0 and (w.still > _rule("stuck_seconds") or w.lost > _rule("lost_seconds")) and _game.horde.move_closer(z):
			_note(w, z, z.flat(), player, z.flat().distance_to(player))
			w.moved = true


func _note(w: Watch, z: Zombie, at: Vector2, player: Vector2, gap: float) -> void:
	w.life = z.life
	w.at = at
	w.player_at = player
	w.closest = gap
	w.still = 0.0
	w.lost = 0.0


func _on_killed(z: Zombie, head: bool, distance: float) -> void:
	if state == FIGHT or state == BREAK:
		score.kill(z.type, head, distance)
