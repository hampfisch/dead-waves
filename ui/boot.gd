extends Node
## Loading screen, title and pause menu. The level is loaded once and kept for the whole run.

const LEVEL := "res://world/level.tscn"

var game: Game
var perf: PerfTest
var _started := false
var _died := false
var _heading: Label
var _play_button: Button
var _results := Label.new()
var _scroll := ScrollContainer.new()
var _settings := VBoxContainer.new()
var _keys_page := KeysPage.new()
var _god_page := GodPage.new()
var _together := TogetherPage.new()
var _god_from_play := false

@onready var _view: SubViewport = $View
var _t0 := Time.get_ticks_msec()

@onready var _menu: VBoxContainer = $Layer/Menu
@onready var _back: ColorRect = $Layer/Back
var _loading := LoadingScreen.new()


func _ready() -> void:
	get_tree().auto_accept_quit = false
	if Game.is_test():  # leave the real mouse and keyboard to whoever is using this Mac
		get_window().mouse_passthrough = true
		get_window().unfocusable = true
	$Picture.texture = _view.get_texture()
	get_window().size_changed.connect(_fit)
	Settings.changed.connect(_fit)
	_fit()
	_build_menu()
	$Layer.add_child(_loading)
	await get_tree().process_frame
	await get_tree().process_frame
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--loadshots="):
			_picture_loading(arg.get_slice("=", 1))
	var kept := await _load_files()
	var scene: PackedScene = ResourceLoader.load_threaded_get(LEVEL)
	_loading.now("The desert, stone by stone", 0.56)
	var version: String = ProjectSettings.get_setting("application/config/version")
	if not _loading._was_here(version):
		_loading.first_start()
	await get_tree().process_frame
	await get_tree().process_frame
	game = scene.instantiate()
	game.hud = preload("res://ui/hud.tscn").instantiate()
	# this menu runs while the game is paused, and everything under it would too unless told otherwise
	game.process_mode = Node.PROCESS_MODE_PAUSABLE
	game.hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(game.hud)
	_view.add_child(game)
	game.player_died.connect(_on_died)
	await game.warm_up(func(p: float, what: String) -> void: _loading.now(what, 0.65 + p * 0.35))
	kept.clear()
	var seen := FileAccess.open(LoadingScreen.SEEN, FileAccess.WRITE)
	if seen:
		seen.store_string(version)
		seen.close()
	if _loading._shown < 0.0:
		_loading._turn(0, true)
	print("LOADED in %.1f s" % ((Time.get_ticks_msec() - _t0) / 1000.0))
	if not Game.is_test():
		_loading.ready_to_go()
		await _loading.go
	_loading.queue_free()
	perf = PerfTest.new()
	perf.game = game
	add_child(perf)
	if perf.run_from_command_line():
		_back.visible = false
		return
	_god_page.visible = false
	_god_page.theme = _menu.theme
	$Layer.add_child(_god_page)
	_god_page.setup(game)
	_god_page.closed.connect(_close_god)
	_god_page.start.connect(func() -> void:
		_god_page.visible = false
		_play())
	Coop.began.connect(func() -> void:
		_together.visible = false
		_play())
	Coop.ended.connect(func(words: String) -> void:
		_started = false
		_died = false
		_show_menu(true)
		if words:
			_open_together())
	Coop.all_down.connect(_on_died)
	_show_menu(true)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--coop="):
			perf.scripted = true
			perf.wants_death = true
			var t: CoopTest = CoopShareTest.new() if "share" in arg.get_slice("=", 1) else CoopTest.new()
			t.game = game
			add_child(t)
			t.start(self, arg.get_slice("=", 1), arg.get_slice("=", 2) if arg.count("=") > 1 else "")
		if arg.begins_with("--newtest="):
			perf.newtest(self, arg.get_slice("=", 1))
		if arg.begins_with("--godtest="):
			perf.godtest(self, arg.get_slice("=", 1))
	if "--playtest" in OS.get_cmdline_user_args():
		perf.playtest(self)


## Everything a scene is made of, the smallest parts first.
func _needs(path: String, files: PackedStringArray) -> void:
	for d in ResourceLoader.get_dependencies(path):
		var part := d.get_slice("::", 2) if d.contains("::") else d
		if ResourceLoader.exists(part) and part not in files and part.get_extension() != "gd":
			_needs(part, files)
	if path not in files:
		files.append(path)


## For --loadshots: a picture of the loading screen every second, and the longest it ever stood still.
func _picture_loading(folder: String) -> void:
	DirAccess.make_dir_recursive_absolute(folder)
	_loading._tell({"cmd": "film", "folder": folder})
	var last := Time.get_ticks_msec()
	var longest := 0
	var next := last
	var n := 0
	while is_instance_valid(_loading) and not _loading.is_queued_for_deletion():
		await get_tree().process_frame
		var t := Time.get_ticks_msec()
		if t - last > 250:
			print("STILL for %d ms after: %s" % [t - last, _loading._names[0] if is_instance_valid(_loading) else ""])
		longest = maxi(longest, t - last)
		if t > next:
			next = t + 1000
			get_window().get_texture().get_image().save_jpg("%s/%02d.jpg" % [folder, n], 0.9) if n % 5 == 0 else null
			n += 1
		last = Time.get_ticks_msec()
	print("LONGEST STANDSTILL %d ms" % longest)


