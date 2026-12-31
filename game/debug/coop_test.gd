class_name CoopTest
extends Node
## Two copies of the game on one Mac, for `tools/coop_test.sh`:
##   --coop=host=/folder    hosts, plays by itself, checks what it sees of the guest
##   --coop=guest=/folder   joins, plays by itself, checks what it sees of the host's zombies
##   --coop=poses=/folder   alone: pictures of the friend's soldier in every pose and with every gun
##   --coop=crowd=/folder   hosts a robot friend against 250 zombies, then the friend's game is killed from outside (tools/coop_crowd.sh)
##   --coop=friend          joins and plays along for as long as the host wants: a partner to try the game with

var game: Game
var _boot: Node
var _folder := ""
var _failed := 0
var _bot := false
var _watch := false  ## looks at the friend, for the pictures
var _safe := false  ## the zombies cannot hurt this one
var _shoots := true
var _prey: Zombie
var _clock := 0.0
var _worst := 0.0
var _frames := 0
var _spent := 0.0


func start(boot: Node, who: String, folder: String) -> void:
	_boot = boot
	_folder = folder
	if folder:
		DirAccess.make_dir_recursive_absolute(folder)
	match who:
		"host":
			_host_test()
		"guest":
			_guest_test()
		"friend":
			_friend()
		"poses":
			_poses()
		"crowd":
			_crowd_test()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Waits until it is so, or gives up.
func _until(what: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if what.call():
			return true
		await get_tree().process_frame
		t += get_process_delta_time()
	return what.call()


func _expect(ok: bool, words: String) -> void:
	_failed += 0 if ok else 1
	print("%s  %s" % ["ok  " if ok else "FAIL", words])


func _picture(name_: String) -> void:
	if not _folder:
		return
	await RenderingServer.frame_post_draw
	get_window().get_texture().get_image().save_jpg("%s/%s.jpg" % [_folder, name_], 0.9)


func _finish(what: String) -> void:
	print("%s %s" % [what, "PASSED" if _failed == 0 else "FAILED %d" % _failed])
	await _wait(1.0)
	Sfx.quit_game(_failed)


func _friend_node() -> Friend:
	return Coop.friends.values()[0] if Coop.friends else null


# ---------------------------------------------------------------- a player who plays by themself

func _process(delta: float) -> void:
	if _safe:
		game.player.health.value = game.player.health.maximum
	if _watch and _friend_node():
		var way_ := _friend_node().global_position + Vector3.UP - game.player.camera.global_position
		game.player.yaw = atan2(-way_.x, -way_.z)
		game.player.pitch = atan2(way_.y, Vector2(way_.x, way_.z).length())
	if not _bot or not Coop.on():
		return
	_frames += 1
	_spent += delta
	_worst = maxf(_worst, delta)
	var p := game.player
	if p.health.is_dead() or not p.controls_on:
		return
	var other := _friend_node()
	# keeps near the friend, a few steps to the side
	var to := other.global_position + Basis(Vector3.UP, other._yaw).x * 3.0 - p.global_position if other else Vector3.ZERO
	to.y = 0.0
	_press("move_forward", false)
	_press("sprint", false)
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.4
		_prey = _nearest()
	if _prey and _prey.alive() and to.length() < 25.0 and _shoots:
		var at := _prey.part_position(Wounds.HEAD if p.global_position.distance_to(_prey.global_position) < 25.0 else Wounds.TORSO)
		at += _prey._drift * 0.06
		var way := (at - p.camera.global_position).normalized()
		p.yaw = lerp_angle(p.yaw, atan2(-way.x, -way.z), 1.0 - exp(-delta * 9.0))
		p.pitch = lerpf(p.pitch, asin(clampf(way.y, -1.0, 1.0)), 1.0 - exp(-delta * 9.0))
		var off := (-Basis.from_euler(Vector3(p.pitch, p.yaw, 0)).z).angle_to(way)
		game.rifle.aim_override = true
		if off < 0.02 and game.rifle._aim > 0.9 and _clock < 0.2:
			_clock = 0.45
			game.rifle.pull_trigger()
	else:
		game.rifle.aim_override = false
		if to.length() > 4.0:
			p.yaw = lerp_angle(p.yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 6.0))
			p.pitch = lerpf(p.pitch, 0.0, 1.0 - exp(-delta * 4.0))
			_press("move_forward", true)
			_press("sprint", to.length() > 12.0)
	if game.rifle.state.reserve < 20:
		game.weapons.refill()


