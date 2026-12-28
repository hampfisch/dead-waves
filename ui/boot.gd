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

@onready var _view: SubViewport = $View
var _t0 := Time.get_ticks_msec()

@onready var _menu: VBoxContainer = $Layer/Menu
@onready var _back: ColorRect = $Layer/Back
@onready var _bar: ProgressBar = $Layer/Loading/Bar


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
	ResourceLoader.load_threaded_request(LEVEL)
	var progress := []
	while ResourceLoader.load_threaded_get_status(LEVEL, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_bar.value = progress[0] * 0.6
		await get_tree().process_frame
	var scene: PackedScene = ResourceLoader.load_threaded_get(LEVEL)
	_bar.value = 0.62
	await get_tree().process_frame
	game = scene.instantiate()
	game.hud = preload("res://ui/hud.tscn").instantiate()
	add_child(game.hud)
	_view.add_child(game)
	game.player_died.connect(_on_died)
	await game.warm_up(func(p: float) -> void: _bar.value = 0.65 + p * 0.35)
	print("LOADED in %.1f s" % ((Time.get_ticks_msec() - _t0) / 1000.0))
	$Layer/Loading.visible = false
	perf = PerfTest.new()
	perf.game = game
	add_child(perf)
	if perf.run_from_command_line():
		_back.visible = false
		return
	_show_menu(true)
	if "--playtest" in OS.get_cmdline_user_args():
		perf.playtest(self)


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
	title.add_theme_font_size_override("font_size", 40)
	_heading = title
	_menu.add_child(title)
	_results.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_results.name = "Results"
	_menu.add_child(_results)
	_play_button = _button("Play", _play)
	_button("Restart", func() -> void:
		game.restart()
		_play())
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
	_menu.add_child(quality)
	var full := CheckButton.new()
	full.text = "Fullscreen"
	full.button_pressed = Settings.fullscreen
	full.toggled.connect(func(on: bool) -> void:
		Settings.fullscreen = on
		Settings.apply())
	_menu.add_child(full)
	_button("Run 20-minute speed test", func() -> void:
		_hide_menu()
		perf.start(1200.0, false))
	_button("Quit", func() -> void: Sfx.quit_game())
	var credits := Label.new()  # the licences of these two recordings ask for credit inside the game
	credits.name = "Credits"
	credits.text = "Uzi sound: Beeld en Geluid, CC BY-SA 3.0, edited.   Barrett sound: SoundBible.com, CC BY 3.0, edited."
	credits.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	credits.add_theme_font_size_override("font_size", 12)
	credits.modulate.a = 0.6
	_menu.add_child(credits)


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
	_menu.add_child(row)


func _show_menu(title: bool) -> void:
	_menu.visible = true
	_back.visible = true
	_heading.text = "You died" if _died else ProjectSettings.get_setting("application/config/name")
	for item in _menu.get_children():  # settings can wait until the next pause
		item.visible = not _died or item.name in ["Heading", "Restart", "Quit"]
	_play_button.text = "Resume" if _started and not _died else "Play"
	(_menu.get_node("Restart") as Button).visible = _started
	_show_results()
	_back.color.a = 0.45 if not title else 0.35
	game.set_playing(false)
	get_tree().paused = not title


func _show_results() -> void:
	var s := game.waves.score
	var best := "Best score  %s      Highest wave  %d" % [Score.grouped(s.best_points), s.best_wave]
	_results.visible = _died or s.best_wave > 0
	if _died:
		_results.text = "Wave  %d%s\nScore  %s%s\nKills  %d      Headshots  %d      Longest  %d m\n\n%s\n" % [game.waves.wave, "   new best" if s.new_best_wave else "",
			Score.grouped(s.points), "   new best" if s.new_best_points else "", s.kills, s.headshots, roundi(s.longest), best]
	else:
		_results.text = best


func _hide_menu() -> void:
	_menu.visible = false
	_back.visible = false
	get_tree().paused = false


## Let the fall play out, then offer a restart. The level stays loaded.
func _on_died() -> void:
	if perf.running or (perf.scripted and not perf.wants_death):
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
