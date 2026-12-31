class_name WaveLoop
extends Node
## Runs the waves: countdown, sending groups in from cover, hurrying stragglers, ending the run.

signal cleared
signal coming(wave: int)  ## a new level is announced and the break before it begins

enum {IDLE, BREAK, FIGHT, OVER}

var state := IDLE
var wave := 0
var clock := 0.0
var plan := WavePlan.new(Data.waves)
var score := Score.new(Data.score)
var wallet := Wallet.new(Data.economy)
var tested := false  ## debug keys were used, so this run sets no records
var held := false  ## god mode: nobody new comes and no wave starts
var _queue := []
var time_left := 0.0  ## seconds until the last zombie of the wave must be out
var _rush := 0  ## zombies due right now: the opening rush, later a small lot at a time
var _full := false  ## the map has been at its limit in this wave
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
	if Game.is_test():
		score = Score.new(Data.score, "user://test_best.cfg")  # tests never touch the real records
	_game = game
	game.horde.killed.connect(_on_killed)
	game.horde.landed.connect(wallet.hit)


func reset() -> void:
	state = IDLE
	wave = 0
	tested = false
	_queue.clear()
	_watch.clear()
	score.reset()
	wallet.reset()
	_game.horde.toughness = 1.0


func begin() -> void:
	if state == IDLE and not Coop.is_guest():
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


## God mode: the run goes on after a death.
func go_on() -> void:
	if state == OVER:
		if left() > 0:
			state = FIGHT
		else:
			_rest(3.0)


## God mode: nobody else is coming in this wave.
func drop_queue() -> void:
	_queue.clear()


## The number to show: the coming wave during a countdown.
func shown() -> int:
	return maxi(1, wave + 1 if state == BREAK else wave)


func left() -> int:
	return _game.horde.alive_count() + left_queued()


func left_queued() -> int:
	var n := 0
	for g: Array in _queue:
		n += g[1]
	return n


func _rest(seconds: float) -> void:
	state = BREAK
	clock = seconds
	_game.crates.restock(plan, wave + 1, _game.weapons.rounds())
	coming.emit(wave + 1)


func _start() -> void:
	wave += 1
	state = FIGHT
	clock = 0.0
	_watch.clear()
	_game.horde.toughness = plan.toughness(wave)
	_queue = plan.groups(wave, _rng)
	_rush = plan.opening(wave)
	_full = false
	time_left = plan.release_within(wave)
	clock = plan.trickle(left_queued() - _rush, time_left)[1]


func _save() -> void:
	if not tested:
		score.record(wave)


## On a guest's Mac: how far the host's waves are.
func hear(its_state: int, its_wave: int, its_clock: float, queued: int) -> void:
	var before := state
	state = its_state
	wave = its_wave
	clock = its_clock
	_queue = [["", queued]] if queued > 0 else []
	if state == BREAK and before != BREAK:
		if wave > 0:
			cleared.emit()
		_game.crates.restock(plan, wave + 1, _game.weapons.rounds())
		coming.emit(wave + 1)


func _process(delta: float) -> void:
	if Coop.is_guest():
		clock = maxf(clock - delta, 0.0) if state == BREAK else clock
		return
	if held or _game.horde.frozen:
		return
	if state == BREAK:
		clock -= delta
		if clock <= 0.0:
			_start()
	elif state == FIGHT:
		clock -= delta
		time_left -= delta
		_check += delta
		if _check >= 0.5:
			_free_stuck(_check)
			_check = 0.0
		var alive := _game.horde.alive_count()
		if _queue:
			var room: int = int(Data.zombies.get_value("crowd", "most_alive")) - alive
			_full = _full or room <= 0  # once the map has been full, everybody who dies is replaced at once (user, 28 Dec 2026)
			if time_left <= 0.0:
				_rush = left_queued()
			if room > 0 and (_rush > 0 or _full):  # one group each frame, every one from its own direction
				_rush = maxi(_rush - _send(room if _full else mini(room, _rush)), 0)
			elif clock <= 0.0 and _rush <= 0:
				var lot := plan.trickle(left_queued(), time_left)
				_rush = lot[0]
				clock = lot[1]
			elif alive == 0:
				clock = minf(clock, 1.0)  # no waiting around with nobody to shoot
		elif alive == 0:
			_save()
			cleared.emit()
			_rest(Data.waves.get_value("timing", "countdown"))
		elif alive <= int(Data.waves.get_value("stragglers", "few")):
			for z in _game.horde.living():
				z.hurry = Data.waves.get_value("stragglers", "hurry")


## Sends in what fits of the next group. Returns how many came.
func _send(room: int) -> int:
	var g: Array = _queue[0]
	var n := mini(mini(g[1], room), _game.horde.spare())
	if n <= 0:
		return 0
	g[1] -= n
	if g[1] <= 0:
		_queue.pop_front()
	_game.horde.send_group(g[0], n, deg_to_rad(plan.direction(wave, _rng)), deg_to_rad(30.0))
	return n


func _rule(key: String) -> float:
	return Data.waves.get_value("stragglers", key)


## No zombie may hold up a wave: one that makes no headway is respawned nearer once, then dies on its own.
func _free_stuck(delta: float) -> void:
	for z in _game.horde.living():
		var at := z.flat()
		var player := _game.horde.goal_of(z)  # or the turret it is after
		var gap := z.way_left(player)  # upstairs and downstairs count
		var w: Watch = _watch.get_or_add(z, Watch.new())
		if w.life != z.life:
			w.moved = false
			_note(w, z, at, player, gap)
			continue
		if z.queuing:  # its turn on the ladder comes; `lost` still counts
			z.queuing = false
			w.still = 0.0
		if z.harmed or z.state >= Zombie.BOARD:  # doing damage, or busy climbing the tank and opening its hatch, or on a ladder
			z.harmed = false
			w.still = 0.0
			w.lost = 0.0
			continue
		w.still += delta
		w.lost += delta
		if at.distance_to(w.at) > _rule("same_spot_metres"):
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
		elif not w.moved and (w.still > _rule("stuck_seconds") or w.lost > _rule("lost_seconds")) and _game.horde.move_closer(z):
			_note(w, z, z.flat(), player, z.way_left(player))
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