## The robot lets go of everything. A key left pressed once made it run away from the test.
func _rest() -> void:
	_bot = false
	_press("move_forward", false)
	_press("sprint", false)
	game.rifle.aim_override = false


func _press(action: String, on: bool) -> void:
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _nearest() -> Zombie:
	var best: Zombie = null
	var here := game.player.camera.global_position
	for z in game.horde.living():
		var d := z.global_position.distance_to(here)
		if d < 70.0 and (not best or d < best.global_position.distance_to(here)) and game.horde._seen(z.part_position(Wounds.TORSO), false):
			best = z
	return best


func _friend() -> void:
	_bot = true
	while true:
		if Coop.role == Coop.ALONE:
			var room := ""
			for arg in OS.get_cmdline_user_args():
				if arg.begins_with("--code="):
					room = arg.get_slice("=", 1)
			Coop.join(room)
		await _wait(2.0)


# ---------------------------------------------------------------- the test, one half in each copy

## Zombies the test puts in the same places on both sides are compared through a file next to the pictures.
func _host_test() -> void:
	if Coop.relay():  # through the real page, like a player
		_boot._open_together()
		(_boot._together.get_node("Host a game") as Button).pressed.emit()
		_expect(await _until(func() -> bool: return Coop.code.length() == 5, 10.0), "gets a room code")
		await _picture("host_0_code")
		var file_ := FileAccess.open(_folder + "/code.txt", FileAccess.WRITE)
		file_.store_string(Coop.code)
		file_.close()
	else:
		_expect(Coop.host(), "hosts")
	_expect(await _until(func() -> bool: return not Coop.friends.is_empty(), 40.0), "the guest is here")
	if Coop.friends.is_empty():
		await _finish("COOPTEST HOST")
		return
	await _wait(0.5)
	await _picture("host_1_menu")
	Coop.begin()
	await _wait(1.0)
	_expect(Coop.is_host() and game.playing and game.waves.state == WaveLoop.BREAK, "the run has begun")
	game.waves.held = true
	_safe = true
	_watch = true
	var f := _friend_node()
	_expect(await _until(func() -> bool: return f.shots > 0, 14.0), "sees the guest shoot")
	await _picture("host_2_guest")
	# the guest walks, crouches and lies down: seen here where they say they are
	var walked := f.global_position
	_expect(await _until(func() -> bool: return f.global_position.distance_to(walked) > 4.0, 10.0), "sees the guest walk")
	await _picture("host_3_walks")
	await _until(func() -> bool: return f._tall < 1.3, 6.0)
	await _wait(0.4)
	_expect(f._tall < 1.3, "sees the guest crouch")
	await _picture("host_4_crouches")
	# a crowd round the guest, far from the host
	await _until(func() -> bool: return f._tall > 1.7, 6.0)
	var horde := game.horde
	for i in 60:
		var a := TAU * i / 60.0
		var p := f.human.at + Vector3(cos(a), 0, sin(a)) * randf_range(16.0, 34.0)
		if not horde.paths.blocked(p.x, p.z):
			horde.spawn(Vector3(p.x, 0, p.z), horde.types[[0, 0, 2][i % 3]] if horde.types.size() > 2 else horde.types[0])
	var n := horde.alive_count()
	var sent := Coop.sent
	await _wait(2.0)
	var after := horde._live.filter(func(z: Zombie) -> bool: return z.human == f.human).size()
	_expect(after > n / 3, "%d of %d zombies are after the guest" % [after, n])
	_watch = false
	_shoots = true
	_bot = true
	await _wait(10.0)
	print("      %.0f kilobytes a second sent with %d zombies" % [(Coop.sent - sent) / 12.0 / 1000.0, n])
	_expect(horde.alive_count() < n, "%d of %d are left after both have shot for 10 s" % [horde.alive_count(), n])
	await _picture("host_5_fight")
	# everybody's place, written down for the guest to compare
	_rest()
	horde.frozen = true
	await _wait(1.2)
	var list := {}
	for z in horde.living():
		list[z.slot] = [z.global_position.x, z._stand, z.global_position.z, z.wounds.gone]
	var file := FileAccess.open("%s/places.json" % _folder, FileAccess.WRITE)
	file.store_string(JSON.stringify(list))
	file.close()
	await _wait(1.5)
	horde.frozen = false
	# the guest is hurt by the host's zombies, falls, and stands up again
	# the host cannot be hurt here, and a crowd round them would never leave: so they step aside
	var aside := f.human.at + Vector3(45, 0, 0)
	game.player.place(Vector3(aside.x, Ground.height(aside.x, aside.z) + 0.05, aside.z), 0.0)
	if not await _until(func() -> bool: return not f.human.alive, 12.0):
		print("      frozen %s, humans %s, guest %v shown %v flags %d, host %v" % [horde.frozen, horde.humans.map(func(h: Human) -> Array: return [h.peer, h.at, h.alive]), f.human.at, f.global_position, f._is, game.player.global_position])
		for z: Zombie in horde.living().slice(0, 14):
			print("      %d: state %d clip %s t %.2f/%.2f human %d at %v, %.1f m from the guest, quarry %s, path %d, pace %.2f" % [z.slot, z.state, z._ap.current_animation, z._t, z._length, z.human.peer, z.global_position, z.global_position.distance_to(f.human.at), z.quarry, z.path.size(), z._ap.speed_scale])
	_expect(not f.human.alive, "the guest was struck down by zombies")
	game.rifle.aim_override = false
	_watch = true
	await _wait(1.5)
	await _picture("host_6_down")
	_watch = false
	_expect(not game.player.health.is_dead() and game.waves.state != WaveLoop.OVER, "and the run goes on")
	horde.clear_all()
	game.player.place(f.global_position + Vector3(1.3, 0, 0), 0.0)
	await _wait(0.3)
	_press("interact", true)
	_expect(await _until(func() -> bool: return f.human.alive, 12.0), "the guest is back on their feet")
	_press("interact", false)
	horde.clear_all()
	game.waves.held = false
	game.waves._rest(2.0)
	_expect(await _until(func() -> bool: return game.waves.state == WaveLoop.FIGHT and horde.alive_count() > 0, 12.0), "a wave comes")
	print("      frames: %.1f ms on average, worst %.0f" % [_spent / maxi(_frames, 1) * 1000.0, _worst * 1000.0])
	# this window loses the keyboard: the menu opens, the zombies come on all the same
	_boot._show_menu(false)
	var spots := horde.living().map(func(z: Zombie) -> Vector3: return z.global_position)
	await _wait(1.0)
	_expect(not get_tree().paused and horde.living().map(func(z: Zombie) -> Vector3: return z.global_position) != spots, "the menu does not stop the zombies")
	_boot._play()
	# both fall: the run is over on both sides, and the host starts it again
	await _wait(1.5)
	_safe = false
	horde.struck_player.emit(9999.0, Vector3.ZERO)
	_expect(await _until(func() -> bool: return _boot._menu.visible, 10.0) and game.waves.state == WaveLoop.OVER, "both down: the run is over")
	await _picture("host_7_over")
	await _wait(1.0)  # the guest's menu opens a moment later, and the test wants to see it
	(_boot._menu.get_node("Restart") as Button).pressed.emit()
	await _wait(1.5)
	_expect(game.playing and f.human.alive and game.waves.state == WaveLoop.BREAK and game.waves.wallet.money < 1 and horde.alive_count() == 0, "a new run together")
	await _until(func() -> bool: return Coop.friends.is_empty(), 25.0)
	_expect(Coop.friends.is_empty() and not Coop.on() and game.waves.state != WaveLoop.OVER, "the guest has left, the host plays on")
	_finish("COOPTEST HOST")


