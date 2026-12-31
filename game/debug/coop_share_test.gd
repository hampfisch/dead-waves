class_name CoopShareTest
extends CoopTest
## More two-player tests. WHAT=share tools/coop_test.sh FOLDER [online|live]: turrets, barrier, lamp, max ammo, waves for two, driving the tank.
## WHAT=sharefall: zombies in the hatch, going down, helping up, being out, and connections that break (needs online or live).
## The two copies wait for each other through small files.


func start(boot: Node, who: String, folder: String) -> void:
	_boot = boot
	_folder = folder
	DirAccess.make_dir_recursive_absolute(folder)
	_safe = true
	match who:
		"hostshare": _host_side()
		"guestshare": _guest_side()
		"hostsharefall": _host_falls()
		"guestsharefall": _guest_falls()


## Notes for the other copy.
func _tell(what: String, value: Variant = 0) -> void:
	var f := FileAccess.open("%s/%s.tmp" % [_folder, what], FileAccess.WRITE)
	f.store_string(JSON.stringify(value))
	f.close()
	DirAccess.rename_absolute("%s/%s.tmp" % [_folder, what], "%s/%s.mark" % [_folder, what])


func _hear(what: String, seconds := 40.0) -> Variant:
	var path := "%s/%s.mark" % [_folder, what]
	if not await _until(func() -> bool: return FileAccess.file_exists(path), seconds):
		_expect(false, "the other copy never got to: " + what)
		return null
	return JSON.parse_string(FileAccess.get_file_as_string(path))


## Stands on the open ground, looking a little down, somewhere flat.
func _stand_at(at: Vector3, yaw := 0.0) -> void:
	at.y = Ground.height(at.x, at.z) + 0.05
	game.player.place(at, yaw)
	game.player.pitch = -0.55
	await _wait(0.3)


## Sets down what is carried, turning until the spot is good.
func _put() -> bool:
	for i in 24:
		game.turrets._aim_spot()
		if game.turrets.spot_ok:
			return game.lamps.place() if game.lamps.carrying else game.turrets.place()
		game.player.yaw += 0.26
		await _wait(0.1)
	return false


func _spot() -> Vector3:
	return game.spawn + Basis(Vector3.UP, game.spawn_facing) * Vector3(-14, 0, 14)


