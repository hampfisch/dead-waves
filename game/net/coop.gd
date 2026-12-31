extends Node
## Two players in one game (user, 31 Dec 2026). The host's Mac runs the zombies and the waves. A guest's Mac shows them, and does
## its own walking, aiming and shooting, so that feels the same as alone; it tells the host whom it hit.
## Two ways to meet: a room code through the relay (`RelayPeer`, `data/online.cfg`), or both copies on this Mac (`--here`, or no relay set).

signal changed  ## somebody came or went: the page in the menu looks again
signal began  ## a run starts, on every Mac
signal ended(words: String)  ## the connection is gone
signal all_down  ## nobody is left standing

enum {ALONE, HOST, GUEST}
const PORT := 24815
const HERE := "127.0.0.1"  ## only this Mac can connect, nobody else in the house or outside
const SPEAKS := 3  ## raise it whenever the messages below change
const MOST := 2  ## players. The messages already carry any number
const STATE_HZ := 20.0
const PLACES_HZ := 15.0

enum {SPRINT = 1, AIM = 2, RELOAD = 4, CLIMB = 8, DEAD = 16, GROUND = 32, HANDS_FULL = 64, DOWN = 128, RIDES = 256}  ## DEAD and DOWN: waits for help. DEAD alone: out

var role := ALONE
var running := false
var words := ""  ## what the menu says about it
var game: Game
var friends := {}  ## connection number -> Friend
var order := PackedInt32Array()  ## everybody in this run, the host first
var sent := 0  ## bytes, for the tests
var _state_t := 0.0
var _places_t := 0.0
var _round := 0
var _waves_t := 0.0
var _waves_said := []
var things := SharedThings.new()  ## turrets, barriers, lamps, the tank
var fallen := Fallen.new()  ## going down and being helped up
var trying := false  ## the connection broke off, and this Mac tries to get back in
var _back_code := ""
var _back_t := 0.0  ## until the next try
var _back_left := 0.0  ## until it gives up
var _kept := {}  ## what this player had when the connection broke off
var _run := 0  ## number of the run under way, 0 for none
var _ticket := randi_range(1, 2000000000)  ## by which the host knows somebody who comes back
var _tickets := {}  ## connection number -> ticket
var code := ""  ## of the room this Mac hosts
var _line: RelayPeer  ## when the relay is in between
var _relay_at := ""
var _relay_port := 0
var over := false  ## everybody is down, the run has ended


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	things.name = "Things"
	add_child(things)
	fallen.name = "Fallen"
	add_child(fallen)
	multiplayer.peer_disconnected.connect(_left)
	multiplayer.connected_to_server.connect(func() -> void: _hello.rpc_id(1, SPEAKS, _version(), _ticket, int(_kept.get("run", 0))))
	multiplayer.connection_failed.connect(_lost)
	multiplayer.server_disconnected.connect(_lost)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):  # tests: 127.0.0.1:24816
			_relay_at = arg.get_slice("=", 1).get_slice(":", 0)
			_relay_port = int(arg.get_slice(":", 1))


## Where the relay is, or "" when both copies run on this Mac.
func relay() -> String:
	if "--here" in OS.get_cmdline_user_args():
		return ""
	return _relay_at if _relay_at else String(Data.online.get_value("relay", "address"))


func _relay_peer(hosting: bool, room := "") -> bool:
	var peer := RelayPeer.new()
	if peer.open(relay(), _relay_port if _relay_port else int(Data.online.get_value("relay", "port")), hosting, room) != OK:
		words = "Could not connect. Are you online?"
		changed.emit()
		return false
	_line = peer
	multiplayer.multiplayer_peer = peer
	role = HOST if hosting else GUEST
	return true


