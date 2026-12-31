class_name SharedThings
extends Node
## What both players see change in a game together: turrets, barriers, lamps, max ammo, and the tank.
## The host's Mac decides who gets what place; a guest asks, and hears back. Only the tank is moved by whoever sits in it.
## Money is never shared: each pays on their own Mac, and a turret earns for whoever set it down.

const POSE_HZ := 20.0
const NOBODY := 65535

var _pose_t := 0.0
var _purse_t := 0.0
var _purses := {}  ## Book -> true: a friend's turret has earned something they have not heard of
var _beset_said := [0.0, false]
var game: Game:
	get:
		return Coop.game


func reset() -> void:
	_purses.clear()
	_beset_said = [0.0, false]


## Whoever sent this, if they play along.
func _sender() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if Coop.on() and id in Coop.friends else 0


func _sound(where: Transform3D) -> bool:
	return where.is_finite() and where.origin.length() < 2000.0 and absf(where.basis.determinant()) > 0.5 and absf(where.basis.determinant()) < 2.0


## Called every frame, after the zombies' news, so that a turret never aims at somebody unheard of.
func advance(delta: float) -> void:
	_pose_t += delta
	if _pose_t >= 1.0 / POSE_HZ:
		_pose_t = fmod(_pose_t, 1.0 / POSE_HZ)
		if game.tank.manned:
			_pose.rpc(game.tank.pack())
		if Coop.is_host():
			var beset := [snappedf(game.tank.prised, 0.01), game.tank.falling_in]
			if beset != _beset_said:
				_beset_said = beset
				_beset.rpc(beset[0], beset[1])
	if not Coop.is_host():
		return
	var aims := StreamPeerBuffer.new()
	for t in game.turrets.up_now:
		var whom := t.target.slot | (t.target.life & 63) << 10 if t.target else NOBODY
		if whom != t.told and (t.target or t.idle > 0.3):
			t.told = whom
			aims.put_u8(game.turrets._all.find(t))
			aims.put_u16(whom)
	if aims.get_size():
		_aims.rpc(aims.data_array)
	_purse_t += delta
	if _purse_t > 0.25:
		_purse_t = 0.0
		for b: Turrets.Book in _purses:
			if b.owner in Coop.friends:
				_earned.rpc_id(b.owner, b.number, b.earned)
		_purses.clear()


# ---------------------------------------------------------------- everything at once, for somebody who joins a run under way

func snapshot() -> Dictionary:
	var all := {"turrets": [], "lamps": [], "open": [], "drops": [], "tank": game.tank.pack(), "crew": 1 if game.tank.manned else game.tank.taken, "junk": game.tank.flattened()}
	for t in game.turrets.up_now:
		t.told = -1
		all.turrets.append([game.turrets._all.find(t), t.book.owner, t.book.number, t.node.global_transform, t.health, t.book.earned])
	for i in game.lamps._all.size():
		if game.lamps._all[i].up:
			all.lamps.append([i, game.lamps._all[i].node.global_transform])
	for k in game.building.opened.size():
		if game.building.opened[k]:
			all.open.append(k)
	for i in game.drops._pool.size():
		var d := game.drops._pool[i]
		if d.visible:
			all.drops.append([i, d.position, d.get_meta("left")])
	return all


func catch_up(all: Dictionary) -> void:
	for t: Array in all.turrets:
		_turret_up(t[0], t[1], t[2], t[3], t[4], t[5], true)
	for l: Array in all.lamps:
		_lamp_up(l[0], l[1], true)
	for k: int in all.open:
		game.building.open(k, true)
	for d: Array in all.drops:
		_drop(d[0], d[1], d[2])
	for j: int in all.junk:
		game.tank.flatten_number(j, true)
	game.tank.hear(all.tank, true)
	game.tank.taken = all.crew


# ---------------------------------------------------------------- turrets

## A guest sets theirs down.
func ask_turret(kind: String, where: Transform3D, health: float, number: int) -> void:
	_set_turret.rpc_id(1, kind, where, health, number)