func _host_side() -> void:
	Coop.host()
	if Coop.relay():
		await _until(func() -> bool: return Coop.code != "", 10.0)
	_tell("code", Coop.code)
	_expect(await _until(func() -> bool: return not Coop.friends.is_empty(), 45.0), "the guest is here")
	if Coop.friends.is_empty():
		return _finish("SHARETEST HOST")
	Coop.begin()
	await _wait(0.5)
	game.waves.held = true
	_expect(game.waves.plan.size(1) == 9, "wave 1 has %d zombies for two" % game.waves.plan.size(1))
	var id: int = Coop.friends.keys()[0]
	var f := _friend_node()
	var turrets := game.turrets
	var horde := game.horde
	# ---- turrets
	await _hear("turret")
	_expect(turrets.up_now.size() == 1 and turrets.up_now[0].book.owner == id and turrets.books.is_empty(), "the guest's turret stands here, and is not on this list")
	_tell("saw_turret")
	await _hear("moved")
	_expect(turrets.up_now.size() == 1 and is_equal_approx(turrets.up_now[0].health, 150.0), "picked up and set down again, as damaged as before")
	game.waves.wallet.money = 5000
	var at := _spot()
	await _stand_at(at + Vector3(5, 0, 0))
	turrets.hand_over("heavy")
	_expect(await _put(), "sets down a 20 mm")
	turrets.hand_over("mini")
	_expect(await _put(), "sets down a minigun")
	await _wait(0.3)
	_expect(turrets.up_now.size() == 3 and turrets.books.size() == 2, "three stand")
	_tell("three")
	var heads := turrets.up_now.duplicate()
	for t: Turrets.Turret in heads:
		var ahead := -t.node.global_basis.z
		for i in 9:
			var p := t.node.global_position + ahead * (12.0 + i * 1.6) + t.node.global_basis.x * ((i % 3) - 1.0) * 2.0
			horde.spawn(Vector3(p.x, 0, p.z))
	await _wait(1.5)
	await _picture("share_host_1_turrets")
	await _until(func() -> bool: return horde.alive_count() == 0, 16.0)
	print("      %d of 27 left, shots %s, %s" % [horde.alive_count(), heads.map(func(t: Turrets.Turret) -> int: return t.shots), heads.map(func(t: Turrets.Turret) -> int: return t.kills)])
	await _wait(0.6)
	var theirs := turrets.theirs[0].earned if turrets.theirs else -1
	_expect(theirs > 0, "the guest's turret has earned $%d" % theirs)
	horde.clear_all()
	_tell("earned", theirs)
	await _hear("saw_earned")
	game.waves.held = false
	game.waves.state = WaveLoop.FIGHT
	game.waves.wave = 1
	game.waves._rest(30.0)
	game.waves.held = true
	await _hear("paid")
	var one: Turrets.Turret = null
	for t in turrets.up_now:
		one = t if t.book.owner == id else one
	turrets.hurt(one, 1e5, one.node.global_position + Vector3(0.5, 0, 0))
	_tell("broken")
	# ---- barrier, lamp, max ammo
	var money := game.waves.wallet.money
	await _hear("barrier")
	_expect(game.building.opened[0] and game.waves.wallet.money == money, "the guest has cleared the stairs, with their own money")
	await _hear("lamp")
	_expect(await _until(func() -> bool: return game.lamps.standing().size() == 1, 3.0), "the guest's lamp stands here")
	await _stand_at(game.lamps.standing()[0].node.global_position + Vector3(1.0, 0, 0))
	game.lamps.use()
	_expect(game.lamps.carrying and game.lamps.standing().is_empty(), "either may move a lamp")
	await _put()
	_tell("lamp_moved")
	game.rifle.state.reserve = 3
	game.tank.drive.shells = 2
	game.drops.drop(f.human.at)
	_expect(await _until(func() -> bool: return game.rifle.state.reserve > 20 and game.tank.drive.shells == 20 and game.drops.on_map().is_empty(), 5.0), "the guest's max ammo fills everybody up")
	# ---- tank
	await _hear("in_tank")
	_expect(game.tank.taken == id and game.tank.occupied() and not game.tank.manned, "the guest sits in the tank")
	await _stand_at(Vector3(game.tank._at.x, 0, game.tank._at.y) + game.tank.global_basis.x * 3.0)
	game.tank.use()
	_expect(not game.tank.manned, "and nobody else gets in")
	_watch = true
	var from := game.tank._at
	_tell("drive")
	await _wait(2.2)
	await _picture("share_host_2_tank")
	var pose: Array = await _hear("driven")
	await _wait(0.6)
	_expect(game.tank._at.distance_to(from) > 5.0, "it drove %.1f m here" % game.tank._at.distance_to(from))
	_expect(game.tank._at.distance_to(Vector2(pose[0], pose[1])) < 0.3 and absf(angle_difference(game.tank._yaw, pose[2])) < 0.05, "and stands where the guest has it, %.2f m off" % game.tank._at.distance_to(Vector2(pose[0], pose[1])))
	_expect(absf(game.tank.global_position.y - game.tank._fit()[0]) < 0.15, "on the ground")
	_watch = false
	var ahead := -game.tank.global_basis.z
	var goal := game.tank.global_position + ahead * 45.0
	for i in 8:
		horde.spawn(Vector3(goal.x + (i % 4) * 0.8, 0, goal.z + (i / 4) * 0.8))
	horde.frozen = true
	await _wait(0.5)
	_tell("target", [goal.x, goal.z])
	await _hear("fired")
	horde.frozen = false
	await _wait(1.0)
	_expect(horde.alive_count() < 6, "the guest's shell has killed %d of 8" % (8 - horde.alive_count()))
	horde.clear_all()
	_finish("SHARETEST HOST")