## Loads every model and sound by itself, four at a time, so the screen can name what is really being read.
func _load_files() -> Array[Resource]:
	var files: PackedStringArray = []
	for folder: String in ["models/guns", "models/zombies", "models/building", "models/tank", "models/lamp", "models/hands", "models/soldier", "sounds"]:
		for f in ResourceLoader.list_directory("res://assets/%s/" % folder):
			if f.get_extension() in ["glb", "wav", "ogg"] and not f.contains("_hands") and not f.contains("standin"):
				files.append("res://assets/%s/%s" % [folder, f])
	_needs(LEVEL, files)
	var kept: Array[Resource] = []
	var busy: PackedStringArray = []
	var next := 0
	while next < files.size() or busy:
		# whatever needs other files waits for them: asked for side by side, both would sometimes read the same one
		while busy.size() < 4 and next < files.size() and not (busy and (files[next] == LEVEL or files[next].ends_with("scn") or busy[0].ends_with("scn"))):
			if ResourceLoader.load_threaded_request(files[next]) == OK:
				busy.append(files[next])
			next += 1
		for f in busy.duplicate():
			var state := ResourceLoader.load_threaded_get_status(f)
			if state != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				busy.remove_at(busy.find(f))
				if state == ResourceLoader.THREAD_LOAD_LOADED and f != LEVEL:
					kept.append(ResourceLoader.load_threaded_get(f))
		if busy:
			_loading.now("The desert, stone by stone" if busy[0] == LEVEL else LoadingScreen.words(busy[0]), 0.55 * float(next - busy.size()) / files.size())
		await get_tree().process_frame
	return kept


## The 3D picture has its own size, capped by the preset; text and reticle stay at full sharpness.
func _fit() -> void:
	var s := get_window().size
	var lines := mini(s.y, Settings.graphics("output_lines"))
	_view.size = Vector2i(roundi(lines * float(s.x) / s.y / 2.0) * 2, lines / 2 * 2)


func _unhandled_input(event: InputEvent) -> void:
	_view.push_input(event, true)


func _build_menu() -> void:
	var title := Label.new()
	title.name = "Heading"
	title.text = ProjectSettings.get_setting("application/config/name")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 84)
	title.add_theme_color_override("font_color", Color(0.80, 0.07, 0.05))
	_heading = title
	_menu.add_child(title)
	_results.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results.name = "Results"
	_menu.add_child(_results)
	_play_button = _button("Play", _play)
	_button("Restart", func() -> void:
		if Coop.on() or (Coop.role == Coop.HOST and Coop.friends):  # also when a friend has come back
			Coop.begin()
			return
		game.restart()
		_play())
	_button("Play together", _open_together)
	_button("Leave the game", Coop.stop)
	_button("Controls", _open_keys)
	_button("God mode", _open_god.bind(false))
	_scroll.name = "Settings"  # only this part scrolls, so Quit stays in reach however small the window is
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings.add_theme_constant_override("separation", 12)
	_scroll.add_child(_settings)
	_menu.add_child(_scroll)
	_slider("Mouse sensitivity", 0.1, 4.0, "sensitivity")
	_slider("Scoped sensitivity", 0.1, 4.0, "scoped_sensitivity")
	_slider("Volume", 0.0, 1.0, "volume")
	var quality := OptionButton.new()
	for p: String in Settings.PRESETS:
		quality.add_item("Graphics: " + p.capitalize())
	quality.select(Settings.PRESETS.find(Settings.preset))
	quality.item_selected.connect(func(i: int) -> void:
		Settings.preset = Settings.PRESETS[i]
		Settings.apply())
	_settings.add_child(quality)
	var full := CheckButton.new()
	full.text = "Fullscreen"
	full.button_pressed = Settings.fullscreen
	full.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply())
	_settings.add_child(full)
	var test := _button("Run 20-minute speed test", func() -> void:
		_hide_menu()
		perf.start(1200.0, false))
	test.reparent(_settings)
	_button("Quit", func() -> void: Sfx.quit_game())
	var credits := Label.new()  # the licence of the people asks for this notice in every copy
	credits.name = "Credits"
	credits.text = "Zombie bodies and movements made from Microsoft Rocketbox, © 2020 Microsoft, MIT licence."
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_font_size_override("font_size", 15)
	credits.modulate.a = 0.6
	_menu.add_child(credits)
	_keys_page.visible = false
	_keys_page.theme = _menu.theme
	$Layer.add_child(_keys_page)
	_together.visible = false
	_together.theme = _menu.theme
	_together.closed.connect(func() -> void:
		_together.visible = false
		_menu.visible = true)
	$Layer.add_child(_together)
	_keys_page.closed.connect(_close_keys)
	$Layer.get_viewport().size_changed.connect(_fit_menu, CONNECT_DEFERRED)