@rpc("any_peer", "call_remote", "reliable", 2)
func _set_turret(kind: String, where: Transform3D, health: float, number: int) -> void:
	var by := _sender()
	if not by or not Coop.is_host() or kind not in Turrets.PIVOT or not _sound(where) or not is_finite(health):
		return
	var t := game.turrets.set_down_for(by, number, where, kind, health)
	if t:
		tell_turret(t)
	else:
		_give_back.rpc_id(by, kind, health, number, "No room for another turret")


## The host tells everybody.
func tell_turret(t: Turrets.Turret) -> void:
	if Coop.is_host():
		t.told = -1
		_turret_up.rpc(game.turrets._all.find(t), t.book.owner, t.book.number, t.node.global_transform, t.health, t.book.earned)


@rpc("authority", "call_remote", "reliable", 2)
func _turret_up(slot: int, owner_: int, number: int, where: Transform3D, health: float, earned: int, quiet := false) -> void:
	if not Coop.is_guest() or slot < 0 or slot >= game.turrets._all.size():
		return
	var whose := owner_ if owner_ else 1
	game.turrets.show_up(slot, 0 if whose == multiplayer.get_unique_id() else whose, number, where, health, earned)
	if not quiet:
		Sfx.play_at("turret_down", where.origin, 6.0)


func ask_lift(t: Turrets.Turret) -> void:
	_lift.rpc_id(1, game.turrets._all.find(t))


@rpc("any_peer", "call_remote", "reliable", 2)
func _lift(slot: int) -> void:
	var by := _sender()
	if not by or not Coop.is_host() or slot < 0 or slot >= game.turrets._all.size():
		return
	var t := game.turrets._all[slot]
	if not t.up or not t.book or t.book.owner != by:
		return
	var health := t.health
	var number := t.book.number
	game.turrets._put_away(t)
	_turret_gone.rpc(slot)
	_give_back.rpc_id(by, t.kind, health, number, "")


func tell_lifted(t: Turrets.Turret) -> void:
	if Coop.is_host():
		_turret_gone.rpc(game.turrets._all.find(t))


@rpc("authority", "call_remote", "reliable", 2)
func _turret_gone(slot: int) -> void:
	if Coop.is_guest() and slot >= 0 and slot < game.turrets._all.size():
		game.turrets._put_away(game.turrets._all[slot])


@rpc("authority", "call_remote", "reliable", 2)
func _give_back(kind: String, health: float, number: int, why: String) -> void:
	if not Coop.is_guest():
		return
	game.turrets.hold_again(kind, health, number)
	if why:
		game.hud.announce(why)
		Sfx.play("denied")


## A zombie has struck one.
func tell_blow(t: Turrets.Turret, away: Vector3) -> void:
	if Coop.is_host():
		_blow.rpc(game.turrets._all.find(t), t.health, away)


@rpc("authority", "call_remote", "reliable", 2)
func _blow(slot: int, health: float, away: Vector3) -> void:
	if Coop.is_guest() and slot >= 0 and slot < game.turrets._all.size() and game.turrets._all[slot].up:
		game.turrets._all[slot].health = health
		game.turrets.show_blow(game.turrets._all[slot], away)


## Whom each turret has picked. The guest's Mac turns the heads and fires by itself: that glides, and costs next to nothing to send.
@rpc("authority", "call_remote", "reliable", 2)
func _aims(data: PackedByteArray) -> void:
	if not Coop.is_guest():
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	for i in data.size() / 3:
		var slot := b.get_u8()
		var whom := b.get_u16()
		if slot >= game.turrets._all.size():
			continue
		var z: Zombie = game.horde._all[whom & 1023] if whom != NOBODY and (whom & 1023) < game.horde._all.size() else null
		game.turrets.aim_at(game.turrets._all[slot], z if z and z.alive() and z.life & 63 == whom >> 10 else null)


func tell_earned(b: Turrets.Book) -> void:
	_purses[b] = true


@rpc("authority", "call_remote", "reliable", 2)
func _earned(number: int, earned: int) -> void:
	var b := game.turrets.book_of(number)
	if Coop.is_guest() and b:
		b.fresh += maxi(earned - b.earned, 0)
		b.earned = earned