func _guest_test() -> void:
	if Coop.relay():
		var page: TogetherPage = _boot._together
		var join := page.get_node("Join a game") as Button
		_boot._open_together()
		join.pressed.emit()
		page._type.text = "QQQQQ"
		join.pressed.emit()
		_expect(await _until(func() -> bool: return Coop.words.begins_with("There is no game"), 10.0) and Coop.role == Coop.ALONE, "a wrong code is refused")
		await _picture("guest_0_wrong")
		await _until(func() -> bool: return FileAccess.file_exists(_folder + "/code.txt"), 40.0)
		await _wait(0.3)
		page._type.text = FileAccess.get_file_as_string(_folder + "/code.txt").to_lower().insert(2, " ")
		join.pressed.emit()
	else:
		Coop.join()
	_expect(await _until(func() -> bool: return Coop.words.begins_with("You are in"), 40.0), "joins")
	_expect(await _until(func() -> bool: return Coop.is_guest(), 15.0), "the host starts the run")
	if not Coop.is_guest():
		await _finish("COOPTEST GUEST")
		return
	await _wait(1.5)
	var p := game.player
	var f := _friend_node()
	_expect(game.playing and game.waves.state == WaveLoop.BREAK and game.waves.clock > 1.0, "counts down with the host: %.1f s" % game.waves.clock)
	_expect(p.global_position.distance_to(f.global_position) < 3.0, "stands beside the host")
	p.yaw = atan2(p.global_position.x - f.global_position.x, p.global_position.z - f.global_position.z)
	await _wait(0.4)
	await _picture("guest_2_host")
	for i in 3:
		game.rifle.pull_trigger()
		await _wait(0.4)
	p.yaw += PI * 0.5
	_press("move_forward", true)
	await _wait(3.0)
	_press("move_forward", false)
	p._set_stance(Player.Stance.CROUCH)
	await _wait(2.5)
	p._set_stance(Player.Stance.STAND)
	var horde := game.horde
	_expect(await _until(func() -> bool: return horde.alive_count() > 30, 10.0), "sees the host's zombies: %d" % horde.alive_count())
	_bot = true
	var paid := [0, 0]
	horde.landed.connect(func(_k: bool, _h: bool) -> void: paid[0] += 1)
	horde.killed.connect(func(_z: Zombie, _h: bool, _d: float) -> void: paid[1] += 1)
	var before := game.waves.wallet.money
	# how evenly they move here
	var jump := 0.0
	var last := {}
	var t := 0.0
	while t < 9.0:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		t += dt
		p.health.value = p.health.maximum
		if int(t / 2.5) != int((t - dt) / 2.5):
			_picture("guest_3_fight_%d" % int(t / 2.5))
		var now := {}
		for z in horde.living():
			now[z] = z.global_position
			if last.has(z) and dt < 0.05 and z.state == Zombie.WALK:
				jump = maxf(jump, (z.global_position - (last[z] as Vector3)).length() - 6.0 * dt)
		last = now
	_expect(jump < 0.35, "nobody jumps: the longest step in a frame was %.2f m beyond a run" % maxf(jump, 0.0))
	_expect(paid[0] > 0 and paid[1] > 0 and game.waves.wallet.money > before, "%d hits and %d kills paid: $%d" % [paid[0], paid[1], game.waves.wallet.money - before])
	_rest()
	var path := "%s/places.json" % _folder
	_expect(await _until(func() -> bool: return FileAccess.file_exists(path), 15.0), "the host's list is here")
	await _wait(0.3)
	var theirs: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var worst := 0.0
	var wrong := 0
	for slot: String in theirs:
		var z := horde._all[int(slot)]
		if not z.alive() or z.wounds.gone != int(theirs[slot][3]):
			wrong += 1
			continue
		worst = maxf(worst, Vector3(z.global_position.x, z._stand, z.global_position.z).distance_to(Vector3(theirs[slot][0], theirs[slot][1], theirs[slot][2])))
	_expect(wrong == 0 and horde.alive_count() == theirs.size(), "the same %d zombies are alive with the same wounds (%d here, %d differ)" % [theirs.size(), horde.alive_count(), wrong])
	_expect(worst < 0.25, "they stand at most %.2f m from where the host has them" % worst)
	var junk := PackedByteArray()  # a packet of nonsense is passed over
	for i in 1003:
		junk.append((i * 37 + 11) % 256)
	CrowdNews.read_places(junk, horde._all)
	_expect(horde.living().all(func(z: Zombie) -> bool: return z.global_position.is_finite()), "survives nonsense")
	var blows := [0, 0.0]
	horde.struck_player.connect(func(d: float, _from: Vector3) -> void:
		blows[0] += 1
		blows[1] += d)
	_expect(await _until(func() -> bool: return p.health.is_dead(), 27.0), "struck down")
	print("      by %d blows, %.0f in all" % blows)
	await _wait(1.5)
	await _picture("guest_4_down")
	_expect(await _until(func() -> bool: return not p.health.is_dead() and p.controls_on, 12.0), "up again")
	_expect(await _until(func() -> bool: return game.waves.state == WaveLoop.FIGHT and horde.alive_count() > 0, 16.0), "the wave arrives here too: wave %d, %d zombies" % [game.waves.wave, horde.alive_count()])
	print("      frames: %.1f ms on average, worst %.0f" % [_spent / maxi(_frames, 1) * 1000.0, _worst * 1000.0])
	if Coop._line:
		print("      %.0f ms to the relay and back" % Coop._line.delay())
	await _wait(1.0)
	horde.struck_player.emit(9999.0, Vector3.ZERO)
	await _wait(0.3)
	_expect(not _boot._menu.visible, "down alone: no menu yet")
	_expect(await _until(func() -> bool: return _boot._menu.visible, 10.0) and not (_boot._menu.get_node("Restart") as Button).visible, "both down: over, and only the host can restart")
	await _picture("guest_5_over")
	_expect(await _until(func() -> bool: return game.playing and not p.health.is_dead() and game.waves.state == WaveLoop.BREAK, 10.0), "the host has started again")
	await _wait(2.0)
	(_boot._menu.get_node("Leave the game") as Button).pressed.emit()
	await _wait(0.5)
	_expect(not Coop.on() and horde.alive_count() == 0 and _boot._menu.visible, "leaves, and is back in the menu")
	_finish("COOPTEST GUEST")


