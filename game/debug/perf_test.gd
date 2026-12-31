class_name PerfTest
extends Node
## Plays the game by itself and records frame times.
## Menu: "Run 20-minute speed test". Command line, after "--":
##   --bench=SECONDS   uncapped timing, prints a summary, quits
##   --shots=FOLDER    saves a set of screenshots, quits

var game: Game
var running := false
var scripted := false
var wants_death := false
var _focus_lost := 0
var _crowd_size := 0
var _seconds := 0.0
var _t := 0.0
var _quit := false
var _minute: PackedFloat32Array = []
var _all: Array[Dictionary] = []
var _gpu := 0.0
var _cpu := 0.0
var _script := 0.0
var _label := Label.new()
var _modes := {}


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	_label.position = Vector2(24, 40)
	_label.visible = false
	layer.add_child(_label)
	add_child(layer)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_focus_lost += 1


func run_from_command_line() -> bool:
	var args := OS.get_cmdline_user_args()
	if "--playtest" not in args and not Array(args).any(func(a: String) -> bool: return a.begins_with("--perktest")):
		Data.economy.set_value("start", "gun", "m40")  # most tests were written for a rifle; the real start is the Beretta
		game.weapons.reset()
		if "--godtest" not in str(args) and "--wildtest" not in args:
			game.start_at()  # and in the open, where nothing is in the way of a shot
	for arg in args:
		if arg.begins_with("--perktest="):
			_perk_test(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--bench="):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			start(float(arg.get_slice("=", 1)), true)
			return true
		if arg.begins_with("--hold="):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			game.restart()
			game.player.pitch = -0.1
			game.rifle.aim_override = arg.ends_with("scoped")
			return true
		if arg == "--selftest":
			_self_test()
			return true
		if arg == "--buildingtest":
			_building_test()
			return true
		if arg == "--stairtest":
			_stair_test()
			return true
		if arg == "--climbtest":
			_climb_test()
			return true
		if arg == "--turrettest":
			_turret_test()
			return true
		if arg.begins_with("--laddertest"):
			_ladder_test(arg.get_slice("=", 1) if "=" in arg else "", arg.get_slice("=", 2) if arg.count("=") > 1 else "all")
			return true
		if arg.begins_with("--churchshots="):
			_church_shots(arg.get_slice("=", 1))
			return true
		if arg == "--workstest":
			_works_test()
			return true
		if arg == "--churchtest":
			_church_test()
			return true
		if arg.begins_with("--buildingshots="):
			_building_shots(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--nightshots="):
			_night_shots(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--glassshots="):
			_glass_shots(arg.get_slice("=", 1))
			return true
		if arg == "--nighttest":
			_night_test()
			return true
		if arg == "--tanktest":
			_tank_test()
			return true
		if arg.begins_with("--tankshots="):
			_tank_shots(arg.get_slice("=", 1))
			return true
		if arg == "--zombietest":
			_zombie_test()
			return true
		if arg.begins_with("--zombieshots="):
			_zombie_shots(arg.get_slice("=", 1))
			return true
		if arg == "--wavetest":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_wave_test()
			return true
		if arg.begins_with("--waveshots="):
			_wave_shots(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--worldshots="):
			_world_shots(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--typeshots="):
			_type_shots(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--balance="):  # tools/balance.sh
			_balance(arg.get_slice("=", 1), int(arg.get_slice("=", 2)))
			return true
		if arg == "--reusetest":
			_reuse_test()
			return true
		if arg.begins_with("--trialtest="):
			_trial_test(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--trialspeed"):
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_trial_speed()
			return true
		if arg.begins_with("--boxtest="):
			_box_test(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--loadpics="):
			_load_pics(arg.get_slice("=", 1), arg.get_slice("=", 2))
			return true
		if arg.begins_with("--handshots="):
			_hand_shots(arg.get_slice("=", 1), arg.get_slice("=", 2))
			return true
		if arg == "--guntest":
			_gun_test()
			return true
		if arg.begins_with("--trailshots="):
			_trail_shots(arg.get_slice("=", 1))
			return true
		if arg == "--goretest":
			_gore_test()
		if arg.begins_with("--goreshots="):
			_gore_shots(arg.trim_prefix("--goreshots="))
		if arg.begins_with("--bloodshots="):
			_trail_walk(arg.trim_prefix("--bloodshots="))
			return true
		if arg.begins_with("--minitest="):
			_mini_test(arg.get_slice("=", 1))
			return true
		if arg.begins_with("--boardtest="):
			_board_test(arg.get_slice("=", 1))
			return true
		if arg == "--throwtest":
			_throw_test()
			return true
		if arg == "--buildingbench":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_building_bench()
			return true
		if arg == "--stress":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_stress()
			return true
		if arg == "--crowd":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_crowd()
			return true
		if arg == "--wildtest":
			_wild_test()
			return true
		if arg == "--scaletest":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_scale_test()
			return true
		if arg == "--weigh":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_weigh()
			return true
		if arg == "--ablate":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_ablate()
			return true
		if arg.begins_with("--shots="):
			_shots(arg.get_slice("=", 1))
			return true
	return false


func start(seconds: float, quit_after: bool) -> void:
	_seconds = seconds
	_quit = quit_after
	_t = 0.0
	_minute.clear()
	_all.clear()
	_modes.clear()
	running = true
	RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(), true)
	if not Game.is_test():
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	game.restart()
	_fill()


## A full crowd at every distance, topped up as they fall.
func _fill() -> void:
	game.player.health.god = true
	var n: int = Data.zombies.get_value("crowd", "most_alive")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--zombies="):
			n = int(arg.get_slice("=", 1))
	_crowd_size = n
	for i in n:
		game.horde.spawn_around(4.0 + 130.0 * i / n, 12.0 + 130.0 * i / n, 0.0, PI if i % 2 else 0.6)


func _process(delta: float) -> void:
	if not running:
		return
	_t += delta
	var vp := game.get_viewport().get_viewport_rid()
	var gpu := RenderingServer.viewport_get_measured_render_time_gpu(vp)
	var cycle := fmod(_t, 20.0)
	var scoped := cycle > 10.0
	var p := game.player
	p.yaw = sin(_t * 0.35) * 0.55 if scoped else sin(_t * 0.31) * PI
	p.pitch = -0.09 if scoped else -0.12 + sin(_t * 0.5) * 0.1
	game.rifle.aim_override = scoped
	game.rifle.zoom_index = int(_t / 4.0) % 5
	if game.rifle.state.magazine < 3:
		game.rifle.reset()
	game.rifle.pull_trigger()
	for i in 2:
		if game.horde.alive_count() < _crowd_size:
			game.horde.spawn_around(70.0, 130.0)
	if _t > 1.0:
		_minute.append(delta * 1000.0)
		_gpu += gpu
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
		_script += game.horde.cost_ms
		var m: Array = _modes.get_or_add("scoped" if scoped else "unscoped", [0.0, 0])
		m[0] += gpu
		m[1] += 1
	if _t >= (_all.size() + 1) * 60.0 or _t >= _seconds:
		_close_minute()
	if _t >= _seconds:
		finish()


func _close_minute() -> void:
	if _minute.is_empty():
		return
	var s := _minute.duplicate()
	s.sort()
	var total := 0.0
	var late := 0
	for v in s:
		total += v
		late += 1 if v > 18.5 else 0
	var n := s.size()
	_all.append({"fps": 1000.0 * n / total, "p99": s[int(n * 0.99)], "worst": s[n - 1], "late": late,
		"gpu": _gpu / n, "cpu": _cpu / n, "script": _script / n, "zombies": game.horde.alive_count(), "mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0})
	_minute.clear()
	_gpu = 0.0
	_cpu = 0.0
	_script = 0.0


func finish() -> void:
	if not running:
		return
	_close_minute()
	running = false
	game.rifle.aim_override = false
	game.horde.clear_all()
	game.player.health.god = false
	var lines := PackedStringArray(["Speed test, %s preset, %s, %s" % [Settings.preset, RenderingServer.get_video_adapter_name(), get_window().size]])
	for i in _all.size():
		var a := _all[i]
		lines.append("min %2d: %5.1f fps | 99%% of frames under %.1f ms | worst %.1f ms | frames missing 60 fps: %d | draw prep %.2f ms, zombie logic %.2f ms | %d zombies | %d MB + %d MB video" % [
			i + 1, a.fps, a.p99, a.worst, a.late, a.cpu, a.script, a.zombies, a.mb, a.vram])
	var text := "\n".join(lines)
	print(text)
	var f := FileAccess.open("user://speed_test.txt", FileAccess.WRITE)
	f.store_string(text)
	f.close()
	if _quit:
		Sfx.quit_game()
		return
	_label.text = text + "\n\nSaved to " + ProjectSettings.globalize_path("user://speed_test.txt") + "\nPress Escape for the menu."
	_label.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _input(event: InputEvent) -> void:
	if not running and event.is_action_pressed("pause"):
		_label.visible = false


func _shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var p := game.player
	var r := game.rifle
	seed(5)
	var views := [["hill", 0.0, -0.10, false, 0], ["left", 0.9, -0.12, false, 0], ["behind", PI, -0.12, false, 0], ["feet", 0.4, -0.75, false, 0]]
	for v: Array in views:
		r.zoom_index = v[4]
		r.aim_override = v[3]
		for f in 60:
			if v[1] is Node3D:
				var d: Vector3 = v[1].global_position + Vector3.UP * 1.0 - p.camera.global_position
				p.yaw = atan2(-d.x, -d.z)
				p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
			else:
				p.yaw = v[1]
				p.pitch = v[2]
			await get_tree().process_frame
		await _save(folder, v[0])
	r.pull_trigger()
	for f in 5:
		await get_tree().process_frame
	await _save(folder, "shot_scoped")
	r.aim_override = false
	for f in 90:
		await get_tree().process_frame
	p.yaw = 0.0
	p.pitch = -0.08
	r.reset()
	for f in 30:
		await get_tree().process_frame
	r.pull_trigger()
	for f in 5:
		await get_tree().process_frame
	await _save(folder, "shot_hip")
	p.pitch = -0.42
	for f in 75:
		await get_tree().process_frame
	r.reset()
	r.pull_trigger()
	for f in 28:
		await get_tree().process_frame
	await _save(folder, "impact_sand")
	Sfx.quit_game()


## Plays through the real menu, mouse and keyboard path with synthetic input events.
## The god mode menu through real keys and clicks. --godtest=FOLDER
func godtest(boot: Node, folder: String) -> void:
	scripted = true
	wants_death = true
	DirAccess.make_dir_recursive_absolute(folder)
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var page: GodPage = boot._god_page
	var press := func(n: String) -> void:
		var b: Button = page.find_child(n, true, false)
		(b.find_parent("*ScrollContainer*") as ScrollContainer).ensure_control_visible(b) if b.find_parent("*ScrollContainer*") else null
		await _frames(2)
		await _click(b.get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
		await _frames(2)
	var p := game.player
	var w := game.waves
	await _wait(0.5)
	await _click((boot.get_node("Layer/Menu/Play") as Button).get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	await _wait(0.3)
	expect.call(game.playing and not w.tested, "a normal run counts for records")
	await _key(KEY_TAB, 0.05)
	await _frames(3)
	expect.call(page.visible and not game.playing and get_tree().paused, "Tab opens the menu and stops the game")
	await _save(folder, "god_menu", get_window())
	await press.call("money")
	await press.call("health")
	await press.call("magazine")
	page._wave.grab_focus()
	for k: int in [KEY_1, KEY_2]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.unicode = k
		e.pressed = true
		Input.parse_input_event(e)
		e = e.duplicate()
		e.pressed = false
		Input.parse_input_event(e)
		await _frames(2)
	expect.call(page._wave.text == "12", "typing a wave number works (%s)" % page._wave.text)
	await _key(KEY_ENTER, 0.05)
	await _wait(2.6)
	expect.call(not page.visible and game.playing and w.wave == 12 and w.state == WaveLoop.FIGHT, "Return goes straight to wave 12 (at %d)" % w.wave)
	expect.call(w.wallet.money >= 50000 and w.tested and p.health.god, "money, health, and no records in this run")
	var m: int = game.rifle.state.magazine
	game.rifle.pull_trigger()
	await _frames(3)
	expect.call(game.rifle.state.magazine == m, "the magazine stays full")
	await _save(folder, "god_wave12", get_window())
	await _key(KEY_TAB, 0.05)
	await _frames(3)
	await press.call("Kill all")
	expect.call(game.horde.alive_count() == 0, "kill all")
	await press.call("Finish this wave")
	await press.call("All perks")
	expect.call(Perks.owned.size() == Perks.ids().size(), "every perk")
	var most := p.health.maximum
	await press.call("No perks")
	expect.call(Perks.owned.is_empty() and p.health.maximum < most, "and none again")
	await press.call("frozen")
	await press.call("Bring them")
	expect.call(game.horde.alive_count() == 10, "ten zombies come (%d)" % game.horde.alive_count())
	await press.call("Minigun")
	expect.call(game.turrets.carrying and game.playing, "a minigun in the hands")
	await _wait(0.6)
	var z := game.horde.living()[0]
	var at := z.global_position
	await _wait(0.6)
	expect.call(z.global_position.distance_to(at) < 0.01 and w.wave == 12, "zombies stand still and the wave waits")
	game.turrets.reset()
	for where in page.cheats.places():
		await _key(KEY_TAB, 0.05)
		await _frames(3)
		await press.call(where)
		await _wait(0.7)
		expect.call(p.is_on_floor(), "taken to: %s (%.1f, %.1f, %.1f)" % [where, p.global_position.x, p.global_position.y, p.global_position.z])
		await _save(folder, "god_at_" + where)
	await _key(KEY_TAB, 0.05)
	await _frames(3)
	await press.call("All off")
	expect.call(not p.health.god and not game.horde.frozen and not page.cheats.on.values().has(true), "all off")
	await _key(KEY_TAB, 0.05)
	await _wait(0.2)
	expect.call(game.playing, "Tab closes it again")
	game.weapons.give("m4")
	game._harm(1e6, p.global_position)
	await _wait(2.3)
	expect.call(boot._menu.visible and p.health.is_dead(), "dead")
	await _click((boot.get_node("Layer/Menu/God mode") as Button).get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	await _frames(3)
	page._wave.text = "5"
	await press.call("Go to this wave")
	await _wait(2.6)
	expect.call(game.playing and not p.health.is_dead() and w.wave == 5 and "m4" in game.weapons.guns, "from death to wave 5, guns and all")
	game._harm(1e6, p.global_position)
	await _wait(2.3)
	await _click((boot.get_node("Layer/Menu/God mode") as Button).get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	await _frames(3)
	await press.call("Come back to life")
	await _wait(0.4)
	expect.call(game.playing and not p.health.is_dead() and w.wave == 5 and w.state == WaveLoop.FIGHT, "back to life in the same wave")
	print("GODTEST PASSED" if bad[0] == 0 else "GODTEST FAILED %d" % bad[0])
	Sfx.quit_game()


func playtest(boot: Node) -> void:
	scripted = true
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var p := game.player
	var r := game.rifle
	var dir := OS.get_environment("SHOTS")
	await _wait(0.5)
	if dir:
		await _save(dir, "menu", get_window())
	var play: Button = boot.get_node("Layer/Menu/Play")
	await _click(play.get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	expect.call(game.playing, "Play button starts the game")
	expect.call(r.gun == "m9" and r.state.magazine == 15, "you start with the Beretta")
	game.weapons.guns = PackedStringArray(["m40"])  # the rest of this test needs a scope and a bolt
	r.reset("m40")
	expect.call(game.waves.state == WaveLoop.BREAK and game.crates.on_map().size() >= 2, "countdown runs and %d crates are out" % game.crates.on_map().size())
	if dir:
		await _save(dir, "countdown", get_window())
	await _wait(0.4)
	var yaw := p.yaw
	var m := InputEventMouseMotion.new()
	m.relative = Vector2(200, 0)
	Input.parse_input_event(m)
	await _wait(0.1)
	expect.call(p.yaw < yaw - 0.05, "mouse turns the view")
	var at := p.global_position
	await _key(KEY_W, 1.0)
	expect.call(p.global_position.distance_to(at) > 2.0, "W walks (%.1f m)" % p.global_position.distance_to(at))
	at = p.global_position
	_hold(KEY_SHIFT, true)
	await _key(KEY_S, 0.1)
	await _key(KEY_W, 1.0)
	_hold(KEY_SHIFT, false)
	expect.call(p.global_position.distance_to(at) > 4.0, "Shift sprints (%.1f m)" % p.global_position.distance_to(at))
	_hold(KEY_SPACE, true)
	await _wait(0.2)
	_hold(KEY_SPACE, false)
	expect.call(p.velocity.y != 0.0 and not p.is_on_floor(), "Space jumps")
	await _wait(1.0)
	await _key(KEY_C, 0.05)
	await _wait(0.8)
	expect.call(p._height < 1.25, "C crouches (%.2f m tall)" % p._height)
	await _key(KEY_Z, 0.05)
	await _wait(1.2)
	expect.call(p._height < 0.6, "Z goes prone (%.2f m tall)" % p._height)
	await _key(KEY_Z, 0.05)
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _wait(0.6)
	expect.call(r.scoped, "right mouse opens the scope")
	var z := r.zoom()
	_mouse(MOUSE_BUTTON_WHEEL_UP, true)
	_mouse(MOUSE_BUTTON_WHEEL_UP, false)
	await _wait(0.2)
	expect.call(r.zoom() > z, "wheel zooms in (%d to %d)" % [z, r.zoom()])
	_hold(KEY_SHIFT, true)
	await _wait(1.2)
	expect.call(r.holding_breath and r.breath < 0.9, "Shift holds breath while scoped")
	var pitch := p.camera.global_rotation.x
	_mouse(MOUSE_BUTTON_LEFT, true)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(0.06)
	expect.call(r.state.magazine == 4, "left mouse fires")
	expect.call(p.camera.global_rotation.x > pitch + 0.002, "recoil kicks the view up")
	_hold(KEY_SHIFT, false)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _wait(1.4)
	expect.call(not r.scoped and r.state.can_fire(), "scope closes and the bolt has cycled")
	await _key(KEY_R, 0.05)
	await _wait(4.2)
	expect.call(r.state.magazine == 5 and r.state.reserve == 44, "R reloads (%d / %d)" % [r.state.magazine, r.state.reserve])
	await _key(KEY_2, 0.05)
	expect.call(game.weapons.slot == 0, "2 does nothing with one gun carried")
	await _key(KEY_1, 0.05)
	game.weapons.give("uzi")
	await _wait(1.2)
	expect.call(r.gun == "uzi" and r.stow == 0.0 and game.weapons.guns.size() == 2, "a second gun goes in slot 2")
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, false)
	await _wait(1.2)
	expect.call(r.gun == "m40" and r.stow == 0.0 and r.state.reserve == 44, "wheel swaps back to the M40, ammo as it was left")
	expect.call(game.waves.wave == 1 and game.horde.alive_count() > 0 and game.waves.left() == 6, "wave 1 has started (%d of 6 on the map)" % game.horde.alive_count())
	var crate: Node3D = game.crates.on_map()[0]
	var ammo := r.state.reserve
	p.place(crate.global_position + Vector3(1.2, 0.4, 0.8), 0.0)
	await _wait(0.4)
	_look_at(crate.global_position + Vector3.UP * 0.3)
	await _wait(0.2)
	if dir:
		await _save(dir, "crate", get_window())
	await _key(KEY_E, 0.05)
	expect.call(r.state.reserve == ammo + 10 and not crate.visible, "E takes the ammo (%d to %d)" % [ammo, r.state.reserve])
	await _key(KEY_EQUAL, 0.05)
	expect.call(game.waves.shown() == 2 and game.waves.tested, "debug key skips to wave 2 and stops records")
	game.waves.tested = false
	await _key(KEY_ESCAPE, 0.05)
	expect.call(get_tree().paused and not game.playing, "Escape pauses")
	var frozen_at := []
	for i in 2:
		if i:
			await _wait(2.0)
		frozen_at.append([game.waves.clock, game.wind.velocity, p.global_position, r.state.phase_time] + game.horde.living().map(func(q: Zombie) -> Vector3: return q.global_position))
	expect.call(frozen_at[0] == frozen_at[1], "nothing moves while paused: clock %.2f to %.2f, wind %s to %s" % [frozen_at[0][0], frozen_at[1][0], frozen_at[0][1], frozen_at[1][1]])
	var going := []
	for n: Node in game.find_children("*", "", true, false) + Sfx.find_children("*", "", true, false) + [game, Sfx, game.hud]:
		if n.can_process() and (n.is_processing() or n.is_physics_processing() or (n is GPUParticles3D) or ("playing" in n and n.playing)):
			going.append(n.name)
	expect.call(going.is_empty(), "nothing in the game keeps running while paused: %s" % [going])
	expect.call((boot.get_node("Layer/Menu/Play") as Button).text == "Resume" and (boot.get_node("Layer/Menu") as Control).visible, "the pause menu shows")
	await _key(KEY_ESCAPE, 0.05)
	expect.call(game.playing, "Escape resumes")
	# stand still and let them win
	wants_death = true
	game.waves.clock = 99.0
	game.waves.score.kill("shambler", true, 300.0)
	p.place(game.spawn, 0.0)
	game.horde.clear_all()
	for i in 6:
		game.horde.spawn_around(4.0, 6.0, p.yaw, 1.0)
	var clock := 0.0
	var hurt_once := false
	while not p.health.is_dead() and clock < 40.0:
		await _wait(0.1)
		clock += 0.1
		if not hurt_once and p.health.share() < 0.7:
			hurt_once = true
			if dir:
				await _save(dir, "hurt", get_window())
	expect.call(p.health.is_dead(), "zombies kill a player who stands still (%.0f s)" % clock)
	await _wait(2.2)
	if dir:
		await _save(dir, "death", get_window())
	var menu: Control = boot.get_node("Layer/Menu")
	expect.call(menu.visible and (menu.get_child(0) as Label).text == "You died" and not menu.get_node("Play").visible and (menu.get_node("Quit") as Control).get_global_rect().end.y < 800.0, "death screen appears and fits")
	var saved := Score.new(Data.score, "user://test_best.cfg")
	expect.call("250" in (menu.get_node("Results") as Label).text and saved.best_points >= 250, "results shown and best score saved (%d)" % saved.best_points)
	await _key(KEY_ESCAPE, 0.05)
	expect.call(not game.playing, "Escape does not skip death")
	var from := Time.get_ticks_usec()
	game.restart()
	var took := (Time.get_ticks_usec() - from) / 1000.0
	expect.call(took < 8.0, "restart takes %.1f ms, no reload" % took)
	await _click((menu.get_node("Restart") as Control).get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	expect.call(game.playing and p.health.share() == 1.0 and p.down == 0.0 and r.state.magazine == 15 and r.state.reserve == 105 and game.weapons.guns.size() == 1 and game.waves.score.points == 0 and game.waves.shown() == 1, "Restart button starts fresh (playing %s, health %.2f, down %.2f, %d / %d, score %d, wave %d)" % [game.playing, p.health.share(), p.down, r.state.magazine, r.state.reserve, game.waves.score.points, game.waves.shown()])
	print("PLAYTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _hold(key: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func _key(key: Key, seconds: float) -> void:
	_hold(key, true)
	await _wait(seconds)
	_hold(key, false)
	await _wait(0.05)


func _mouse(button: MouseButton, down: bool, at := Vector2.ZERO) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)


func _click(at: Vector2) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.global_position = at
	Input.parse_input_event(m)
	await _wait(0.1)
	_mouse(MOUSE_BUTTON_LEFT, true, at)
	await _wait(0.05)
	_mouse(MOUSE_BUTTON_LEFT, false, at)
	await _wait(0.1)


## Fires real bullets in the real level, then tries to climb out of the map.
func _self_test() -> void:
	var bad := 0
	var b := game.bullets
	var hits: Array = []
	b.hit.connect(func(i: Dictionary) -> void: hits.append(i))
	game.wind.frozen = true
	var eye := game.player.camera.global_position
	game.player.health.god = true
	for d in range(100, 301, 40):
		var z: Zombie = null
		for i in 400:  # a spot at this distance the hill does not hide
			game.horde.clear_all()
			var a := randf_range(-1.2, 1.2)
			var p := Vector2(eye.x - sin(a) * d, eye.z - cos(a) * d)
			if maxf(absf(p.x), absf(p.y)) < Ground.EDGE + 15.0 and not game.horde.hidden(p):
				var sight := PhysicsRayQueryParameters3D.create(eye, Vector3(p.x, Ground.height(p.x, p.y) + 1.3, p.y))
				if not game.get_world_3d().direct_space_state.intersect_ray(sight).is_empty():
					continue  # a rock or a wreck in the way
				z = game.horde.spawn(Vector3(p.x, 0, p.y))
				break
		if not z:
			bad += 1
			print("FAIL  no open spot at %d m" % d)
			continue
		await _frames(2)
		game.horde.frozen = true
		for w: Vector3 in [Vector3.ZERO, Vector3(6, 0, 0), Vector3(-5, 0, 3)]:
			game.wind.velocity = w
			game.wind.speed = w.length()
			var goal := z.part_position(Wounds.HEAD)
			var look := Basis.looking_at(goal - eye)
			# hold off by the calculated drop and drift, as a player would with the reticle
			for i in 4:
				look = Basis.looking_at((-look.z * eye.distance_to(goal) - _miss(game.rifle.flight, eye, look, goal, w)).normalized())
			hits.clear()
			b.fire(eye, look, 0.0, game.rifle.flight)
			for f in 70:
				await get_tree().physics_frame
				if hits:
					break
			var ok: bool = hits.size() == 1 and hits[0].get("part", -1) == Wounds.HEAD
			bad += 0 if ok else 1
			print("%s  head at %d m, wind %s, flight %.2f s" % ["ok  " if ok else "FAIL", d, w, hits[0].time if hits else -1.0])
			if not ok and hits:
				print("      struck %s part %s, %.2f m from the head" % [hits[0].collider, hits[0].get("part", -1), hits[0].position.distance_to(goal)])
		game.horde.frozen = false
	game.wind.frozen = false
	game.horde.clear_all()
	Engine.time_scale = 6.0
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var dir := Vector3(sin(a), 0, -cos(a))
		var e := 275.0 / pow(pow(absf(dir.x), 4.0) + pow(absf(dir.z), 4.0), 0.25)
		var at := dir * e
		game.player.place(Vector3(at.x, Ground.height(at.x, at.z) + 0.3, at.z), -a)
		game.player.controls_on = true
		for k in ["move_forward", "sprint"]:
			Input.action_press(k)
		for s in 12:
			Input.action_press("jump")
			await get_tree().create_timer(1.0).timeout
			Input.action_release("jump")
			await get_tree().create_timer(0.7).timeout
		for k in ["move_forward", "sprint"]:
			Input.action_release(k)
		var p := game.player.global_position
		var inside := pow(pow(absf(p.x), 4.0) + pow(absf(p.z), 4.0), 0.25) <= Ground.STOP + 1.0 and p.y > Ground.height(p.x, p.z) - 0.5
		bad += 0 if inside else 1
		print("%s  border run %d: from %.0f m to %.0f m out, height %.0f" % ["ok  " if inside else "FAIL", i, at.length(), Vector2(p.x, p.z).length(), p.y])
	Engine.time_scale = 1.0
	print("SELFTEST ", "PASSED" if bad == 0 else "FAILED %d" % bad)
	Sfx.quit_game(1 if bad else 0)


func _miss(bal: Ballistics, eye: Vector3, look: Basis, goal: Vector3, w: Vector3) -> Vector3:
	var pos := eye
	var vel := bal.launch_velocity(look)
	var forward := (goal - eye).normalized()
	while true:
		var n := bal.advance(pos, vel, w, bal.step)
		if (n[0] - goal).dot(forward) >= 0.0:
			var f := (goal - pos).dot(forward) / (n[0] - pos).dot(forward)
			return pos.lerp(n[0], f) - goal
		pos = n[0]
		vel = n[1]
	return Vector3.ZERO


## Times the same two views with features switched off one at a time.
## A player without a plan: real keys pressed at random beside every shop, turret, tank and zombie, with deaths, pauses and
## restarts at any moment. The game must stay sane throughout. `--seed=N` repeats a run.
func _wild_test() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			dice.seed = int(a.get_slice("=", 1))
	await _begin_quiet()
	var bad := {}
	var p := game.player
	var w := game.waves
	var b := game.building
	var t := game.tank
	var money: int = w.wallet.money
	var last := ""
	var wrong := func(what: String) -> void:
		if what not in bad:
			print("FAIL  %s (after %s)" % [what, last])
		bad[what] = bad.get(what, 0) + 1
	var keys := [KEY_E, KEY_E, KEY_E, KEY_F, KEY_L, KEY_R, KEY_1, KEY_2, KEY_3, KEY_C, KEY_Z, KEY_SPACE]
	var holds := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT]
	var spots: Array[Callable] = [func() -> Vector3: return game.box.global_position]
	for g in game.wall_guns:
		spots.append(func() -> Vector3: return g.global_position)
	for k: String in game.turrets._shops:
		spots.append(func() -> Vector3: return game.turrets._shops[k].global_position)
	for k: String in game.perks._machines:
		spots.append(func() -> Vector3: return game.perks._machines[k].node.global_position)
	spots.append(func() -> Vector3: return game.lamps._rack.global_position)
	for i in 3:
		spots.append(func() -> Vector3: return t.global_position)
	var began := Time.get_ticks_msec()
	var acts := 0
	var lives := 0
	while Time.get_ticks_msec() - began < 100000:
		acts += 1
		var roll := dice.randf()
		w.wallet.money = maxi(w.wallet.money, dice.randi_range(0, 20000))
		if roll < 0.22 and not t.manned:
			var at: Vector3 = spots[dice.randi() % spots.size()].call()
			var side := Vector3.RIGHT.rotated(Vector3.UP, dice.randf() * TAU) * (3.2 if at == t.global_position else 1.3)
			if not (b.near(at.x, at.z) and b._shut(clampi(roundi((at.y - b.position.y) / b._storey), 0, 3), Vector2(b.to_local(at + side).x, b.to_local(at + side).z))):
				p.place(at + side + Vector3.UP * 0.15, 0.0)
			_look_at(at + Vector3.UP * 0.8)
			last = "going to %.0f, %.0f, %.0f" % [at.x, at.y, at.z]
		elif roll < 0.62:
			var k: Key = keys[dice.randi() % keys.size()]
			last = "key " + OS.get_keycode_string(k)
			await _key(k, dice.randf_range(0.02, 0.2))
		elif roll < 0.74:
			var k: Key = holds[dice.randi() % holds.size()]
			last = "holding " + OS.get_keycode_string(k)
			await _key(k, dice.randf_range(0.2, 0.9))
		elif roll < 0.88:
			last = "mouse"
			var side := MOUSE_BUTTON_LEFT if dice.randf() < 0.6 else MOUSE_BUTTON_RIGHT
			_mouse(side, true)
			await _wait(dice.randf_range(0.05, 0.7))
			_mouse(side, false)
		elif roll < 0.93:
			last = "zombies"
			game.horde.spawn_around(5.0, 14.0, 0.0, TAU)
			game.horde.spawn_around(5.0, 14.0, 0.0, TAU)
		elif roll < 0.95:
			last = "wave"
			w.skip_to(dice.randi_range(1, 14))
			w.clock = minf(w.clock, 0.5)
		elif roll < 0.97:
			last = "pause"
			get_tree().paused = true
			await get_tree().create_timer(0.3, true).timeout
			get_tree().paused = false
		else:
			last = "death" if dice.randf() < 0.6 else "restart in mid-game"
			if last == "death":
				game._harm(1e6, p.global_position + Vector3.FORWARD)
				await _wait(dice.randf_range(0.0, 2.0))
			game.restart()
			game.set_playing(true)
			lives += 1
			if t.manned or p.vehicle or not t.boarders.is_empty(): wrong.call("the tank is still taken after a restart")
			if game.turrets.carrying or game.lamps.carrying or p.hands_full: wrong.call("hands still full after a restart")
			if game.turrets.standing().size() > 0: wrong.call("turrets left after a restart")
			if w.wallet.money != money: wrong.call("money after a restart is %d" % w.wallet.money)
			if p.health.share() < 1.0: wrong.call("health after a restart")
			if game.horde.alive_count() > 0: wrong.call("zombies left after a restart")
			if game.weapons.guns.size() != 1: wrong.call("%d guns after a restart" % game.weapons.guns.size())
			await _wait(0.3)
			if not game.rifle.visible: wrong.call("no gun in hand after a restart")
		await _wait(0.05)
		if p.health.is_dead():
			await _wait(0.5)
			game.restart()
			game.set_playing(true)
			continue
		var at := p.global_position
		if not at.is_finite() or not p.camera.global_transform.is_finite(): wrong.call("the player's place is not a number")
		elif at.y < Ground.height(at.x, at.z) - 0.5 and not t.manned: wrong.call("the player is %.1f m under the ground" % (Ground.height(at.x, at.z) - at.y))
		if absf(at.x) > 352.0 or absf(at.z) > 352.0: wrong.call("the player left the map")
		if not p.get_viewport().get_camera_3d(): wrong.call("no camera")
		if w.wallet.money < 0: wrong.call("money below zero")
		if game.weapons.guns.size() > 3: wrong.call("more than three guns")
		if Engine.time_scale != 1.0: wrong.call("time runs at %.1f" % Engine.time_scale)
		if t.manned and (game.turrets.carrying or game.lamps.carrying): wrong.call("carrying something inside the tank")
		if game.turrets.carrying and game.lamps.carrying: wrong.call("carrying a turret and a lamp")
		if not t.manned and not p.hands_full and not game.rifle.visible and game.weapons.ready_(): wrong.call("the gun is missing")
		for z in game.horde.living():
			if not z.global_position.is_finite(): wrong.call("a zombie's place is not a number")
			if z.state == Zombie.BOARD and not z in t.boarders: wrong.call("a zombie climbs without the tank knowing")
	print("%d actions, %d lives" % [acts, lives])
	print("WILDTEST %s" % ("PASSED" if bad.is_empty() else "FAILED %d" % bad.size()))
	Sfx.quit_game()


## What a lower render scale gains in a full crowd, and whether changing it is felt.
func _scale_test() -> void:
	await _begin_quiet()
	var p := game.player
	p.health.god = true
	var road: PackedVector3Array = game.get_node("Desert/Road").get_meta("line")
	var to := road[140] - road[80]
	p.place(road[80] + Vector3.UP * 0.4, atan2(-to.x, -to.z))
	p.pitch = -0.04
	game.horde.frozen = true
	for i in 250:
		game.horde.spawn_around(6.0 + i / 3.0, 8.0 + i / 3.0, p.yaw, 0.6)
	await _wait(1.5)
	for scale: float in ([0.67, 0.5, 0.67] if "--looks" not in " ".join(OS.get_cmdline_user_args()) else []):
		game.get_viewport().scaling_3d_scale = scale
		var worst := 0.0
		var last := Time.get_ticks_usec()
		for i in 12:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			worst = maxf(worst, (now - last) / 1000.0)
			last = now
		var from := Time.get_ticks_usec()
		for i in 110:
			await get_tree().process_frame
		print("SCALE %.2f: %.2f ms a frame, longest right after the change %.1f ms" % [scale, (Time.get_ticks_usec() - from) / 110000.0, worst])
	var vp := game.get_viewport()
	var bushes := game.get_node("Desert/Scatter").get_children().filter(func(c: Node) -> bool: return c.name.begins_with("bush"))
	var shade := func(who: Array, on: int) -> void:
		for g: GeometryInstance3D in who:
			g.cast_shadow = on
	var bodies := game.horde._all.map(func(z: Zombie) -> MeshInstance3D: return z._body)
	var far_bodies := game.horde.living().filter(func(z: Zombie) -> bool: return z.flat().distance_to(game.horde.target_flat()) > 40.0).map(func(z: Zombie) -> MeshInstance3D: return z._body)
	var tries := {"nothing": [func() -> void: pass, func() -> void: pass],
		"detail 1.5": [func() -> void: vp.mesh_lod_threshold = 1.5, func() -> void: vp.mesh_lod_threshold = 1.0],
		"detail 2.5": [func() -> void: vp.mesh_lod_threshold = 2.5, func() -> void: vp.mesh_lod_threshold = 1.0],
		"no zombies": [func() -> void: game.horde.visible = false, func() -> void: game.horde.visible = true],
		"no zombie shadows": [func() -> void: shade.call(bodies, 0), func() -> void: shade.call(bodies, 1)],
		"no zombie shadows past 40 m": [func() -> void: shade.call(far_bodies, 0), func() -> void: shade.call(far_bodies, 1)],
		"no bush shadows": [func() -> void: shade.call(bushes, 0), func() -> void: shade.call(bushes, 1)],
		"no bushes": [func() -> void: for g: Node3D in bushes: g.visible = false, func() -> void: for g: Node3D in bushes: g.visible = true],
		"2 shadow splits": [func() -> void: game.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS, func() -> void: game.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS],
		"no shadows": [func() -> void: game.sun.shadow_enabled = false, func() -> void: game.sun.shadow_enabled = true],
		"no ambient occlusion": [func() -> void: game.environment.ssao_enabled = false, func() -> void: game.environment.ssao_enabled = true],
		"no hands or gun": [func() -> void: game.weapons.visible = false, func() -> void: game.weapons.visible = true]}
	for o in OS.get_cmdline_user_args():
		if o.begins_with("--looks="):  # pictures of the visible savings
			var b := game.building
			var sets := {"now": func() -> void: pass,
				"no_ao": func() -> void: game.environment.ssao_enabled = false,
				"full_smoothing": func() -> void: vp.use_taa = false; vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL,
				"detail": func() -> void: vp.mesh_lod_threshold = 2.5}
			for view in 2:
				if view == 1:
					p.place(b.to_global(Vector3(9.0, 0.2, 15.0)), 0.0)
					_look_at(b.to_global(Vector3(-2.0, 3.0, 0.0)))
				for k: String in sets:
					sets[k].call()
					await _frames(60)
					var from := Time.get_ticks_usec()
					await _frames(120)
					print("LOOK %d %s %.2f ms" % [view, k, (Time.get_ticks_usec() - from) / 120000.0])
					await _save(o.get_slice("=", 1), "%d_%s" % [view, k], get_window())
					game.environment.ssao_enabled = true
					vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
					vp.use_taa = true
					vp.mesh_lod_threshold = 1.0
			game.horde.frozen = false  # everything in motion: walking zombies, the player turning, then through the scope
			p.place(b.to_global(Vector3(9.0, 0.2, 15.0)), 0.0)
			for scoped: bool in [false, true]:
				game.rifle.aim_override = scoped
				for k: String in ["now", "full_smoothing"]:
					sets[k].call()
					_look_at(b.to_global(Vector3(-14.0, 2.0, 60.0)))
					if scoped:  # a row of them 120 m off, held still so that both pictures show the same
						if k == "now":
							game.horde.clear_all()
							p.place(game.spawn, 0.0)
							for i in 7:
								game.horde.spawn(road[95] + Vector3(i * 1.3 - 4.0, 0, (i % 3) * 1.5))
							await _frames(30)
							game.horde.frozen = true
						_look_at(game.horde.living()[3].part_position(Wounds.HEAD))
						p.yaw += 0.012  # it turns back onto them
						await _frames(60)
						await _save(o.get_slice("=", 1), "still_scope_" + k, get_window())
					await _frames(60)
					for f in 40:
						p.yaw += (-0.0003 if scoped else 0.010)
						await get_tree().process_frame
					await _save(o.get_slice("=", 1), "turn_%s_%s" % ["scope" if scoped else "hip", k], get_window())
					vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
					vp.use_taa = true
			Sfx.quit_game()
			return
	var clock := func() -> float:
		await _frames(12)
		var from := Time.get_ticks_usec()
		await _frames(60)
		return (Time.get_ticks_usec() - from) / 60000.0
	var before: float = await clock.call()
	for k: String in tries:
		tries[k][0].call()
		var ms: float = await clock.call()
		var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6
		tries[k][1].call()
		var after: float = await clock.call()
		print("SCALE saves %5.2f ms, %.2f M triangles: %s" % [(before + after) * 0.5 - ms, tris, k])
		before = after
	Sfx.quit_game()


## What each thing in the world costs: hides one after the other, the full picture measured in between.
func _weigh() -> void:
	await _begin_quiet()
	game.hud.visible = false
	var parts: Array[Node3D] = []
	for holder: Node in [game, game.get_node("Desert"), game.get_node("Desert/Scatter"), game.building]:
		for c in holder.get_children():
			if c is Node3D and c.visible and not c is Camera3D and c != game.player and c != game.building and c.name not in ["Desert", "Scatter"] and (c is GeometryInstance3D or c.find_children("*", "GeometryInstance3D", true, false)):
				parts.append(c)
	parts.append(game.building)
	var kinds := {}
	for c in game.get_node("Desert/Scatter").get_children():
		kinds.get_or_add(c.name.rstrip("0123456789_"), []).append(c)
		parts.erase(c)
	var measure := func() -> Array:
		await get_tree().create_timer(0.15).timeout
		var from := Time.get_ticks_usec()
		var n := Engine.get_frames_drawn()
		await get_tree().create_timer(0.55).timeout
		return [(Time.get_ticks_usec() - from) / 1000.0 / (Engine.get_frames_drawn() - n), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
	var full: Array = await measure.call()
	for c in parts if "--all" in OS.get_cmdline_user_args() else []:
		c.visible = false
		var without: Array = await measure.call()
		c.visible = true
		var again: Array = await measure.call()
		if absf((full[0] + again[0]) * 0.5 - without[0]) > 0.15 or full[1] - without[1] > 8:
			print("WEIGH %5.2f ms %4d draws %6d k tris  %s" % [(full[0] + again[0]) * 0.5 - without[0], full[1] - without[1], (full[2] - without[2]) / 1000, c.get_path()])
		full = again
	for k: String in kinds:
		for c: Node3D in kinds[k]:
			c.visible = false
		var without: Array = await measure.call()
		for c: Node3D in kinds[k]:
			c.visible = true
		var again: Array = await measure.call()
		print("WEIGH %5.2f ms %4d draws %6d k tris  all %s" % [(full[0] + again[0]) * 0.5 - without[0], full[1] - without[1], (full[2] - without[2]) / 1000, k])
		full = again
	print("WEIGH full %.2f ms, %d parts" % [full[0], parts.size()])
	Sfx.quit_game()


func _ablate() -> void:
	var vp := game.get_viewport() as SubViewport
	var scatter: Node3D = game.get_node("Desert/Scatter")
	var ground: Node3D = game.get_node("Desert/Ground")
	var plain := StandardMaterial3D.new()
	var tests := {"baseline": [func() -> void: pass, func() -> void: pass],
		"no shimmer": [func() -> void: game.shimmer.visible = false, func() -> void: game.shimmer.visible = true],
		"no shadows": [func() -> void: game.sun.shadow_enabled = false, func() -> void: game.sun.shadow_enabled = true],
		"no scatter": [func() -> void: scatter.visible = false, func() -> void: scatter.visible = true],
		"no glow": [func() -> void: game.environment.glow_enabled = false, func() -> void: game.environment.glow_enabled = true],
		"no dust": [func() -> void: game.effects.visible = false, func() -> void: game.effects.visible = true],
		"no rifle": [func() -> void: game.rifle.visible = false, func() -> void: game.rifle.visible = true],
		"plain ground": [func() -> void: for c: MeshInstance3D in ground.get_children(): c.material_override = plain,
			func() -> void: for c: MeshInstance3D in ground.get_children(): c.material_override = null],
		"no smoothing": [func() -> void: vp.use_taa = false, func() -> void: vp.use_taa = true],
		"quarter render size": [func() -> void: vp.scaling_3d_scale *= 0.5, func() -> void: vp.scaling_3d_scale *= 2.0],
		"nothing 3D": [func() -> void: vp.disable_3d = true, func() -> void: vp.disable_3d = false]}
	var fsz := vp.size
	tests["MetalFX spatial + MSAA 2x"] = [func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL; vp.use_taa = false; vp.msaa_3d = Viewport.MSAA_2X,
		func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; vp.use_taa = true; vp.msaa_3d = Viewport.MSAA_DISABLED]
	tests["full smoothing (MetalFX)"] = [func() -> void: vp.use_taa = false; vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL,
		func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; vp.use_taa = true]
	tests["output 1600 lines"] = [func() -> void: vp.size = Vector2i(2560, 1600), func() -> void: vp.size = fsz]
	print("vsync %d, most fps %d" % [DisplayServer.window_get_vsync_mode(), Engine.max_fps])
	print("ABLATE %s window %s view %s" % [Settings.preset, get_window().size, vp.size])
	for scoped: bool in [false, true]:
		game.restart()
		game.player.pitch = -0.1
		game.rifle.zoom_index = 1
		game.rifle.aim_override = scoped
		await get_tree().create_timer(1.0).timeout
		for t: String in tests:
			tests[t][0].call()
			await get_tree().create_timer(0.4).timeout
			var from := Time.get_ticks_usec()
			var n := Engine.get_frames_drawn()
			await get_tree().create_timer(1.3).timeout
			print("%s | %-28s %6.2f ms | %d draws %.2f M tris" % ["scoped  " if scoped else "unscoped", t, (Time.get_ticks_usec() - from) / 1000.0 / (Engine.get_frames_drawn() - n),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
			tests[t][1].call()
	Sfx.quit_game()


func _save(folder: String, shot: String, from: Viewport = null) -> void:
	await RenderingServer.frame_post_draw
	var img := (from if from else get_viewport()).get_texture().get_image()
	img.resize(1440, 1440 * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
	DirAccess.make_dir_recursive_absolute(folder)
	img.save_jpg("%s/%s.jpg" % [folder, shot], 0.9)


func _look_at(at: Vector3) -> void:
	var p := game.player
	var d := at - p.camera.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())


## Real bullets at every body part, then boulders in the way, then a crowd.
func _zombie_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var h := game.horde
	game.restart()
	game.player.health.god = true
	game.wind.frozen = true
	var eye := game.player.camera.global_position
	var names := ZombieRig.PART_NAMES
	var tried := PackedInt32Array()
	var covered := PackedInt32Array()
	tried.resize(Wounds.PARTS)
	covered.resize(Wounds.PARTS)
	# how often each part is behind another, over many poses and both distances
	for i in 150:
		h.clear_all()
		var a := randf_range(-0.6, 0.6)
		var z := h.spawn(Vector3(-sin(a), 0, -cos(a)) * (60.0 if i % 2 else 200.0))
		await get_tree().process_frame
		for part in Wounds.PARTS:
			var first := z.sweep(eye, eye + (z.part_position(part) - eye) * 1.05)
			tried[part] += 1
			covered[part] += 0 if first and first[1] == part else 1
	var shares := PackedStringArray()
	for part in Wounds.PARTS:
		shares.append("%s %d%%" % [names[part], roundi(100.0 * covered[part] / tried[part])])
		bad[0] += 1 if covered[part] * 4 > tried[part] else 0
	bad[0] += covered[Wounds.HEAD]
	print("behind another part: ", ", ".join(shares))
	for d: float in [60.0, 300.0, 300.0, 300.0, 300.0]:
		var hits := PackedStringArray()
		for part in Wounds.PARTS:
			h.clear_all()
			h.frozen = false
			var z: Zombie = null
			for i in 60:  # somewhere the hill does not hide
				if z:
					z.retire()
					h._live.clear()
				var a := randf_range(-0.6, 0.6)
				var p := Vector3(-sin(a), 0, -cos(a)) * d
				z = h.spawn(p)
				await get_tree().process_frame
				var q := PhysicsRayQueryParameters3D.create(eye, z.part_position(part), 1)
				if game.get_world_3d().direct_space_state.intersect_ray(q):
					continue
				# an arm can swing behind the chest: a shot there rightly hits the chest, so wait for a clear one
				var first := z.sweep(eye, eye + (z.part_position(part) - eye) * 1.05)
				tried[part] += 1
				if first and first[1] == part:
					break
				covered[part] += 1
			h.frozen = true
			await get_tree().process_frame
			var goal := z.part_position(part)
			var look := Basis.looking_at(goal - eye)
			for i in 4:
				look = Basis.looking_at((-look.z * eye.distance_to(goal) - _miss(game.bullets.ballistics, eye, look, goal, game.wind.velocity)).normalized())
			game.bullets.fire(eye, look, 100.0)
			for f in 70:
				await get_tree().physics_frame
				if z.wounds.health < 140.0:
					break
			var ok := z.wounds.health < 140.0 and (part == Wounds.TORSO or not z.wounds.has(part))
			hits.append(names[part] + ("" if ok else " MISSED (health %d, gone %d)" % [z.wounds.health, z.wounds.gone]))
			bad[0] += 0 if ok else 1
		print("ok    " if not "MISSED" in " ".join(hits) else "FAIL  ", "at %d m: %s" % [d, ", ".join(hits)])
	h.clear_all()
	h.frozen = false
	# aim straight at the throat and the chin from the front: both must count as the head
	for z: Zombie in [h.spawn(game.player.global_position + Vector3(0, 0, -20))]:
		var throats := 0
		for f in 90:
			await get_tree().process_frame
			var sk := z._sk
			for bone: String in ["Neck", "Head"]:
				var pose := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bone))
				var at := pose.origin + pose.basis.y * 0.05
				var front := z.global_basis.z.normalized()
				var s := z.sweep(at + front * 3.0, at - front)
				throats += 1 if s and s[1] == Wounds.HEAD else 0
		expect.call(throats == 180, "throat and chin count as headshots through the walk (%d of 180)" % throats)
	# paths: start behind boulders
	h.clear_all()
	var here := Vector2(game.player.global_position.x, game.player.global_position.z)
	var walkers: Array[Zombie] = []
	for i in 4000:
		var a := randf() * TAU
		var at := here + Vector2(sin(a), cos(a)) * randf_range(35.0, 90.0)
		if walkers.size() < 24 and not h.paths.blocked(at.x, at.y) and not h.paths.clear_line(at, here):
			walkers.append(h.spawn(Vector3(at.x, 0, at.y)))
	Engine.time_scale = 5.0
	var inside := 0
	var longest := 0
	for f in 1100:
		var from := Time.get_ticks_usec()
		h._find_ways()
		longest = maxi(longest, Time.get_ticks_usec() - from)
		await get_tree().physics_frame
		for z in walkers:
			inside += 1 if h.paths.blocked(z.global_position.x, z.global_position.z) else 0
	Engine.time_scale = 1.0
	var arrived := 0
	for z in walkers:
		arrived += 1 if z.flat().distance_to(here) < 6.0 else 0
	expect.call(arrived == walkers.size() and arrived > 0, "%d of %d reached the player from behind boulders" % [arrived, walkers.size()])
	expect.call(inside == 0, "walked through rock on %d occasions" % inside)
	expect.call(longest < 1500, "path upkeep costs the main thread at most %.2f ms" % (longest / 1000.0))
	# crowd limits and reuse
	h.clear_all()
	var most: int = Data.zombies.get_value("crowd", "most_alive")
	var bodies := h.get_child_count()
	for i in most + 30:
		h.spawn_around(10.0, 100.0)
	expect.call(h.alive_count() == most, "never more than %d alive (%d)" % [most, h.alive_count()])
	for round_ in 4:
		for z: Zombie in h._live.duplicate():
			if z.alive():
				h.hit({"collider": z, "part": randi() % 10, "damage": 100.0, "position": z.global_position + Vector3.UP, "velocity": Vector3(0, 0, -1)})
		for i in 60:
			h.spawn_around(10.0, 100.0)
		await _wait(0.3)
	expect.call(h.alive_count() <= most and h.get_child_count() == bodies, "bodies are reused, none created")
	h.clear_all()
	print("ZOMBIETEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


func _zombie_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var h := game.horde
	var p := game.player
	var r := game.rifle
	seed(8)
	game.restart()
	p.health.god = true
	var here := p.global_position
	var put := func(right: float, ahead: float) -> Zombie:
		return h.spawn(Vector3(here.x + right, 0, here.z - ahead))
	var hit := func(z: Zombie, part: int, dir := Vector3(0, 0, -1), damage := 100.0) -> void:
		h.hit({"collider": z, "part": part, "damage": damage, "position": z.part_position(part), "velocity": dir})
	# a line-up up close, one with every wound
	r.visible = false
	game.weapons.process_mode = Node.PROCESS_MODE_DISABLED
	r.model.visible = false
	var line: Array[Zombie] = []
	for i in 5:
		line.append(put.call(-2.4 + 1.2 * i, 4.6))
	await _frames(8)
	h.frozen = true
	p.pitch = -0.12
	await _frames(30)
	await _save(folder, "lineup")
	hit.call(line[0], Wounds.ARM_L)
	hit.call(line[1], Wounds.FOREARM_R)
	hit.call(line[2], Wounds.HEAD)
	hit.call(line[3], Wounds.LEG_R)
	hit.call(line[4], Wounds.TORSO)
	h.frozen = false
	await _frames(7)
	await _save(folder, "wounds_early")
	await _frames(70)
	p.pitch = -0.22
	await _frames(4)
	await _save(folder, "wounds_late")
	r.model.visible = true
	game.weapons.process_mode = Node.PROCESS_MODE_INHERIT
	h.clear_all()
	game.gore.clear_all()
	# far away: bare eye and scope
	for i in 9:
		h.spawn(Vector3(randf_range(-22, 22), 0, -190 - 28.0 * i))
	p.pitch = -0.10
	await _frames(230)
	r.model.scale = Vector3.ONE * 0.001
	await _save(folder, "far")
	r.zoom_index = 2
	r.aim_override = true
	var t: Zombie = h._live[4]
	for f in 60:
		_look_at(t.global_position + Vector3.UP)
		await get_tree().process_frame
	await _save(folder, "far_scoped")
	hit.call(t, Wounds.HEAD, (t.global_position - here).normalized())
	for f in 6:
		await get_tree().process_frame
	await _save(folder, "far_head")
	r.aim_override = false
	h.clear_all()
	# Uzi against a rush
	game.weapons.give("uzi")
	for i in 60:
		h.spawn_around(3.0 + i * 0.7, 6.0 + i * 0.9, 0.0, 0.7)
	p.yaw = 0.0
	p.pitch = -0.12
	await _frames(70)
	game.rifle.pull_trigger()
	await _frames(3)
	await _save(folder, "uzi_rush")
	game.rifle.aim_override = true
	await _frames(40)
	await _save(folder, "uzi_aim")
	Sfx.quit_game()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Worst case: every zombie on screen at once. Prices the horde piece by piece.
## Version 1.7's new things, checked and photographed: menu, keys page, wave show, payout, bullet trail, arrow to the last crawlers, lanterns on the wall.
func _trail_shots(folder: String) -> void:
	await _begin_quiet()
	var p := game.player
	_look_at(game.spawn + Vector3(40, 12, -300))
	for i in 3:
		game.rifle.aim_override = i == 1
		await _wait(1.0)
		var turn := Basis(Vector3.UP, 0.9) if i == 2 else Basis()
		var side := p.camera.global_basis * (Vector3(14, 1, -14) if i == 2 else Vector3(0.12, -0.08, 0))
		game.bullets.fire(p.camera.global_position + side, turn * p.camera.global_basis, 0.0)
		await _wait(0.12 if i == 2 else 0.6)
		await _save(folder, "trail_%d" % i, get_window())
		await _wait(1.5)
	Sfx.quit_game()


func newtest(boot: Node, folder: String) -> void:
	scripted = true
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var p := game.player
	var w := game.waves
	var page: KeysPage = boot._keys_page
	var press := func(b: Control) -> void:
		await _click(b.get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	await _wait(0.4)
	await _save(folder, "01_menu", get_window())
	var results: Label = boot._results
	results.text = "A line of results\n".repeat(9)
	results.visible = true
	boot._fit_menu()
	await _wait(0.5)
	var quit: Control = boot.get_node("Layer/Menu/Quit")
	expect.call(quit.get_global_rect().end.y < quit.get_viewport_rect().size.y and boot._scroll.size.y < boot._settings.size.y, "with a long list of results Quit stays on screen and the settings scroll (%.0f of %.0f)" % [boot._scroll.size.y, boot._settings.size.y])
	await _save(folder, "02_menu_low", get_window())
	results.visible = false
	boot._fit_menu()
	await _wait(0.5)
	await press.call(boot.get_node("Layer/Menu/Controls"))
	expect.call(page.visible and not boot._menu.visible, "Controls opens its page")
	await press.call(page._caps.reload)
	await _key(KEY_T, 0.05)
	expect.call(Controls.key("reload") == "T" and page._caps.reload.text == "T", "reload is now T")
	await press.call(page._caps.jump)
	await _key(KEY_T, 0.05)
	expect.call("Reload" in page._notes.jump.text, "a key used twice is pointed out: " + page._notes.jump.text)
	await press.call(page._caps.crouch)
	await _save(folder, "03_keys", get_window())
	await _key(KEY_ESCAPE, 0.05)
	expect.call(page.visible and Controls.key("crouch") != "Esc", "Escape leaves a key as it was")
	expect.call(Controls.clashes("sprint").is_empty() and Controls.clashes("zoom_in").is_empty(), "keys shared on purpose are not flagged")
	await press.call(page.get_node("Put all keys back"))
	expect.call(Controls.key("reload") == "R" and Controls.key("jump") == "Space", "all keys back")
	await press.call(page.get_node("Back"))
	expect.call(boot._menu.visible and not page.visible, "Back returns to the menu")
	# the show for wave 1
	await press.call(boot.get_node("Layer/Menu/Play"))
	expect.call(game.playing and not game.hud.wave_show.landed and not game.hud.get_node("Wave").visible, "the first level is announced")
	await _wait(0.5)
	await _save(folder, "04_show", get_window())
	await _wait(1.0)
	await _save(folder, "05_show", get_window())
	await _wait(0.5)
	await _save(folder, "06_flying", get_window())
	await _wait(1.6)
	expect.call(game.hud.get_node("Wave").visible, "and the number has landed")
	await _save(folder, "07_landed", get_window())
	# bullets
	p.health.god = true
	w.clock = 1e6
	var road := game.spawn + Vector3(0, 0, -1)
	_look_at(road + Vector3(40, 12, -300))
	var solution := game.bullets.ballistics.solve(450.0)
	print("      450 m: %.2f s, %.1f m low" % [solution.time, -solution.offset.y])
	expect.call(solution.time > 0.9 and solution.offset.y < -4.0, "a far shot takes its time and drops")
	for i in 2:
		game.rifle.aim_override = i == 1
		await _wait(1.0)
		game.bullets.fire(p.camera.global_position + p.camera.global_basis * Vector3(0.12, -0.08, 0), p.camera.global_basis, 0.0)
		expect.call(game.trails._live.size() == 1, "a trail follows the bullet")
		await _wait(0.35)
		await _save(folder, "08_trail_%s" % ["hip", "scoped"][i], get_window())
		await _wait(4.9)  # the bullet itself may fly for 4 s
		expect.call(game.trails._live.is_empty(), "and it is gone a second after the bullet")
	game.rifle.aim_override = false
	# turrets hand over their money, a broken one does not
	var t := game.turrets
	for i in 3:
		var one := t.set_down(Transform3D(Basis(), game.spawn + Vector3(i * 2.5 - 2.5, 0, -7)))
		one.book.earned = 75 + i * 50
	await _wait(0.6)
	t.standing()[1].book.dead = true
	var before := w.wallet.money
	w.wave = 1
	w.cleared.emit()
	w._rest(20.0)
	expect.call(w.wallet.money == before + 75 + 175, "the two that lived hand over $%d" % (w.wallet.money - before))
	expect.call(game.hud.casino._held == 250, "which is still flying to the counter")
	await _wait(0.9)
	await _save(folder, "09_payout", get_window())
	await _wait(2.4)
	expect.call(game.hud.casino._held == 0, "and has arrived")
	t.reset()
	# lanterns on the wall
	var b := game.building
	p.place(game.lamps._rack.to_global(Vector3(0.3, 0.1, 1.3)), 0.0)
	_look_at(game.lamps._rack.global_position + Vector3.UP * 1.6)
	w.wallet.money = 300
	w.clock = 1e6
	await _wait(0.8)
	await _save(folder, "10_rack", get_window())
	await _key(KEY_E, 0.05)
	expect.call(game.lamps.carrying and w.wallet.money == 50, "E at the wall buys a lantern")
	p.place(b.to_global(Vector3(-7.0, 0.1, 3.0)), 0.0)
	_look_at(b.to_global(Vector3(-9.5, 0.0, 3.0)))
	await _wait(0.2)
	await _key(KEY_E, 0.05)
	await _wait(0.3)
	expect.call(game.lamps.standing().size() == 1 and not game.lamps.carrying, "and E sets it down")
	# the Uzi on the wall
	var wg := game.wall_gun
	p.place(b.to_global(wg.position + Vector3(1.6, 0.1, 0.3)), 0.0)
	await _wait(0.2)
	_look_at(wg.global_position + Vector3.UP * 1.6)
	w.wallet.money = 1700
	await _wait(0.6)
	await _save(folder, "13_wall_gun", get_window())
	expect.call(not game.lamps.at_wall(), "the lantern board and the gun do not share a spot")
	await _key(KEY_E, 0.05)
	expect.call(game.weapons.held == "uzi" and w.wallet.money == 900, "E buys the Uzi for $800")
	await _wait(1.4)
	await _key(KEY_F, 0.05)
	expect.call(w.wallet.money == 900, "a full one takes no money")
	game.rifle.state.magazine = 3
	game.rifle.state.reserve = 0
	await _key(KEY_F, 0.05)
	await _wait(0.2)
	expect.call(game.rifle.is_full("uzi") and w.wallet.money == 100, "F fills it up for $800")
	game.rifle.state.magazine = 3
	await _key(KEY_1, 0.05)
	await _wait(1.4)
	w.wallet.money = 800
	await _key(KEY_F, 0.05)
	expect.call(game.rifle.gun == "m40" and game.rifle.is_full("uzi") and w.wallet.money == 0, "and does so with another gun in hand")
	# the last crawlers
	p.place(game.spawn, 0.0)
	w.wave = 1
	w._queue.clear()
	w.state = WaveLoop.FIGHT
	var z := game.horde.spawn(game.spawn + Vector3(6, 0, 34), "crawler")
	var other := game.horde.spawn(game.spawn + Vector3(-5, 0, -30), "shambler")
	_look_at(game.spawn + Vector3(0, 1, -30))
	await _wait(0.6)
	expect.call(game.hud.last_ones.target == null, "no arrow while one still walks")
	other.take_hit(Wounds.HEAD, 9999.0, other.global_position, Vector3.FORWARD)
	await _wait(1.0)
	expect.call(game.hud.last_ones.target == z, "an arrow once only a crawler is left")
	await _save(folder, "11_arrow_behind", get_window())
	_look_at(z.global_position + Vector3.UP * 0.4)
	await _wait(0.3)
	await _save(folder, "12_arrow_seen", get_window())
	print("NEWTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## Bodies thrown by a blast: their middles must follow a parabola and stay on a straight line seen from above.
func _throw_test() -> void:
	await _begin_quiet()
	var bad := 0
	var at := game.spawn + Vector3(0, 0, -26)
	at.y = Ground.height(at.x, at.z)
	game.player.health.god = true
	_look_at(at + Vector3.UP * 3.0)
	for i in 8:
		var a := TAU * i / 8.0
		game.horde.spawn(at + Vector3(sin(a), 0, cos(a)) * (1.2 + 0.25 * i), "shambler")
	await _wait(0.4)
	var all := game.horde.living()
	for z: Zombie in all:
		game.horde.maul(z, 9999.0, at, z.global_position.distance_to(at), 20.0, 5.0, 13.0)
	var paths := all.map(func(_z: Zombie) -> PackedVector3Array: return PackedVector3Array())
	var clock := 0.0
	var shot := false
	var free := PackedFloat32Array()
	free.resize(all.size())
	while clock < 4.5:
		await get_tree().process_frame
		clock += get_process_delta_time()
		for i in all.size():
			if all[i]._air > 0.0:
				paths[i].append(all[i].global_transform * Vector3(0, 0.9, 0))
				free[i] = maxf(free[i], all[i]._free.y)
		if clock > 0.7 and not shot:
			shot = true
			await _save(ProjectSettings.globalize_path("res://build/house"), "17_thrown", get_window())
	for i in all.size():
		var p: PackedVector3Array = paths[i]
		if p.size() < 12:
			print("      body %d hardly flew" % i)
			continue
		var from := Vector2(p[0].x, p[0].z)
		var line := (Vector2(p[-1].x, p[-1].z) - from).normalized()
		var off := 0.0
		var high := 0.0
		for q in p:
			off = maxf(off, absf((Vector2(q.x, q.z) - from).cross(line)))
			high = maxf(high, q.y - p[0].y)
		var ok: bool = off < 0.4 and high > 0.12 and all[i].state in [Zombie.CORPSE, Zombie.SINKING] and all[i]._spin == 0.0
		bad += 0 if ok else 1
		if not ok:
			print("      %d samples, from %s to %s, flight peak %.2f, state %d, spin %.2f" % [p.size(), p[0], p[-1], free[i], all[i].state, all[i]._spin])
		print("%s  body %d: %.1f m up, %.1f m away, %.2f m off a straight line" % ["ok  " if ok else "FAIL", i, high, Vector2(p[-1].x, p[-1].z).distance_to(from), off])
	print("THROWTEST ", "PASSED" if bad == 0 else "FAILED %d" % bad)
	Sfx.quit_game(bad)


## The blood trail from the entrance to the roof.
func _trail_walk(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await _begin_quiet()
	var b := game.building
	for v: Array in [["a_outside", 3.5, 0.0, 18.0, 1.4, 0.0, 9.0], ["b_door", 1.6, 0.05, 9.0, 1.4, 0.0, 3.5], ["c_lobby", 3.6, 0.05, 5.0, -1.0, 0.2, 2.0], ["e_stairs", 2.4, 0.05, 0.6, 2.2, 1.0, -5.5],
			["f_second", 2.3, 3.65, 0.6, 2.0, 4.0, -5.0], ["i_deck", 6.5, 10.85, 0.6, 4.5, 10.8, -4.0]]:
		game.player.place(b.to_global(Vector3(v[1], v[2], v[3])), 0.0)
		await _wait(0.25)
		_look_at(b.to_global(Vector3(v[4], v[5], v[6])))
		await _wait(0.5)
		await _save(folder, v[0], get_window())
	Sfx.quit_game()


## Building 2 from all sides, by day; the first picture is taken from where the user's photo was.
## The eyes of the camera that takes the pictures, not the player's.
func _eyes(indoors: bool) -> void:
	game.day.set_process(false)
	RenderingServer.global_shader_parameter_set("indoor_eyes", 1.0 if indoors else float(Data.daylight.get_value("indoors", "from_outside")))


func _church_shots(folder: String) -> void:
	await _begin_quiet()
	var b := game.church
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 9500.0
	game.add_child(cam)
	game.hud.visible = false
	game.rifle.visible = false
	game.player.place(b.to_global(Vector3(0, 0.2, 25)), b.rotation.y)
	for v: Array in [["01_photo", Vector3(21.5, 2.2, 41), Vector3(1.5, 15.6, 2), 46.0], ["02_front", Vector3(-4, 4.5, 23), Vector3(0, 8.5, 8), 78.0], ["03_doors", Vector3(4.5, 1.7, 19), Vector3(-1, 3.4, 12), 60.0], ["04_tower", Vector3(12, 14, 30), Vector3(0, 20, 7.5), 50.0],
			["05_east", Vector3(31, 9, -12), Vector3(8, 5, -1), 55.0], ["06_back", Vector3(-19, 8, -27), Vector3(0, 7, -4), 52.0], ["07_nave", Vector3(0.0, 7.2, 2.7), Vector3(0, 4.6, -10), 80.0], ["08_nave_low", Vector3(-0.3, 1.7, 3.2), Vector3(0, 3.6, -10), 78.0], ["09_nave_back", Vector3(-1.5, 1.8, -8.8), Vector3(1, 5.0, 4), 84.0],
			["10_altar", Vector3(1.6, 1.7, -7.6), Vector3(-0.2, 3.4, -12.5), 78.0], ["11_niche", Vector3(3.2, 1.8, -7.2), Vector3(5.6, 2.8, -9.7), 66.0], ["12_pews", Vector3(0.2, 1.5, -2.2), Vector3(6, 0.6, -4.2), 70.0], ["13_side", Vector3(-7.4, 1.7, 2.6), Vector3(-9, 3.6, -5), 80.0], ["14_sacristy", Vector3(8.4, 1.7, -8.8), Vector3(6.2, 1.5, -12.5), 78.0],
			["15_hall", Vector3(5.0, 1.7, 12.0), Vector3(0.8, 1.5, 8.6), 80.0], ["16_hall_west", Vector3(-4.6, 1.7, 11.8), Vector3(-7, 1.6, 2), 80.0], ["17_stair_foot", Vector3(1.6, 1.7, 9.6), Vector3(1.6, 1.9, 5.0), 74.0], ["18_stair_turn", Vector3(1.6, 3.0, 4.6), Vector3(-2, 3.6, 4.6), 84.0], ["19_loft", Vector3(6.6, 6.5, 9.6), Vector3(-3, 6.6, 2.0), 82.0], ["20_loft_door", Vector3(1.4, 6.5, 12.0), Vector3(0.8, 6.3, 8), 78.0],
			["21_attic", Vector3(-3.0, 11.3, 10.6), Vector3(2.6, 11.0, 8.4), 84.0], ["22_tower_room", Vector3(-3.0, 16.1, 10.6), Vector3(2.4, 15.9, 8.0), 86.0], ["23_belfry", Vector3(-3.1, 20.9, 10.6), Vector3(1.4, 20.6, 5.6), 84.0], ["24_belfry_back", Vector3(1.6, 20.9, 8.9), Vector3(0.2, 20.6, 3.0), 84.0], ["25_view", Vector3(0.0, 20.9, 9.6), Vector3(12, 12, 50), 72.0],
			["32_ladder_east", Vector3(17.5, 1.8, 10.5), Vector3(9.6, 6.6, 3.0), 62.0], ["33_ladder_top", Vector3(6.6, 13.0, 2.2), Vector3(10.6, 10.0, 3.2), 72.0], ["34_iron_stair", Vector3(8.6, 13.2, 1.8), Vector3(4.2, 13.8, 8.2), 74.0], ["35_iron_stair_west", Vector3(-9.4, 12.2, 2.2), Vector3(-4.0, 13.8, 8.4), 70.0], ["36_landing", Vector3(1.2, 16.1, 10.4), Vector3(5.0, 15.4, 9.6), 74.0], ["37_ladder_west", Vector3(-19, 3, -3), Vector3(-8, 8.6, 5.0), 62.0], ["38_foot", Vector3(12.6, 1.7, 4.6), Vector3(10.6, 1.4, 2.9), 74.0], ["39_landing_west", Vector3(-0.5, 16.1, 10.2), Vector3(-5.0, 15.3, 9.6), 74.0],
			["26_west", Vector3(-27, 2.5, 20), Vector3(-3, 7, 4), 58.0], ["27_boards", Vector3(8.4, 1.8, 14.5), Vector3(8.2, 2.2, 11), 60.0], ["28_window", Vector3(7.6, 1.8, 2.6), Vector3(9.8, 2.4, 1.0), 60.0], ["29_vault", Vector3(-3, 1.8, -5), Vector3(3.4, 11, -4.6), 84.0], ["30_loft_edge", Vector3(-1, 1.8, -4), Vector3(0.6, 5.4, 3), 70.0]]:
		cam.global_position = b.to_global(v[1])
		cam.look_at(b.to_global(v[2]))
		cam.fov = v[3]
		cam.current = true
		_eyes(b.indoors(cam.global_position))
		await _wait(0.4)
		await _save(folder, v[0])
	for v: Array in [["31_from_ruin", game.building.to_global(Vector3(0, 12.6, 0)), b.global_position + Vector3.UP * 9.0, 40.0]]:
		cam.global_position = v[1]
		cam.look_at(v[2])
		cam.fov = v[3]
		await _wait(0.4)
		await _save(folder, v[0])
	print("saved church pictures PASSED")
	Sfx.quit_game()


## Building 2: ways to and from every floor, the player walks up, zombies follow, turrets, and what it costs.
## The church's ladders (user, 31 Dec 2026): routes over the roof, the player up and down with real keys, zombies after them, falls, a crowd.
## `part`: hands, player, zombies, falls or crowd; all without one.
func _ladder_test(folder: String, part: String) -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	await _begin_quiet()
	var b := game.church
	var up := b.up_top
	var p := game.player
	var h := game.horde
	p.health.god = true
	var local := func(at: Vector3) -> Vector3: return b.to_local(at)
	var one := func(name_: String) -> bool: return part in ["all", name_]
	if one.call("hands"):
		await _ladder_hands(folder, expect)
	var sum := 0
	var began := Time.get_ticks_usec()
	var searches := 0
	for i in b.cols * b.rows:
		var c := b._centre(i)
		if b._solid[b.levels][i] or i % 11:
			continue
		sum += 1
		var to := b.to_global(Vector3(c.x, up.height(c) + 0.05, c.y))
		for crawls: bool in [false, true]:
			for from: Vector3 in [game.spawn, b.to_global(Vector3(-12.5, 0, -6)), b.to_global(Vector3(0, 0.1, 2.6)), b.to_global(Vector3(0, 19.3, 9.8))]:
				var way := game.buildings.route(h.paths, from, to, RoofWay.CRAWLER if crawls else -1)
				var back := game.buildings.route(h.paths, to, from, RoofWay.CRAWLER if crawls else -1)
				searches += 2
				if way.is_empty() or way[-1].distance_to(Vector2(to.x, to.z)) > 0.9 or back.is_empty() or back[-1].distance_to(Vector2(from.x, from.z)) > 2.5:
					expect.call(false, "a way from %s to the roof at %s and back, crawling %s" % [local.call(from).round(), c, crawls])
				if crawls and (way.has(up.ladders[0].top_w) or way.has(up.ladders[1].top_w) or back.has(up.ladders[0].foot_w) or back.has(up.ladders[1].foot_w)):
					expect.call(false, "a crawler sent to a ladder")
	expect.call(sum > 60, "ways to and from %d places on the roof, %.2f ms each on the other core" % [sum, (Time.get_ticks_usec() - began) / 1000.0 / searches])
	# the player, with real keys: up each ladder, into the tower, back out and down
	for side: float in [1.0, -1.0] if one.call("player") else []:
		p.place(b.to_global(Vector3(side * 12.6, 0.1, 3.0)), b.rotation.y + side * PI / 2)
		await _wait(0.3)
		_hold(KEY_W, true)
		var t := 0.0
		var held := false
		while t < 9.0 and (p.climbing() or not held):
			await get_tree().process_frame
			t += get_process_delta_time()
			held = held or p.climbing()
		_hold(KEY_W, false)
		await _wait(0.4)
		var at: Vector3 = local.call(p.global_position)
		expect.call(held and absf(at.y - up.height(Vector2(at.x, at.z))) < 0.2, "up the ladder on side %d in %.1f s, now at %s" % [side, t, at.snappedf(0.1)])
		if folder and side > 0.0:
			await _save(folder, "top")
		var ok := await _walk_to([b.to_global(Vector3(side * 4.4, 12, 4.5)), b.to_global(Vector3(side * 4.4, 14, 9.75)), b.to_global(Vector3(side * 2.5, 14.4, 9.75))])
		at = local.call(p.global_position)
		expect.call(ok and absf(at.y - 14.4) < 0.15, "over the roof and up the iron stair into the tower: %s" % at.snappedf(0.1))
		ok = await _walk_to([b.to_global(Vector3(side * 4.4, 14, 9.75)), b.to_global(Vector3(side * 4.4, 12, 4.5)), b.to_global(Vector3(side * 9.0, 10, 3.0))])
		p.yaw = b.rotation.y - side * PI / 2
		_hold(KEY_W, true)
		t = 0.0
		held = false
		while t < 9.0 and (p.climbing() or not held):
			await get_tree().process_frame
			t += get_process_delta_time()
			held = held or p.climbing()
		_hold(KEY_W, false)
		await _wait(0.3)
		at = local.call(p.global_position)
		expect.call(ok and held and at.y < 0.3 and absf(at.x) > 10.6, "and down again in %.1f s: %s" % [t, at.snappedf(0.1)])
	p.place(b.to_global(Vector3(11.0, 5.0, 3.0)), b.rotation.y + PI / 2)
	await _key(KEY_W, 0.2)
	var hung := p.climbing()
	await _wait(0.5)
	var y0 := p.global_position.y
	await _wait(0.5)
	expect.call(hung and absf(p.global_position.y - y0) < 0.01, "lets go of the key: hangs still")
	await _key(KEY_SPACE, 0.1)
	await _wait(1.6)
	expect.call(not p.climbing() and local.call(p.global_position).y < 0.5, "jumps off")
	# zombies: up to the roof from both sides, no leaps on the way
	h.frozen = false
	for place: Array in [["the roof", Vector3(0.0, 14.0, -2.0), 16], ["the belfry", Vector3(0.6, 19.3, 9.8), 24], ["the ground again", Vector3(16, 0.1, 6), 0]] if one.call("zombies") else []:
		p.place(b.to_global(place[1]), b.rotation.y)
		for i in int(place[2]):
			var side := 1.0 if i % 2 else -1.0
			var at := b.to_global(Vector3(side * (16 + i * 0.6), 0, 4 + (i % 5) * 1.5))
			h.spawn(Vector3(at.x, Ground.height(at.x, at.z), at.z), "runner" if i % 3 == 0 else "shambler")
		var all := h.living()
		var last := {}
		var rode := {}
		var arrived := 0
		var leap := 0.0
		var sunk := 0
		var clock := 0.0
		var seen := false
		Engine.time_scale = 3.0
		while clock < 60.0 and arrived < ceili(all.size() * 0.9):
			await get_tree().process_frame
			var dt := get_process_delta_time()
			clock += dt
			arrived = 0
			for z in all:
				if not z.alive():
					continue
				var q := z.global_position
				if last.has(z):
					var d: float = (last[z] as Vector3).distance_to(q)
					if d > 0.65 + dt * 5.0:
						leap = maxf(leap, d)
						if d > 1.0:
							print("      leap %.1f m from %s to %s, state %d" % [d, local.call(last[z]).snappedf(0.1), local.call(q).snappedf(0.1), z.state])
				last[z] = q
				if z.state == Zombie.LADDER:
					rode[z] = true
				arrived += 1 if q.distance_to(p.global_position) < 6.0 else 0
				sunk += 1 if q.y < minf(Ground.height(q.x, q.z), b.position.y) - 0.6 else 0
			if folder and not seen and rode.size() > 6 and place[0] == "the roof":
				seen = true
				await _ladder_picture(folder)
				last.clear()
		Engine.time_scale = 1.0
		var alive := all.filter(func(z: Zombie) -> bool: return z.alive()).size()
		expect.call(arrived >= ceili(all.size() * 0.75) and leap < 1.0 and sunk == 0, "%s: %d of %d there after %.0f s, %d by ladder, %d alive, longest leap %.2f m" % [place[0], arrived, all.size(), clock, rode.size(), alive, leap])
		for z in all:
			if z.alive() and z.global_position.distance_to(p.global_position) > 6.0:
				print("      still at ", local.call(z.global_position).snappedf(0.1), " state ", z.state, " path ", z.path.size())
	# hanging on the ladder is no safe place
	h.clear_all()
	p.place(b.to_global(Vector3(11.1, 5.0, 3.0)), b.rotation.y + PI / 2)
	await _key(KEY_W, 0.1)
	p.health.god = false
	h.spawn(b.to_global(Vector3(14, 0, 3)), "shambler")
	var t := 0.0
	while t < 14.0 and p.health.share() == 1.0:
		await _wait(0.2)
		t += 0.2
	expect.call(p.climbing() and p.health.share() < 1.0, "one climbs up below a player who hangs there and strikes after %.1f s" % t)
	p.health.god = true
	# shot on the ladder
	for leg: bool in [false, true] if one.call("falls") else []:
		h.clear_all()
		p.place(b.to_global(Vector3(0, 14.0, 0)), 0.0)
		var z := h.spawn(b.to_global(Vector3(12.5, 0, 3)), "shambler")
		t = 0.0
		while t < 20.0 and z.rung < 5.0:
			await get_tree().process_frame
			t += get_process_delta_time()
		var how := z.rung
		var trace := []
		var push := b.basis * Vector3(-1, 0, 0)
		if leg:
			z.take_hit(Wounds.LEG_L, z.wounds.health * 0.6, z.part_position(Wounds.LEG_L), push)
		else:
			z.take_hit(Wounds.TORSO, 9999.0, z.part_position(Wounds.TORSO), push)
		for i in 8:
			await _wait(0.3)
			trace.append([z.state, z._thrown, snappedf(z._air, 0.1), snappedf(z._stand - b.position.y, 0.1), snappedf(local.call(z._free).y, 0.1)])
		var at: Vector3 = local.call(z.global_position)
		if not leg:
			print("      ", trace)
		if leg:
			expect.call(how >= 5.0 and z.alive() and z.wounds.crawling and at.y < 0.4, "a leg shot off at %.1f m: falls and crawls on, at %s" % [how, at.snappedf(0.1)])
		else:
			expect.call(how >= 5.0 and not z.alive() and at.y < 0.6 and at.x > 10.4, "shot dead at %.1f m: falls to %s" % [how, at.snappedf(0.1)])
	# a big crowd: what it costs, and whether the queue is taken for being stuck
	h.clear_all()
	p.place(b.to_global(Vector3(0.0, 14.0, -2.0)), 0.0)
	for i in 120 if one.call("crowd") else 0:
		var a := randf() * TAU
		var at := b.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(24.0, 40.0)
		h.spawn(Vector3(at.x, Ground.height(at.x, at.z), at.z), "runner" if i % 3 == 0 else "shambler")
	var everyone := h.living()
	var watch := game.waves
	var cost := 0.0
	var frames := 0
	var died := 0
	t = 0.0
	var next := 1.0
	Engine.time_scale = 2.0
	while t < 40.0 and one.call("crowd"):
		await get_tree().process_frame
		t += get_process_delta_time()
		cost += h.cost_ms
		frames += 1
		if t > next:
			next += 1.0
			watch._free_stuck(1.0)
	Engine.time_scale = 1.0
	died = everyone.filter(func(z: Zombie) -> bool: return not z.alive()).size()
	var there := h.living().filter(func(z: Zombie) -> bool: return local.call(z.global_position).y > 9.0).size()
	expect.call(not one.call("crowd") or there > 30 and died <= 6, "a crowd of %d: %d on the roof after 40 s, %d given up as stuck, %.1f ms a frame for the horde" % [everyone.size(), there, died, cost / maxi(frames, 1)])
	print("LADDERTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## No shot while climbing or running, and the hands on the rungs.
func _ladder_hands(folder: String, expect: Callable) -> void:
	var b := game.church
	var p := game.player
	var gun := game.rifle
	game.weapons.give("uzi")
	p.place(b.to_global(Vector3(12.6, 0.1, 3.0)), b.rotation.y + PI / 2)
	await _wait(1.5)
	var shots := [0]
	gun.fired.connect(func() -> void: shots[0] += 1)
	_hold(KEY_W, true)
	while not p.climbing():
		await get_tree().process_frame
	_mouse(MOUSE_BUTTON_LEFT, true)
	for i in 7:
		await _wait(0.13 if i else 0.5)
		if folder:
			_hold(KEY_W, false)
			await _frames(2)
			await _save(folder, "hands_%d" % i)
			_hold(KEY_W, true)
	p.pitch = -0.7
	await _wait(0.3)
	if folder:
		await _save(folder, "hands_down")
	p.pitch = 0.75
	await _wait(0.3)
	if folder:
		await _save(folder, "hands_up")
	p.pitch = 0.0
	expect.call(shots[0] == 0 and not gun.visible, "the trigger held on the ladder: %d shots, gun away" % shots[0])
	while p.climbing() and p.ladder_over() < 0.35:
		await get_tree().process_frame
	if folder:
		await _save(folder, "hands_top")
	while p.climbing():
		await get_tree().process_frame
	_hold(KEY_W, false)
	await _wait(1.2)
	expect.call(shots[0] > 3, "off the ladder the gun comes up and fires: %d shots" % shots[0])
	_mouse(MOUSE_BUTTON_LEFT, false)
	p.place(b.to_global(Vector3(0, 0.1, 24)), b.rotation.y + PI)
	await _wait(0.5)
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	await _wait(0.3)
	shots[0] = 0
	_mouse(MOUSE_BUTTON_LEFT, true)
	await _wait(0.8)
	expect.call(shots[0] == 0, "running with the trigger held: %d shots" % shots[0])
	_hold(KEY_SHIFT, false)
	await _wait(0.6)
	expect.call(shots[0] > 2, "walking again: %d shots" % shots[0])
	_mouse(MOUSE_BUTTON_LEFT, false)
	_hold(KEY_W, false)


func _ladder_picture(folder: String) -> void:
	var b := game.church
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 9500.0
	game.add_child(cam)
	game.hud.visible = false
	for v: Array in [["climb_side", Vector3(14.5, 5.5, 7.5), Vector3(11.0, 5.0, 3.0), 60.0], ["climb_out", Vector3(17, 2.0, 1.0), Vector3(10.8, 5.0, 3.0), 60.0], ["climb_top", Vector3(8.6, 11.8, 4.6), Vector3(10.9, 9.6, 3.0), 70.0]]:
		cam.global_position = b.to_global(v[1])
		cam.look_at(b.to_global(v[2]))
		cam.fov = v[3]
		cam.current = true
		await _wait(0.5)
		await _save(folder, v[0])
	game.player.camera.current = true
	cam.queue_free()
	game.hud.visible = true


## Walks through these places with the real keys. False if it gets stuck.
func _walk_to(places: Array) -> bool:
	var p := game.player
	_hold(KEY_W, true)
	for to: Vector3 in places:
		var t := 0.0
		while Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() > 0.35:
			p.yaw = atan2(p.global_position.x - to.x, p.global_position.z - to.z)
			await get_tree().process_frame
			t += get_process_delta_time()
			if t > 9.0:
				_hold(KEY_W, false)
				print("      stuck at ", game.church.to_local(p.global_position))
				return false
	_hold(KEY_W, false)
	return true


## The engine hall, the parking lot and what stands beside the brick works: ways in and out, a walk with real keys, zombies.
func _works_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	var here := func(x: float, z: float) -> Vector3:
		var q := b.to_global(Vector3(x, 0, z))
		return Vector3(q.x, game.buildings.all[0].floor_at(q.x, q.z, b.position.y) if b.near(q.x, q.z) else Ground.height(q.x, q.z), q.z)
	var sum := 0
	for i in b.cols * b.rows:
		var c := b._centre(i)
		if b._solid[0][i] or i % 3 or not b._within(c, -0.6) or b._well(c) >= 0:
			continue
		sum += 1
		for from: Vector3 in [game.spawn, here.call(-34, 2), here.call(42, 4), here.call(8, 4)]:
			var to: Vector3 = here.call(c.x, c.y)
			var way := game.buildings.route(game.horde.paths, from, to)
			if way.is_empty() or way[-1].distance_to(Vector2(to.x, to.z)) > 0.9:
				expect.call(false, "a way from %s to %s" % [b.to_local(from).round(), c])
	expect.call(sum > 100, "ways to %d places on the ground floor checked" % sum)
	expect.call(b.indoors(here.call(-21, -2) + Vector3.UP * 0.1) and not b.indoors(here.call(-21, 7) + Vector3.UP * 0.1), "the hall counts as indoors")
	for q: Array in [["chimney", -18.4, -10.2], ["pay hut", 31.2, 7.4], ["hall", -27, 0]]:
		var at: Vector3 = here.call(q[1], q[2])
		expect.call(not game.tank._hits(Vector2(at.x, at.z), 0.0).is_empty(), "the tank cannot drive through the %s" % q[0])
	Engine.time_scale = 2.0
	p.place(here.call(-21, 14) + Vector3.UP * 0.1, 0.0)
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	for leg: Array in [[-21, 1, "through the gate"], [-21.4, -11, "out at the back"], [-21.4, 1, "in again"], [-12, 0, "into the lobby"], [1.5, 11, "out of the front door"], [26.6, 2, "past the tank"], [36.2, 4.2, "onto the parking lot"], [43, -7, "through the parked cars"], [26.6, -6.4, "under the water tower"]]:
		var to: Vector3 = here.call(leg[0], leg[1])
		var stuck := false
		for w in game.buildings.route(game.horde.paths, p.global_position, to):
			var t := 0.0
			while Vector2(p.global_position.x, p.global_position.z).distance_to(w) > 0.5 and t < 9.0:
				var d := w - Vector2(p.global_position.x, p.global_position.z)
				p.yaw = atan2(-d.x, -d.y)
				await get_tree().process_frame
				t += get_process_delta_time()
			if t >= 9.0:
				stuck = true
				break
		expect.call(not stuck and Vector2(p.global_position.x - to.x, p.global_position.z - to.z).length() < 2.5, "the player walks %s (at %s)" % [leg[2], b.to_local(p.global_position).snappedf(0.1)])
	_hold(KEY_W, false)
	_hold(KEY_SHIFT, false)
	game.horde.frozen = false
	Engine.time_scale = 4.0
	for stand: Array in [[-23, -0.5, "in the engine hall"], [42.8, 3.4, "on the parking lot"], [26.6, -7.6, "under the water tower"]]:
		game.horde.clear_all()
		p.place(here.call(stand[0], stand[1]) + Vector3.UP * 0.1, 0.0)
		for i in 10:
			game.horde.spawn(here.call(stand[0] - 20 + i * 4, 28.0 + i % 3), "runner" if i % 2 else "shambler")
		var close := 0
		var clock := 0.0
		while clock < 80.0 and close < 7:
			await _wait(1.0)
			clock += 1.0
			close = game.horde.living().filter(func(z: Zombie) -> bool: return z.global_position.distance_to(p.global_position) < 3.2).size()
		expect.call(close >= 7, "%d of 10 zombies reach somebody %s after %.0f s" % [close, stand[2], clock])
	print("WORKSTEST ", "PASSED" if bad[0] == 0 else "FAILED")
	get_tree().quit(0 if bad[0] == 0 else 1)


func _church_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	await _begin_quiet()
	var b := game.church
	var p := game.player
	var all := game.buildings
	p.health.god = true
	expect.call(all.at(b.position.x, b.position.z) == b and all.at(game.building.position.x, game.building.position.z) == game.building and all.at(0, 0) == null, "each place knows its building")
	var near_road: float = INF
	for q in game._road:
		near_road = minf(near_road, Vector2(q.x - b.position.x, q.z - b.position.z).length())
	print("      %.0f m from the ruin, %.0f m from the middle of the road" % [b.position.distance_to(game.building.position), near_road])
	var sum := 0
	for level in b.levels:
		for i in b.cols * b.rows:
			var c := b._centre(i)
			if b._solid[level][i] or not Building._in(b._floors[level], c) or i % 7:
				continue
			sum += 1
			var to := b.to_global(Vector3(c.x, level * b._storey + 0.1, c.y))
			var foot := b.footing(to)
			if foot.y >= 0.0:
				continue
			for from: Vector3 in [game.spawn, b.to_global(Vector3(-16, 0, 2)), game.building.to_global(Vector3(7, 0.1, 0))]:
				var way := all.route(game.horde.paths, from, to)
				if way.is_empty() or way[-1].distance_to(Vector2(to.x, to.z)) > 0.9:
					expect.call(false, "a way from %s to level %d, %s" % [from, level, c])
			var out := all.route(game.horde.paths, to, game.spawn)
			if out.is_empty() or out[-1].distance_to(Vector2(game.spawn.x, game.spawn.z)) > 2.5:
				expect.call(false, "a way out from level %d, %s" % [level, c])
	expect.call(sum > 100, "ways to and from %d places on %d levels checked" % [sum, b.levels])
	var wall := b.to_global(Vector3(-10, 0, 1))
	var clear := b.to_global(Vector3(0, 0, 21))
	expect.call(game.tank._hits(Vector2(wall.x, wall.z), 0.0).size() > 0 and game.tank._hits(Vector2(clear.x, clear.z), 0.0).is_empty(), "the tank cannot drive through its walls")
	# the player walks from the road to the belfry with real keys
	var top := b.to_global(Vector3(0.6, 4 * b._storey + 0.1, 9.8))
	var start := b.to_global(Vector3(2, 0, 19))
	p.place(Vector3(start.x, Ground.height(start.x, start.z) + 0.1, start.z), 0.0)
	var way := all.route(game.horde.paths, p.global_position, top)
	Engine.time_scale = 2.0
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	var stuck := false
	for i in way.size():
		var t := 0.0
		while Vector2(p.global_position.x, p.global_position.z).distance_to(way[i]) > 0.4 and t < 10.0:
			var to := way[i] - Vector2(p.global_position.x, p.global_position.z)
			p.yaw = atan2(-to.x, -to.y)
			await get_tree().process_frame
			t += get_process_delta_time()
		if t >= 10.0:
			stuck = true
			print("      stuck at ", b.to_local(p.global_position))
			break
	_hold(KEY_W, false)
	_hold(KEY_SHIFT, false)
	Engine.time_scale = 1.0
	await _wait(0.4)
	expect.call(not stuck and p.global_position.y - b.position.y > 18.9, "the player walks up to the belfry (%.1f m high)" % (p.global_position.y - b.position.y))
	# zombies climb after them
	game.horde.clear_all()
	game.horde.frozen = false
	for i in 10:
		var at := b.to_global(Vector3(-6 + i * 1.3, 0, 21 + (i % 3)))
		game.horde.spawn(Vector3(at.x, Ground.height(at.x, at.z), at.z), "runner" if i % 2 else "shambler")
	Engine.time_scale = 4.0
	var high := 0
	var clock := 0.0
	while clock < 150.0:
		await _wait(1.0)
		clock += 1.0
		high = game.horde.living().filter(func(z: Zombie) -> bool: return z.global_position.y - b.position.y > 18.5).size()
		if high >= 5:
			break
	Engine.time_scale = 1.0
	expect.call(high >= 5, "%d of 10 zombies are up in the belfry after %.0f s" % [high, clock])
	for z in game.horde.living():
		var l := b.to_local(z.global_position)
		if l.y < 18.5:
			print("      still at ", l)
	# a turret upstairs draws them up, not to the floor below it
	game.horde.clear_all()
	p.place(game.spawn, 0.0)
	var t := game.turrets.set_down(Transform3D(b.basis, b.to_global(Vector3(-7.6, b._storey + 0.02, 5.0))), "")
	expect.call(t.house == b and int(t.foot.z) == 1, "a turret on the gallery knows where it stands")
	# speed
	game.horde.clear_all()
	game.turrets.reset()
	for v: Array in [["road", Vector3(16, 0.3, 34), Vector3(0, 9, 0)], ["nave", Vector3(0, 0.1, 2.2), Vector3(0, 2.5, -9)], ["belfry", Vector3(0.6, 19.3, 9.8), Vector3(20, 12, 60)]]:
		p.place(b.to_global(v[1]), 0.0)
		_look_at(b.to_global(v[2]))
		await _wait(0.6)
		var full := await _time()
		b.visible = false
		await _wait(0.2)
		var none := await _time()
		b.visible = true
		print("      %-6s %.2f ms, without the church %.2f" % [v[0], full, none])
	print("CHURCHTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## What the building costs: frame times looking at it from the road, close up, inside and from the roof, and without it.
func _building_bench() -> void:
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	print("BUILDING SPEED %s" % Settings.preset)
	for v: Array in [["road", Vector3(20, 0.3, 34), Vector3(0, 8, 0)], ["close", Vector3(9, 0.3, 15), Vector3(4, 7, 8)], ["lobby", Vector3(13.2, 0.1, 6.6), Vector3(-1, 1.3, -1.5)], ["deck", Vector3(6.5, 10.9, 0.4), Vector3(-5, 10.6, -3)], ["hall", Vector3(-16.5, 0.1, 1), Vector3(-26, 2.5, -5)], ["lot", Vector3(54, 0.5, 13), Vector3(30, 3, 0)]]:
		p.place(b.to_global(v[1]), 0.0)
		_look_at(b.to_global(v[2]))
		await _wait(0.6)
		var full := await _time()
		var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6
		b.visible = false
		await _wait(0.2)
		var none := await _time()
		b.visible = true
		print("%-6s %.2f ms, without the building %.2f, %.2f M triangles" % [v[0], full, none, tris])
	print("BUILDING SPEED done")
	get_tree().quit()


func _crowd() -> void:
	var h := game.horde
	var p := game.player
	print("CROWD %s" % Settings.preset)
	for view: Array in [["swarm 3-20 m", 3.0, 20.0, 0.75, false], ["band 25-90 m", 25.0, 90.0, 0.5, false], ["scoped 5x, 60-160 m", 60.0, 160.0, 0.07, true],
			["on the highway", 5.0, 70.0, 0.6, false], ["highway, scoped", 40.0, 150.0, 0.07, true]]:
		game.restart()
		p.health.god = true
		p.pitch = -0.16 if not view[4] else -0.10
		var yaw := 0.0
		if "highway" in view[0]:  # looking down the longest row of wrecks
			var road: PackedVector3Array = game.get_node("Desert/Road").get_meta("line")
			var to := road[140] - road[80]
			yaw = atan2(-to.x, -to.z)
			p.place(road[80] + Vector3.UP * 0.4, yaw)
			p.pitch = -0.04
		game.rifle.zoom_index = 0
		game.rifle.aim_override = view[4]
		for i in 60:
			h.spawn_around(lerpf(view[1], view[2], i / 60.0), lerpf(view[1], view[2], i / 60.0) + 1.0, yaw, view[3])
		await _wait(1.0)
		if view[4]:
			_look_at(h._live[35].global_position + Vector3.UP)
			await _frames(5)
		var seen := 0
		for z in h._live:
			seen += 1 if p.camera.is_position_in_frustum(z.global_position + Vector3.UP) else 0
		var full := await _time()
		var logic := h.cost_ms
		var tris := Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6
		h.frozen = true
		var still := await _time()
		game.sun.shadow_enabled = false
		var flat := await _time()
		game.sun.shadow_enabled = true
		h.visible = false
		var none := await _time()
		h.visible = true
		h.frozen = false
		print("%-20s %d in view | %.2f ms per frame | logic %.2f | moving+skinning %.2f | drawing %.2f | whole scene without shadows %.2f | %.2f M triangles" % [
			view[0], seen, full, logic, full - still, still - none, flat, tris])
	Sfx.quit_game()


## Bigger and bigger crowds, walking, in the two heaviest views: average and slowest one in a hundred frames.
func _stress() -> void:
	var h := game.horde
	var p := game.player
	var most: int = Data.zombies.get_value("crowd", "most_alive")
	var road: PackedVector3Array = game.get_node("Desert/Road").get_meta("line")
	var to := road[140] - road[80]
	print("STRESS %s, window %s" % [Settings.preset, get_window().size])
	var n := mini(180, most) if "--quick" not in OS.get_cmdline_user_args() else most
	while n <= most:
		for scoped: bool in [false, true]:
			game.restart()
			p.health.god = true
			game.rifle.zoom_index = 0
			p.place(road[80] + Vector3.UP * 0.4, atan2(-to.x, -to.z))
			p.pitch = -0.04 if not scoped else -0.10
			game.rifle.aim_override = scoped
			for i in n:
				h.spawn_around(lerpf(6.0, 90.0, float(i) / n), lerpf(6.0, 90.0, float(i) / n) + 2.0, p.yaw, 0.6 if not scoped else 0.12, h.types[0 if i % 6 < 4 else 1])
			await _wait(2.0)
			var times := PackedFloat32Array()
			var logic := 0.0
			var slowest := 0.0
			var last := Time.get_ticks_usec()
			var end := last + 4000000
			var strike := 0.0
			var blows := 0
			while last < end:
				strike -= get_process_delta_time()
				if strike <= 0.0:  # a fight: bullets and blood every quarter second, a tank shell every 1.5 s, and new ones for the fallen
					strike = 0.25
					var live := h.living()
					if live:
						var c: Vector3 = live.pick_random().global_position
						blows += 1
						if blows % 6 == 0:
							game.tank.blast.explode(c, Vector3.UP, p.global_position)
						h.maul(live.pick_random(), 400.0, c, 1.0, 20.0)
					game.bullets.fire(p.camera.global_position, p.camera.global_basis, 0.0, game.rifle.flight)
					while h.alive_count() < n and h.spawn_around(20.0, 90.0, p.yaw, 0.6):
						pass
				await get_tree().process_frame
				var now := Time.get_ticks_usec()
				times.append((now - last) / 1000.0)
				logic += h.cost_ms
				slowest = maxf(slowest, h.cost_ms)
				last = now
			for z in h.living():
				if not (z.global_position.length() < 700.0 and absf(z.global_position.y - Ground.below(z.global_position.x, z.global_position.z, z._stand)) < 1.0):
					print("FAIL  a zombie is at ", z.global_position)
			print("      slowest zombie work in a frame %.1f ms" % slowest)
			var mean := 4000.0 / times.size()
			await _wait(0.1)
			times.sort()
			print("%3d zombies %-7s %3d alive | %5.2f ms, slowest 1 in 100: %5.2f ms | logic %.2f | %.1f M triangles" % [n, "scoped" if scoped else "hip",
				h.alive_count(), mean, times[int(times.size() * 0.99)], logic / times.size(), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])
		n = n + 35 if n + 35 <= most or n == most else most
	Sfx.quit_game()


func _time() -> float:
	await _wait(0.25)
	var from := Time.get_ticks_usec()
	var n := Engine.get_frames_drawn()
	await _wait(1.2)
	return (Time.get_ticks_usec() - from) / 1000.0 / (Engine.get_frames_drawn() - n)


## A bot plays whole waves at ten times speed: shoots whatever comes within 70 m, never leaves the hill.
func _wave_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var w := game.waves
	var h := game.horde
	game.restart()
	game.player.health.god = true
	game.player.pitch = -0.1  # looking up the highway, the hardest view to hide from
	var born := {}
	var popped := [0, 0]
	Engine.time_scale = 10.0
	var last_spots := PackedVector3Array()
	for n: int in ([1, 3, 5, 6, 8] if not OS.get_cmdline_user_args().has("--quick") else [1]):
		if n == 1:
			w.begin()
		elif n != w.shown():
			last_spots.clear()
			for c in game.crates.on_map():
				last_spots.append(c.position)
			w.skip_to(n)
		var spots := PackedVector3Array()
		for c in game.crates.on_map():
			spots.append(c.position)
		var moved := true
		for a in spots:
			for b in last_spots:
				moved = moved and a.distance_to(b) > 8.0
		last_spots = spots
		while w.state == WaveLoop.BREAK:
			await get_tree().process_frame
		var killed := 0
		var t := 0.0
		var clock := 0.0
		var bearings := {}
		var most := 0
		var nearest_start := 1e9
		born.clear()
		while w.state == WaveLoop.FIGHT and t < 600.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			clock -= d
			most = maxi(most, h.alive_count())
			for z in h.living():
				if born.get(z, -1) != z.life:
					born[z] = z.life
					var to := z.flat() - h.target_flat()
					bearings[int(fposmod(rad_to_deg(atan2(to.x, -to.y)) + 22.5, 360.0) / 45.0)] = true
					nearest_start = minf(nearest_start, to.length())
					popped[1] += 1
					popped[0] += 0 if h.unseen(z.flat()) else 1
				if clock <= 0.0 and z.flat().distance_to(h.target_flat()) < 70.0:
					clock = 0.35
					h.hit({"collider": z, "part": Wounds.HEAD, "damage": 1e5, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD, "distance": 60.0})
					killed += 1
		expect.call(w.state == WaveLoop.BREAK and killed == w.plan.size(n) and moved,
			"wave %d: %d of %d killed in %.0f s, most at once %d, from %d directions, nearest start %.0f m, %d crates%s" % [
			n, killed, w.plan.size(n), t, most, bearings.size(), nearest_start, spots.size(), "" if moved else ", CRATES DID NOT MOVE"])
		expect.call(is_equal_approx(ceilf(w.clock), 15.0), "15 second countdown follows")
	expect.call((popped[1] >= 187 or "--quick" in OS.get_cmdline_user_args()) and popped[0] * 50 <= popped[1], "%d of %d zombies appeared in plain view" % popped)
	# a full map: whoever dies is replaced at once, and everybody of the wave comes in the end
	w.skip_to(12)
	while w.state == WaveLoop.BREAK or h.alive_count() < int(Data.zombies.get_value("crowd", "most_alive")):
		await get_tree().process_frame
	var full := h.alive_count()
	var gone := [0]
	var count := func(_z: Zombie, _head: bool, _far: float) -> void: gone[0] += 1
	h.killed.connect(count)
	var longest := 0
	while w.left_queued() > 0 and longest < 200:
		for z in h.living().slice(0, 10):
			h.hit({"collider": z, "part": Wounds.HEAD, "damage": 1e5, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD, "distance": 60.0})
		var frames := 0
		while w.left_queued() > 0 and h.alive_count() < full and frames < 200:
			await get_tree().process_frame
			frames += 1
		longest = maxi(longest, frames)
		await _wait(2.0)
	h.killed.disconnect(count)
	var dead: int = gone[0]
	expect.call(longest <= 12 and w.plan.size(12) - dead - h.alive_count() in range(-8, 41),  # some get stuck in the crush and die on their own
		 "full map of %d: 10 dead are replaced within %d frames, %d of %d came" % [full, longest, dead + h.alive_count(), w.plan.size(12)])
	# a whole wave that cannot take a step must still end without a shot: half hidden, half in plain view
	w.skip_to(1)
	while w.state == WaveLoop.BREAK or w._queue:
		w.time_left = minf(w.time_left, 0.0) if w.state == WaveLoop.FIGHT else w.time_left  # all of them now
		await get_tree().process_frame
	var points := w.score.points
	var stuck := h.living()
	var lives := []
	var in_view := 0
	for i in stuck.size():
		stuck[i]._pace = 0.0
		if i % 2 == 0:
			for attempt in 300:
				var a := randf_range(-0.3, 0.3)
				var q := h.target_flat() + Vector2(sin(a), -cos(a)) * randf_range(60.0, 200.0)
				if not h.paths.blocked(q.x, q.y) and not h.unseen(q):
					stuck[i].move_to(q)
					break
		in_view += 0 if h.unseen(stuck[i].flat()) else 1
		lives.append(stuck[i].life)
	await _wait(20.0)
	var respawned := 0
	for i in stuck.size():
		respawned += 1 if stuck[i].life != lives[i] else 0
	var waited := 20.0
	while w.state == WaveLoop.FIGHT and waited < 120.0:
		await get_tree().process_frame
		waited += get_process_delta_time()
	expect.call(w.state == WaveLoop.BREAK and w.score.points == points and respawned > 0 and in_view > 0,
		"6 stuck zombies: %d in plain view, %d respawned nearer, wave over by itself after %.0f s, no points" % [in_view, respawned, waited])
	Engine.time_scale = 1.0
	expect.call(await _reuse_check(), "a zombie that reuses a sunken body stays alive")
	# sending a group must not cause a hitch, in the hardest direction to hide in
	var worst := 0.0
	var total := 0.0
	for i in 60:
		if i % 10 == 0:
			h.clear_all()
			await _frames(3)
		var from := Time.get_ticks_usec()
		h.send_group("shambler", 6, deg_to_rad(w.plan.direction(1, w._rng)), deg_to_rad(30.0))
		var ms := (Time.get_ticks_usec() - from) / 1000.0
		worst = maxf(worst, ms)
		total += ms
		await get_tree().process_frame
	expect.call(worst < 4.0, "sending in 6 zombies takes %.2f ms, at worst %.2f ms" % [total / 60.0, worst])
	print("WAVETEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


func _wave_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	seed(3)
	var p := game.player
	var w := game.waves
	game.restart()
	p.health.god = true
	w.skip_to(11)
	w.clock = 0.1
	Engine.time_scale = 8.0
	await _wait(62.0)
	Engine.time_scale = 1.0
	p.yaw = -0.15
	p.pitch = -0.12
	await _frames(40)
	for z in game.horde.living():
		var to := z.flat() - game.horde.target_flat()
		print("zombie at %.0f m, bearing %.0f, %s" % [to.length(), fposmod(rad_to_deg(atan2(to.x, -to.y)), 360.0), "hidden" if game.horde.hidden(z.flat()) else "in the open"])
	await _save(folder, "wave11")
	var eye := p.camera.global_position
	var best: Node3D = null
	for c in game.crates.on_map():
		if not game.horde.hidden(Vector2(c.position.x, c.position.z)) and (not best or eye.distance_to(c.position) < eye.distance_to(best.position)):
			best = c
	if best:
		print("nearest crate in view %.0f m" % eye.distance_to(best.position))
		_look_at(best.position)
		await _frames(30)
		await _save(folder, "crate_eye")
		game.rifle.zoom_index = 0
		game.rifle.aim_override = true
		for f in 60:
			_look_at(best.position)
			await get_tree().process_frame
		await _save(folder, "crate_scope")
		game.rifle.aim_override = false
	game.horde.clear_all()
	w._queue.clear()
	w.score.points = 6350
	await _frames(60)
	p.yaw = -0.15
	p.pitch = -0.12
	await _frames(5)
	await _save(folder, "break", get_window())
	Sfx.quit_game()


## Fires and reloads both guns over and over through real key presses while a wave is running.
func _gun_test() -> void:
	var bad := 0
	game.restart()
	game.player.health.god = true
	game.player.controls_on = true
	game.waves.skip_to(8)
	Engine.time_scale = 4.0
	game.weapons.give("uzi")
	await _wait(1.0)
	game.rifle.state.unlimited = true
	for i in 60:
		_mouse(MOUSE_BUTTON_LEFT, true)
		await _wait(0.4)
		_mouse(MOUSE_BUTTON_LEFT, false)
		await _wait(0.15)
		var s := game.rifle.state
		var fired := s.magazine
		_hold(KEY_R, true)
		await _wait(0.05)
		var began := s.phase
		_hold(KEY_R, false)
		await _wait(2.0)
		if fired > 29 or fired < 26 or s.magazine != 32:
			bad += 1
			print("FAIL  round %d: %d after firing, phase %d after R, then %d, phase %d at %.2f, in hand %s" % [i, fired, began, s.magazine, s.phase, s.phase_time, game.rifle.gun])
			await _wait(2.0)
	Engine.time_scale = 1.0
	print("GUNTEST ", "PASSED" if bad == 0 else "FAILED %d of 60" % bad)
	Sfx.quit_game(bad)


## A body handed to a new zombie the moment it has sunk must not be cleaned up as a corpse again.
func _reuse_check() -> bool:
	var h := game.horde
	h.clear_all()
	h.frozen = false
	game.player.health.god = true
	var z := h.spawn_around(60.0, 90.0)
	h.hit({"collider": z, "part": Wounds.HEAD, "damage": 1e5, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD})
	for i in 2000:
		if z.state == Zombie.CORPSE:
			z.sink()
			z._t = 2.9
		if z.state == Zombie.OFF:
			break
		await get_tree().process_frame
	var again := h.spawn_around(60.0, 90.0)
	again._t = 1000.0  # as after walking for a long time
	await _frames(5)
	var ok := z == again and again.alive() and h.alive_count() == 1
	print("reused %s, state %d, alive %d" % [z == again, again.state, h.alive_count()])
	h.clear_all()
	return ok


func _reuse_test() -> void:
	game.restart()
	var ok := await _reuse_check()
	print("REUSETEST ", "PASSED" if ok else "FAILED")
	Sfx.quit_game(0 if ok else 1)


## Every type side by side, then through the scope.
func _type_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	seed(4)
	var h := game.horde
	var p := game.player
	game.restart()
	p.health.god = true
	var c := p.global_position
	for i in 9:
		h.spawn(Vector3(c.x - 6.0 + 1.5 * i, 0, c.z - 11.0), h.types[i % h.types.size()])
	p.pitch = -0.22
	for f in 45:
		await get_tree().process_frame
		if f == 44:
			h.frozen = true
	await _save(folder, "types")
	h.frozen = false
	h.clear_all()
	for t: String in ["runner", "crawler"]:
		h.clear_all()
		var z: Zombie = null
		for i in 300:
			var a := randf_range(-0.7, 0.7)
			var q := Vector2(c.x + sin(a) * 170.0, c.z - cos(a) * 170.0)
			if not h.paths.blocked(q.x, q.y) and not h.hidden(q):
				z = h.spawn(Vector3(q.x, 0, q.y), t)
				break
		game.rifle.zoom_index = 2
		game.rifle.aim_override = true
		for f in 90:
			_look_at(z.global_position + Vector3.UP * 0.8)
			await get_tree().process_frame
		await _save(folder, "scope_" + t)
		game.rifle.aim_override = false
		await _wait(0.4)
	Sfx.quit_game()


## Plays whole runs with a pretend shooter to see where each skill level dies. It never leaves the hill and
## never runs dry (unit tests cover the ammo supply), and it stops after 35 minutes of play. Hit chances fall with distance and with speed; everything else is the real game.
func _balance(who: String, start_seed: int) -> void:
	var h := game.horde
	var w := game.waves
	var p := game.player
	for skill: Array in [["beginner", 0.45, 0.25, 3.2], ["decent", 0.68, 0.45, 2.5], ["expert", 0.88, 0.70, 2.0]]:
		if skill[0] != who:
			continue
		seed(start_seed)
		w._rng.seed = start_seed
		game.restart()
		p.controls_on = false
		w.begin()
		var reload := 0.0
		var rounds := 5
		var shots := 0
		var log_ := PackedStringArray()
		var last := 0
		var t := 0.0
		var lowest := 1.0
		var extra := {}  # the gun from the box, as this pretend player uses it
		var bought := PackedStringArray()
		var purse := PackedStringArray()
		var shops := "--shops" in OS.get_cmdline_user_args()
		if "m9" in BoxGuns.ids():  # everybody starts with the Beretta: useless far away, quick up close
			extra = {"id": "m9", "all": 1e6, "left": 1e6, "size": 15, "mag": 15, "damage": 36.0, "reload": 1.6, "gap": 0.4, "aim": 0.95, "head": 0.7, "reach": 60.0}
		var pistol := not extra.is_empty()
		while not p.health.is_dead() and w.wave < 25 and t < 2100.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			lowest = minf(lowest, p.health.share())
			if w.wave != last:
				log_.append("%d:%.0f%%" % [last, lowest * 100.0])
				purse.append("%d:$%d" % [last, w.wallet.earned])
				if shops:
					extra = _shop(extra, bought, w.wave)
				last = w.wave
				lowest = 1.0
				shots = 0
			reload -= d
			if reload > 0.0 or w.state != WaveLoop.FIGHT:
				continue
			var goal: Zombie = null
			var threat := 1e9
			for z in h.living():
				var eta := z.flat().distance_to(h.target_flat()) / z._v("crawl_speed" if z.wounds.crawling else "walk_speed")
				if eta < threat and not h.hidden(z.flat()):
					threat = eta
					goal = z
			if not goal:
				continue
			var gap := goal.flat().distance_to(h.target_flat())
			var close := gap < 14.0
			if extra and extra.left > 0 and gap < extra.reach:
				reload = extra.gap
				extra.left -= 1
				extra.mag -= 1
				if extra.mag <= 0:
					extra.mag = extra.size
					reload = extra.reload
				if randf() < skill[1] * extra.aim * lerpf(1.0, 0.35, gap / extra.reach) * (0.65 if goal.type == "runner" else 1.0):
					var where := Wounds.HEAD if randf() < skill[2] * extra.head else Wounds.TORSO
					h.hit({"collider": goal, "part": where, "damage": extra.damage, "position": goal.part_position(where), "velocity": Vector3.FORWARD, "distance": gap})
				continue
			if pistol:
				continue
			var chance: float = lerpf(skill[1], skill[1] * 0.35, clampf(gap / 350.0, 0.0, 1.0))
			if goal.type == "runner" and not goal.wounds.crawling:
				chance *= 0.65
			if goal.wounds.crawling:
				chance *= 0.75
			if close:
				chance = skill[1]
			shots += 1
			rounds -= 1
			reload = maxf(1.05, skill[3] * 0.5) if close else skill[3]
			if rounds <= 0:
				rounds = 5
				reload = 3.9
			if randf() < chance:
				var part := Wounds.HEAD if randf() < skill[2] else ([Wounds.TORSO, Wounds.TORSO, Wounds.ARM_L, Wounds.LEG_R].pick_random() as int)
				if goal.wounds.has(part):
					h.hit({"collider": goal, "part": part, "damage": 150.0, "position": goal.part_position(part), "velocity": Vector3.FORWARD, "distance": gap})
		print("%s: %s wave %d after %.0f min, score %s, lowest health per wave %s" % [skill[0], "died in" if p.health.is_dead() else "ALIVE at", w.wave, t / 60.0, Score.grouped(w.score.points), " ".join(log_)])
		print("%s: earned by the end of each wave %s | bought %s | $%d left" % [skill[0], " ".join(purse), ", ".join(bought), w.wallet.money])
	Sfx.quit_game()


## The highway from the hill, up close, and through the scope with zombies between the wrecks.
func _world_shots(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	seed(9)
	var p := game.player
	game.restart()
	p.health.god = true
	var road: PackedVector3Array = game.get_node("Desert/Road").get_meta("line")
	game.waves.clock = 1e6
	for v: Array in [["hill_n", -0.12, -0.04], ["hill_e", -1.35, -0.04], ["hill_s", 3.0, -0.04], ["hill_w", 1.4, -0.04]]:
		p.yaw = v[1]
		p.pitch = v[2]
		await _frames(50)
		await _save(folder, v[0])
	for v: Array in [["near_a", 75, 6.5, 14], ["near_b", 118, 7.5, 14], ["near_c", 172, -3.0, 16], ["near_d", 196, 8.0, -14]]:
		var at := road[v[1]]
		var goal := road[v[1] + v[3]]
		var side := (goal - at).normalized().cross(Vector3.UP)
		var from := at + side * float(v[2])
		p.place(Vector3(from.x, Ground.height(from.x, from.z) + 0.4, from.z), 0.0)
		await _frames(20)
		_look_at(goal + Vector3.UP * 0.7)
		await _frames(40)
		await _save(folder, v[0])
	for v: Array in [["edge_e", Vector2(330, 40), -PI / 2], ["edge_n", Vector2(30, -331), 0.0], ["edge_in", Vector2(-331, 60), -PI / 2]]:
		p.place(Vector3(v[1].x, Ground.height(v[1].x, v[1].y) + 0.2, v[1].y), v[2])
		await _wait(1.4)
		await _save(folder, v[0], get_window())
	p.place(game.spawn, 0.0)
	for v: Array in [["scope_a", 95, 2], ["scope_b", 130, 1], ["scope_c", 60, 3]]:
		game.horde.clear_all()
		for i in 5:
			var q := road[v[1]] + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
			if not game.horde.paths.blocked(q.x, q.z):
				game.horde.spawn(q, game.horde.types[i % game.horde.types.size()])
		game.rifle.zoom_index = v[2]
		game.rifle.aim_override = true
		for f in 70:
			_look_at(road[v[1]] + Vector3.UP * 0.8)
			await get_tree().process_frame
		await _save(folder, v[0])
	Sfx.quit_game()


## Every trial gun: size, parts, true rate of fire, reload, hits at range, sound level, and pictures.
func _trial_test(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var p := game.player
	var r := game.rifle
	game.restart()
	p.health.god = true
	game.waves.clock = 1e6
	AudioServer.set_bus_volume_db(0, 0.0)
	for id: String in BoxGuns.ids():
		game.weapons.give(id)
		await _wait(1.0)
		p.controls_on = true
		p.yaw = -0.3
		p.pitch = -0.06
		expect.call(r.gun == id and game.weapons.held == id and game.weapons.guns.size() <= 3, "%s: in hand, carrying %s" % [id, ", ".join(game.weapons.guns)])
		for lod in 2:
			var m := BoxGuns.build(id, lod)
			var box := _bounds(m)
			var real: float = {"m9": 0.217, "spas12": 0.80, "m4": 0.846, "m40": 1.117, "m82": 1.448, "mg42": 1.49, "bar": 1.215, "uzi": 0.47, "ray": 0.465}[id]
			expect.call(absf(box.size.z - real) < 0.05 and box.position.z < -0.1, "%s LOD%d: %.2f m long (real %.2f), muzzle forward" % [id, lod, box.size.z, real])
			m.free()
		await _frames(30)
		await _save(folder, id + "_1hip")
		# rate of fire, through the real mouse button
		var shots := [0]
		var count := func() -> void: shots[0] += 1
		r.fired.connect(count)
		var gap: float = r.state.bolt_time
		var began := Time.get_ticks_usec()
		var peak := -99.0
		var bolt_moved := 0.0
		var rest: Vector3 = r._bolt_rest.origin
		var n: int = mini(r.state.magazine_size, 40 if r.action == "auto" else 4)
		var cut := 0
		if r.action == "auto":
			_mouse(MOUSE_BUTTON_LEFT, true)
		var last := began
		while shots[0] < n and Time.get_ticks_usec() - began < 9e6:
			if r.action != "auto" and r.state.can_fire():
				_mouse(MOUSE_BUTTON_LEFT, true)
				_mouse(MOUSE_BUTTON_LEFT, false)
			var had: int = shots[0]
			await get_tree().process_frame
			if shots[0] > had:
				last = Time.get_ticks_usec()
				cut += 1 if Sfx._flat.all(func(v: AudioStreamPlayer) -> bool: return v.playing) else 0
			peak = maxf(peak, maxf(AudioServer.get_bus_peak_volume_left_db(0, 0), AudioServer.get_bus_peak_volume_right_db(0, 0)))
			bolt_moved = maxf(bolt_moved, r._bolt.position.distance_to(rest))
			if shots[0] == 2 and had == 1:
				await _save(folder, id + "_2fire")
		if r.action == "auto":
			if not Input.is_action_pressed("fire"):
				print("      %s: the trigger was let go from outside the test, focus lost %d times" % [id, _focus_lost])
			_mouse(MOUSE_BUTTON_LEFT, false)
		var rate: float = (shots[0] - 1) / ((last - began) / 1e6)
		expect.call(shots[0] >= n and rate > 0.85 / gap and rate < 1.15 / gap, "%s: %d shots at %.0f a minute (wanted %.0f)" % [id, shots[0], rate * 60, 60 / gap])
		expect.call(bolt_moved > 0.02, "%s: bolt moves %.0f mm" % [id, bolt_moved * 1000])
		expect.call(cut == 0, "%s: %d shots cut off an earlier sound" % [id, cut])
		print("      %s: loudest moment %.1f dB (over 0 distorts)" % [id, peak])
		r.fired.disconnect(count)
		await _wait(gap + 0.1)
		# reload
		var before := r.state.magazine
		await _key(KEY_R, 0.05)
		var out := 0.0  # furthest from its place: guns fed one by one have a round in the hand only now and then
		var until := Time.get_ticks_msec() + int(r.state.reload_time * 400.0)
		while Time.get_ticks_msec() < until:
			await get_tree().process_frame
			out = maxf(out, r._magazine.position.distance_to(r._mag_rest.origin))
		await _save(folder, id + "_3reload")
		await _wait(r.state.reload_time * 0.65 + 0.2)
		expect.call(out > (0.05 if id == "m40" else 0.1) and r.state.magazine == r.state.magazine_size, "%s: reload %d to %d, magazine moved %.0f mm" % [id, before, r.state.magazine, out * 1000])
		# aim, and hit a zombie
		game.horde.frozen = true
		var range_m := 60.0 if r.has_scope else 25.0
		var ahead := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
		var at := p.global_position + ahead * range_m
		var z := game.horde.spawn(Vector3(at.x, Ground.height(at.x, at.z), at.z), "shambler")
		game.wind.frozen = true
		r.aim_override = true
		for f in 90:
			_look_at(z.global_position + Vector3.UP * 1.1)
			await get_tree().process_frame
		expect.call(r.scoped == r.has_scope, "%s: aiming uses %s" % [id, "the scope" if r.has_scope else "its own sights"])
		await _save(folder, id + "_4aim")
		var need := 0
		while z.alive() and need < 40 and r.state.magazine > 0:
			_look_at(z.global_position + Vector3.UP * 1.1)
			r.breath = 1.0
			if r.state.can_fire() and r._recoil.length() < 0.004:
				r.pull_trigger()
				need += 1
			await get_tree().process_frame
		await _wait(0.4)
		expect.call(not z.alive(), "%s: body shots kill a shambler at %.0f m (%d fired)" % [id, range_m, need])
		game.horde.clear_all()
		game.horde.frozen = false
		r.aim_override = false
		await _wait(0.4)
	await _key(KEY_1, 0.05)
	await _wait(1.4)
	expect.call(r.gun == "m40" and game.weapons.guns == PackedStringArray(["m40", "m9", "ray"]), "1 brings the M40 back; the third slot was traded each time (%s)" % ", ".join(game.weapons.guns))
	await _key(KEY_3, 0.05)
	await _wait(1.4)
	expect.call(r.gun == "ray" and r.state.magazine < 16, "3 brings the ray gun back with %d rounds, as it was left" % r.state.magazine)
	# one Barrett round through three in a row
	game.weapons.give("m82")
	await _wait(1.4)
	game.horde.frozen = true
	var row := []
	for k in 4:
		var q := p.global_position + Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * (14.0 + k * 1.5)
		row.append(game.horde.spawn(Vector3(q.x, Ground.height(q.x, q.z), q.z), "shambler"))
	await _frames(5)
	var from: Vector3 = p.camera.global_position
	var goal: Vector3 = row[3].global_position + Vector3.UP * 1.1
	game.waves.wallet.reset()
	game.bullets.fire(from, Basis.looking_at(goal - from), 250.0, r.flight, r.cfg.get_value("damage", "pierce"))
	await _wait(0.4)
	var down := row.filter(func(z: Zombie) -> bool: return not z.alive()).size()
	expect.call(down == 3 and game.waves.wallet.money == 165, "one Barrett round goes through three zombies (%d) and pays $%d" % [down, game.waves.wallet.money])
	game.horde.frozen = false
	game.restart()
	expect.call(r.gun == "m40" and game.weapons.guns.size() == 1, "a restart leaves only the M40")
	print("TRIALTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## The pictures on the loading screen, taken in the real game: --loadpics=/project/assets/loading, or =headshot,night for some.
func _load_pics(folder: String, only: String) -> void:
	await _begin_quiet()
	var p := game.player
	var r := game.rifle
	var b := game.building
	var h := game.horde
	p.health.god = true
	game.hud.visible = false
	for k in Building.STAIRS:
		b.open(k)
	await _wait(1.4)
	var snap := func(name_: String) -> void:
		await RenderingServer.frame_post_draw
		var img := get_window().get_texture().get_image()
		img.resize(1920, 1920 * img.get_height() / img.get_width(), Image.INTERPOLATE_LANCZOS)
		img.save_jpg("%s/%s.jpg" % [folder, name_], 0.92)
	var want := func(name_: String) -> bool: return only == "" or name_ in only.split(",")
	# a crowd walking at the player: how many, how near and far, how wide
	var crowd := func(n: int, near: float, far: float, wide: float, kinds: Array) -> void:
		h.clear_all()
		seed(7)
		var ahead := Vector3(-sin(p.yaw), 0, -cos(p.yaw))
		var side := Vector3(ahead.z, 0, -ahead.x) * -1.0
		for i in n:
			var d := lerpf(near, far, float(i) / maxf(n - 1, 1))
			var q := p.global_position + ahead * d + side * randf_range(-wide, wide) * d
			h.spawn(Vector3(q.x, Ground.height(q.x, q.z), q.z), kinds[i % kinds.size()])
	var open_ := _open_place(Vector2(40, -40), 14.0)
	var field := Vector3(open_.x, Ground.height(open_.x, open_.y) + 0.1, open_.y)
	var fire := func(name_: String, seconds: float) -> void:  # the picture with the brightest flash
		r.trigger_override = r.action == "auto"
		var t := 0.0
		while t < seconds:
			await get_tree().process_frame
			t += get_process_delta_time()
			if r.action != "auto" and r.state.can_fire() and t > seconds * 0.7:
				r.pull_trigger()
				break
		for i in 40:
			if r._since_shot < 0.02:
				break
			await get_tree().process_frame
		await snap.call(name_)
		r.trigger_override = false
	if want.call("building"):
		p.place(b.to_global(Vector3(16, 0, 40)), b.rotation.y)
		p.global_position.y = Ground.height(p.global_position.x, p.global_position.z) + 0.1
		game.weapons.give("m4")
		await _frames(3)
		_look_at(b.global_position + Vector3.UP * 6.0)
		p.yaw += 0.26
		await _wait(6.0)
		await crowd.call(9, 9.0, 26.0, 0.35, ["shambler", "runner"])
		await _wait(1.0)
		await snap.call("building")
	if want.call("headshot"):
		_at_wave(4)
		p.place(field, 0.3)
		game.weapons.give("m4")
		await _wait(1.2)
		await crowd.call(16, 6.0, 26.0, 0.42, ["shambler", "shambler", "runner"])
		await _wait(0.9)
		await fire.call("headshot", 0.7)
	if want.call("zombies"):
		_at_wave(4)
		p.place(field, 0.0)
		game.weapons.give("spas12")
		await _wait(1.2)
		await crowd.call(60, 4.5, 60.0, 0.5, ["shambler", "runner", "shambler", "crawler"])
		await _wait(0.8)
		await fire.call("zombies", 0.5)
	h.clear_all()
	_at_wave(1)
	if want.call("box"):
		game.weapons.give("m9")
		p.place(game.box.to_global(Vector3(0.9, 0.1, 2.9)), 0.0)
		await _frames(3)
		_look_at(game.box.global_position + Vector3.UP * 0.9)
		p.yaw -= 0.16
		game.waves.wallet.money = 9000
		await _wait(1.2)
		game.box.use()
		await _wait(4.4)
		await snap.call("box")
	if want.call("wall"):
		game.weapons.give("uzi")
		var wg: Node3D = game.wall_guns[0]
		p.place(wg.to_global(Vector3(1.2, 0.1, 2.3)), 0.0)
		await _frames(3)
		_look_at(wg.global_position + Vector3(0, 1.2, 0))
		p.yaw -= 0.12
		await _wait(1.4)
		await snap.call("wall")
	if want.call("perks"):
		game.weapons.give("m40")
		var m: Node3D = game.perks._machines["health"].node
		p.place(m.to_global(Vector3(0.9, 0.1, 2.3)), 0.0)
		await _frames(3)
		_look_at(m.global_position + Vector3.UP * 1.0)
		p.yaw -= 0.18
		await _wait(1.4)
		await snap.call("perks")
	if want.call("barrier"):
		b.reset()
		game.weapons.give("bar")
		p.place(b.to_global(Vector3(-1.9, 2.75, -2.45)), 0.0)
		await _frames(3)
		_look_at(b.to_global(Vector3(1.8, 4.6, -2.45)))
		await _wait(1.4)
		await snap.call("barrier")
	if want.call("turret"):
		_at_wave(4)
		p.place(field, 0.0)
		game.weapons.give("mg42")
		for q: Vector2 in [Vector2(2.6, -4.2), Vector2(-0.6, -6.5), Vector2(5.4, -6.0)]:
			var at := Vector3(field.x + q.x, Ground.height(field.x + q.x, field.z + q.y), field.z + q.y)
			game.turrets.set_down(Transform3D(Basis(), at))
		await _wait(1.2)
		await crowd.call(26, 13.0, 40.0, 0.5, ["shambler", "runner"])
		for i in 90:
			await get_tree().process_frame
			if i > 25 and game.turrets._all.filter(func(t: Variant) -> bool: return t.flash.visible).size() >= 2:
				break
		await snap.call("turret")
		game.turrets.reset()
	for big: Array in [["heavy", "heavy", "m82"], ["minigun", "mini", "m4"]]:
		if not want.call(big[0]):
			continue
		_at_wave(3)
		var front := b.global_rotation.y + PI
		var spot := b.to_global(Vector3(4.0, 3 * b._storey, 0.2))
		var t: Variant = game.turrets.set_down(Transform3D(Basis(Vector3.UP, front), spot), big[1])
		p.place(t.node.to_global(Vector3(1.5, 0.1, 2.0)), front)
		game.weapons.give(big[2])
		await _frames(3)
		_look_at(t.node.to_global(Vector3(-0.1, 1.05, -1.2)))
		var out: Vector3 = -t.node.global_basis.z
		for i in 60:
			var q: Vector3 = spot + out * (45.0 + i % 12 * 5.0) + out.cross(Vector3.UP) * (i / 12 - 2) * 7.0
			h.spawn(Vector3(q.x, Ground.height(q.x, q.z), q.z), "shambler" if i % 4 else "runner")
		await _wait(1.0 if big[1] == "heavy" else 9.3)
		for i in 400:
			await get_tree().process_frame
			if t.flash.visible and t.flash.scale.x > (1.7 if big[1] == "mini" else 3.0):
				break
		await snap.call(big[0])
		game.turrets.reset()
		h.clear_all()
	if want.call("boarding"):
		_at_wave(4)
		var tk := game.tank
		p.place(tk.global_position + tk.global_basis * Vector3(-2.6, 0.2, 0.3), 0.0)
		await _wait(0.2)
		tk.use()
		await _wait(0.5)
		var cam := Camera3D.new()
		cam.fov = 50.0
		game.add_child(cam)
		cam.global_position = tk.global_position + tk.global_basis * Vector3(4.4, 3.5, 3.0)
		cam.look_at(tk.global_position + Vector3.UP * 2.3)
		var z: Zombie
		for i in 5:
			z = h.spawn(tk.global_position + tk.global_basis * Vector3(4.6 + i * 0.7, 0, 0.6 - i * 0.9), "shambler")
		for i in 1500:
			cam.current = true
			await get_tree().process_frame
			if tk.boarders.any(func(one: Zombie) -> bool: return one.aboard == Zombie.PRYING and one._t > 1.0):
				break
		await snap.call("boarding")
		tk.use()
		p.camera.current = true
		cam.queue_free()
		h.clear_all()
	h.clear_all()
	if want.call("tank"):
		_at_wave(3)
		var tk := game.tank
		_put_tank(tk, open_, 0.6)
		await _wait(0.5)
		var cam := Camera3D.new()
		cam.near = 0.05
		cam.far = 9500.0
		cam.fov = 52.0
		game.add_child(cam)
		var o := Vector3(open_.x, Ground.height(open_.x, open_.y), open_.y)
		cam.global_position = o + Vector3(-7.5, 1.5, -7.0)
		cam.look_at(o + Vector3(-1.6, 1.5, 1.0))
		r.visible = false
		p.place(Vector3(o.x - 6.0, Ground.height(o.x - 6.0, o.z - 26.0) + 0.1, o.z - 26.0), 0.0)
		for i in 14:
			var q := o + Vector3(-0.8, 0, 0.6) * (3.2 + (i * 5 % 9) * 0.7) + Vector3(0.6, 0, 0.8) * (-2.5 + (i * 3 % 7) * 2.0)
			h.spawn(Vector3(q.x, Ground.height(q.x, q.z), q.z), "shambler")
		cam.current = true
		await _wait(0.6)
		tk.blast.muzzle(tk.rig.muzzle().origin, tk.bore())
		await _frames(3)
		await snap.call("tank")
		tk.park()
		p.camera.current = true
		r.visible = true
		cam.queue_free()
	h.clear_all()
	if want.call("max_ammo"):
		_at_wave(5)
		p.place(field, 0.0)
		game.weapons.give("m4")
		game.drops.drop(field + Vector3(-0.9, 0, -5.5))
		await _wait(1.3)
		await crowd.call(12, 14.0, 34.0, 0.4, ["shambler", "runner"])
		await _wait(0.6)
		await snap.call("max_ammo")
		game.drops.clear_all()
	if want.call("night"):
		_at_wave(7)
		p.place(field, 0.0)
		game.weapons.give("ray")
		for q: Vector2 in [Vector2(-3, -9), Vector2(5, -13), Vector2(-9, -20)]:
			game.lamps.set_down(Transform3D(Basis(), Vector3(field.x + q.x, Ground.height(field.x + q.x, field.z + q.y), field.z + q.y)))
		await _wait(1.6)
		await crowd.call(24, 6.0, 30.0, 0.5, ["shambler", "runner"])
		await _wait(0.9)
		await snap.call("night")
		game.lamps.reset()
	if want.call("scope"):
		_at_wave(2)
		h.clear_all()
		p.place(game.spawn, 0.0)
		game.weapons.give("m40")
		game.hud.visible = true
		for c: CanvasItem in game.hud.find_children("*", "CanvasItem", false, false):
			if not c.name.to_lower().contains("scope"):
				c.modulate.a = 0.0
		r.aim_override = true
		await _wait(1.0)
		h.frozen = true
		var ahead := Vector3(-sin(0.45), 0, -cos(0.45))
		var tgt: Vector3
		for i in 7:
			var q := p.global_position + ahead * (95.0 + i * 4.0) + Vector3(i * 1.5 - 5.0, 0, 0)
			tgt = Vector3(q.x, Ground.height(q.x, q.z), q.z)
			h.spawn(tgt, "shambler")
		h.frozen = false
		for i in 90:
			_look_at((h._live[3] as Zombie).global_position + Vector3(0, 1.45, 0))
			await get_tree().process_frame
		await snap.call("scope")
	print("PICTURES DONE")
	Sfx.quit_game()


## Every gun in the hands: held, aimed and at moments of a reload. --handshots=FOLDER=m9,m4 for some of them.
func _hand_shots(folder: String, only: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	await _begin_quiet()
	var p := game.player
	var r := game.rifle
	p.health.god = true
	game.start_at(Data.player.get_value("start", "beside_building"))
	await _wait(5.0)
	await _save(folder, "start")
	game.start_at()
	for id: String in only.split(",") if only else BoxGuns.ids():
		game.weapons.give(id)
		p.yaw = -0.3
		p.pitch = -0.02
		p.controls_on = true
		await _wait(0.9)
		await _save(folder, id + "_0hip")
		print("WRISTS %s right %.0f left %.0f degrees" % [id, rad_to_deg(r.hands._sides.right.bent), rad_to_deg(r.hands._sides.left.bent)])
		r.aim_override = true
		r.has_scope = false
		await _wait(0.6)
		await _save(folder, id + "_1aim")
		r.aim_override = false
		await _wait(0.5)
		r.has_scope = r.cfg.get_value("scope", "fitted", true)
		r.state.magazine = 0
		r.state.start_reload()
		var k := 2
		for at: float in [0.10, 0.2, 0.27, 0.40, 0.55, 0.66, 0.76, 0.83, 0.93]:
			while r.state.phase == GunState.RELOADING and r.state.progress() < at:
				await get_tree().process_frame
			await _save(folder, "%s_%dreload" % [id, k])
			k += 1
		await _wait(0.7)
		if r.action == "bolt":
			r.pull_trigger()
			for at: float in [0.35, 0.55, 0.8]:
				while r.state.phase == GunState.BOLTING and r.state.progress() < at:
					await get_tree().process_frame
				await _save(folder, "%s_b%d" % [id, at * 100])
			await _wait(1.0)
	Sfx.quit_game()


func _bounds(root: Node3D) -> AABB:
	var out := AABB()
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D.IDENTITY
		var n: Node = m
		var skip := not m.visible
		while n != root:
			t = (n as Node3D).transform * t
			skip = skip or "hand" in n.name or "leg" in n.name
			n = n.get_parent()
		if not skip:
			out = t * m.get_aabb() if out.size == Vector3.ZERO else out.merge(t * m.get_aabb())
	return out


## Frame time with 60 zombies: each gun in hand, then firing, then ten guns lying around.
func _trial_speed() -> void:
	var h := game.horde
	var r := game.rifle
	for id: String in BoxGuns.ids():
		game.restart()
		game.player.health.god = true
		game.player.pitch = -0.12
		r.hold(id)
		game.weapons.guns = PackedStringArray([id])
		for i in 60:
			h.spawn_around(lerpf(25.0, 90.0, i / 60.0), lerpf(26.0, 91.0, i / 60.0), 0.0, 0.5)
		h.frozen = true
		await _wait(0.8)
		var held := await _time()
		r.model.visible = false
		var without := await _time()
		r.model.visible = true
		var firing := 0.0
		if r.action == "auto":
			r.state.unlimited = true
			r.state.magazine = 9999
			r.trigger_override = true
			firing = await _time()
			r.trigger_override = false
		print("%-6s in hand %.2f ms | the gun costs %.2f | while firing %s" % [id, held, held - without, "%.2f" % firing if firing else "-"])
	var lying := Node3D.new()
	game.add_child(lying)
	game.restart()
	h.frozen = false
	await _wait(0.8)
	var bare := await _time()
	for i in 10:
		var g := BoxGuns.build(BoxGuns.ids()[i % 5], 1)
		lying.add_child(g)
		g.global_position = game.player.camera.to_global(Vector3(-2.0 + i * 0.45, -0.6, -3.0))
	await _wait(0.5)
	print("ten guns lying 3 m away cost %.2f ms" % (await _time() - bare))
	Sfx.quit_game()


## Earning and spending through the real keys: hits, kills, the box, taking the gun, refilling, running out of time.
func _box_test(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var p := game.player
	var w := game.waves.wallet
	var b := game.box
	game.restart()
	p.health.god = true
	game.waves.clock = 1e6
	game.set_playing(true)
	var hill := Vector2(game.spawn.x, game.spawn.z).distance_to(Vector2(b.home.x, b.home.z))
	expect.call(hill > 40.0 and hill < 200.0, "the box is %.0f m from the hilltop" % hill)
	for k in Building.STAIRS:
		game.building.open(k)
	game.building.settle()
	var way := game.building.route(game.horde.paths, game.spawn, b.home + b.basis * Vector3(0, 0.1, 1.5))
	expect.call(way[-1].distance_to(Vector2(b.home.x, b.home.z)) < 2.5, "it can be walked to")
	_look_at(b.global_position + Vector3.UP * 3.0)
	await _wait(9.0)
	await _save(folder, "from_hill")
	# money
	game.horde.frozen = true
	var z := game.horde.spawn(game.spawn + Vector3(0, 0, -15), "shambler")
	game.horde.hit({"collider": z, "part": Wounds.TORSO, "damage": 100.0, "position": z.part_position(Wounds.TORSO), "velocity": Vector3.FORWARD})
	expect.call(w.money == 5, "a hit pays $5 (%d)" % w.money)
	game.horde.hit({"collider": z, "part": Wounds.TORSO, "damage": 100.0, "position": z.part_position(Wounds.TORSO), "velocity": Vector3.FORWARD})
	expect.call(w.money == 60, "the killing hit pays $5 and $50 (%d)" % w.money)
	game.horde.hit({"collider": z, "part": Wounds.TORSO, "damage": 100.0, "position": z.part_position(Wounds.TORSO), "velocity": Vector3.FORWARD})
	expect.call(w.money == 60, "shooting a dead one pays nothing")
	z = game.horde.spawn(game.spawn + Vector3(0, 0, -15), "shambler")
	z.collapse()
	await _wait(0.2)
	expect.call(w.money == 60, "a zombie that dies on its own pays nothing")
	await _key(KEY_E, 0.05)
	expect.call(b.state == GunBox.CLOSED and w.money == 60, "E far from the box does nothing")
	z = game.horde.spawn(game.spawn + Vector3(0, 0, -15), "shambler")
	game.horde.hit({"collider": z, "part": Wounds.HEAD, "damage": 1e5, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD})
	expect.call(w.money == 160, "a headshot pays $100 (%d)" % w.money)
	w.money = 60
	# at the box
	var out := b.global_position + b.global_basis.z * 2.3
	p.place(Vector3(out.x, Ground.below(out.x, out.z, b.home.y + 1.0) + 0.1, out.z), 0.0)
	await _frames(20)
	_look_at(b.global_position + Vector3.UP * 0.9)
	await _wait(0.5)
	await _key(KEY_E, 0.05)
	expect.call(b.state == GunBox.CLOSED and w.money == 60, "too poor: the box stays shut and takes nothing")
	await _save(folder, "poor")
	w.money = 2700
	await _wait(1.4)
	var had := game.rifle.state.magazine + game.rifle.state.reserve
	Engine.time_scale = 5.0
	await _wait(30.0)
	Engine.time_scale = 1.0
	expect.call(w.money == 2700 and game.weapons.guns.size() == 1 and game.rifle.state.magazine + game.rifle.state.reserve == had, "standing beside it for 30 s without a key gives nothing")
	await _save(folder, "closed")
	await _key(KEY_E, 0.05)
	expect.call(b.state == GunBox.SPIN and w.money == 1200, "a spin costs $1500 (left %d)" % w.money)
	await _key(KEY_E, 0.05)
	expect.call(w.money == 1200, "pressing again while it spins costs nothing")
	await _wait(1.3)
	await _save(folder, "spin")
	await _wait(2.4)
	expect.call(b.state == GunBox.OFFER and b._shown == b.result, "it settles on %s" % b.result)
	await _save(folder, "offer")
	var won := b.result
	await _key(KEY_E, 0.05)
	await _wait(1.5)
	var full: int = game.rifle.cfg.get_value("ammo", "starting_rounds")
	expect.call(game.weapons.held == won and game.weapons.guns == PackedStringArray(["m40", won]) and game.rifle.gun == won and game.rifle.state.magazine + game.rifle.state.reserve == full, "E takes it: %s in hand with %d rounds" % [won, full])
	await _save(folder, "carrying")
	# ammo
	await _key(KEY_F, 0.05)
	expect.call(w.money == 1200, "no charge for ammo when full")
	game.rifle.state.magazine = 0
	game.rifle.state.reserve = 1
	var price := BoxGuns.refill_price(won)
	await _key(KEY_F, 0.05)
	expect.call(w.money == 1200 - price and game.rifle.state.magazine + game.rifle.state.reserve == full, "F refills it for $%d" % price)
	var c := game.crates._crates[0]
	game.crates._place(c, _open_place(Vector2(40, -40), 14.0), 10)
	p.place(c.global_position + Vector3(0, 0.6, 1.4), 0.0)
	await _frames(10)
	await _key(KEY_E, 0.05)
	var gain := game.rifle.state.reserve + game.rifle.state.magazine - full
	expect.call(gain == roundi(10 * BoxGuns.crate_share(won)) and game.rifle.rounds_in("m40") == 50, "a crate feeds only the gun in hand (%d rounds for %s)" % [gain, won])
	# max ammo, by walking over it
	for id in game.weapons.guns:
		if game.rifle.gun != id:
			game.rifle._stash[id].reserve = 1
	game.rifle.state.magazine = 1
	game.rifle.state.reserve = 0
	var stand := p.global_position
	game.drops.drop(stand + Vector3(-sin(p.yaw), 0, -cos(p.yaw)) * 6.0)
	await _frames(20)
	expect.call(game.rifle.state.magazine == 1 and game.drops.on_map().size() == 1, "max ammo lies there until walked over")
	p.pitch = -0.1
	await _frames(5)
	await _save(folder, "max_ammo")
	await _key(KEY_W, 1.6)
	await _frames(5)
	var held := game.rifle.state
	var spare: int = game.rifle._full(game.rifle.cfg) - held.magazine_size
	expect.call(game.rifle.is_full("m40") and held.magazine == 1 and held.reserve == spare and game.drops.on_map().is_empty(),
		"walking over it fills the spare ammo of both guns, not the magazine (%d in it, %d spare)" % [held.magazine, held.reserve])
	held.reserve = 40
	held.phase = GunState.READY
	held.start_reload()
	var before := held.phase_time
	game.drops.drop(p.global_position)
	await _frames(4)
	expect.call(game.rifle.state == held and held.phase == GunState.RELOADING and held.phase_time > before and held.magazine == 1 and held.reserve == spare, "max ammo during a reload does not stop it")
	await _wait(held.reload_time + 0.3)
	expect.call(held.magazine == held.magazine_size and held.reserve == spare - held.magazine_size + 1, "and the reload then takes its rounds from the spare ones")
	await _save(folder, "max_ammo_got", get_window())
	game.drops.drop(stand + Vector3(40, 0, 0))
	Engine.time_scale = 10.0
	await _wait(62.0)
	Engine.time_scale = 1.0
	expect.call(game.drops.on_map().is_empty(), "left lying for a minute, it goes away")
	game.drops.clear_all()
	game.drops._rng.seed = 3
	var kept := [game.waves.state, game.waves.wave]
	var dropped := 0
	z = game.horde.spawn(game.spawn + Vector3(0, 0, -15), "shambler")
	game.waves.state = WaveLoop.FIGHT
	for wave in 100:  # 25 kills in each of 100 waves
		game.waves.wave = wave + 1
		for k in 25:
			game.drops._on_killed(z, false, 0.0)
		dropped += game.drops.in_wave
		if game.drops.in_wave > 2:
			expect.call(false, "at most two in a wave")
		for d in game.drops.on_map():
			game.drops._put_away(d)
	game.waves.state = kept[0]
	game.waves.wave = kept[1]
	game.horde.clear_all()
	expect.call(dropped > 32 and dropped < 84, "a little over one every two waves with 25 kills each (%d in 100 waves)" % dropped)
	# not taking it in time
	p.place(Vector3(out.x, Ground.below(out.x, out.z, b.home.y + 1.0) + 0.1, out.z), 0.0)
	await _frames(10)
	expect.call(w.spin_price() == 1500, "the second spin costs $1500 too")
	w.money = 1500
	await _key(KEY_E, 0.05)
	expect.call(b.result not in game.weapons.guns and w.money == 0, "the next spin is another gun (%s)" % b.result)
	Engine.time_scale = 5.0
	await _wait(15.0)
	Engine.time_scale = 1.0
	expect.call(b.state == GunBox.CLOSED and game.weapons.held == won and game.weapons.guns.size() == 2, "left too long: the box shuts, nothing changes")
	for turn in 2:
		w.money = 5000
		await _key(KEY_1 if turn else KEY_2, 0.05)
		await _wait(1.0)
		var carried := game.weapons.guns.duplicate()
		await _key(KEY_E, 0.05)
		await _wait(3.6)
		var next := b.result
		_look_at(b.global_position + Vector3.UP * 0.9)
		await _frames(5)
		await _save(folder, "trade" if turn else "third")
		await _key(KEY_E, 0.05)
		await _wait(1.2)
		if turn:
			carried[0] = next
		else:
			carried.append(next)
		expect.call(next != "" and game.weapons.guns == carried and game.rifle.gun == next, "%s: now carrying %s" % ["a fourth gun replaces the one in hand" if turn else "a third gun is added", ", ".join(game.weapons.guns)])

	w.money = 900
	game.restart()
	expect.call(w.money == 0 and game.weapons.guns == PackedStringArray(["m40"]) and b.state == GunBox.CLOSED, "a new run starts with no money and only the M40")
	print("BOXTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## What a pretend player buys between waves: a first gun, then ammo, then another spin when rich.
func _shop(gun: Dictionary, bought: PackedStringArray, wave: int) -> Dictionary:
	var purse := game.waves.wallet
	var price := purse.spin_price()
	if gun and gun.left < gun.all * 0.4 and purse.pay(BoxGuns.refill_price(gun.id)):
		gun.left = gun.all
		bought.append("%d:ammo" % wave)
	if (gun.is_empty() or purse.money > price * 3 or gun.left < gun.all * 0.2) and purse.pay_spin():
		var id := Wallet.draw(BoxGuns.weights(), PackedStringArray(["m40", gun.get("id", "")]), game.box._rng)
		var c := BoxGuns.numbers(id)
		var auto: bool = c.get_value("handling", "action", "bolt") == "auto"
		var all: int = c.get_value("ammo", "starting_rounds")
		var size: int = c.get_value("ammo", "magazine_size")
		bought.append("%d:%s" % [wave, id])
		return {"id": id, "all": all, "left": all, "size": size, "mag": size, "damage": c.get_value("damage", "base"), "reload": float(c.get_value("handling", "reload_time")),
			"gap": c.get_value("handling", "bolt_time") if auto else 2.0, "aim": 0.5 if auto else 1.0, "head": 0.3 if auto else 1.0,
			"reach": {"uzi": 50.0, "bar": 110.0, "mg42": 100.0}.get(id, 350.0)}
	return gun


## Climbs in with real keys, drives, turns, crushes a car and zombies, fires, gets out. Prints what each frame costs.
func _tank_test() -> void:
	scripted = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	var t := game.tank
	var p := game.player
	game.restart()
	game.set_playing(true)
	game.waves.clock = 9999.0
	p.health.god = false
	await _wait(0.3)
	var home := t.global_position
	expect.call(home.distance_to(game.building.global_position) < 26.0 and t.global_basis.y.y > 0.9, "parked %.0f m from the building, leaning %.0f degrees" % [home.distance_to(game.building.global_position), rad_to_deg(acos(t.global_basis.y.y))])
	await _key(KEY_E, 0.05)
	expect.call(not t.manned, "E does nothing far from the tank")
	p.place(t.to_global(Vector3(-2.4, 0.6, 0.0)), 0.0)
	await _wait(0.3)
	var rifle_rounds := game.rifle.state.magazine
	await _key(KEY_E, 0.05)
	await _wait(1.0)
	expect.call(t.manned and p.vehicle == t and not game.rifle.visible and t._hatch < 0.1, "E climbs in, the rifle is put away, the hatch shuts")
	var at := t.flat()
	await _key(KEY_W, 3.0)
	expect.call(t.flat().distance_to(at) > 4.0 and t.drive.speed > 2.0, "W drives (%.1f m, %.1f m/s)" % [t.flat().distance_to(at), t.drive.speed])
	expect.call(absf(t.rig.rolled[0] - t.flat().distance_to(at)) < 1.6, "the tracks ran as far as the tank went (%.1f m)" % t.rig.rolled[0])
	await _key(KEY_SPACE, 1.8)
	expect.call(absf(t.drive.speed) < 0.1, "Space brakes")
	var yaw := t._yaw
	await _key(KEY_A, 1.5)
	expect.call(angle_difference(yaw, t._yaw) > 0.3, "A swings it left on the spot (%.0f degrees)" % rad_to_deg(angle_difference(yaw, t._yaw)))
	yaw = t._yaw
	await _key(KEY_D, 1.5)
	expect.call(angle_difference(yaw, t._yaw) < -0.2, "D swings it right")
	# the turret takes its time
	p.yaw = wrapf(t._yaw + t.gun_yaw + 1.2, -PI, PI)
	p.pitch = -0.1
	var from := t.gun_yaw
	await _wait(1.0)
	var swung := rad_to_deg(absf(angle_difference(from, t.gun_yaw)))
	expect.call(swung > 12.0 and swung < 25.0, "the turret turns at its own pace (%.0f degrees in a second)" % swung)
	await _wait(3.0)
	expect.call(t.off_target < 0.01, "and settles on the target (%.4f)" % t.off_target)
	# a shell into a crowd
	var flat_spot := _open_place(Vector2(0, -120), 14.0)
	_put_tank(t, flat_spot + Vector2(0, 55), 0.0)
	game.horde.clear_all()
	for i in 14:
		var q := flat_spot + Vector2.from_angle(i * 2.4) * (0.5 + i * 0.28)
		game.horde.spawn(Vector3(q.x, 0, q.y), "shambler")
	var far := game.horde.spawn(Vector3(flat_spot.x + 22.0, 0, flat_spot.y), "shambler")
	var money := game.waves.wallet.money
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 6000 and (t.off_target > 0.003 or Time.get_ticks_msec() - began < 1500):
		var middle := Vector2.ZERO
		for i in 14:
			middle += game.horde._live[i].flat() / 14.0
		_tank_look(t, Vector3(middle.x, Ground.height(middle.x, middle.y) + 0.2, middle.y))
		await get_tree().process_frame
	while not t.drive.ready_to_fire():
		await get_tree().process_frame
	_mouse(MOUSE_BUTTON_LEFT, true)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await get_tree().process_frame
	await get_tree().process_frame
	expect.call(t._recoil > 0.2 and t.drive.reload > 5.0, "left mouse fires, the barrel slides back %.2f m" % t._recoil)
	expect.call(not t.fire(), "no second shot while loading")
	var worst := 0.0
	var flew := 0.0
	var torn := {}
	began = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 1800:
		var f := Time.get_ticks_usec()
		await get_tree().process_frame
		worst = maxf(worst, (Time.get_ticks_usec() - f) / 1000.0)
		for z: Zombie in game.horde._live:
			flew = maxf(flew, z._air)
		for g in game.gore._parts:
			if not g.resting:
				var q: Vector3 = g.node.global_position
				flew = maxf(flew, q.y - Ground.height(q.x, q.z))
				torn[g.node.get_instance_id()] = true
	print("      off target %.4f, crowd at %s, hull at %s, first zombie %s" % [t.off_target, flat_spot, t.flat(), game.horde._live[0].flat() if game.horde._live else "none"])
	expect.call(t.blast.kills >= 10, "the shell killed %d of 14" % t.blast.kills)
	expect.call(far.alive(), "one 22 m away is unhurt")
	expect.call(flew > 0.8 and torn.size() >= 40, "bodies are torn apart: %d pieces, up to %.1f m high" % [torn.size(), flew])
	expect.call(game.waves.wallet.money - money >= t.blast.kills * 50, "and pays $%d" % (game.waves.wallet.money - money))
	expect.call(worst < 40.0, "worst frame during the blast %.1f ms" % worst)
	await _wait(maxf(0.0, t.drive.reload - 0.3))
	expect.call(not t.drive.ready_to_fire(), "still loading after 5.7 s")
	await _wait(0.5)
	expect.call(t.drive.ready_to_fire(), "loaded again after 6 s")
	# the gunner's sight
	_mouse(MOUSE_BUTTON_RIGHT, true)
	await _wait(0.5)
	expect.call(t.sighting and p.camera.fov < 20.0, "right mouse opens the gun sight")
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _wait(0.3)
	expect.call(not t.sighting and p.camera.fov > 50.0, "and closes it")
	# zombies under the tracks
	game.horde.clear_all()
	_put_tank(t, flat_spot + Vector2(0, 40), 0.0)
	for i in 5:
		game.horde.spawn(Vector3(flat_spot.x - 1.0 + i * 0.5, 0, flat_spot.y + 12.0 - i * 2.0), "shambler")
	t.pedals = Vector2(1, 0)
	await _wait(6.5)
	t.pedals = Vector2.ZERO
	print("      ", game.horde.living().map(func(z: Zombie) -> Array: return [z.state, z.aboard, t.to_local(z.global_position), t.drive.speed]))
	expect.call(game.horde.alive_count() <= 1, "driving over five zombies leaves %d" % game.horde.alive_count())
	# a car under the tracks
	var car: Tank.Junk = null
	for j: Tank.Junk in t._junk.values():
		var c: Vector3 = j.at
		if j.radius > 1.8 and maxf(absf(c.x), absf(c.z)) < 300.0 and t._hits(Vector2(c.x, c.z + 14.0), 0.0).is_empty() and Ground.normal(c.x, c.z + 7.0).y > 0.97:
			car = j
			break
	expect.call(t._junk.size() > 40 and car != null, "%d things can be flattened" % t._junk.size())
	if car:
		var c: Vector3 = car.at
		_put_tank(t, Vector2(c.x, c.z + 14.0), 0.0)
		t.pedals = Vector2(1, 0)
		worst = 0.0
		var highest := -99.0
		began = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 7000 and t.flat().y > c.z - 7.0:
			var f := Time.get_ticks_usec()
			await get_tree().process_frame
			worst = maxf(worst, (Time.get_ticks_usec() - f) / 1000.0)
			highest = maxf(highest, t.global_position.y - Ground.height(t.flat().x, t.flat().y))
		t.pedals = Vector2.ZERO
		expect.call(car.flat >= 1.0 and car.shape.disabled, "a car goes flat, worst frame %.1f ms" % worst)
		expect.call(t.flat().y < c.z - 5.0 and highest > 0.2, "and the tank climbs over it (%.2f m up)" % highest)
	# a boulder stops it
	var rock: CollisionShape3D = null
	for cs: CollisionShape3D in game.get_node("Desert/RockBody").get_children():
		var c := cs.global_position
		if not t._junk.has(cs) and cs.shape is ConvexPolygonShape3D and maxf(absf(c.x), absf(c.z)) < 300.0 and t._hits(Vector2(c.x, c.z + 12.0), 0.0).is_empty() and not t._hits(Vector2(c.x, c.z), 0.0).is_empty() and Ground.normal(c.x, c.z + 6.0).y > 0.98:
			rock = cs
			break
	_put_tank(t, Vector2(rock.global_position.x, rock.global_position.z + 12.0), 0.0)
	t.pedals = Vector2(1, 0)
	await _wait(5.0)
	expect.call(t.flat().y > rock.global_position.z, "a boulder stops it (%.1f m short)" % (t.flat().y - rock.global_position.z))
	t.pedals = Vector2(-1, 0)
	at = t.flat()
	await _wait(2.0)
	t.pedals = Vector2.ZERO
	expect.call(t.flat().distance_to(at) > 1.5, "and it can back away (%.1f m)" % t.flat().distance_to(at))
	# the edge of the map
	_put_tank(t, Vector2(235, -40), -PI / 2)
	t.pedals = Vector2(1, 0)
	await _wait(9.0)
	t.pedals = Vector2.ZERO
	expect.call(absf(t.flat().x) < 320.0, "it stays on the map (x = %.0f)" % t.flat().x)
	# zombies at the hatches
	_put_tank(t, flat_spot, 0.0)
	game.horde.clear_all()
	for i in 6:
		var q := t.to_global(Vector3(-4.0 if i % 2 else 4.0, 0, i - 2.5))
		game.horde.spawn(Vector3(q.x, 0, q.z), "shambler")
	var lowest := 1.0
	var inside := 0
	for i in 80:
		await _wait(0.1)
		lowest = minf(lowest, p.health.share())
		for z in game.horde.living():
			var q := t._inside(z.global_position)
			inside += 1 if z.state != Zombie.BOARD and absf(q.x) < Tank.HALF.x - 0.05 and absf(q.y) < Tank.HALF.y - 0.05 else 0
	for z in game.horde.living():
		print("      state %d stage %d at %s, %.1f from the target" % [z.state, z.aboard, t.to_local(z.global_position), z.flat().distance_to(game.horde.goal_of(z))])
	expect.call(lowest < 0.99 and lowest > 0.3, "six zombies beating on it hurt a little (health down to %d%%)" % roundi(lowest * 100))
	expect.call(inside == 0, "and none stands inside the hull")
	# out again; zombies walk round the parked tank
	game.horde.clear_all()
	await _key(KEY_E, 0.05)
	await _wait(1.0)
	expect.call(not t.manned and p.vehicle == null and p.global_position.distance_to(t.global_position) < 5.0 and p.camera.global_position.distance_to(p.global_position) < 2.2, "E climbs out beside it")
	expect.call(game.rifle.visible and game.rifle.state.magazine == rifle_rounds, "the rifle is back in hand")
	p.health.god = true
	var side := t.to_global(Vector3(-4.0, 0, 0))
	p.place(Vector3(side.x, Ground.height(side.x, side.z) + 0.1, side.z), 0.0)
	var other := t.to_global(Vector3(7.0, 0, 0.3))
	var walker := game.horde.spawn(Vector3(other.x, 0, other.z), "shambler")
	await _wait(14.0)
	expect.call(walker.flat().distance_to(Vector2(p.global_position.x, p.global_position.z)) < 2.5, "a zombie finds its way round the tank (%.1f m away)" % walker.flat().distance_to(Vector2(p.global_position.x, p.global_position.z)))
	# worst case: driving among 60
	p.health.god = false
	game.horde.clear_all()
	p.place(t.to_global(Vector3(-2.3, 0.5, 0)), 0.0)
	await _wait(0.2)
	await _key(KEY_E, 0.05)
	var ride := []
	for i in 300:
		var f := Time.get_ticks_usec()
		t._process(1.0 / 60.0)
		ride.append((Time.get_ticks_usec() - f) / 1000.0)
	ride.sort()
	expect.call(ride[150] < 1.5, "the tank's own work costs %.2f ms a frame standing" % ride[150])
	t.pedals = Vector2(1, 0.4)
	ride.clear()
	for i in 300:
		var f := Time.get_ticks_usec()
		t._process(1.0 / 60.0)
		ride.append((Time.get_ticks_usec() - f) / 1000.0)
	ride.sort()
	expect.call(ride[150] < 2.5, "and %.2f ms driving (worst %.2f)" % [ride[150], ride[299]])
	# what a whole frame costs, driving through 60 with the gun going off
	_put_tank(t, flat_spot + Vector2(0, 40), 0.0)
	game.horde.clear_all()
	for i in 60:
		var q := flat_spot + Vector2.from_angle(i * 2.4) * (3.0 + i * 0.35)
		game.horde.spawn(Vector3(q.x, 0, q.y), "shambler")
	p.yaw = 0.0
	p.pitch = -0.1
	t.pedals = Vector2(0.6, 0.1)
	await _wait(0.5)
	ride.clear()
	began = Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 7000:
		var f := Time.get_ticks_usec()
		t.fire()
		await get_tree().process_frame
		ride.append((Time.get_ticks_usec() - f) / 1000.0)
	t.pedals = Vector2.ZERO
	ride.sort()
	# was 12.0, see the turret test
	expect.call(ride[ride.size() / 2] < 14.0, "driving through 60 zombies: %.1f ms a frame, slowest 1%% %.1f, worst %.1f" % [ride[ride.size() / 2], ride[ride.size() * 99 / 100], ride[-1]])
	game.restart()
	await _wait(0.3)
	expect.call(not t.manned and t.global_position.distance_to(home) < 0.5 and t._flat.is_empty() and p.vehicle == null and (car == null or not car.shape.disabled), "restart puts the tank and the cars back")
	print("TANKTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


func _put_tank(t: Tank, at: Vector2, yaw: float) -> void:
	t._at = at
	t._yaw = yaw
	t.drive.speed = 0.0
	t.drive.turn = 0.0
	var fit := t._fit()
	t._height = fit[0]
	t._height_v = 0.0
	t._tilt = Vector2(fit[1], fit[2])
	t._tilt_v = Vector2.ZERO
	t._place(1.0)


## Level ground with nothing on it, near a wanted place.
func _open_place(want: Vector2, room: float) -> Vector2:
	for i in 900:
		var q := want + Vector2.from_angle(i * 2.4) * sqrt(i) * 4.0
		var ok := Ground.normal(q.x, q.y).y > 0.985
		for k in 24:
			var e := q + Vector2.from_angle(TAU * k / 8.0) * room * (1 + k / 8) / 3.0
			ok = ok and not game.horde.paths.blocked(e.x, e.y)
		for k in 7:
			ok = ok and game.tank._hits(q + Vector2(0, k * 9.0), 0.0).is_empty() and Ground.normal(q.x, q.y + k * 9.0).y > 0.97
		if ok:
			return q
	return want


## Turns the view so that the middle of the picture lies on a point.
func _tank_look(t: Tank, at: Vector3) -> void:
	var p := game.player
	var to := (at - (t.global_position + Vector3.UP * float(Data.tank.get_value("view", "height")))).normalized()
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = asin(to.y)


func _tank_shots(folder: String) -> void:
	scripted = true
	var t := game.tank
	var p := game.player
	game.restart()
	game.set_playing(true)
	game.waves.clock = 9999.0
	p.health.god = true
	await _wait(0.5)
	_look_at(t.global_position + Vector3.UP)
	await _wait(0.5)
	await _save(folder, "01_from_start", get_window())
	var cam := Camera3D.new()
	cam.near = 0.04
	cam.far = 9500.0
	game.add_child(cam)
	var spot := _open_place(Vector2(0, -120), 14.0)
	_put_tank(t, spot + Vector2(0, 40), 0.35)
	game.rifle.visible = false
	game.hud.visible = false
	var views := [["02_front", Vector3(4.6, 1.9, -6.2), Vector3(0, 1.2, 0), 42.0], ["03_side", Vector3(9.5, 1.5, 0), Vector3(0, 1.25, 0), 38.0], ["04_rear", Vector3(-4.4, 3.4, 6.4), Vector3(0, 1.2, 0), 42.0],
		["05_gear", Vector3(3.1, 0.75, -2.3), Vector3(1.0, 0.6, -0.7), 45.0], ["06_turret", Vector3(2.4, 3.9, -2.2), Vector3(0.1, 2.3, 0), 45.0], ["07_sprocket", Vector3(2.6, 0.9, -3.6), Vector3(1.05, 0.75, -2.4), 34.0]]
	for v: Array in views:
		cam.global_position = t.to_global(v[1])
		cam.look_at(t.to_global(v[2]))
		cam.fov = v[3]
		cam.current = true
		for k in 12:
			await get_tree().process_frame
		await _save(folder, v[0])
	var bang := Vector3(spot.x, Ground.height(spot.x, spot.y), spot.y)
	cam.global_position = bang + Vector3(20, 3.0, 20)
	cam.global_position.y = maxf(cam.global_position.y, Ground.height(cam.global_position.x, cam.global_position.z) + 1.7)
	cam.look_at(bang + Vector3.UP * 5.0)
	cam.fov = 60.0
	for k in 20:
		await get_tree().process_frame
	t.blast.explode(bang, Vector3.UP, bang)
	for w: Array in [["20", 0.06], ["21", 0.15], ["22", 0.45], ["23", 1.2], ["24", 2.0]]:
		await _wait(w[1])
		await _save(folder, w[0] + "_explosion")
	var m := t.rig.muzzle()
	cam.global_position = m.origin + t.global_basis * Vector3(8, 1.2, 1)
	cam.look_at(m.origin)
	await _wait(0.2)
	t.blast.muzzle(m.origin, t.bore())
	await _wait(0.04)
	await _save(folder, "25_muzzle")
	await _wait(0.4)
	await _save(folder, "26_muzzle")
	p.camera.current = true
	game.hud.visible = true
	t._enter()
	await _wait(1.0)
	t.pedals = Vector2(1, 0.15)
	p.yaw = t._yaw - 0.5
	p.pitch = -0.15
	await _wait(3.0)
	await _save(folder, "08_driving", get_window())
	t.pedals = Vector2.ZERO
	_put_tank(t, spot + Vector2(0, 45), 0.0)
	for i in 16:
		var q := spot + Vector2.from_angle(i * 2.4) * (0.5 + i * 0.4)
		game.horde.spawn(Vector3(q.x, 0, q.y), "shambler")
	var goal := Vector3(spot.x, Ground.height(spot.x, spot.y) + 0.3, spot.y)
	for i in 150:
		_tank_look(t, goal)
		await get_tree().process_frame
	t.fire()
	await get_tree().process_frame
	await get_tree().process_frame
	await _save(folder, "09_shot", get_window())
	await _wait(0.12)
	await _save(folder, "10_blast", get_window())
	await _wait(0.45)
	await _save(folder, "11_blast_later", get_window())
	await _wait(1.4)
	await _save(folder, "12_blast_after", get_window())
	p.sight_override = true
	await _wait(1.2)
	p.pitch = asin(t.rig.shield.global_position.direction_to(goal).y)
	await _wait(1.0)
	await _save(folder, "13_sight", get_window())
	p.sight_override = false
	await _wait(0.2)
	for j: Tank.Junk in t._junk.values():
		var c: Vector3 = j.at
		if j.radius > 1.8 and maxf(absf(c.x), absf(c.z)) < 300.0 and t._hits(Vector2(c.x, c.z + 14.0), 0.0).is_empty() and Ground.normal(c.x, c.z + 7.0).y > 0.97:
			_put_tank(t, Vector2(c.x + 0.8, c.z + 13.0), 0.0)
			t.pedals = Vector2(1, 0)
			p.yaw = 0.9
			p.pitch = -0.12
			while t.flat().y > c.z + 1.6:
				await get_tree().process_frame
			await _save(folder, "14_car", get_window())
			break
	game.horde.clear_all()
	_put_tank(t, spot + Vector2(0, 26), 0.0)
	for i in 6:
		game.horde.spawn(Vector3(spot.x - 1.1 + (i % 3) * 1.1, 0, spot.y + 8.0 - i * 2.2), "shambler")
	p.yaw = 0.0
	t.pedals = Vector2(1, 0)
	game.hud.visible = false
	cam.fov = 50.0
	cam.current = true
	var shot := 0
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 7000 and shot < 3:
		await get_tree().process_frame
		var low := t.flat().y - spot.y
		cam.global_position = Vector3(spot.x + 6.0, Ground.height(spot.x + 6.0, spot.y + 1.0) + 1.8, spot.y + 1.0)
		cam.look_at(Vector3(spot.x, Ground.height(spot.x, spot.y + 4.0) + 0.7, spot.y + 4.0))
		if low < [8.0, 3.0, -6.0][shot]:
			await _save(folder, "3%d_crush" % shot)
			shot += 1
	t.pedals = Vector2.ZERO
	print("saved tank pictures")
	Sfx.quit_game()


func _begin_quiet() -> void:
	scripted = true
	game.restart()
	game.set_playing(true)
	game.waves.clock = 1e6
	await _wait(0.3)


## Barriers through real keys, the player walking every stair to the roof, zombies following from outside.
func _building_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	await _begin_quiet()
	var b := game.building
	var p := game.player
	var w := game.waves.wallet
	p.health.god = true
	var top := b.to_global(Vector3(0, 10.9, 0.2))
	# the plan: from the desert to every floor, closed and open
	b.settle()
	var way := b.route(game.horde.paths, game.spawn, top)
	expect.call(way[-1].distance_to(Vector2(top.x, top.z)) > 3.0, "barriers shut: no way to the deck")
	for k in Building.STAIRS:
		b.open(k)
	b.settle()
	for level in 4:
		for spot: Vector2 in [[Vector2(3.4, 5.6), Vector2(-4.0, 1.5), Vector2(10.5, 1.8), Vector2(-9.5, 0.6)], [Vector2(3.4, 1.8), Vector2(-9.0, -3.0), Vector2(0.5, 6.0), Vector2(13.2, -3.0), Vector2(-13.4, 2.0)],
				[Vector2(5.5, -0.8), Vector2(-5.5, -2.0), Vector2(0.5, 2.4), Vector2(12.0, 2.4), Vector2(-12.0, 2.4), Vector2(-11.5, -2.4)], [Vector2(5.5, -1.0), Vector2(-3.6, -1.0), Vector2(9.0, -5.0), Vector2(-12.0, -2.0)]][level]:
			if b._shut(level, spot):
				expect.call(false, "level %d, %s is shut" % [level, spot])
				continue
			var to := b.to_global(Vector3(spot.x, level * 3.6 + 0.1, spot.y))
			for from: Vector3 in [game.spawn, b.to_global(Vector3(-17.5, 0, 2)), b.to_global(Vector3(2, 0, -90))]:
				way = b.route(game.horde.paths, from, to)
				if way[-1].distance_to(Vector2(to.x, to.z)) > 0.8:
					expect.call(false, "a way to level %d, %s" % [level, spot])
			way = b.route(game.horde.paths, to, game.spawn)
			if way[-1].distance_to(Vector2(game.spawn.x, game.spawn.z)) > 2.5:
				expect.call(false, "a way out from level %d, %s: ends %s" % [level, spot, way[-1]])
	expect.call(true, "ways to and from every floor checked")
	var began := Time.get_ticks_usec()
	for i in 20:
		b.route(game.horde.paths, game.spawn, top)
	print("      one search from the hill to the deck takes %.1f ms, on another core" % ((Time.get_ticks_usec() - began) / 20000.0))
	b.reset()
	b.settle()
	# buying
	var gate := b._barriers[0].global_position
	p.place(gate + b.basis * Vector3(-1.5, 0.0, 0), b.rotation.y - PI / 2)  # on the last steps below it
	await _wait(0.4)
	w.money = 900
	await _key(KEY_E, 0.05)
	expect.call(not b.opened[0] and w.money == 900, "$900 is not enough")
	await _key(KEY_W, 1.2)
	expect.call(b.to_local(p.global_position).x < b.to_local(gate).x, "a shut barrier cannot be walked through")
	w.money = 5000
	for k in Building.STAIRS:
		gate = b._barriers[k].global_position
		p.place(gate + b.basis * Vector3(-1.5, 0.0, 0), b.rotation.y - PI / 2)
		await _wait(0.25)
		await _key(KEY_E, 0.05)
		expect.call(b.opened[k] and w.money == 5000 - 1000 * (k + 1), "E clears floor %d for $1000 (%d left)" % [k, w.money])
	await _wait(1.3)
	# the player walks the whole way up
	var outside := b.to_global(Vector3(1.5, 0.2, 13))
	p.place(Vector3(outside.x, Ground.height(outside.x, outside.z) + 0.1, outside.z), 0.0)
	b.settle()
	way = b.route(game.horde.paths, p.global_position, top)
	Engine.time_scale = 2.0
	var stuck := 0.0
	_hold(KEY_W, true)
	_hold(KEY_SHIFT, true)
	for i in way.size():
		var t := 0.0
		while Vector2(p.global_position.x, p.global_position.z).distance_to(way[i]) > 0.45 and t < 12.0:
			var to := way[i] - Vector2(p.global_position.x, p.global_position.z)
			p.yaw = atan2(-to.x, -to.y)
			await get_tree().process_frame
			t += get_process_delta_time()
		if t >= 12.0:
			stuck += 1
			print("      stuck at ", b.to_local(p.global_position), " going to ", way[i] - Vector2(b.position.x, b.position.z))
			break
	_hold(KEY_W, false)
	_hold(KEY_SHIFT, false)
	Engine.time_scale = 1.0
	await _wait(0.4)
	expect.call(stuck == 0 and p.global_position.y - b.position.y > 10.5, "the player walks up to the deck (%.1f m high)" % (p.global_position.y - b.position.y))
	# falling
	p.health.god = false
	for drop: Array in [[Vector3(0, 7.4, 9.6), 1.0, 0.5, "the third floor at full health"], [Vector3(0, 7.4, 9.6), 0.45, 0.0, "the third floor below half"], [Vector3(0, 3.8, 9.6), 0.45, 0.45, "the second floor"]]:
		game.restart()
		game.set_playing(true)
		game.waves.clock = 1e6
		await _frames(3)
		p.health.value = p.health.maximum * float(drop[1])
		p.place(b.to_global(drop[0]), 0.0)
		await _wait(1.6)
		expect.call(absf(p.health.share() - float(drop[2])) < 0.02 and p.health.is_dead() == (drop[2] == 0.0), "a fall from %s leaves %d%%" % [drop[3], roundi(p.health.share() * 100)])
	game.restart()
	game.set_playing(true)
	game.waves.clock = 1e6
	await _frames(3)
	# walls and floors stop blows
	game.horde.clear_all()
	p.health.god = false
	p.place(b.to_global(Vector3(3.0, 3.7, 1.0)), 0.0 + b.rotation.y)
	await _wait(0.3)
	var under := b.to_global(Vector3(3.0, 0, 1.4))
	game.horde.frozen = false
	var z := game.horde.spawn(under, "shambler")
	expect.call(z != null and absf(z._stand - b.position.y) < 0.2, "a zombie on the ground floor stands on it")
	await _wait(2.5)
	expect.call(p.health.share() == 1.0, "one below cannot hit through the floor")
	# the gun box on the roof
	game.horde.clear_all()
	var box := game.box
	p.place(box.to_global(Vector3(0, 0.1, 1.6)), box.rotation.y)
	await _wait(0.3)
	w.money = 1500
	await _key(KEY_E, 0.05)
	expect.call(box.state == GunBox.SPIN and w.money == 0, "the box on the deck sells a random gun")
	game.restart()
	await _wait(0.3)
	expect.call(not b.opened[0] and b._barriers[2].visible and not b._body(2).disabled, "restart puts the barriers back")
	print("BUILDINGTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## Zombies follow the player to the roof and down again. Nobody may stand still for long on the way.
func _climb_test() -> void:
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	for k in Building.STAIRS:
		b.open(k)
	var bad := 0
	var climbers: Array[Zombie] = []
	for i in 12:
		var q := b.to_global(Vector3(-22.0 + i * 4.0, 0, 20.0 if i % 3 else -20.0))
		climbers.append(game.horde.spawn(Vector3(q.x, 0, q.z), ["shambler", "runner", "crawler"][i % 3]))
	Engine.time_scale = 8.0
	for goal: Array in [["the deck", Vector3(0.5, 10.9, 0.0)], ["the ground", Vector3(7.5, 0.2, -17)]]:
		p.place(b.to_global(goal[1]), 0.0 + b.rotation.y)
		var t := 0.0
		var there := 0
		var worst := 0.0
		var slowest := ""
		var last := {}
		while t < 230.0 and there < 12:
			await get_tree().process_frame
			t += get_process_delta_time()
			there = 0
			for z in climbers:
				if z.global_position.distance_to(p.global_position) < 4.5:
					there += 1
				elif not last.has(z) or z.global_position.distance_to(last[z][0]) > 0.7:
					last[z] = [z.global_position, t]
				elif t - last[z][1] > worst:
					worst = t - last[z][1]
					slowest = "%s at %s, stairs %s, path %s, state %d" % [z.type, b.to_local(z.global_position), b._footing(b._local(z.global_position), z._stand - b.position.y), z.path.slice(0, 2), z.state]
		var ok := there == 12 and worst < 15.0
		bad += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", "%d of 12 reach %s in %.0f s; longest standstill %.1f s" % [there, goal[0], t, worst])
		if not ok:
			print("      slowest: ", slowest, "  building at ", b.position)
		if there < 12:
			for z in climbers:
				print("      ", z.type, " at ", b.to_local(z.global_position), " to ", b._local(Vector3(z.path[0].x, 0, z.path[0].y)) if z.path else Vector2.ZERO, " corners left ", z.path.size(), " state ", z.state)
	print("CLIMBTEST ", "PASSED" if bad == 0 else "FAILED")
	Sfx.quit_game(bad)


## Turrets on the stairs and on upper floors: the crowd has to climb to them, never gather underneath (user, 28 Dec 2026).
func _stair_test() -> void:
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	game.turrets.set_process(false)  # they hold their fire, so everybody lives to arrive
	for k in Building.STAIRS:
		b.open(k)
	var c := func(k: int, i: int) -> Vector2: return b._corner(b._stairs[k], i)
	var places := [["half way up the first stairs", c.call(0, 1).lerp(c.call(0, 2), 0.5), 0.5 * b._storey], ["a landing of the second stairs", c.call(1, 2), 1.5 * b._storey],
		["the second floor", Vector2(1.0, 1.5), 1.0 * b._storey], ["the terrace on the first roof", Vector2(-2.0, 6.0), 1.0 * b._storey], ["the third floor", Vector2(-4.8, -0.5), 2.0 * b._storey]]
	var bad := 0
	Engine.time_scale = 8.0
	for where: Array in places:
		for from: Array in [["outside"], ["below it"]]:
			game.horde.clear_all()
			game.turrets.reset()
			p.place(b.to_global(Vector3(0, 0.2, -170.0)), 0.0)  # far off: the turret is nearer, stairs and all
			var at: Vector2 = where[1]
			var spot := b.to_global(Vector3(at.x, 0, at.y))
			spot.y = b.floor_at(spot.x, spot.z, b.position.y + float(where[2]) + 0.3)
			var t := game.turrets.set_down(Transform3D(Basis(), spot))
			t.health = 1e9
			var crowd: Array[Zombie] = []
			for i in 16:
				var q := b.to_global(Vector3(-11.0 + i * 1.4, 0, 16.0 + i % 3) if from[0] == "outside" else Vector3(-4.0 + i % 8 * 1.2, 0.0, 2.0 + i / 8 * 1.3))
				crowd.append(game.horde.spawn(Vector3(q.x, b.position.y, q.z), "shambler"))
			var clock := 0.0
			var reached := {}
			var under := {}
			var worst := 0.0
			while clock < 100.0 and reached.size() < 8:
				await get_tree().process_frame
				var dt := get_process_delta_time()
				clock += dt
				for z in crowd:
					if z.state == Zombie.ATTACK and z._prey == t:
						reached[z] = true
					var off := z.global_position - spot
					if Vector2(off.x, off.z).length() < 2.5 and absf(off.y) > 1.8 and z._stand < spot.y:
						under[z] = float(under.get(z, 0.0)) + dt
						worst = maxf(worst, under[z])
			var ok := reached.size() >= 8 and worst < 12.0
			bad += 0 if ok else 1
			print("%s turret %s, crowd %s: %d of 16 beat on it after %.0f s; longest anyone spent underneath %.1f s" % ["ok   " if ok else "FAIL ", where[0], from[0], reached.size(), clock, worst])
			if not ok:
				for z in crowd:
					print("      at %s, after the %s, corners left %d, stairs %s" % [b.to_local(z.global_position), "turret" if z.quarry else "player", z.path.size(), b.footing(z.global_position)])
	print("STAIRTEST ", "PASSED" if bad == 0 else "FAILED")
	Sfx.quit_game(bad)


func _turret_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _begin_quiet()
	var b := game.building
	var p := game.player
	var w := game.waves.wallet
	var t := game.turrets
	var shop: Vector3 = t._shops[""].global_position
	p.place(t._shops[""].to_global(Vector3(0, 0.1, 1.7)), t._shops[""].rotation.y)
	await _wait(0.4)
	w.money = 1400
	await _key(KEY_E, 0.05)
	expect.call(not t.carrying and w.money == 1400, "$1400 is not enough")
	w.money = 1500
	await _key(KEY_E, 0.05)
	expect.call(t.carrying and w.money == 0 and t.price() == 1525, "E buys one for $1500, the next costs %d" % t.price())
	await _wait(0.3)
	expect.call(not game.rifle.visible, "the rifle is away while carrying")
	# against a wall it will not go
	p.place(b.to_global(Vector3(14.2, 0.1, -3.0)), -PI / 2 + b.rotation.y)
	p.pitch = 0.2
	await _wait(0.3)
	print("      it would stand at ", b.to_local(t.spot.origin))
	expect.call(not t.spot_ok, "no room against a wall")
	p.place(b.to_global(Vector3(9.0, 0.1, 0.5)), PI + b.rotation.y)
	p.pitch = -0.5
	await _wait(0.3)
	expect.call(t.spot_ok and t._ghost.visible, "a free floor shows green")
	_mouse(MOUSE_BUTTON_LEFT, true)
	_mouse(MOUSE_BUTTON_LEFT, false)
	await _wait(0.3)
	expect.call(not t.carrying and t.standing().size() == 1 and game.rifle.state.magazine == 5, "a click sets it down and does not fire the rifle")
	await _wait(0.4)
	expect.call(game.rifle.visible, "the rifle is back")
	p.place(t.standing()[0].node.to_global(Vector3(0, 0.1, -1.3)), t.standing()[0].node.rotation.y + PI)
	await _wait(0.2)
	await _key(KEY_E, 0.05)
	expect.call(t.carrying and t.standing().is_empty() and w.money == 0, "E picks it up again")
	t.reset()
	# on the sand, and on the roof
	var open_ := _open_place(Vector2(40, -40), 14.0)
	p.place(Vector3(open_.x, Ground.height(open_.x, open_.y) + 0.1, open_.y), 0.0)
	p.health.god = true
	await _wait(0.2)
	var at := Vector3(open_.x, Ground.height(open_.x, open_.y), open_.y)
	var one := t.set_down(Transform3D(Basis(), at))
	var front: Array[Zombie] = []
	var back: Array[Zombie] = []
	for i in 6:
		var a := deg_to_rad(-38.0 + i * 15.0)
		front.append(game.horde.spawn(at + Vector3(sin(a), 0, -cos(a)) * 12.0, "shambler"))
	for a: float in [70.0, -70.0, 180.0]:
		back.append(game.horde.spawn(at + Vector3(sin(deg_to_rad(a)), 0, -cos(deg_to_rad(a))) * 9.0, "shambler"))
	await _wait(1.2)
	var untouched := back.all(func(z: Zombie) -> bool: return z.alive() and z.wounds.health >= 139.0)
	await _wait(5.0)  # 7 hits a shambler since its damage went from 26 to 22.7 (30 Dec 2026)
	var dead := front.filter(func(z: Zombie) -> bool: return not z.alive()).size()
	expect.call(dead >= 5, "it kills %d of 6 in front in 6 s" % dead)
	expect.call(untouched, "those beside and behind it are left alone")
	expect.call(one.kills >= 5 and w.money == 0 and one.book.earned == one.kills * 25, "each kill earns $25, held by the turret (%d kills, $%d)" % [one.kills, one.book.earned])
	t.pay_out()
	expect.call(w.money == one.kills * 25 and one.book.earned == 0, "and paid out when a new level starts ($%d)" % w.money)
	game.horde.clear_all()
	await _wait(0.4)
	expect.call(not one.sound.playing, "and it falls silent")
	t.reset()
	# zombies break one from behind
	one = t.set_down(Transform3D(Basis(), at))
	p.place(Vector3(at.x, Ground.height(at.x, at.z - 9.0) + 0.1, at.z - 9.0), PI)
	for i in 3:
		game.horde.spawn(at + Vector3(i * 1.2 - 1.2, 0, 4.0), "shambler")
	var took := 0.0
	var hurt := false
	while one.up and took < 25.0:
		await get_tree().process_frame
		took += get_process_delta_time()
		hurt = hurt or one.health < 200.0 and one.up
	expect.call(hurt and not one.up and one.wreck > 0.0, "three zombies behind it break it in %.0f s" % took)
	await _wait(0.7)
	_look_at(at + Vector3.UP * 0.4)
	await _wait(0.1)
	await _save(ProjectSettings.globalize_path("res://build/house"), "16_broken_turret", get_window())
	expect.call(t.standing().is_empty() and t.price() == 1500 + 25 * t.bought[""], "a broken one is gone")
	Engine.time_scale = 4.0
	await _wait(8.5)
	Engine.time_scale = 1.0
	expect.call(not one.node.visible, "and its wreck is cleared away")
	game.horde.clear_all()
	t.reset()
	p.place(at + Vector3(0, 0.1, 3), 0.0)
	# does not see through walls
	one = t.set_down(Transform3D(b.basis, b.to_global(Vector3(-8.0, 0, 6.6))))
	var behind := game.horde.spawn(b.to_global(Vector3(-4.0, 0, -10.5)), "shambler")
	await _wait(1.0)
	expect.call(behind.wounds.health >= 139.0, "it does not shoot through walls")
	# twenty-five of them and sixty zombies
	game.horde.clear_all()
	t.reset()
	p.place(at + Vector3(0, 0.1, 3), 0.0)
	game.horde.toughness = 200.0
	for i in 60:
		game.horde.spawn(at + Vector3(randf_range(-12, 12), 0, randf_range(-28, -10)), "shambler")
	p.pitch = 0.0
	await _wait(0.6)
	print("      60 zombies and no turrets: %.1f ms" % await _time())
	for i in 25:
		t.set_down(Transform3D(Basis(), at + Vector3((i % 9) * 1.6 - 6.4, 0, (i / 9) * 1.8)))
	await _wait(0.6)
	var ms := []
	var began := Time.get_ticks_msec()
	while Time.get_ticks_msec() - began < 6000:
		var f := Time.get_ticks_usec()
		await get_tree().process_frame
		ms.append((Time.get_ticks_usec() - f) / 1000.0)
	ms.sort()
	# was 13.0; blood and blasts (29 Dec 2026) cost 0.7 ms here, and a warm Mac read 13.5 even before them
	expect.call(ms[ms.size() / 2] < 15.5, "25 turrets firing at 60 zombies: %.1f ms a frame, slowest 1%% %.1f, worst %.1f" % [ms[ms.size() / 2], ms[ms.size() * 99 / 100], ms[-1]])
	# sixty inside, seen from the ground floor and the deck
	t.reset()
	game.horde.clear_all()
	for k in Building.STAIRS:
		b.open(k)
	for i in 60:
		game.horde.spawn(b.to_global(Vector3(randf_range(2, 14), 0, randf_range(-6, 7))), "shambler")
	for view: Array in [["ground floor", Vector3(1.2, 0.1, 6.8), -0.9], ["deck", Vector3(4.0, 10.9, 0.6), PI]]:
		p.place(b.to_global(view[1]), view[2] + b.rotation.y)
		await _wait(0.5)
		ms.clear()
		began = Time.get_ticks_msec()
		while Time.get_ticks_msec() - began < 3000:
			var f := Time.get_ticks_usec()
			await get_tree().process_frame
			ms.append((Time.get_ticks_usec() - f) / 1000.0)
		ms.sort()
		expect.call(ms[ms.size() / 2] < 13.0, "60 inside, from the %s: %.1f ms a frame, worst %.1f" % [view[0], ms[ms.size() / 2], ms[-1]])
	game.restart()
	await _wait(0.2)
	expect.call(t.standing().is_empty() and t.price() == 1500 and game.horde.toughness == 1.0, "restart takes the turrets away")
	print("TURRETTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


func _building_shots(folder: String) -> void:
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	_look_at(b.global_position + Vector3.UP * 14.0)
	await _wait(9.0)
	game.rifle.aim_override = true
	await _wait(0.12)
	print("crosshair while raising the sights: %.2f" % game.hud.crosshair._seen)
	await _wait(1.0)
	print("crosshair when aimed: %.2f" % game.hud.crosshair._seen)
	game.rifle.aim_override = false
	await _wait(1.0)
	print("crosshair from the hip: %.2f, %.0f px from the middle" % [game.hud.crosshair._seen, game.hud.crosshair._gap])
	await _save(folder, "01_from_start", get_window())
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 9500.0
	game.add_child(cam)
	game.hud.visible = false
	game.rifle.visible = false
	for k in Building.STAIRS:
		b.open(k)
	b.reset()
	for v: Array in [["02_front", Vector3(20, 5, 32), Vector3(0, 5, 0), 48.0], ["03_corner", Vector3(-28, 14, 24), Vector3(-2, 5, 0), 48.0], ["04_lobby", Vector3(6.5, 1.7, 6.8), Vector3(-0.5, 1.3, -2.0), 68.0], ["05_barrier", Vector3(-1.9, 4.3, -2.45), Vector3(1.8, 4.7, -2.45), 62.0],
		["06_health", Vector3(-6.6, 1.7, -2.6), Vector3(-3.2, 1.3, -4.8), 68.0], ["07_stairwell", Vector3(2.3, 5.3, -1.8), Vector3(-0.6, 4.6, -6.6), 80.0], ["08_box", Vector3(6.9, 12.5, 0.6), Vector3(4.4, 11.0, -5.4), 66.0], ["09_floor2", Vector3(7.6, 5.3, 2.8), Vector3(2.6, 5.0, -4.6), 70.0], ["10_terrace", Vector3(-13.8, 5.4, 6.9), Vector3(2, 4.8, 3.6), 72.0],
		["11_terrace2", Vector3(10.6, 9.0, 3.3), Vector3(-2, 8.2, 0.8), 72.0], ["12_floor3", Vector3(7.0, 8.9, 0.9), Vector3(2.8, 8.4, -4.8), 70.0], ["16_heavy", Vector3(-2.8, 12.5, 0.8), Vector3(-5.8, 11.2, -3.0), 66.0], ["17_tank", Vector3(27, 3.0, 17), Vector3(15, 3.5, 0), 62.0], ["18_back", Vector3(-20, 3.0, -26), Vector3(0, 5, 0), 50.0],
		["19_whole", Vector3(-4, 9, 46), Vector3(4, 6, 0), 74.0], ["20_hall_front", Vector3(-24, 1.8, 15), Vector3(-20, 3.6, 2), 66.0], ["21_hall", Vector3(-16, 1.7, 1.6), Vector3(-25, 2.6, -5), 84.0], ["22_hall_out", Vector3(-25.6, 1.7, 0.6), Vector3(-15, 2.4, -1), 84.0], ["23_tower", Vector3(18, 1.7, 8), Vector3(26.6, 8.5, -9), 66.0],
		["24_lot", Vector3(56, 4.5, 15), Vector3(40, 0.5, 2), 62.0], ["25_lot_low", Vector3(36.5, 2.1, 5.2), Vector3(48, 1.2, 0), 70.0], ["26_hut", Vector3(37, 2.2, 14.5), Vector3(31.5, 1.6, 7), 60.0], ["27_deck_east", Vector3(12, 12.5, -2), Vector3(38, 2, 0), 70.0], ["28_deck_west", Vector3(-11, 12.5, 0.2), Vector3(-24, 5, -4), 74.0], ["29_wall", Vector3(4.6, 1.8, 13), Vector3(1, 2.6, 8), 62.0], ["30_north", Vector3(6, 2, -24), Vector3(-6, 6, -6), 72.0], ["31_door", Vector3(-11, 1.7, -1), Vector3(-20, 1.6, 0.4), 70.0]]:
		cam.global_position = b.to_global(v[1])
		cam.look_at(b.to_global(v[2]))
		cam.fov = v[3]
		cam.current = true
		_eyes(b.indoors(cam.global_position))
		for k in 10:
			await get_tree().process_frame
		await _save(folder, v[0])
	p.camera.current = true
	game.hud.visible = true
	p.place(b.to_global(Vector3(-1.2, 10.9, 0.8)), PI + b.rotation.y)
	await _wait(0.6)
	await _save(folder, "12_deck_view", get_window())
	p.place(game.turrets._shops[""].to_global(Vector3(0, 0.1, 2.2)), game.turrets._shops[""].rotation.y)
	p.pitch = -0.2
	await _wait(0.5)
	await _save(folder, "13_shop", get_window())
	game.waves.wallet.money = 1500
	game.turrets.use()
	p.place(b.to_global(Vector3(7.5, 0.1, 2.5)), PI + b.rotation.y)
	p.pitch = -0.35
	await _wait(0.5)
	await _save(folder, "14_placing", get_window())
	game.turrets.place()
	for i in 8:
		game.horde.spawn(b.to_global(Vector3(5.6 + (i % 4) * 1.2, 0, 12.0 + (i / 4) * 2.0)), "shambler")
	p.place(b.to_global(Vector3(9.6, 0.1, 1.2)), PI - 0.25 + b.rotation.y)
	for i in 60:
		await get_tree().process_frame
		if game.turrets._all[0].flash.visible and i > 14:
			break
	await _save(folder, "15_turret", get_window())
	print("saved building pictures")
	Sfx.quit_game()


# ---------------------------------------------------------------- version 1.6: the day, lamps, the casino, the ray gun

func _at_wave(n: int) -> void:
	game.waves.wave = n
	game.day.jump(n)


func _night_shots(folder: String) -> void:
	await _begin_quiet()
	var b := game.building
	var p := game.player
	p.health.god = true
	var cam := Camera3D.new()
	cam.near = 0.05
	cam.far = 9500.0
	game.add_child(cam)
	for w in [3, 7]:
		_at_wave(w)
		p.camera.current = true
		p.place(game.spawn, 0.0)
		_look_at(b.global_position + Vector3.UP * 8.0)
		await _wait(0.7)
		await _save(folder, "a%02d_hill" % w, get_window())
	# west, where the sun goes down
	_at_wave(5)
	p.yaw = PI * 0.53
	p.pitch = 0.06
	await _wait(0.5)
	await _save(folder, "b1_sunset", get_window())
	_at_wave(7)
	_look_at(p.camera.global_position + Vector3(0.6, 0.55, -0.5) * 100.0)
	await _wait(0.5)
	await _save(folder, "b2_moon", get_window())
	# the building from outside, by day, then from inside
	_at_wave(1)
	game.hud.visible = false
	game.rifle.visible = false
	for v: Array in [["c1_front", Vector3(8, 1.8, 24), Vector3(2, 5, 0), 55.0], ["c2_west_end", Vector3(-31, 5.0, 3), Vector3(-15, 5.0, 0), 50.0], ["c3_corner", Vector3(30, 14, 22), Vector3(2, 5, 0), 48.0]]:
		cam.global_position = b.to_global(v[1])
		cam.look_at(b.to_global(v[2]))
		cam.fov = v[3]
		cam.current = true
		await _wait(0.4)
		await _save(folder, v[0])
	game.hud.visible = true
	p.camera.current = true
	p.place(b.to_global(Vector3(10.5, 0.1, 5.0)), PI * 0.5 + b.rotation.y)
	await _wait(1.8)
	await _save(folder, "c4_inside", get_window())
	# lamps and zombies in the dark
	_at_wave(7)
	var open_ := _open_place(Vector2(40, -40), 14.0)
	var at := Vector3(open_.x, Ground.height(open_.x, open_.y), open_.y)
	p.place(at + Vector3(0, 0.1, 0), 0.0)
	for q: Vector2 in [Vector2(-5, -11), Vector2(7, -22), Vector2(-12, -34)]:
		game.lamps.set_down(Transform3D(Basis(), Vector3(at.x + q.x, Ground.height(at.x + q.x, at.z + q.y), at.z + q.y)))
	game.horde.frozen = true
	for i in 14:
		var q := at + Vector3(-9.0 + i * 1.4, 0, -14.0 - (i * 7 % 5) * 4.0)
		game.horde.spawn(q, "shambler")
	game.horde.frozen = false
	await _wait(1.8)
	await _save(folder, "d1_lamps", get_window())
	var guns := [Vector2(3.5, -5), Vector2(-3.5, -6)]
	for q: Vector2 in guns:
		game.turrets.set_down(Transform3D(Basis(), Vector3(at.x + q.x, Ground.height(at.x + q.x, at.z + q.y), at.z + q.y)))
	for l in game.lamps.standing():
		game.lamps._put_away(l)
	game.weapons.give("mg42")
	await _wait(1.0)
	game.rifle.pull_trigger()
	for i in 3:
		await get_tree().process_frame
	await _save(folder, "d2_flashes", get_window())
	# the ray gun
	game.horde.clear_all()
	game.turrets.reset()
	game.weapons.give("ray")
	await _wait(1.2)
	await _save(folder, "e1_ray_night", get_window())
	for i in 6:
		game.horde.spawn(at + Vector3(-3.0 + i * 1.2, 0, -16.0), "shambler")
	await _wait(0.4)
	game.rifle.pull_trigger()
	for i in 4:
		await get_tree().process_frame
	await _save(folder, "e2_bolt", get_window())
	await _wait(0.12)
	await _save(folder, "e3_blast", get_window())
	_at_wave(1)
	game.rifle.aim_override = true
	await _wait(1.0)
	await _save(folder, "e4_ray_aimed", get_window())
	game.rifle.aim_override = false
	await _wait(0.5)
	await _save(folder, "e5_ray_day", get_window())
	# the casino
	game.waves.wallet.money = 1240
	for i in 5:
		game.turrets.set_down(Transform3D(Basis(), at + Vector3(-60 + i * 3, 0, 60)))
	await _wait(1.0)
	game.waves.wallet.hit(false)
	await _wait(0.12)
	game.waves.wallet.hit(true)
	await _wait(0.12)
	game.waves.wallet.hit(true, true)
	for i in 5:
		game.turrets.scored(game.turrets.up_now[i % 3])
	game.turrets.hurt(game.turrets._all[1], 9999.0, game.turrets._all[1].node.global_position + Vector3.BACK)
	await _wait(0.22)
	await _save(folder, "f1_casino", get_window())
	await _wait(0.55)
	await _save(folder, "f2_casino", get_window())
	await _wait(0.5)
	await _save(folder, "f3_casino", get_window())
	print("saved night pictures")
	Sfx.quit_game()


func _night_test() -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _begin_quiet()
	var p := game.player
	var w := game.waves
	p.health.god = true
	expect.call(game.sun.light_energy > 3.6 and game.day.height > 49.0, "wave 1 at high noon")
	_at_wave(6)
	await _wait(0.2)
	expect.call(game.day.height < 0.0 and game.sun.light_energy < 1.1, "wave 6 at 10 pm is dark: sun at %.0f degrees, light %.2f" % [game.day.height, game.sun.light_energy])
	# the sun moves on during a break, with no hitch
	_at_wave(1)
	w.state = WaveLoop.BREAK
	w.clock = 60.0
	var before := game.day.hour
	var worst := 0.0
	for i in 200:
		await get_tree().process_frame
		worst = maxf(worst, get_process_delta_time())
	expect.call(game.day.hour > before, "it moves in the break, slowly: %.2f hours in 200 frames" % (game.day.hour - before))
	expect.call(worst < 0.030, "without a hitch (slowest frame %.1f ms)" % (worst * 1000.0))
	# lamps
	var open_ := _open_place(Vector2(40, -40), 14.0)
	var at := Vector3(open_.x, Ground.height(open_.x, open_.y), open_.y)
	p.place(at + Vector3.UP * 0.1, 0.0)
	p.pitch = -0.4
	w.wallet.money = 100
	await _wait(0.3)
	await _key(KEY_L, 0.05)
	expect.call(not game.lamps.carrying and w.wallet.money == 100, "$100 buys no lamp")
	w.wallet.money = 300
	await _key(KEY_L, 0.05)
	expect.call(game.lamps.carrying and w.wallet.money == 50 and game.lamps.price() == 250, "L buys one for $250, the next costs the same: %d" % game.lamps.price())
	await _wait(0.3)
	await _key(KEY_E, 0.05)
	expect.call(game.lamps.standing().size() == 1 and not game.lamps.carrying, "E sets it down")
	expect.call(not game.lamps._all[0].light.visible, "it is out by day")
	w.state = WaveLoop.IDLE
	_at_wave(7)
	await _wait(1.8)
	expect.call(game.lamps._all[0].light.light_energy > 5.0, "and burns at midnight")
	w.wallet.money = 1000
	await _key(KEY_L, 0.05)
	expect.call(not game.lamps.carrying, "no sale during a wave")
	# whichever is nearer
	game.lamps.reset()
	var t := game.turrets.set_down(Transform3D(Basis(Vector3.UP, PI), at + Vector3(0, 0, -20)))
	var near_gun: Array[Zombie] = []
	var near_me: Array[Zombie] = []
	for i in 3:
		near_gun.append(game.horde.spawn(at + Vector3(-1.5 + i * 1.5, 0, -30), "shambler"))
		near_me.append(game.horde.spawn(at + Vector3(-1.5 + i * 1.5, 0, 9), "shambler"))
	t.yaw = 0.0
	await _wait(0.6)
	expect.call(near_gun.all(func(z: Zombie) -> bool: return z.quarry == t), "those near the turret go for the turret")
	expect.call(near_me.all(func(z: Zombie) -> bool: return z.quarry == null), "those near you go for you")
	var clock := 0.0
	while t.up and clock < 40.0:
		await get_tree().process_frame
		clock += get_process_delta_time()
	expect.call(not t.up and game.turrets.books[0].dead, "it is beaten to pieces after %.1f s, and its line turns red" % clock)
	await _wait(0.4)
	expect.call(near_gun.all(func(z: Zombie) -> bool: return z.quarry == null), "then they come for you")
	w.cleared.emit()
	expect.call(game.turrets.books.is_empty(), "the line is gone when the wave clears")
	game.horde.clear_all()
	# the ray gun
	game.weapons.give("ray")
	await _wait(1.0)
	expect.call(game.rifle.gun == "ray" and game.rifle.state.magazine == 16, "the ray gun is in hand")
	p.place(at + Vector3.UP * 0.1, 0.0)
	var crowd: Array[Zombie] = []
	for i in 5:
		crowd.append(game.horde.spawn(at + Vector3(-1.8 + i * 0.9, 0, -15), "shambler"))
	await _wait(0.3)
	w.wallet.money = 0
	_look_at(crowd[2].part_position(Wounds.TORSO))
	await _wait(0.1)
	game.rifle.pull_trigger()
	await _wait(0.8)
	var dead := crowd.filter(func(z: Zombie) -> bool: return not z.alive()).size()
	expect.call(dead >= 3, "one bolt kills %d of 5 standing together" % dead)
	expect.call(w.wallet.money >= dead * 55, "and pays for each: $%d" % w.wallet.money)
	var left := game.rifle.state.magazine
	Input.action_press("fire")
	await _wait(0.8)
	Input.action_release("fire")
	expect.call(left - game.rifle.state.magazine <= 1, "holding the trigger fires once at most")
	# the tank runs dry
	game.tank.drive.shells = 1
	game.tank.drive.reload = 0.0
	expect.call(game.tank.drive.fire() and not game.tank.drive.ready_to_fire(), "the last shell")
	game.tank.drive.reload = 0.0
	expect.call(not game.tank.drive.fire(), "empty")
	game.drops.drop(p.global_position)
	await _wait(0.4)
	expect.call(game.tank.drive.shells == 20, "max ammo fills it to %d, wherever it stands" % game.tank.drive.shells)
	print("NIGHTTEST ", "PASSED" if bad[0] == 0 else "%d FAILED" % bad[0])
	Sfx.quit_game(1 if bad[0] else 0)


## The Barrett and the ray gun close by, and the view through the scope at noon, towards the sun and at night.
func _glass_shots(folder: String) -> void:
	await _begin_quiet()
	var p := game.player
	p.place(game.spawn, 0.0)
	for id: String in ["m82", "ray"]:
		game.weapons.give(id)
		await _wait(1.3)
		_look_at(game.building.global_position + Vector3.UP * 8.0)
		await _wait(0.2)
		await _save(folder, id + "_1_hip", get_window())
		var show := BoxGuns.build(id)
		game.add_child(show)
		var eye := p.camera.global_transform
		game.rifle.visible = false
		game.hud.visible = false
		var far := 0.95 if id == "m82" else 0.42
		var turn := 0
		for a: float in [-2.45, -0.75, 1.35]:
			turn += 1
			show.global_transform = Transform3D(eye.basis * Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, 0.0), eye * Vector3(0.0, -0.06, -far * (0.62 if turn == 1 and id == "m82" else 1.0)))
			await _wait(0.25)
			await _save(folder, id + "_%d_near" % (turn + 1), get_window())
		show.queue_free()
		game.rifle.visible = true
		game.hud.visible = true
	game.weapons.give("m82")
	await _wait(1.2)
	game.rifle.aim_override = true
	await _wait(1.2)
	await _save(folder, "s1_noon", get_window())
	p.yaw = atan2(-game.sun.global_basis.z.x, -game.sun.global_basis.z.z) + 0.3
	p.pitch = 0.0
	await _wait(0.5)
	await _save(folder, "s2_towards_sun", get_window())
	_at_wave(5)
	await _wait(0.5)
	_look_at(p.camera.global_position + game.sun.global_basis.z * 100.0 + Vector3(12, -4, 0))
	await _wait(0.4)
	await _save(folder, "s3_sunset", get_window())
	_at_wave(7)
	_look_at(game.building.global_position + Vector3.UP * 8.0)
	await _wait(0.5)
	await _save(folder, "s4_night", get_window())
	Sfx.quit_game()


## Version 1.8: the Beretta to start with, the five machines, the badges, the M4 on the wall and the 20 mm on the roof.
func _perk_test(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	await _begin_quiet()
	var b := game.building
	var p := game.player
	var r := game.rifle
	var w := game.waves.wallet
	expect.call(r.gun == "m9" and game.weapons.guns == PackedStringArray(["m9"]), "you start with the Beretta")
	p.controls_on = true
	await _wait(0.5)
	await _save(folder, "00_m9", get_window())
	for id: String in BoxGuns.ids():  # as the player sees them, in the open
		game.weapons.give(id)
		await _wait(1.1)
		r.aim_override = false
		await _save(folder, "gun_%s_hip" % id)
		r.aim_override = true
		await _wait(0.7)
		await _save(folder, "gun_%s_aim" % id, get_window())
		r.aim_override = false
	game.weapons.reset()
	for k in Building.STAIRS:
		b.open(k)
	b.settle()
	var full := r.rounds_in("m9")
	var reload := r.state.reload_time
	var gap := r.state.bolt_time
	for id in Perks.ids():
		var m: Node3D = game.perks._machines[id].node
		p.place(m.to_global(Vector3(0.3, 0.1, 2.4)), 0.0)
		await _wait(0.3)
		_look_at(m.global_position + Vector3.UP * 1.25)
		await _wait(0.4)
		await _save(folder, "machine_" + id, get_window())
		p.place(m.to_global(Vector3(0.0, 0.1, 1.3)), 0.0)
		_look_at(m.global_position + Vector3.UP * 1.3)
		await _wait(0.3)
		var price: int = Data.perks.get_value(id, "price")
		w.money = price - 5
		await _key(KEY_E, 0.05)
		expect.call(not Perks.has(id) and w.money == price - 5, "%s: $%d is not enough" % [id, w.money])
		w.money = price + 5
		await _key(KEY_E, 0.05)
		expect.call(Perks.has(id) and w.money == 5, "%s: E buys it for $%d" % [id, price])
		await _key(KEY_E, 0.05)
		expect.call(w.money == 5, "and only once")
		await _wait(0.4)
		await _save(folder, "bought_" + id, get_window())
	expect.call(is_equal_approx(p.health.maximum, 1.5 * float(Data.player.get_value("health", "maximum"))) and p.health.value == p.health.maximum, "health is half as much again (%.0f)" % p.health.maximum)
	expect.call(is_equal_approx(r.state.reload_time, reload * 0.5), "reloads take half as long")
	expect.call(is_equal_approx(r.state.bolt_time, gap / 1.5), "guns fire half as fast again")
	expect.call(r.rounds_in("m9") == roundi(full * 1.5) and r.is_full("m9"), "%d rounds instead of %d" % [r.rounds_in("m9"), full])
	r.pull_trigger()
	expect.call(is_equal_approx(game.bullets._live[-1].damage, 54.0), "bullets hit half as hard again (%.0f)" % game.bullets._live[-1].damage)
	# the M4 on the second floor
	var wg := game.wall_guns[1]
	p.place(wg.to_global(Vector3(0.3, 0.1, 1.5)), 0.0)
	await _wait(0.2)
	_look_at(wg.global_position + Vector3.UP * 1.6)
	w.money = 3000
	await _wait(0.4)
	await _save(folder, "wall_m4", get_window())
	await _key(KEY_E, 0.05)
	expect.call(game.weapons.held == "m4" and w.money == 1000, "E buys the M4 for $2000")
	await _wait(1.4)
	expect.call(r.rounds_in("m4") == 360, "it comes with the perk's extra rounds (%d)" % r.rounds_in("m4"))
	r.state.reserve = 0
	await _key(KEY_F, 0.05)
	expect.call(r.is_full("m4") and w.money == 0, "F fills it for $1000")
	# the shotgun beside the Uzi
	wg = game.wall_guns[2]
	p.place(wg.to_global(Vector3(0.3, 0.1, 1.5)), 0.0)
	await _wait(0.2)
	_look_at(wg.global_position + Vector3.UP * 1.6)
	w.money = 1200
	await _wait(0.4)
	await _save(folder, "wall_spas", get_window())
	await _key(KEY_E, 0.05)
	expect.call(game.weapons.held == "spas12" and w.money == 0, "E buys the SPAS-12 for $1200")
	await _wait(1.4)
	game.bullets.clear_all()
	r.pull_trigger()
	expect.call(game.bullets._live.size() == 9, "one shell throws nine pellets")
	# the 20 mm on the roof
	var t := game.turrets
	p.place(t._shops["heavy"].to_global(Vector3(0.4, 0.1, 2.6)), 0.0)
	await _wait(0.3)
	_look_at(t._shops["heavy"].global_position + Vector3.UP * 1.1)
	await _wait(0.4)
	await _save(folder, "shop_20mm", get_window())
	p.place(t._shops["heavy"].to_global(Vector3(0.0, 0.1, 1.6)), 0.0)
	await _wait(0.2)
	w.money = 11000
	await _key(KEY_E, 0.05)
	expect.call(t.carrying and t._kind == "heavy" and w.money == 0 and t.price("heavy") == 11183 and t.price() == 1500, "E buys the 20 mm for $11000")
	t.reset()
	game.horde.clear_all()
	game.horde.frozen = false
	var at := b.to_global(Vector3(-6.0, 3 * b._storey, 0.7))
	var goal := Vector2.ZERO
	for turn: float in [-30.0, -20.0, 20.0, 30.0, -40.0, 40.0, -10.0, 10.0]:  # a line past the hill in the middle
		goal = Vector2(at.x, at.z) - Vector2(at.x, at.z).normalized().rotated(deg_to_rad(turn)) * 200.0
		var see := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.4, Vector3(goal.x, Ground.height(goal.x, goal.y) + 1.2, goal.y), 1)
		if goal.length() < 250.0 and b.get_world_3d().direct_space_state.intersect_ray(see).is_empty():
			break
	var gun := t.set_down(Transform3D(Basis(Vector3.UP, atan2(at.x - goal.x, at.z - goal.y)), at), "heavy")
	var many: Array[Zombie] = []
	for i in 6:
		var q := goal + Vector2(i * 5.0 - 12.0, i * 3.0)
		many.append(game.horde.spawn(Vector3(q.x, Ground.height(q.x, q.y), q.y), "shambler"))
	p.place(gun.node.to_global(Vector3(1.8, 0.1, 1.9)), 0.0)
	await _wait(0.15)
	_look_at(gun.node.to_global(Vector3(0, 1.0, -1.2)))
	var shots := 0
	var far := 0.0
	var clock := 0.0
	var snapped_ := false
	var dead := 0
	while clock < 25.0 and dead < 5:
		await get_tree().process_frame
		clock += get_process_delta_time()
		if gun.flash.visible:
			shots += 1
			if gun.target:
				far = maxf(far, gun.target.global_position.distance_to(at))
			if not snapped_:
				snapped_ = true
				await _save(folder, "firing_20mm", get_window())
		dead = many.filter(func(z: Zombie) -> bool: return not z.alive()).size()
	expect.call(dead >= 5, "the 20 mm kills %d of 6 at %.0f m with %d shots in %.0f s" % [dead, far, shots, clock])
	t.reset()
	game.horde.clear_all()
	# a full house of turrets, and the list that shows them
	for i in 25:
		t.set_down(Transform3D(Basis(), at + Vector3(0, -40, i)), "heavy" if i < 10 else "")
	expect.call(t.standing().size() == 25, "twenty-five stand at once")
	await _wait(1.0)
	await _save(folder, "ledger_25", get_window())
	game.restart()
	await _wait(0.2)
	expect.call(Perks.owned.is_empty() and r.gun == "m9" and r.rounds_in("m9") == full and p.health.maximum == float(Data.player.get_value("health", "maximum")), "a new run starts without perks")
	print("PERKTEST ", "PASSED" if bad[0] == 0 else "FAILED %d" % bad[0])
	Sfx.quit_game(bad[0])


## Zombies jump on the tank and climb in (user, 28 Dec 2026): a still tank is death, a fast one shakes them off. And the edge of the map.
## The minigun turret: bought on the deck, eight seconds to spin up, then a whole horde torn down.
func _mini_test(folder: String) -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	DirAccess.make_dir_recursive_absolute(folder)
	await _begin_quiet()
	var p := game.player
	var t := game.turrets
	var w := game.waves.wallet
	var b := game.building
	p.health.god = true
	var shop: Node3D = t._shops["mini"]
	p.place(shop.to_global(Vector3(1.5, 0.1, 2.4)), 0.0)
	await _wait(0.3)
	_look_at(shop.global_position + Vector3.UP * 1.0)
	await _wait(0.4)
	await _save(folder, "shop", get_window())
	p.place(shop.to_global(Vector3(0.0, 0.1, 1.6)), 0.0)
	await _wait(0.2)
	w.money = t.price("mini")
	await _key(KEY_E, 0.05)
	expect.call(t.carrying and t._kind == "mini" and w.money == 0, "E buys the minigun for $%d" % (t.price("mini") - 183))
	t.reset()
	game.horde.clear_all()
	game.horde.frozen = false
	var at := b.to_global(Vector3(4.0, 3 * b._storey, 0.2))
	var best := 0.0
	var goal := Vector2.ZERO
	for turn in range(-60, 61, 10):  # the longest free view
		var way := (Vector2(b.global_basis.z.x, b.global_basis.z.z)).rotated(deg_to_rad(turn))
		for far: float in [190.0, 150.0, 110.0]:
			var g: Vector2 = Vector2(at.x, at.z) + way * far
			var see := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.15, Vector3(g.x, Ground.height(g.x, g.y) + 1.2, g.y), 1)
			if far > best and g.length() < 300.0 and b.get_world_3d().direct_space_state.intersect_ray(see).is_empty():
				best = far
				goal = g
	var gun := t.set_down(Transform3D(Basis(Vector3.UP, atan2(at.x - goal.x, at.z - goal.y)), at), "mini")
	p.place(gun.node.to_global(Vector3(1.3, 0.1, 1.5)), 0.0)
	await _wait(0.3)
	expect.call(gun.spin == 0.0 and not gun.sound.playing, "it stands still with nobody about")
	_look_at(gun.node.to_global(Vector3(0, 1.1, -0.6)))
	await _wait(0.4)
	await _save(folder, "still", get_window())
	var many: Array[Zombie] = []
	var ahead := (goal - Vector2(at.x, at.z)).normalized()
	for i in 80:
		var q := goal - ahead * (i % 8) * 6.0 + ahead.orthogonal() * (i / 8 - 5) * 3.0
		many.append(game.horde.spawn(Vector3(q.x, Ground.height(q.x, q.y), q.y), "shambler" if i % 4 else "runner"))
	var clock := 0.0
	var first := -1.0
	var seen := -1.0
	var slow := 0.0
	var frames := 0
	var pics := 0
	var kills := 0
	var was_turned := Vector2.INF
	var jerk := 0.0
	var longest := 0.0
	var before := 1.0 / 60.0
	var tell := 0.0
	while clock < 40.0 and kills < 80:
		await get_tree().process_frame
		var dt := get_process_delta_time()
		clock += dt
		if dt > 0.03:
			print("      a frame of %.0f ms at %.1f s" % [dt * 1000.0, clock])
		if seen < 0.0 and gun.target:
			seen = clock
		if first < 0.0 and gun.flash.visible:
			first = clock
		if gun.target or gun.swing != Vector2.ZERO:  # how suddenly the head changes its speed
			if was_turned != Vector2.INF:
				jerk = maxf(jerk, rad_to_deg((gun.swing - was_turned).length()) / maxf(before * 60.0, 1.0))  # the turrets last moved in the frame before
				longest = maxf(longest, get_process_delta_time() * 1000.0)
			was_turned = gun.swing
		before = dt
		if first > 0.0:
			frames += 1
			slow += dt
			if pics < 4 and clock > first + 0.4 + pics * 0.9:
				pics += 1
				if pics == 3:
					_look_at(Vector3(goal.x, Ground.height(goal.x, goal.y) + 1.0, goal.y))
				await _save(folder, "firing_%d" % pics, get_window())
		kills = many.filter(func(z: Zombie) -> bool: return not z.alive()).size()
		if first > 0.0 and clock - first > tell:
			tell += 3.0
			print("      %.0f s: %d dead, on target: %s, off by %.3f, yaw %.2f" % [clock - first, kills, gun.target != null, gun.on_line, gun.yaw])
	expect.call(absf(first - seen - 8.0) < 0.6, "the first shot comes %.1f s after it saw them, %.0f m away" % [first - seen, best])
	expect.call(jerk < 26.0, "its head never changes speed by more than %.1f degrees a second within a sixtieth of a second (longest frame %.0f ms)" % [jerk, longest])
	expect.call(kills >= 70, "%d of 80 dead %.1f s after it opened fire, %.1f ms a frame" % [kills, clock - first, slow / maxi(frames, 1) * 1000.0])
	game.horde.clear_all()
	await _wait(12.0)
	expect.call(gun.spin == 0.0 and not gun.whine.playing, "it runs down again")
	game.restart()
	expect.call(t.standing().is_empty() and t._tracers.visible_instance_count == 0, "a new run starts without it")
	print("MINITEST PASSED" if bad[0] == 0 else "MINITEST FAILED %d" % bad[0])
	Sfx.quit_game(mini(bad[0], 1))


func _board_test(folder: String) -> void:
	var bad := [0]
	var expect := func(ok: bool, what: String) -> void:
		bad[0] += 0 if ok else 1
		print("ok    " if ok else "FAIL  ", what)
	DirAccess.make_dir_recursive_absolute(folder)
	await _begin_quiet()
	var p := game.player
	var t := game.tank
	var h := game.horde
	for kind: String in ["shambler", "crawler", "runner"]:
		game.restart()
		game.set_playing(true)
		h.frozen = false
		game.waves.clock = 1e6
		p.health.god = false
		await _frames(3)
		p.place(t.global_position + t.global_basis * Vector3(-2.6, 0.2, 0.3), 0.0)
		await _wait(0.2)
		t.use()
		await _wait(0.5)
		if not t.manned:
			expect.call(false, "the player is in the tank")
			break
		var z := h.spawn(t.global_position + t.global_basis * Vector3(-5.5 if h.stops((t.global_transform * Vector3(6.0, 0, 0.6)).x, (t.global_transform * Vector3(6.0, 0, 0.6)).z, t.global_position.y) else 6.0, 0, 0.6), kind)
		var clock := 0.0
		var stages := {}
		var highest := 0.0
		var cam := Camera3D.new()
		game.add_child(cam)
		cam.global_position = t.global_position + t.global_basis * Vector3(3.9, 3.4, 3.6)
		cam.look_at(t.global_position + Vector3.UP * 1.9)
		while clock < 14.0 and not p.health.is_dead():
			cam.current = true
			await get_tree().process_frame
			clock += get_process_delta_time()
			if z.state == Zombie.BOARD:
				highest = maxf(highest, z.global_position.y - t.global_position.y)
				if not stages.has(z.aboard):
					stages[z.aboard] = 0
				var at_: Array = [[0.35, 0.9, 1.3, 1.7, 2.1, 2.5], [0.5, 1.0], [0.25, 0.65, 1.1, 1.55], [0.2, 0.42, 0.6, 0.75]][z.aboard]
				if stages[z.aboard] < at_.size() and z._t > at_[stages[z.aboard]] + (t.board_v("climb_seconds") if z.aboard == 1 else 0.0):
					stages[z.aboard] += 1
					await _save(folder, "%s_%d%d" % [kind, z.aboard, stages[z.aboard]])
					if kind == "runner" and z.aboard >= Zombie.PRYING:
						t.sighting = true
						await _save(folder, "inside_%d%d" % [z.aboard, stages[z.aboard]])
						t.sighting = false
		expect.call(p.health.is_dead() and stages.size() == 4, "a %s climbs in and kills: %d stages, %.1f s after it was 6 m away, %.1f m up" % [kind, stages.size(), clock, highest])
		cam.queue_free()
		await _wait(0.6)
	# driving off throws them down; shot on the way they fall
	game.restart()
	game.set_playing(true)
	h.frozen = false
	game.waves.clock = 1e6
	p.health.god = false
	await _frames(3)
	p.place(t.global_position + t.global_basis * Vector3(-2.6, 0.2, 0.3), 0.0)
	await _wait(0.2)
	t.use()
	await _wait(0.4)
	var many: Array[Zombie] = []
	for i in 6:
		many.append(h.spawn(t.global_position + t.global_basis * Vector3(3.4, 0, -2.0 + i * 0.8), "shambler"))
	var up := 0
	for i in 400:
		await get_tree().process_frame
		up = maxi(up, t.boarders.size())
		if up == 3:
			break
	expect.call(up == 3, "at most three at once (%d)" % up)
	var hit := t.boarders[0]
	hit.take_hit(Wounds.TORSO, 9999.0, hit.global_position, Vector3.RIGHT)
	await _wait(0.3)
	expect.call(hit not in t.boarders and hit.state == Zombie.DYING, "one shot up there falls off")
	t.drive.speed = 9.0
	await _wait(0.1)
	expect.call(t.boarders.is_empty(), "driving fast shakes the others off")
	await _wait(1.0)
	expect.call(not p.health.is_dead() and many.all(func(z: Zombie) -> bool: return z == hit or z.state != Zombie.BOARD), "and the player lives")
	# getting out while they are on it
	game.restart()
	game.set_playing(true)
	h.frozen = false
	# the edge
	game.waves.clock = 1e6
	await _frames(3)
	for a: float in [0.3, 2.0, 4.4]:
		var dir := Vector3(sin(a), 0, -cos(a))
		var at := dir * 318.0 / Ground.out(dir.x, dir.z)
		p.place(Vector3(at.x, Ground.height(at.x, at.z) + 0.3, at.z), -a)
		p.controls_on = true
		await _wait(0.8)
		var before := game.hud._turn_seen
		Engine.time_scale = 3.0
		_hold(KEY_W, true)
		_hold(KEY_SHIFT, true)
		await _wait(8.0)
		_hold(KEY_W, false)
		_hold(KEY_SHIFT, false)
		Engine.time_scale = 1.0
		await _wait(0.4)
		var far := Ground.out(p.global_position.x, p.global_position.z)
		expect.call(before == 0.0 and game.hud._turn_seen > 0.9 and far <= Ground.STOP + 0.2 and far > Ground.TURN, "at the edge it says to turn around, and stops the player %.0f m out" % far)
	await _save(folder, "edge", get_window())
	print("BOARDTEST ", "PASSED" if bad[0] == 0 else "FAILED")
	Sfx.quit_game(bad[0])


## Pictures of blood, wounds, bodies coming apart and the blasts, each at set moments after the hit.
## --goreshots=/folder, or --goreshots=/folder,tank to see only the scenes named (rifle, head, fifty, twenty, walk, tank, small, muzzle).
func _gore_shots(arg: String) -> void:
	var words := arg.split(",")
	var folder := words[0]
	var only := words.slice(1)
	await _begin_quiet()
	game.player.health.god = true
	game.rifle.visible = false
	game.hud.visible = false
	get_tree().current_scene.get("_menu").visible = false
	get_tree().current_scene.get("_back").visible = false
	var cam := Camera3D.new()
	cam.near = 0.04
	cam.far = 9500.0
	game.add_child(cam)
	var spot := _open_place(Vector2(0, -120), 16.0)
	var mid := Vector3(spot.x, Ground.height(spot.x, spot.y), spot.y)
	var there := func(x: float, z: float) -> Vector3: return Vector3(mid.x + x, Ground.height(mid.x + x, mid.z + z), mid.z + z)
	var view := func(from: Vector3, to: Vector3, fov: float) -> void:
		cam.global_position = there.call(from.x, from.z) + Vector3.UP * from.y
		cam.look_at(there.call(to.x, to.z) + Vector3.UP * to.y)
		cam.fov = fov
		cam.current = true
	var film := func(name: String, moments: Array) -> void:
		var t := 0.0
		for m: float in moments:
			Engine.time_scale = 0.25 if m < 1.0 else 1.0
			while t < m:
				await get_tree().process_frame
				t += get_process_delta_time()
			Engine.time_scale = 0.0001
			await _save(folder, "%s_%04d" % [name, int(m * 1000)])
		Engine.time_scale = 1.0
	var force := {"rifle": Zombie.BULLET, "head": Zombie.BULLET, "fifty": Zombie.HEAVY, "twenty": Zombie.CANNON, "arm": Zombie.HEAVY, "walk": Zombie.BULLET}
	for scene: String in ["rifle", "head", "fifty", "twenty", "arm", "walk"]:
		if only and not scene in only:
			continue
		game.horde.clear_all()
		game.gore.clear_all()
		await _wait(0.2)
		var z := game.horde.spawn(there.call(0, 0), "shambler")
		view.call(Vector3(0.6, 1.5, 3.4), Vector3(0.6, 1.0, 0), 50.0)
		await _wait(0.8)
		view.call(Vector3(z.global_position.x - mid.x + 0.6, 1.5, z.global_position.z - mid.z + 3.4), Vector3(z.global_position.x - mid.x + 0.6, 1.0, z.global_position.z - mid.z), 50.0)
		var part: int = {"head": Wounds.HEAD, "arm": Wounds.LEG_L}.get(scene, Wounds.TORSO)
		var damage: float = {"rifle": 60.0, "head": 900.0, "fifty": 250.0, "twenty": 320.0, "arm": 60.0, "walk": 40.0}[scene]
		if scene == "arm":
			z.wounds.health = 900.0
		if scene == "walk":
			z.wounds.health = 900.0
			for i in 2:
				z.take_hit(Wounds.TORSO, 40.0, z.part_position(Wounds.TORSO) + Vector3(-0.12, 0.1 * i, 0.05), Vector3.RIGHT)
			z.take_hit(Wounds.ARM_L, 90.0, z.part_position(Wounds.ARM_L), Vector3.RIGHT)
		if scene == "twenty":
			game.tank.blast.small(z.part_position(Wounds.TORSO), Vector3.LEFT, false)
		z.take_hit(part, damage, z.part_position(part) - Vector3.RIGHT * 0.12, Vector3.RIGHT, force[scene])
		await film.call(scene, [0.03, 0.10, 0.22, 0.5, 2.0] if scene != "walk" else [0.1, 3.0])
		if scene in ["fifty", "twenty"]:
			var c := z.part_position(Wounds.TORSO) - mid
			view.call(Vector3(c.x + 0.5, 1.4, c.z + 1.7), Vector3(c.x, 0.1, c.z), 55.0)
			await film.call(scene + "_close", [0.1])
		if scene == "walk":
			var w := z.global_position - mid
			view.call(Vector3(w.x + 1.5, 1.9, w.z + 3.4), Vector3(w.x, 0.6, w.z), 55.0)
			await film.call("walk_close", [0.1])
	if not only or "tank" in only:
		for close: bool in [false, true]:
			game.horde.clear_all()
			game.gore.clear_all()
			await _wait(0.3)
			for i in 10:
				var a := TAU * i / 10.0
				game.horde.spawn(there.call(sin(a) * (1.6 + 0.4 * i), cos(a) * (1.6 + 0.4 * i)), "shambler")
			view.call(Vector3(2, 1.7, 13) if close else Vector3(6, 2.2, 38), Vector3(0, 1.8 if close else 4.0, 0), 60.0 if close else 42.0)
			await _wait(0.8)
			game.tank.blast.explode(mid + Vector3.UP * 0.05, Vector3.UP, mid + Vector3(0, 1, 60))
			await film.call("tank_close" if close else "tank", [0.017, 0.05, 0.10, 0.2, 0.4, 0.8, 1.6, 3.5, 7.0])
		view.call(Vector3(1.5, 1.7, 7), Vector3(0, 0.2, 0), 65.0)
		await film.call("after", [2.0])
	if not only or "small" in only:
		game.horde.clear_all()
		view.call(Vector3(1, 1.7, 9), Vector3(0, 0.8, 0), 45.0)
		await _wait(0.3)
		game.tank.blast.small(there.call(0, 0), Vector3.UP, true)
		await film.call("small", [0.017, 0.05, 0.12, 0.3, 0.8, 1.6])
	if not only or "muzzle" in only:
		_put_tank(game.tank, spot, 0.0)
		await _wait(0.6)
		var m: Transform3D = game.tank.rig.muzzle()
		cam.global_position = m.origin + game.tank.global_basis * Vector3(15, 0.8, 3)
		cam.look_at(m.origin + game.tank.global_basis * Vector3(0, 0, -2))
		cam.fov = 48.0
		await _wait(0.3)
		game.tank.blast.muzzle(m.origin, -game.tank.global_basis.z)
		await film.call("muzzle", [0.017, 0.05, 0.12, 0.3, 0.8, 2.0])
	print("GORESHOTS PASSED")
	get_tree().quit()


## What blood and blasts cost: 100 zombies close by; quiet, then heads, .50 cal and 20 mm hits, then tank shells.
func _gore_test() -> void:
	await _begin_quiet()
	game.player.health.god = true
	var spot := _open_place(Vector2(0, -120), 16.0)
	var mid := Vector3(spot.x, Ground.height(spot.x, spot.y), spot.y)
	var home := mid + Vector3(0, 0, 24)
	home.y = Ground.height(home.x, home.z)
	game.player.place(home, 0.0)
	_look_at(mid + Vector3.UP)
	var fill := func() -> void:
		while game.horde.alive_count() < 100:
			var a := randf() * TAU
			var r := randf_range(1.0, 15.0)
			var p := mid + Vector3(sin(a) * r, 0, cos(a) * r)
			game.horde.spawn(Vector3(p.x, Ground.height(p.x, p.z), p.z), "shambler")
	fill.call()
	await _wait(1.0)
	var bad := 0
	for scene: String in ["quiet", "small arms", "shells"]:
		var times := PackedFloat32Array()
		var script_times := PackedFloat32Array()
		var next := 0.3
		var next_fill := 1.0
		var t := 0.0
		while t < 9.0:
			var began := Time.get_ticks_usec()
			if scene != "quiet" and t > next:
				if scene == "shells":
					next += 2.5
					var p := mid + Vector3(randf_range(-6, 6), 0, randf_range(-6, 6))
					p.y = Ground.height(p.x, p.z)
					game.tank.blast.explode(p + Vector3.UP * 0.05, Vector3.UP, home)
				else:
					next += 0.09
					var z: Zombie = game.horde.living().pick_random()
					var kind := randi() % 3
					var part := Wounds.HEAD if kind == 0 else Wounds.TORSO
					if kind == 2:
						game.tank.blast.small(z.part_position(part), Vector3.BACK, false)
					z.take_hit(part, [900.0, 250.0, 320.0][kind], z.part_position(part), Vector3.FORWARD, kind)
			script_times.append((Time.get_ticks_usec() - began) / 1000.0)
			if t > next_fill:
				next_fill += 0.05
				if game.horde.alive_count() < 100:
					var a := randf() * TAU
					var q := mid + Vector3(sin(a) * 14.0, 0, cos(a) * 14.0)
					game.horde.spawn(Vector3(q.x, Ground.height(q.x, q.z), q.z), "shambler")
			var from := Time.get_ticks_usec()
			await get_tree().process_frame
			times.append((Time.get_ticks_usec() - from) / 1000.0)
			t += get_process_delta_time()
		times.sort()
		script_times.sort()
		var sum := 0.0
		for x in times:
			sum += x
		print("      %-10s average %.1f ms, slowest 1%% %.1f ms, slowest %.1f ms; hit itself up to %.1f ms" % [scene, sum / times.size(), times[int(times.size() * 0.99)], times[-1], script_times[-1]])
		bad += 1 if times[-1] > 50.0 else 0
	print("GORETEST %s" % ("PASSED" if bad == 0 else "FAILED"))
	get_tree().quit()