## The break begins: a friend's turret hands over what it made.
func tell_paid(b: Turrets.Book) -> void:
	_purses.erase(b)
	_paid.rpc_id(b.owner, b.number, b.earned)


@rpc("authority", "call_remote", "reliable", 2)
func _paid(number: int, amount: int) -> void:
	var b := game.turrets.book_of(number)
	if Coop.is_guest() and b:
		b.earned = amount
		game.turrets.settle_up(b)


# ---------------------------------------------------------------- barriers

func tell_barrier(k: int) -> void:
	if Coop.on():
		_barrier.rpc(k)


@rpc("any_peer", "call_remote", "reliable", 2)
func _barrier(k: int) -> void:
	if _sender() and k >= 0 and k < game.building.opened.size():
		game.building.open(k)


# ---------------------------------------------------------------- lamps

func ask_lamp(where: Transform3D) -> void:
	_set_lamp.rpc_id(1, where)


@rpc("any_peer", "call_remote", "reliable", 2)
func _set_lamp(where: Transform3D) -> void:
	var by := _sender()
	if not by or not Coop.is_host() or not _sound(where):
		return
	var l := game.lamps.set_down(where)
	if l:
		tell_lamp(l)
		Sfx.play_at("turret_down", where.origin, 2.0, 0.05, 1.3)
	else:
		_lamp_back.rpc_id(by, "No room for another lamp")


func tell_lamp(l: Lamps.Lamp) -> void:
	if Coop.is_host():
		_lamp_up.rpc(game.lamps._all.find(l), l.node.global_transform)


@rpc("authority", "call_remote", "reliable", 2)
func _lamp_up(i: int, where: Transform3D, quiet := false) -> void:
	if Coop.is_guest() and i >= 0 and i < game.lamps._all.size():
		game.lamps.stand(game.lamps._all[i], where)
		if not quiet:
			Sfx.play_at("turret_down", where.origin, 2.0, 0.05, 1.3)


func ask_lift_lamp(l: Lamps.Lamp) -> void:
	_lift_lamp.rpc_id(1, game.lamps._all.find(l))


@rpc("any_peer", "call_remote", "reliable", 2)
func _lift_lamp(i: int) -> void:
	var by := _sender()
	if by and Coop.is_host() and i >= 0 and i < game.lamps._all.size() and game.lamps._all[i].up:
		game.lamps._put_away(game.lamps._all[i])
		_lamp_gone.rpc(i)
		_lamp_back.rpc_id(by, "")


func tell_lamp_gone(l: Lamps.Lamp) -> void:
	if Coop.is_host():
		_lamp_gone.rpc(game.lamps._all.find(l))


@rpc("authority", "call_remote", "reliable", 2)
func _lamp_gone(i: int) -> void:
	if Coop.is_guest() and i >= 0 and i < game.lamps._all.size():
		game.lamps._put_away(game.lamps._all[i])


@rpc("authority", "call_remote", "reliable", 2)
func _lamp_back(why: String) -> void:
	if not Coop.is_guest():
		return
	game.lamps._take()
	if why:
		game.hud.announce(why)
		Sfx.play("denied")
	else:
		Sfx.play("mag_out", -2.0)


# ---------------------------------------------------------------- max ammo: one crate for everybody

func tell_drop(i: int, at: Vector3, left: float) -> void:
	if Coop.is_host():
		_drop.rpc(i, at, left)


@rpc("authority", "call_remote", "reliable", 2)
func _drop(i: int, at: Vector3, left: float) -> void:
	if Coop.is_guest() and i >= 0 and i < Drops.POOL:
		game.drops.appear(i, at, left)


## Somebody has walked over it. The host makes sure it counts once.
func take_drop(i: int) -> void:
	if Coop.is_host():
		_max_ammo.rpc(i)
	else:
		_took_drop.rpc_id(1, i)