## The connection is gone, not by this player's wish.
func _lost() -> void:
	if role == HOST and _run and not over:  # goes on alone rather than losing everything
		var was_down := not fallen.rules.state == Downed.UP
		for id: int in friends.keys():
			_drop(id)
		running = false
		role = ALONE
		code = ""
		_line = null
		_run = 0
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		game.horde.news = null
		game.waves.plan.players = 1
		if was_down:
			fallen.rise(Vector3.INF, 0.5)
		game.hud.announce("The connection was lost. You play on alone")
		changed.emit()
		return
	if role == GUEST and running and not over and not (_line and _line.why):
		_back_code = _line.code if _line else ""
		_kept = _keep()
		trying = true
		_back_left = 45.0
		_back_t = 1.0
		leave("The connection was lost. Trying to get back in...")
		return
	if trying:
		var no := _line.why if _line else ""
		if no.begins_with("There is no game"):
			no = "The host has left."
		if no:
			stop()
			words = no
			changed.emit()
		else:
			leave("The connection was lost. Trying to get back in...")
			_back_t = 2.0
		return
	if not _line:
		leave("Nobody is hosting on this Mac yet." if friends.is_empty() else "The host has left.")
	elif _line.why:
		leave(_line.why)
	elif not _line.reached:
		leave("Cannot reach the server. Are you online?")
	elif role == HOST:
		leave("The connection was lost.")
	else:
		leave("The host has left, or the connection was lost.")


## This player gives up, or wants to be alone.
func stop() -> void:
	trying = false
	_kept = {}
	leave()


func _try_again(delta: float) -> void:
	_back_left -= delta
	_back_t -= delta
	if role != ALONE:
		if _back_t < -9.0:  # no answer: hang up and ask again
			leave("The connection was lost. Trying to get back in...")
			_back_t = 0.5
		return
	if _back_left <= 0.0:
		stop()
		words = "Could not get back in. Is your friend still there?"
		changed.emit()
	elif _back_t <= 0.0:
		_back_t = 2.0
		join(_back_code)
		words = "The connection was lost. Trying to get back in..."
		changed.emit()


## Money, guns and all that, so that coming back is no new beginning.
func _keep() -> Dictionary:
	var w := game.weapons
	w.get_up()
	game.rifle._stash[game.rifle.gun] = game.rifle.state
	var rounds := {}
	for id in w.guns:
		var s: GunState = game.rifle._stash.get(id)
		if s:
			rounds[id] = [s.magazine, s.reserve]
	var s := game.waves.score
	var t := game.turrets
	return {"run": _run, "money": game.waves.wallet.money, "earned": game.waves.wallet.earned, "guns": w.guns.duplicate(), "slot": w.slot, "rounds": rounds,
		"perks": Perks.owned.duplicate(), "bought": t.bought.duplicate(), "score": [s.points, s.kills, s.headshots, s.longest],
		"turret": [t._kind, t._carried_health, t._carried_book.number] if t.carrying else [], "lamp": game.lamps.carrying}


func _give_back() -> void:
	var k := _kept
	_kept = {}
	game.waves.wallet.money = k.money
	game.waves.wallet.earned = k.earned
	for id: String in k.perks:
		game.perks.give(id)
	var w := game.weapons
	w.guns = k.guns
	w.slot = k.slot
	for id: String in k.rounds:
		game.rifle.forget(id)
		game.rifle.hold(id)
		game.rifle.state.magazine = k.rounds[id][0]
		game.rifle.state.reserve = k.rounds[id][1]
	game.rifle.hold(w.held)
	game.turrets.bought = k.bought
	var s := game.waves.score
	s.points = k.score[0]
	s.kills = k.score[1]
	s.headshots = k.score[2]
	s.longest = k.score[3]
	if k.turret:
		game.turrets.hold_again(k.turret[0], k.turret[1], k.turret[2])
	elif k.lamp:
		game.lamps._take()


## A run with a friend is under way.
func on() -> bool:
	return running


func is_host() -> bool:
	return running and role == HOST


func is_guest() -> bool:
	return running and role == GUEST


func _version() -> String:
	return ProjectSettings.get_setting("application/config/version")


func host() -> bool:
	leave()
	if relay():
		if not _relay_peer(true):
			return false
		_line.room_open.connect(func(room: String) -> void:
			code = room
			words = "Tell your friend this code"
			changed.emit())
		words = "Opening a room..."
		changed.emit()
		return true
	var peer := ENetMultiplayerPeer.new()
	peer.set_bind_ip(HERE)
	if peer.create_server(PORT, MOST - 1) != OK:
		words = "Somebody is hosting on this Mac already. Join them instead."
		changed.emit()
		return false
	multiplayer.multiplayer_peer = peer
	role = HOST
	words = "Waiting for your friend..."
	changed.emit()
	return true