func _host_falls() -> void:
	Coop.host()
	if Coop.relay():
		await _until(func() -> bool: return Coop.code != "", 10.0)
	_tell("code", Coop.code)
	_expect(await _until(func() -> bool: return not Coop.friends.is_empty(), 45.0), "the guest is here")
	if Coop.friends.is_empty():
		return _finish("SHARETEST HOST")
	Coop.begin()
	await _wait(0.5)
	game.waves.held = true
	var id: int = Coop.friends.keys()[0]
	var f := _friend_node()
	var turrets := game.turrets
	var horde := game.horde
	game.building.open(0)
	Coop.things.tell_barrier(0)
	await _hear("in_tank")
	await _stand_at(Vector3(game.tank._at.x, 0, game.tank._at.y) + game.tank.global_basis.x * 30.0)
	for i in 3:
		var p := game.tank.global_position + game.tank.global_basis * Vector3(-5.0, 0, i * 1.2)
		horde.spawn(Vector3(p.x, 0, p.z))
	game.waves.wave = 1
	_tell("boarding")
	_expect(await _until(func() -> bool: return f.is_(Coop.DOWN), 40.0), "zombies climbed in: the guest is down")
	horde.clear_all()
	_expect(await _until(func() -> bool: return not game.tank.occupied(), 3.0), "and the tank is free")
	_watch = false
	# ---- helping up
	var before := f.shots
	_expect(await _until(func() -> bool: return f.shots > before, 8.0), "the guest shoots from the ground")
	game.player.place(f.global_position + Vector3(4, 0, 0), 0.0)
	_watch = true
	await _wait(0.8)
	await _picture("share_host_3_down")
	game.player.place(f.global_position + Vector3(1.4, 0, 0), 0.0)
	await _wait(0.4)
	_press("interact", true)
	await _wait(2.0)
	_expect(Coop.fallen.near == f and Coop.fallen.rules.help > 0.3, "helping: %.0f percent" % (Coop.fallen.rules.help * 100.0))
	await _picture("share_host_4_helps")
	_expect(await _until(func() -> bool: return f.human.alive, 5.0), "the guest is on their feet")
	_press("interact", false)
	_watch = false
	await _wait(0.3)
	_expect(not game.player.hands_full and not Coop.over, "hands free again")
	# ---- out until the break
	game.waves.held = false
	game.waves.state = WaveLoop.FIGHT
	game.waves._queue = [["shambler", 1]]
	game.waves.held = true
	_tell("fall_again")
	_expect(await _until(func() -> bool: return f.is_(Coop.DEAD) and not f.is_(Coop.DOWN), 12.0), "nobody came: the guest is out")
	_expect(not Coop.over, "the run goes on")
	await _hear("is_out")
	game.waves.held = false
	game.waves._rest(60.0)
	game.waves.held = true
	_expect(await _until(func() -> bool: return f.human.alive, 5.0), "and back when the break begins")
	# ---- the connection breaks
	for i in 40:
		var a := TAU * i / 40.0
		var p := game.spawn + Vector3(cos(a), 0, sin(a)) * 60.0
		if not horde.paths.blocked(p.x, p.z):
			horde.spawn(Vector3(p.x, 0, p.z))
	horde.frozen = true
	await _stand_at(_spot() + Vector3(5, 0, 0))
	turrets.set_process(false)  # nobody shoots: the zombies are to be counted
	turrets.hand_over("heavy")
	await _put()
	turrets.hand_over("mini")
	await _put()
	Coop.things.tell_lamp(game.lamps.set_down(Transform3D(Basis(), game.spawn + Vector3(3, 0, 0))))
	await _wait(1.0)
	if Coop.relay():
		_tell("break", horde.alive_count())
		_expect(await _until(func() -> bool: return Coop.friends.is_empty() or id not in Coop.friends, 25.0), "the guest is gone")
		_expect(await _until(func() -> bool: return Coop.on() and not Coop.friends.is_empty(), 30.0), "and back in the same run")
		await _hear("back")
		_expect(turrets.theirs.size() == 1 and turrets.theirs[0].owner == Coop.friends.keys()[0], "their turret is theirs again")
		# they go again; the host starts over alone meanwhile, and opens the menu, which stops the time
		_tell("break_again")
		_expect(await _until(func() -> bool: return Coop.friends.is_empty(), 35.0), "gone again")
		game.waves.held = false
		game.restart()
		game.set_playing(true)  # as the menu does
		await _wait(0.5)
		get_tree().paused = true
		_tell("noticed")
		_expect(await _until(func() -> bool: return Coop.on(), 30.0) and not get_tree().paused, "back in a run that is a new one, and time goes on")
		await _hear("back_again")
		turrets.hand_over("heavy")
		await _put()
		(Coop._line as RelayPeer)._gone()
		_expect(await _until(func() -> bool: return Coop.role == Coop.ALONE, 5.0) and game.playing and turrets.up_now.size() == 1, "the host's own connection breaks: they play on alone")
		await _wait(1.0)
	_finish("SHARETEST HOST")