func _poses() -> void:
	game.restart()
	_boot._play()
	game.waves.held = true
	game.hud.visible = false
	var f := Friend.new()
	game.add_child(f)
	f.setup(game, 2)
	var cam := Camera3D.new()
	cam.fov = 38.0
	game.add_child(cam)
	cam.make_current()
	game.rifle.visible = false
	var spot := game.player.global_position + Vector3(3, 0, -4)
	var u := Coop.GROUND
	# name, gun, going (to the right and forward), height, pitch, flags, seen from this side
	var list := [["idle", "m4", Vector3.ZERO, 1.8, 0.0, u, 0.6], ["aim", "m4", Vector3.ZERO, 1.8, 0.0, u | Coop.AIM, 0.6], ["aim_side", "m40", Vector3.ZERO, 1.8, 0.0, u | Coop.AIM, 1.57],
		["pistol", "m9", Vector3.ZERO, 1.8, 0.0, u | Coop.AIM, 0.6], ["pistol_hip", "m9", Vector3.ZERO, 1.8, 0.0, u, -0.6], ["walk", "bar", Vector3(0, 0, -1.8), 1.8, 0.0, u, 1.2], ["run", "uzi", Vector3(0, 0, -6), 1.8, 0.0, u | Coop.SPRINT, 1.0],
		["back", "spas12", Vector3(0, 0, 2), 1.8, 0.0, u, 1.2], ["left", "m82", Vector3(-2, 0, 0), 1.8, 0.0, u, 0.3], ["up", "mg42", Vector3.ZERO, 1.8, 0.8, u | Coop.AIM, 1.3], ["down", "ray", Vector3.ZERO, 1.8, -0.8, u, 1.3],
		["crouch", "m4", Vector3.ZERO, 1.15, 0.0, u | Coop.AIM, 1.0], ["crouch_walk", "m4", Vector3(0, 0, -1.2), 1.15, 0.0, u, 1.0], ["prone", "m40", Vector3.ZERO, 0.5, 0.0, u | Coop.AIM, 1.2], ["reload", "m4", Vector3.ZERO, 1.8, 0.0, u | Coop.RELOAD, 0.4],
		["climb", "m4", Vector3(0, 0.9, 0), 1.8, 0.0, Coop.CLIMB, 2.2], ["dead", "m4", Vector3.ZERO, 1.8, 0.0, Coop.DEAD, 1.0]]
	for one: Array in list:
		var at := spot
		at.y = Ground.height(at.x, at.z)
		f.put(at, 0.0)
		var t := 0.0
		while t < (2.2 if one[0] == "dead" else 1.0):
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			at += Vector3(one[2].x, 0.0, one[2].z) * d
			at.y = Ground.height(at.x, at.z) if one[0] != "climb" else at.y + one[2].y * d
			f.hear(at, 0.0, one[4], one[2], one[3], one[5], BoxGuns.ids().find(one[1]))
			var middle := f.global_position + Vector3.UP * (float(one[3]) * 0.52 if one[0] != "dead" else 0.3)
			cam.global_position = middle + Vector3(sin(one[6]), 0.12, -cos(one[6])) * 3.6
			cam.look_at(middle)
		await _picture("pose_" + one[0])
		if one[0] == "aim":  # and a shot, with its flash
			f.shoot(f.human.eye, Vector3(0, 0, -1), "m4")
			await get_tree().process_frame
			await _picture("pose_shot")
	_finish("POSES")