func join(room := "") -> void:
	leave()
	if relay():
		room = clean(room)
		if room.length() != 5:
			words = "A code has five letters."
		elif _relay_peer(false, room):
			words = "Looking for the game..."
		changed.emit()
		return
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(HERE, PORT) != OK:
		words = "Could not connect."
		changed.emit()
		return
	multiplayer.multiplayer_peer = peer
	role = GUEST
	words = "Looking for the host..."
	changed.emit()


## However somebody types a code: small letters, spaces, a dash.
static func clean(room: String) -> String:
	var out := ""
	for c in room.to_upper():
		if c >= "A" and c <= "Z":
			out += c
	return out


## Back to playing alone. With words when that was not this player's own wish.
func leave(why := "") -> void:
	var was := running
	var before := role
	running = false
	role = ALONE
	code = ""
	_line = null
	_run = 0
	_tickets.clear()
	fallen.reset()
	things.reset()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer or multiplayer.multiplayer_peer is RelayPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	for id: int in friends:
		friends[id].queue_free()
	friends.clear()
	if game:
		game.horde.news = null
		game.horde.humans.resize(1)
		game.waves.plan.players = 1
	words = why
	if before != ALONE:
		changed.emit()
	if was:
		game.restart()
		ended.emit(why)


func _add(id: int) -> void:
	if id in friends:
		return
	var f := Friend.new()
	game.add_child(f)
	f.setup(game, id)
	friends[id] = f
	# stands before the camera behind the menu: that also draws every part of them once before it matters
	var ahead := game.player.global_position - Basis(Vector3.UP, game.player.yaw).z * 3.2
	ahead.y = Ground.height(ahead.x, ahead.z)
	f.put(ahead, game.player.yaw + PI)


func _left(id: int) -> void:
	if role != HOST or id not in friends:
		return
	var name_: String = friends[id].title
	_drop(id)
	if running:
		game.hud.announce("%s has left" % name_)
	if running and friends.is_empty():  # goes on alone, as an ordinary run that keeps no record, until they come back
		if fallen.rules.state != Downed.UP and not over:  # nobody is left to help
			fallen.rise(Vector3.INF, 0.5)
		running = false
		game.horde.news = null
	words = "Your friend has left. They can join again" if code else "Your friend has left. Waiting for them..."
	changed.emit()


## A friend's soldier, turrets and seat in the tank.
func _drop(id: int) -> void:
	var f: Friend = friends[id]
	friends.erase(id)
	if running:
		game.horde.forget(f.human)
		game.turrets.inherit(id, _tickets.get(id, 0))
		if game.tank.taken == id:
			game.tank.taken = 0
			if friends:
				things.tell_crew()
	_tickets.erase(id)
	game.waves.plan.players = 1 + friends.size()
	f.queue_free()


# ---------------------------------------------------------------- coming together

