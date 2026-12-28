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


func run_from_command_line() -> bool:
	for arg in OS.get_cmdline_user_args():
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
		if arg == "--guntest":
			_gun_test()
			return true
		if arg == "--crowd":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			_crowd()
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
	expect.call(r.state.magazine == 9, "left mouse fires")
	expect.call(p.camera.global_rotation.x > pitch + 0.002, "recoil kicks the view up")
	_hold(KEY_SHIFT, false)
	_mouse(MOUSE_BUTTON_RIGHT, false)
	await _wait(1.4)
	expect.call(not r.scoped and r.state.can_fire(), "scope closes and the bolt has cycled")
	await _key(KEY_R, 0.05)
	await _wait(3.4)
	expect.call(r.state.magazine == 10 and r.state.reserve == 29, "R reloads (%d / %d)" % [r.state.magazine, r.state.reserve])
	await _key(KEY_2, 0.05)
	await _wait(0.8)
	expect.call(game.weapons.using_pistol and game.pistol.stow == 0.0 and not r.visible, "2 draws the pistol")
	for i in 3:
		_mouse(MOUSE_BUTTON_LEFT, true)
		_mouse(MOUSE_BUTTON_LEFT, false)
		await _wait(0.22)
	expect.call(game.pistol.state.magazine == 12, "pistol fires three quick shots")
	await _key(KEY_R, 0.05)
	await _wait(1.8)
	expect.call(game.pistol.state.magazine == 15, "pistol reloads from endless spares (%d rounds, phase %d at %.2f s, in hand %s)" % [game.pistol.state.magazine, game.pistol.state.phase, game.pistol.state.phase_time, game.weapons.using_pistol])
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, true)
	_mouse(MOUSE_BUTTON_WHEEL_DOWN, false)
	await _wait(1.0)
	expect.call(not game.weapons.using_pistol and r.stow == 0.0, "wheel swaps back to the rifle")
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
	expect.call(game.playing and p.health.share() == 1.0 and p.down == 0.0 and r.state.magazine == 10 and r.state.reserve == 30 and game.waves.score.points == 0 and game.waves.shown() == 1, "Restart button starts fresh (playing %s, health %.2f, down %.2f, %d / %d, score %d, wave %d)" % [game.playing, p.health.share(), p.down, r.state.magazine, r.state.reserve, game.waves.score.points, game.waves.shown()])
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
	for d in range(100, 451, 50):
		var z: Zombie = null
		for i in 400:  # a spot at this distance the hill does not hide
			game.horde.clear_all()
			var a := randf_range(-1.2, 1.2)
			var p := Vector2(eye.x - sin(a) * d, eye.z - cos(a) * d)
			if maxf(absf(p.x), absf(p.y)) < 440.0 and not game.horde.hidden(p):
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
				look = Basis.looking_at((-look.z * eye.distance_to(goal) - _miss(b.ballistics, eye, look, goal, w)).normalized())
			hits.clear()
			b.fire(eye, look, 0.0)
			for f in 70:
				await get_tree().physics_frame
				if hits:
					break
			var ok: bool = hits.size() == 1 and hits[0].get("part", -1) == Wounds.HEAD
			bad += 0 if ok else 1
			print("%s  head at %d m, wind %s, flight %.2f s" % ["ok  " if ok else "FAIL", d, w, hits[0].time if hits else -1.0])
		game.horde.frozen = false
	game.wind.frozen = false
	game.horde.clear_all()
	Engine.time_scale = 6.0
	for i in 8:
		var a := TAU * i / 8.0 + 0.2
		var dir := Vector3(sin(a), 0, -cos(a))
		var e := 395.0 / pow(pow(absf(dir.x), 4.0) + pow(absf(dir.z), 4.0), 0.25)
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
		var inside := pow(pow(absf(p.x), 4.0) + pow(absf(p.z), 4.0), 0.25) < 500.0 and p.y > Ground.height(p.x, p.z) - 0.5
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
		"bilinear instead of MetalFX": [func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR, func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL],
		"quarter render size": [func() -> void: vp.scaling_3d_scale *= 0.5, func() -> void: vp.scaling_3d_scale *= 2.0],
		"nothing 3D": [func() -> void: vp.disable_3d = true, func() -> void: vp.disable_3d = false]}
	var fsz := vp.size
	tests["MetalFX spatial + MSAA 2x"] = [func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_SPATIAL; vp.msaa_3d = Viewport.MSAA_2X,
		func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL; vp.msaa_3d = Viewport.MSAA_DISABLED]
	tests["TAA + bilinear"] = [func() -> void: vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR; vp.use_taa = true,
		func() -> void: vp.use_taa = false; vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_METALFX_TEMPORAL]
	tests["output 1600 lines"] = [func() -> void: vp.size = Vector2i(2560, 1600), func() -> void: vp.size = fsz]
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
	for i in 90:
		h.spawn_around(10.0, 100.0)
	expect.call(h.alive_count() == 60, "never more than 60 alive (%d)" % h.alive_count())
	for round_ in 4:
		for z: Zombie in h._live.duplicate():
			if z.alive():
				h.hit({"collider": z, "part": randi() % 10, "damage": 100.0, "position": z.global_position + Vector3.UP, "velocity": Vector3(0, 0, -1)})
		for i in 60:
			h.spawn_around(10.0, 100.0)
		await _wait(0.3)
	expect.call(h.alive_count() <= 60 and h.get_child_count() == 75, "bodies are reused, none created")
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
	# pistol against a rush
	game.weapons.switch(true)
	for i in 60:
		h.spawn_around(3.0 + i * 0.7, 6.0 + i * 0.9, 0.0, 0.7)
	p.yaw = 0.0
	p.pitch = -0.12
	await _frames(70)
	game.pistol.pull_trigger()
	await _frames(3)
	await _save(folder, "pistol_rush")
	game.pistol.aim_override = true
	await _frames(40)
	await _save(folder, "pistol_aim")
	Sfx.quit_game()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Worst case: every zombie on screen at once. Prices the horde piece by piece.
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
			var to := road[190] - road[130]
			yaw = atan2(-to.x, -to.z)
			p.place(road[130] + Vector3.UP * 0.4, yaw)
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
	for n: int in [1, 3, 5, 6, 11, 16]:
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
					h.hit({"collider": z, "part": Wounds.HEAD, "damage": 100.0, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD, "distance": 60.0})
					killed += 1
		expect.call(w.state == WaveLoop.BREAK and killed == w.plan.size(n) and moved,
			"wave %d: %d of %d killed in %.0f s, most at once %d, from %d directions, nearest start %.0f m, %d crates%s" % [
			n, killed, w.plan.size(n), t, most, bearings.size(), nearest_start, spots.size(), "" if moved else ", CRATES DID NOT MOVE"])
		expect.call(is_equal_approx(ceilf(w.clock), 15.0), "15 second countdown follows")
	expect.call(popped[1] >= 187 and popped[0] * 50 <= popped[1], "%d of %d zombies appeared in plain view" % popped)
	# a whole wave that cannot take a step must still end without a shot: half hidden, half in plain view
	w.skip_to(1)
	while w.state == WaveLoop.BREAK or w._queue:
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
	game.weapons.switch(true)
	await _wait(1.0)
	for i in 60:
		for n in 3:
			_mouse(MOUSE_BUTTON_LEFT, true)
			_mouse(MOUSE_BUTTON_LEFT, false)
			await _wait(0.22)
		var fired := game.pistol.state.magazine
		_hold(KEY_R, true)
		await _wait(0.05)
		var began := game.pistol.state.phase
		_hold(KEY_R, false)
		await _wait(1.85)
		var s := game.pistol.state
		if fired != 12 or s.magazine != 15:
			bad += 1
			print("FAIL  round %d: %d after firing, phase %d after R, then %d, phase %d at %.2f, pistol in hand %s, stow %.2f" % [i, fired, began, s.magazine, s.phase, s.phase_time, game.weapons.using_pistol, game.pistol.stow])
			await _wait(2.0)
			s.magazine = 15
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
	h.hit({"collider": z, "part": Wounds.HEAD, "damage": 100.0, "position": z.part_position(Wounds.HEAD), "velocity": Vector3.FORWARD})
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
		var rounds := 10
		var shots := 0
		var log_ := PackedStringArray()
		var last := 0
		var t := 0.0
		var lowest := 1.0
		while not p.health.is_dead() and w.wave < 25 and t < 2100.0:
			await get_tree().process_frame
			var d := get_process_delta_time()
			t += d
			lowest = minf(lowest, p.health.share())
			if w.wave != last:
				log_.append("%d:%.0f%%" % [last, lowest * 100.0])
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
			var pistol := gap < 14.0
			var chance: float = lerpf(skill[1], skill[1] * 0.35, clampf(gap / 350.0, 0.0, 1.0))
			if goal.type == "runner" and not goal.wounds.crawling:
				chance *= 0.65
			if goal.wounds.crawling:
				chance *= 0.75
			if pistol:
				chance = skill[1]
			shots += 1
			rounds -= 0 if pistol else 1
			reload = 0.38 if pistol else skill[3]
			if rounds <= 0:
				rounds = 10
				reload = 3.2
			if randf() < chance:
				var part := Wounds.HEAD if randf() < skill[2] else ([Wounds.TORSO, Wounds.TORSO, Wounds.ARM_L, Wounds.LEG_R].pick_random() as int)
				if goal.wounds.has(part):
					h.hit({"collider": goal, "part": part, "damage": 26.0 if pistol else 100.0, "position": goal.part_position(part), "velocity": Vector3.FORWARD, "distance": gap})
		print("%s: %s wave %d after %.0f min, score %s, lowest health per wave %s" % [skill[0], "died in" if p.health.is_dead() else "ALIVE at", w.wave, t / 60.0, Score.grouped(w.score.points), " ".join(log_)])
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
	for v: Array in [["hill_n", -0.12, -0.10], ["hill_e", -1.35, -0.12]]:
		p.yaw = v[1]
		p.pitch = v[2]
		await _frames(50)
		await _save(folder, v[0])
	for v: Array in [["near_a", 125, 6.5, 14], ["near_b", 168, 7.5, 14], ["near_c", 222, -3.0, 16], ["near_d", 246, 8.0, -14]]:
		var at := road[v[1]]
		var goal := road[v[1] + v[3]]
		var side := (goal - at).normalized().cross(Vector3.UP)
		var from := at + side * float(v[2])
		p.place(Vector3(from.x, Ground.height(from.x, from.z) + 0.4, from.z), 0.0)
		await _frames(20)
		_look_at(goal + Vector3.UP * 0.7)
		await _frames(40)
		await _save(folder, v[0])
	p.place(game.spawn, 0.0)
	for v: Array in [["scope_a", 95, 2], ["scope_b", 130, 1], ["scope_c", 60, 3]]:
		game.horde.clear_all()
		for i in 5:
			var q := road[v[1]] + Vector3(randf_range(-7, 7), 0, randf_range(-7, 7))
			if not game.horde.paths.blocked(q.x, q.z):
				game.horde.spawn(q, game.horde.types[i % 3])
		game.rifle.zoom_index = v[2]
		game.rifle.aim_override = true
		for f in 70:
			_look_at(road[v[1]] + Vector3.UP * 0.8)
			await get_tree().process_frame
		await _save(folder, v[0])
	Sfx.quit_game()
