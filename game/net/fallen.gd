class_name Fallen
extends Node
## Going down and being helped up in a game with a friend (user, 31 Dec 2026): whoever falls lies there for a while with a pistol.
## A friend beside them holds the use key to help them up. Nobody came: they are out until the next break. All down: the run is over.

var rules := Downed.new(Data.player)
var near: Friend  ## a fallen friend within reach, who could be helped
var _helped := 0.0  ## seconds this player still counts as being helped
var _said := 0.0
var _busy := false  ## the hands are helping, so no gun
var _gone := 0.0  ## seconds since being out, before looking on
var game: Game:
	get:
		return Coop.game


func _v(key: String) -> Variant:
	return Data.player.get_value("together", key)


func reset() -> void:
	rules = Downed.new(Data.player)
	near = null
	_helped = 0.0
	_gone = 0.0
	_let_go()
	if game:
		game.player.floored = false
		game.player.watching = null


func is_down() -> bool:
	return rules.state == Downed.DOWN


func is_out() -> bool:
	return rules.state == Downed.OUT


func being_helped() -> bool:
	return _helped > 0.0


## This player's health is gone.
func fall() -> void:
	if rules.state != Downed.UP:
		return
	_let_go()
	if game.tank.manned:
		game.tank._leave()
	rules.fall()
	game.player.fall_down()
	game.weapons.lie_down()


func rise(at: Vector3, share: float) -> void:
	rules.rise()
	_helped = 0.0
	_gone = 0.0
	var p := game.player
	p.watching = null
	p.get_up(share)
	if at != Vector3.INF:
		p.place(at, game.spawn_facing)
	game.weapons.get_up()
	p.hands_full = game.turrets.carrying or game.lamps.carrying
	game.back_in()


func _let_go() -> void:
	if _busy:
		_busy = false
		game.player.hands_full = game.turrets.carrying or game.lamps.carrying


## Everybody is down.
func give_up() -> void:
	rules.state = Downed.OUT
	game.player.floored = false
	game.player.watching = null
	near = null


func advance(delta: float) -> void:
	_helped -= delta
	if Coop.over:
		return
	var p := game.player
	if rules.advance(delta, being_helped()):
		p.floored = false
		game.back_in()
	if is_out():
		_gone += delta
		if game.waves.state == WaveLoop.BREAK:
			rise(Coop.place_of(multiplayer.get_unique_id()), 1.0)
		elif _gone > 2.0:
			p.watching = _somebody_up()
	_mind_friend(delta)


func _somebody_up() -> Friend:
	for f: Friend in Coop.friends.values():
		if f.human.alive:
			return f
	return null


func _mind_friend(delta: float) -> void:
	near = null
	var p := game.player
	if rules.state == Downed.UP and game.playing and not p.vehicle and not p.climbing() and (_busy or not p.hands_full):
		var best: float = _v("help_reach")
		for f: Friend in Coop.friends.values():
			var gap := f.global_position - p.global_position
			if f.is_(Coop.DOWN) and absf(gap.y) < 1.4 and Vector2(gap.x, gap.z).length() < best:
				best = Vector2(gap.x, gap.z).length()
				near = f
	var work := near != null and Input.is_action_pressed("interact")
	if work and not _busy:
		_busy = true
		_said = 0.0
		p.hands_full = true
		Sfx.play("mag_out", -4.0)
	elif not work:
		_let_go()
	if work:
		_said -= delta
		if _said <= 0.0:
			_said = 0.2
			_help.rpc_id(near.human.peer)
	if rules.lift(delta, work):
		_up.rpc_id(near.human.peer)
		_let_go()
		Sfx.play("buy", -4.0)


@rpc("any_peer", "call_remote", "reliable", 2)
func _help() -> void:
	if Coop.on() and multiplayer.get_remote_sender_id() in Coop.friends and is_down():
		_helped = 0.7


@rpc("any_peer", "call_remote", "reliable", 2)
func _up() -> void:
	if Coop.on() and multiplayer.get_remote_sender_id() in Coop.friends and is_down():
		rise(Vector3.INF, _v("up_with"))