@rpc("any_peer", "call_remote", "reliable")
func _hello(speaks: int, version: String, ticket: int, run: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if role != HOST:
		return
	if speaks != SPEAKS or version != _version():
		_refuse.rpc_id(id, "Sorry, you two have different versions of the game.")
		return
	for other: int in _tickets.keys():  # back already, before anybody noticed they were gone
		if _tickets[other] == ticket and other != id:
			_left(other)
	if friends.size() >= MOST - 1:
		_refuse.rpc_id(id, "Sorry, that game is full.")
		return
	_add(id)
	_tickets[id] = ticket
	words = "Your friend is here!"
	if _run and not over and game.waves.state in [WaveLoop.BREAK, WaveLoop.FIGHT]:
		_let_in(id, ticket, run == _run)
	else:
		_welcome.rpc_id(id)
	changed.emit()


## Into a run under way: they hear about everything that stands and walks there.
func _let_in(id: int, ticket: int, back: bool) -> void:
	var seat := -1
	for i in order.size():
		if order[i] != 1 and order[i] not in friends:
			seat = i
	if seat < 0:
		order.append(id)
	else:
		order[seat] = id
	var f: Friend = friends[id]
	f.title = "Player %d" % (order.find(id) + 1)
	f.put(place_of(id), game.spawn_facing)
	game.horde.humans.append(f.human)
	game.waves.tested = true  # no records
	get_tree().paused = false  # alone, the menu stopped the time
	if not running:
		running = true
		_waves_said = []
		game.horde.news = CrowdNews.new(game.horde.rig.clip_names())
	elif game.horde.news.events.get_size() > 0:  # what happened before must not reach them after
		_events.rpc(game.horde.news.take())
	game.waves.plan.players = 1 + friends.size()
	if back:
		game.turrets.give_back(id, ticket)
	var w := game.waves
	_catch_up.rpc_id(id, order, game.wind._noise.seed, game.wind._time, _run, CrowdNews.all_of(game.horde), things.snapshot())
	_waves.rpc_id(id, w.state, w.wave, w.clock, w.left_queued())
	game.hud.announce("%s is back" % f.title if back else "%s has joined" % f.title)


@rpc("authority", "call_remote", "reliable", 2)
func _catch_up(all: PackedInt32Array, wind_seed: int, wind_time: float, run: int, crowd: PackedByteArray, stands: Dictionary) -> void:
	if role != GUEST:
		return
	_add(1)
	_set_up(all, wind_seed, wind_time, run)
	_reader = CrowdNews.new(game.horde.rig.clip_names())
	_reader.read(crowd, game.horde, multiplayer.get_unique_id())
	things.catch_up(stands)
	if _kept.get("run", 0) == run:
		_give_back()
	_kept = {}
	trying = false
	began.emit()


@rpc("authority", "call_remote", "reliable")
func _refuse(why: String) -> void:
	leave(why.left(120))


@rpc("authority", "call_remote", "reliable")
func _welcome() -> void:
	trying = false  # the run they knew is over: a new one begins with everybody
	_kept = {}
	_add(1)
	words = "You are in. The host starts the game."
	changed.emit()


## The host starts a run, or starts it over.
func begin() -> void:
	if role != HOST or friends.is_empty():
		return
	var all := PackedInt32Array([1])
	for id: int in friends:
		all.append(id)
	_begin.rpc(all, game.wind._noise.seed, game.wind._time, randi_range(1, 2000000000))


@rpc("authority", "call_local", "reliable")
func _begin(all: PackedInt32Array, wind_seed: int, wind_time: float, run: int) -> void:
	_kept = {}
	trying = false
	_set_up(all, wind_seed, wind_time, run)
	began.emit()


func _set_up(all: PackedInt32Array, wind_seed: int, wind_time: float, run: int) -> void:
	order = all
	_run = run
	running = true
	over = false
	fallen.reset()
	things.reset()
	_waves_said = []
	game.wind._noise.seed = wind_seed
	game.wind._time = wind_time
	var horde := game.horde
	horde.news = CrowdNews.new(horde.rig.clip_names())
	game.restart()
	game.waves.plan.players = all.size()
	game.waves.tested = true  # no records: they are for playing alone
	horde.humans.resize(1)
	for id: int in friends:
		var f: Friend = friends[id]
		f.title = "Player %d" % (order.find(id) + 1)
		f.put(place_of(id), game.spawn_facing)
		if role == HOST:
			horde.humans.append(f.human)
	if role == GUEST:
		horde.news = null
	game.player.place(place_of(multiplayer.get_unique_id()), game.spawn_facing)


## The host, alone while the friend is away, has started over: whoever comes back finds another run than the one they left.
func new_run() -> void:
	if role == HOST and not running and _run:
		_run = randi_range(1, 2000000000)
		_tickets.clear()
		order = PackedInt32Array([1])
		over = false


## Side by side where a run begins.
func place_of(id: int) -> Vector3:
	var at := game.spawn + Basis(Vector3.UP, game.spawn_facing).x * 1.8 * order.find(id)
	at.y = Ground.height(at.x, at.z) + 0.05
	return at


# ---------------------------------------------------------------- every moment

func _process(delta: float) -> void:
	RelayPeer.fade()
	if trying:
		_try_again(delta)
	if not running or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	_state_t += delta
	if _state_t >= 1.0 / STATE_HZ:
		_state_t = fmod(_state_t, 1.0 / STATE_HZ)
		var mine := _pack_me()
		sent += mine.size()
		_me.rpc(mine)
	fallen.advance(delta)
	if role != HOST:
		things.advance(delta)
		return
	if game.player.health.is_dead() and not over and friends.values().all(func(f: Friend) -> bool: return not f.human.alive):
		_everybody_down.rpc()
	var horde := game.horde
	if horde.news.events.get_size() > 0:
		var data := horde.news.take()
		sent += data.size()
		_events.rpc(data)
	things.advance(delta)
	_places_t += delta
	if _places_t >= 1.0 / PLACES_HZ:
		_places_t = fmod(_places_t, 1.0 / PLACES_HZ)
		_round += 1
		for id: int in friends:
			for data in CrowdNews.places(horde._live, _round, friends[id].human.eye):
				sent += data.size()
				_places.rpc_id(id, data)
	_waves_t += delta
	var w := game.waves
	var now := [w.state, w.wave, w.left_queued()]
	if now != _waves_said or _waves_t > 1.0:
		_waves_t = 0.0
		_waves_said = now
		_waves.rpc(w.state, w.wave, w.clock, now[2])


func _pack_me() -> PackedByteArray:
	var p := game.player
	var b := StreamPeerBuffer.new()
	for v in [p.global_position.x, p.global_position.y, p.global_position.z]:
		b.put_float(v)
	b.put_half(p.yaw)
	b.put_half(p.pitch)
	var going := p.get_real_velocity()
	b.put_half(going.x)
	b.put_half(going.y)
	b.put_half(going.z)
	b.put_u8(clampi(roundi(p._height * 100.0), 0, 255))
	var is_ := 0
	for pair: Array in [[SPRINT, p.is_sprinting()], [AIM, p.aiming], [RELOAD, game.rifle.state.phase == GunState.RELOADING], [CLIMB, p.climbing()],
			[DEAD, p.health.is_dead()], [GROUND, p.is_on_floor()], [HANDS_FULL, p.hands_full], [DOWN, fallen.is_down()], [RIDES, p.vehicle != null]]:
		is_ |= pair[0] if pair[1] else 0
	b.put_u16(is_)
	b.put_u8(maxi(BoxGuns.ids().find(game.rifle.gun), 0))
	b.put_u8(ceili(fallen.rules.left))
	return b.data_array


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _me(data: PackedByteArray) -> void:
	var f: Friend = friends.get(multiplayer.get_remote_sender_id())
	if not running or not f or data.size() != 27:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var at := Vector3(b.get_float(), b.get_float(), b.get_float())
	var yaw := b.get_half()
	var pitch := b.get_half()
	var going := Vector3(b.get_half(), b.get_half(), b.get_half())
	if not (at.is_finite() and going.is_finite() and is_finite(yaw) and is_finite(pitch)) or at.length() > 2000.0:
		return
	f.hear(at, yaw, pitch, going.limit_length(40.0), b.get_u8() / 100.0, b.get_u16(), b.get_u8(), b.get_u8())


@rpc("authority", "call_remote", "reliable", 2)
func _events(data: PackedByteArray) -> void:
	if is_guest():
		if not _reader:
			_reader = CrowdNews.new(game.horde.rig.clip_names())
		_reader.read(data, game.horde, multiplayer.get_unique_id())

var _reader: CrowdNews


@rpc("authority", "call_remote", "unreliable_ordered", 3)
func _places(data: PackedByteArray) -> void:
	if is_guest():
		CrowdNews.read_places(data, game.horde._all)


@rpc("authority", "call_remote", "reliable", 2)
func _waves(state: int, wave: int, clock: float, queued: int) -> void:
	if is_guest():
		game.waves.hear(state, wave, clock, queued)


# ---------------------------------------------------------------- shooting

## This player has fired: the others see the flash and hear it.
func shot(from: Vector3, look: Basis, gun: String) -> void:
	if running:
		_shot.rpc(from, -look.z, BoxGuns.ids().find(gun))


@rpc("any_peer", "call_remote", "unreliable", 4)
func _shot(from: Vector3, dir: Vector3, gun: int) -> void:
	var f: Friend = friends.get(multiplayer.get_remote_sender_id())
	if running and f and from.is_finite() and dir.is_finite() and dir.length() > 0.5 and gun >= 0 and gun < BoxGuns.ids().size():
		f.shoot(from, dir.normalized(), BoxGuns.ids()[gun])


## A guest's bullet has met a zombie on their own screen: that counts, wherever the host sees it.
func report_hit(z: Zombie, info: Dictionary) -> void:
	_hit.rpc_id(1, z.slot, z.life, info.part, info.damage, info.position - z.part_position(info.part), info.velocity, info.get("distance", 0.0), info.get("shot", 0), info.get("ray", false))


@rpc("any_peer", "call_remote", "reliable", 5)
func _hit(slot: int, life: int, part: int, damage: float, at: Vector3, velocity: Vector3, distance: float, one: int, ray: bool) -> void:
	var by := multiplayer.get_remote_sender_id()
	var z := _aimed_at(by, slot, life)
	if not z or part < 0 or part >= Wounds.PARTS or not at.is_finite() or not velocity.is_finite() or velocity.length() < 0.01 or not is_finite(damage) or not is_finite(distance):
		return
	var info := {"collider": z, "part": part, "damage": clampf(damage, 0.0, 1e5), "position": z.part_position(part) + at.limit_length(1.0), "velocity": velocity,
		"distance": clampf(distance, 0.0, 1000.0), "ray": ray}
	if one:
		info.shot = one
	game.horde.hit(info, by)


func report_maul(z: Zombie, damage: float, at: Vector3, d: float, distance: float, reach: float, throw: float) -> void:
	_maul.rpc_id(1, z.slot, z.life, damage, at, d, distance, reach, throw)


@rpc("any_peer", "call_remote", "reliable", 5)
func _maul(slot: int, life: int, damage: float, at: Vector3, d: float, distance: float, reach: float, throw: float) -> void:
	var by := multiplayer.get_remote_sender_id()
	var z := _aimed_at(by, slot, life)
	if z and at.is_finite() and is_finite(damage + d + distance + reach + throw):
		game.horde.maul(z, clampf(damage, 0.0, 1e5), at, d, distance, clampf(reach, 0.0, 30.0), clampf(throw, 0.0, 30.0), by)


func _aimed_at(by: int, slot: int, life: int) -> Zombie:
	if not is_host() or by not in friends or slot < 0 or slot >= game.horde._all.size():
		return null
	var z := game.horde._all[slot]
	return z if z.alive() and z.life == life else null


## The host tells a guest what their hit was worth.
func credit_hit(to: int, killed: bool, head: bool) -> void:
	_credit.rpc_id(to, -1, killed, head, 0.0)


func credit_kill(to: int, z: Zombie, head: bool, distance: float) -> void:
	_credit.rpc_id(to, z.slot, true, head, distance)


@rpc("authority", "call_remote", "reliable", 2)
func _credit(slot: int, killed: bool, head: bool, distance: float) -> void:
	if not is_guest():
		return
	if slot < 0:
		game.horde.landed.emit(killed, head)
	elif slot < game.horde._all.size():
		game.horde.killed.emit(game.horde._all[slot], head, distance)


## A zombie on the host has struck this friend.
func strike(to: int, damage: float, from: Vector3) -> void:
	_struck.rpc_id(to, damage, from)


@rpc("authority", "call_remote", "reliable", 2)
func _struck(damage: float, from: Vector3) -> void:
	if is_guest():
		game.horde.struck_player.emit(damage, from)


@rpc("authority", "call_local", "reliable")
func _everybody_down() -> void:
	over = true
	fallen.give_up()
	game.set_playing(false)
	game.waves.over()
	all_down.emit()