func _guest_side() -> void:
	var code: Variant = await _hear("code", 60.0)
	Coop.join(str(code))
	_expect(await _until(func() -> bool: return Coop.is_guest(), 40.0), "in the run")
	if not Coop.is_guest():
		return _finish("SHARETEST GUEST")
	await _wait(1.0)
	var turrets := game.turrets
	var wallet := game.waves.wallet
	var at := _spot()
	wallet.money = 20000
	# ---- turrets
	await _stand_at(at)
	turrets.hand_over("")
	_expect(await _put(), "sets down a turret")
	_expect(await _until(func() -> bool: return turrets.up_now.size() == 1 and turrets.books.size() == 1 and not turrets.carrying, 3.0), "it stands, and is on the list")
	await _wait(0.4)
	_tell("turret")
	await _hear("saw_turret")
	var t := turrets.up_now[0]
	game.player.place(t.node.global_position + Vector3(1.2, 0, 0), 0.0)
	await _wait(0.2)
	turrets.use()
	_expect(await _until(func() -> bool: return turrets.carrying and turrets.up_now.is_empty(), 3.0), "picks it up again")
	turrets._carried_health = 150.0
	await _stand_at(at)
	await _put()
	_expect(await _until(func() -> bool: return turrets.up_now.size() == 1 and turrets.books.size() == 1, 3.0), "still one line in the list")
	await _wait(0.4)
	_tell("moved")
	await _hear("three")
	_expect(turrets.up_now.size() == 3 and turrets.books.size() == 1, "sees the host's two as well")
	game.player.place(at + Vector3(0, 0, 5), 0.0)
	var worst := 0.0
	var last := {}
	var c := 0.0
	while c < 6.0 or c < 14.0 and turrets.up_now.any(func(g: Turrets.Turret) -> bool: return g.shots == 0):
		await get_tree().process_frame
		var dt := get_process_delta_time()
		c += dt
		if int(c / 1.2) == 1 and int((c - dt) / 1.2) == 0:
			_picture("share_guest_1_turrets")
		for g in turrets.up_now:
			if last.has(g) and dt < 0.05:
				worst = maxf(worst, absf(((g.swing as Vector2) - (last[g] as Vector2)).length() / dt))
			last[g] = g.swing
	_expect(turrets.up_now.all(func(g: Turrets.Turret) -> bool: return g.shots > 0), "all three fire here too: %s shots" % [turrets.up_now.map(func(g: Turrets.Turret) -> int: return g.shots)])
	print("      hardest push on a turret's head: %.0f radians per second squared" % worst)
	var theirs: Variant = await _hear("earned")
	_expect(await _until(func() -> bool: return turrets.books[0].earned == int(theirs), 3.0), "the list shows $%d, like the host's" % turrets.books[0].earned)
	var money := wallet.money
	_tell("saw_earned")
	_expect(await _until(func() -> bool: return wallet.money == money + int(theirs), 5.0), "paid out when the break begins: $%d" % (wallet.money - money))
	_expect(game.waves.state == WaveLoop.BREAK and game.waves.wave == 1, "the break is on here too")
	_tell("paid")
	await _hear("broken")
	_expect(await _until(func() -> bool: return turrets.books.any(func(b: Turrets.Book) -> bool: return b.dead) and turrets.up_now.size() == 2, 3.0), "sees its turret break")
	# ---- barrier, lamp, max ammo
	var b := game.building._barriers[0].global_position
	money = wallet.money
	game.player.place(b + game.building.global_basis * Vector3(1.0, 0.1, 0), 0.0)
	await _wait(0.3)
	_expect(game.building.use() and game.building.opened[0] and wallet.money == money - 1000, "clears the stairs for $%d" % (money - wallet.money))
	await _wait(0.4)
	_tell("barrier")
	await _stand_at(at + Vector3(-6, 0, 0))
	_expect(game.lamps.on_sale() and game.lamps.buy(), "buys a lamp in the break")
	await _put()
	_tell("lamp")
	await _hear("lamp_moved")
	_expect(await _until(func() -> bool: return game.lamps.standing().size() == 1, 3.0), "sees it moved")
	game.rifle.state.reserve = 3
	_expect(await _until(func() -> bool: return game.rifle.state.reserve > 20 and game.drops.on_map().is_empty(), 6.0), "max ammo for both")
	# ---- tank
	var tank := game.tank
	await _stand_at(Vector3(tank._at.x, 0, tank._at.y) + tank.global_basis.x * 2.6)
	_expect(tank.use() and await _until(func() -> bool: return tank.manned, 3.0), "climbs into the tank")
	await _wait(1.2)
	_tell("in_tank")
	await _hear("drive")
	tank.pedals = Vector2(1, 0.12)
	await _wait(3.0)
	tank.pedals = Vector2.ZERO
	await _until(func() -> bool: return tank.drive.speed == 0.0, 8.0)
	await _wait(0.3)
	_tell("driven", [tank._at.x, tank._at.y, tank._yaw])
	var goal: Array = await _hear("target")
	var to := Vector3(goal[0], Ground.height(goal[0], goal[1]) + 0.8, goal[1])
	for i in 260:
		var way := to - game.player.camera.global_position
		game.player.yaw = atan2(-way.x, -way.z)
		game.player.pitch = asin(clampf(way.normalized().y, -1.0, 1.0))
		await get_tree().process_frame
		if tank.off_target < 0.004 and i > 60:
			break
	money = wallet.money
	_expect(tank.fire(), "fires the cannon")
	await _wait(1.2)
	_tell("fired")
	_expect(await _until(func() -> bool: return wallet.money > money, 4.0), "paid for the shell: $%d" % (wallet.money - money))
	_finish("SHARETEST GUEST")