@rpc("any_peer", "call_remote", "reliable", 2)
func _took_drop(i: int) -> void:
	if _sender() and Coop.is_host() and i >= 0 and i < Drops.POOL and game.drops._pool[i].visible:
		_max_ammo.rpc(i)


@rpc("authority", "call_local", "reliable", 2)
func _max_ammo(i: int) -> void:
	if Coop.on() and i >= 0 and i < Drops.POOL:
		game.drops.fill_up(i)


# ---------------------------------------------------------------- the tank: one at a time

func ask_tank() -> void:
	_want_tank.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable", 2)
func _want_tank() -> void:
	var by := _sender()
	if by and Coop.is_host() and not game.tank.occupied() and Coop.friends[by].human.alive:
		game.tank.taken = by
		_crew.rpc(by, game.tank.pack())


## The host got in or out, or a guest's place has become free.
func tell_crew() -> void:
	if Coop.is_host():
		_crew.rpc(1 if game.tank.manned else game.tank.taken, game.tank.pack())


@rpc("authority", "call_remote", "reliable", 2)
func _crew(id: int, pose: PackedByteArray) -> void:
	if not Coop.is_guest():
		return
	if id == multiplayer.get_unique_id():
		game.tank.taken = 0
		if game.player.health.is_dead() or not game.tank.in_reach():
			tell_out()
		else:
			game.tank._enter()
		return
	game.tank.taken = id
	if not game.tank.manned:
		game.tank.hear(pose)


## This player has climbed out.
func tell_out() -> void:
	if Coop.is_host():
		tell_crew()
	elif Coop.is_guest():
		_out.rpc_id(1, game.tank.pack())


@rpc("any_peer", "call_remote", "reliable", 2)
func _out(pose: PackedByteArray) -> void:
	var by := _sender()
	if by and Coop.is_host() and game.tank.taken == by:
		game.tank.hear(pose)
		game.tank.taken = 0
		tell_crew()


@rpc("any_peer", "call_remote", "unreliable_ordered", 6)
func _pose(data: PackedByteArray) -> void:
	var by := _sender()
	if by and game.tank.taken == by:
		game.tank.hear(data)


## What the zombies on top do to the hatch.
@rpc("authority", "call_remote", "reliable", 2)
func _beset(prised: float, falling: bool) -> void:
	if Coop.is_guest():
		if game.tank.manned and prised > game.tank.prised:
			game.tank.rock(0.05)
		game.tank.prised = prised
		game.tank.falling_in = falling


func warn_driver() -> void:
	_climbing.rpc_id(game.tank.taken)


@rpc("authority", "call_remote", "reliable", 2)
func _climbing() -> void:
	if Coop.is_guest() and game.tank.manned:
		game.tank.warn()


func caught(id: int) -> void:
	_caught.rpc_id(id)


@rpc("authority", "call_remote", "reliable", 2)
func _caught() -> void:
	if Coop.is_guest() and game.tank.manned:
		game.caught_inside()


func tell_tank_shot(at: Vector3, dir: Vector3) -> void:
	if Coop.on():
		_tank_shot.rpc(at, dir)


@rpc("any_peer", "call_remote", "reliable", 2)
func _tank_shot(at: Vector3, dir: Vector3) -> void:
	if _sender() and at.is_finite() and dir.is_finite() and dir.length() > 0.5:
		game.tank.seen_firing(at, dir.normalized())


## A shell has burst. Whom it hits, the Mac of whoever fired it works out.
func tell_blast(at: Vector3, normal: Vector3) -> void:
	if Coop.on():
		_blast.rpc(at, normal)


@rpc("any_peer", "call_remote", "reliable", 2)
func _blast(at: Vector3, normal: Vector3) -> void:
	if _sender() and at.is_finite() and at.length() < 3000.0 and normal.is_finite() and normal.length() > 0.5:
		game.tank.blast.explode(at, normal.normalized(), at, true)


func tell_junk(i: int) -> void:
	if Coop.on():
		_junk.rpc(i)


@rpc("any_peer", "call_remote", "reliable", 2)
func _junk(i: int) -> void:
	if _sender():
		game.tank.flatten_number(i)
