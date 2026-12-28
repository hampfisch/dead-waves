extends Node
## Player preferences, saved between launches in user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const PRESETS := ["low", "medium", "high"]

var sensitivity := 1.0
var scoped_sensitivity := 1.0
var volume := 0.8
var fullscreen := true
var preset := "medium"
var persist := true
var needs_test := false  ## no preset chosen yet on this Mac


func _ready() -> void:
	sensitivity = Data.player.get_value("mouse_defaults", "sensitivity")
	scoped_sensitivity = Data.player.get_value("mouse_defaults", "scoped_sensitivity")
	preset = Data.graphics.get_value("general", "default_preset")
	Engine.max_fps = Data.graphics.get_value("general", "max_fps")
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for key in ["sensitivity", "scoped_sensitivity", "volume", "fullscreen", "preset"]:
			set(key, cfg.get_value("settings", key, get(key)))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--preset="):
			preset = arg.get_slice("=", 1)
			persist = false
		elif arg == "--window":  # use with Godot's own --windowed --resolution WxH
			fullscreen = false
			persist = false
			_force_window.call_deferred()
	if preset not in PRESETS:
		preset = "low"
		needs_test = true
	apply()


func _force_window() -> void:
	for i in 40:
		await get_tree().process_frame
	print("window mode ", get_window().mode, " size ", get_window().size, " usable ", DisplayServer.screen_get_usable_rect(), " scale ", DisplayServer.screen_get_scale())
	get_window().size = Vector2i(2560, 1600)
	await get_tree().process_frame
	print("window now ", get_window().size)


func apply() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	if DisplayServer.get_name() != "headless":
		var mode := Window.MODE_FULLSCREEN if fullscreen else Window.MODE_WINDOWED
		if get_window().mode != mode:
			get_window().mode = mode
	changed.emit()
	if not persist or needs_test:
		return
	var cfg := ConfigFile.new()
	for key in ["sensitivity", "scoped_sensitivity", "volume", "fullscreen", "preset"]:
		cfg.set_value("settings", key, get(key))
	cfg.save(PATH)


func graphics(key: String) -> Variant:
	return Data.graphics.get_value(preset, key)