func _guest_falls() -> void:
	var code: Variant = await _hear("code", 60.0)
	Coop.join(str(code))
	_expect(await _until(func() -> bool: return Coop.is_guest(), 40.0), "in the run")
	if not Coop.is_guest():
		return _finish("SHARETEST GUEST")
	await _wait(1.0)
	var turrets := game.turrets
	var wallet := game.waves.wallet
	var at := _spot()
	var tank := game.tank
	await _stand_at(Vector3(tank._at.x, 0, tank._at.y) + tank.global_basis.x * 2.6)
	_expect(tank.use() and await _until(func() -> bool: return tank.manned, 3.0), "climbs into the tank")
	tank.pedals = Vector2(1, 0)
	await _wait(1.8)
	tank.pedals = Vector2.ZERO
	await _until(func() -> bool: return tank.drive.speed == 0.0, 8.0)
	await _wait(0.3)
	_tell("in_tank")
	await _hear("boarding")
	_safe = false
	var open := 0.0
	var c := 0.0
	while c < 38.0 and not game.player.health.is_dead():
		await get_tree().process_frame
		c += get_process_delta_time()
		if open < 0.3 and tank.prised >= 0.3:
			_picture("share_guest_2_hatch")
		open = maxf(open, tank.prised)
	_expect(open > 0.9, "sees the hatch torn open")
	_expect(Coop.fallen.is_down() and not tank.manned and game.playing and game.weapons.held == "m9", "down beside the tank with a pistol")
	# ---- helped up
	await _wait(1.0)
	await _picture("share_guest_3_down")
	game.player.pitch = 0.1
	await _until(func() -> bool: return game.rifle.active and game.rifle.stow < 0.1, 3.0)
	for i in 3:
		game.rifle.pull_trigger()
		await _wait(0.4)
	_expect(await _until(func() -> bool: return Coop.fallen.being_helped(), 14.0), "somebody is helping")
	await _picture("share_guest_4_helped")
	_expect(await _until(func() -> bool: return not game.player.health.is_dead(), 8.0), "up again")
	_expect(game.player.health.share() < 0.7 and not game.player.floored and game.playing, "with %.0f percent health" % (game.player.health.share() * 100.0))
	await _hear("fall_again")
	game.horde.struck_player.emit(9999.0, Vector3.ZERO)
	await _wait(0.5)
	Coop.fallen.rules.left = 1.0
	_expect(await _until(func() -> bool: return Coop.fallen.is_out(), 4.0) and not game.playing, "out")
	await _wait(3.5)
	_expect(game.player.watching != null and game.player.camera.global_position.distance_to(_friend_node().global_position) < 9.0, "looks on over the host's shoulder")
	await _picture("share_guest_5_out")
	_tell("is_out")
	_expect(await _until(func() -> bool: return not game.player.health.is_dead() and game.playing, 6.0), "back with the break")
	_safe = true
	# ---- the connection breaks
	if Coop.relay():
		var alive: Variant = await _hear("break")
		game.weapons.give("uzi")
		game.perks.give("health")
		await _stand_at(at)
		turrets.hand_over("")
		await _put()
		await _wait(0.8)
		wallet.money = 4321
		var guns := game.weapons.guns.duplicate()
		(Coop._line as RelayPeer)._gone()
		await _wait(0.4)
		_expect(Coop.trying and not Coop.on(), "thrown out, and trying again")
		await _picture("share_guest_6_trying")
		_expect(await _until(func() -> bool: return Coop.is_guest(), 40.0), "back in")
		await _wait(0.6)
		_expect(wallet.money == 4321 and game.weapons.guns == guns and Perks.has("health") and game.player.health.maximum > 101.0, "with money, guns and perks as before")
		_expect(turrets.up_now.size() == 3 and turrets.books.size() == 1 and game.building.opened[0] and game.lamps.standing().size() == 1, "turrets, stairs and lamp are as they were (%d turrets, %d mine)" % [turrets.up_now.size(), turrets.books.size()])
		_expect(game.horde.alive_count() == int(alive), "%d zombies, the host had %d" % [game.horde.alive_count(), int(alive)])
		_expect(game.tank._at.distance_to(Vector2(game.tank.home.origin.x, game.tank.home.origin.z)) > 4.0, "the tank is where it was left")
		_expect(game.waves.state == WaveLoop.BREAK and game.waves.wave == 1, "the same wave")
		await _picture("share_guest_7_back")
		_tell("back")
		await _hear("break_again")
		(Coop._line as RelayPeer)._gone()
		await _wait(0.3)
		Coop._back_t = 1000.0  # not before the host has noticed
		Coop._back_left = 1000.0
		await _hear("noticed")
		Coop._back_t = 0.0
		Coop._back_left = 45.0
		_expect(await _until(func() -> bool: return Coop.is_guest(), 40.0), "back in once more")
		await _wait(0.6)
		_expect(wallet.money == 0 and turrets.up_now.is_empty() and not Coop.trying, "in a new run nobody keeps old money or turrets")
		_tell("back_again")
		_expect(await _until(func() -> bool: return Coop.role == Coop.ALONE and not Coop.trying and Coop.words == "The host has left.", 30.0), "the host is gone for good: %s" % Coop.words)
	_finish("SHARETEST GUEST")