func _crowd_test() -> void:
	Coop.host()
	if Coop.relay():
		await _until(func() -> bool: return Coop.code != "", 10.0)
		var note := FileAccess.open(_folder + "/code.txt", FileAccess.WRITE)
		note.store_string(Coop.code)
		note.close()
	_expect(await _until(func() -> bool: return not Coop.friends.is_empty(), 45.0), "the friend is here")
	if Coop.friends.is_empty():
		await _finish("CROWDTEST")
		return
	Coop.begin()
	_safe = true
	game.waves.held = true
	await _wait(1.0)
	var horde := game.horde
	var f := _friend_node()
	for i in 2000:
		if horde.alive_count() >= 250:
			break
		var a := randf() * TAU
		var p := f.human.at + Vector3(cos(a), 0, sin(a)) * randf_range(30.0, 110.0)
		if not horde.paths.blocked(p.x, p.z):
			horde.spawn(Vector3(p.x, 0, p.z), horde.types[0])
	var n := horde.alive_count()
	_bot = true
	var before := Coop.sent
	var most := 0
	var fell := 0
	var up := true
	var t := 0.0
	while t < 30.0:
		var sec := Coop.sent
		await _wait(1.0)
		t += 1.0
		most = maxi(most, Coop.sent - sec)
		if up and not f.human.alive:
			fell += 1
		up = f.human.alive
	print("      %d zombies: %.0f kilobytes a second, %.0f at most, %.0f ms there and back" % [n, (Coop.sent - before) / 30000.0, most / 1000.0, Coop._line.delay() if Coop._line else 0.0])
	_expect(f.shots > 0 and horde.alive_count() < n, "both fight: %d shots by the friend, who fell %d times, %d zombies left" % [f.shots, fell, horde.alive_count()])
	await _picture("crowd")
	var file := FileAccess.open(_folder + "/kill", FileAccess.WRITE)
	file.close()
	var gone := Time.get_ticks_msec()
	_expect(await _until(func() -> bool: return Coop.friends.is_empty(), 25.0), "a friend whose game dies is missed after %.0f s" % ((Time.get_ticks_msec() - gone) / 1000.0))
	await _wait(2.0)
	_expect(game.playing and not Coop.on() and horde.living().all(func(z: Zombie) -> bool: return z.human == horde.humans[0]), "the host fights on, everybody is after them now")
	_finish("CROWDTEST")