## The settings get the room that is left between the title and Quit, and scroll if they need more.
func _fit_menu() -> void:
	if not _menu.visible:
		return
	var others := 0.0
	var gap := float(_menu.get_theme_constant("separation"))
	for item: Control in _menu.get_children():
		if item.visible and item != _scroll:
			others += item.get_combined_minimum_size().y + gap
	var need := _settings.get_combined_minimum_size().y
	_scroll.custom_minimum_size.y = clampf(_menu.get_viewport_rect().size.y - 48.0 - others, 70.0, need)


func _open_god(from_play: bool) -> void:
	_god_from_play = from_play
	_menu.visible = false
	_back.visible = true
	_back.color.a = 0.86
	game.set_playing(false)
	get_tree().paused = true
	_god_page.open()


func _close_god() -> void:
	_god_page.visible = false
	if _god_from_play:
		_play()
	else:
		_show_menu(not _started)


func _open_together() -> void:
	_menu.visible = false
	_together.visible = true


func _open_keys() -> void:
	_menu.visible = false
	_keys_page.open()


func _close_keys() -> void:
	_keys_page.visible = false
	_menu.visible = true


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text
	b.pressed.connect(action)
	_menu.add_child(b)
	return b


func _slider(text: String, lo: float, hi: float, key: String) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = text
	label.custom_minimum_size.x = 210
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = 0.01
	s.value = Settings.get(key)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(v: float) -> void:
		Settings.set(key, v)
		Settings.apply())
	row.add_child(label)
	row.add_child(s)
	_settings.add_child(row)


func _show_menu(title: bool) -> void:
	_menu.visible = true
	_back.visible = true
	_heading.text = "You died" if _died else ProjectSettings.get_setting("application/config/name")
	for item in _menu.get_children():  # settings can wait until the next pause
		item.visible = not _died or item.name in ["Heading", "Restart", "God mode", "Quit"]
	_play_button.text = "Resume" if _started and not _died else "Play"
	(_menu.get_node("Restart") as Button).visible = _started and not Coop.is_guest()
	(_menu.get_node("Play together") as Button).visible = not _started and not _died
	(_menu.get_node("Leave the game") as Button).visible = Coop.role != Coop.ALONE and _started
	(_menu.get_node("God mode") as Button).visible = not Coop.on()  # it changes the zombies of one player only
	_show_results()
	_back.color.a = 0.45 if not title else 0.35
	_keys_page.visible = false
	_scroll.scroll_vertical = 0
	_fit_menu.call_deferred()
	game.set_playing(false)
	get_tree().paused = not title and not Coop.on()  # nobody can stop the time for a friend


func _show_results() -> void:
	var s := game.waves.score
	var best := "Best score  %s      Highest wave  %d" % [Score.grouped(s.best_points), s.best_wave]
	_results.visible = _died or s.best_wave > 0
	if _died:
		_results.text = "Wave  %d%s\nScore  %s%s\nKills  %d      Headshots  %d      Longest  %d m\n\n%s\n" % [game.waves.wave, "   new best" if s.new_best_wave else "",
			Score.grouped(s.points), "   new best" if s.new_best_points else "", s.kills, s.headshots, roundi(s.longest), best]
		if Coop.is_guest():
			_results.text += "\nThe host can start again.\n"
	else:
		_results.text = best


func _hide_menu() -> void:
	_menu.visible = false
	_keys_page.visible = false
	_back.visible = false
	get_tree().paused = false


## Let the fall play out, then offer a restart. The level stays loaded.
func _on_died() -> void:
	if perf.running or (perf.scripted and not perf.wants_death):
		return
	if Coop.on() and not Coop.over:  # the friend fights on
		return
	_died = true
	await get_tree().create_timer(1.8).timeout
	if _died:
		_show_menu(false)
		get_tree().paused = false


func _play() -> void:
	_started = true
	_died = false
	_hide_menu()
	game.set_playing(true)


func _input(event: InputEvent) -> void:
	if _keys_page.visible:
		if _keys_page.take(event):
			get_viewport().set_input_as_handled()
		return
	if _together.visible:
		return
	if _god_page.visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("god_menu"):
			_close_god()
			get_viewport().set_input_as_handled()
		return
	if game and event.is_action_pressed("god_menu") and not Coop.on() and not (perf and perf.running) and _god_page.cheats and (_menu.visible or game.playing):
		_open_god(not _menu.visible)
		get_viewport().set_input_as_handled()
		return
	if not game or not event.is_action_pressed("pause"):
		return
	if perf and perf.running:
		perf.finish()
		_show_menu(true)
	elif _died:
		return
	elif _menu.visible and _started:
		_play()
	elif not _menu.visible:
		_show_menu(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		Sfx.quit_game()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT and game and game.playing and not perf.scripted and not Game.is_test():
		_show_menu(false)
