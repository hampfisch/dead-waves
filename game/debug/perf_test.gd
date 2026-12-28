class_name PerfTest
extends Node
## Plays the game by itself and records frame times.
## Menu: "Run 20-minute speed test". Command line, after "--":
##   --bench=SECONDS   uncapped timing, prints a summary, quits
##   --shots=FOLDER    saves a set of screenshots, quits

var game: Game
var running := false
var scripted := false
var _seconds := 0.0
var _t := 0.0
var _quit := false
var _minute: PackedFloat32Array = []
var _all: Array[Dictionary] = []
var _gpu := 0.0
var _cpu := 0.0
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
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	game.restart()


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
	if _t > 1.0:
		_minute.append(delta * 1000.0)
		_gpu += gpu
		_cpu += RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu()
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
		"gpu": _gpu / n, "cpu": _cpu / n, "mb": Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		"vram": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0})
	_minute.clear()
	_gpu = 0.0
	_cpu = 0.0


func finish() -> void:
	if not running:
		return
	_close_minute()
	running = false
	game.rifle.aim_override = false
	var lines := PackedStringArray(["Speed test, %s preset, %s, %s" % [Settings.preset, RenderingServer.get_video_adapter_name(), get_window().size]])
	for i in _all.size():
		var a := _all[i]
		lines.append("min %2d: %5.1f fps | 99%% of frames under %.1f ms | worst %.1f ms | frames missing 60 fps: %d | CPU %.2f ms | %d MB + %d MB video" % [
			i + 1, a.fps, a.p99, a.worst, a.late, a.cpu, a.mb, a.vram])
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
	var targets := game.shooting_range.get_children()
	for i in [0, 4, 7]:
		if i < targets.size():
			views.append(["target_%d" % targets[i].distance, targets[i], 0.0, true, [1, 2, 4][views.size() - 4]])
	if targets.size() > 9:
		views.append(["walker", targets[targets.size() - 1], 0.0, true, 2])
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
	var w: RangeTarget = game.shooting_range.moving[0]
	r.zoom_index = 2
	r.aim_override = true
	for f in 90:
		var d: Vector3 = w.global_position + Vector3.UP * 1.0 - p.camera.global_position
		p.yaw = atan2(-d.x, -d.z)
		p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().process_frame
	await _save(folder, "walker_near")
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
	var play: Button = boot.get_node("Layer/Menu").get_child(1)
	await _click(play.get_global_rect().get_center() * get_window().get_screen_transform().get_scale())
	expect.call(game.playing, "Play button starts the game")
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
	await _key(KEY_ESCAPE, 0.05)
	expect.call(get_tree().paused and not game.playing, "Escape pauses")
	await _key(KEY_ESCAPE, 0.05)
	expect.call(game.playing, "Escape resumes")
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
	for w: Vector3 in [Vector3.ZERO, Vector3(6, 0, 0), Vector3(-5, 0, 3)]:
		game.wind.velocity = w
		game.wind.speed = w.length()
		for t: RangeTarget in game.shooting_range.get_children():
			if t in game.shooting_range.moving:
				continue
			var goal: Vector3 = t.get_node("Plate/Head").global_position
			var look := Basis.looking_at(goal - eye)
			# hold off by the calculated drop and drift, as a player would with the reticle
			for i in 4:
				var d := eye.distance_to(goal)
				var miss := _miss(b.ballistics, eye, look, goal, w)
				look = Basis.looking_at((-look.z * d - miss).normalized())
			hits.clear()
			b.fire(eye, look, 100.0)
			for f in 70:
				await get_tree().physics_frame
				if hits:
					break
			var ok: bool = hits.size() == 1 and hits[0].collider.name == "Head"
			bad += 0 if ok else 1
			print("%s  head at %d m, wind %s, flight %.2f s" % ["ok  " if ok else "FAIL", t.distance, w, hits[0].time if hits else -1.0])
	game.wind.frozen = false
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
