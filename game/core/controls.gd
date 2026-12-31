extends Node
## Builds the input map from data/controls.cfg. Files inside the finished app cannot be edited, so players get
## their own copy next to the saved settings; whatever it says wins, and a mistake in it falls back to the default.
## The menu's Controls page writes to the same file.

## Names for the menu, in the order shown there.
const NAMES := {"move_forward": "Walk forward", "move_back": "Walk back", "move_left": "Walk left", "move_right": "Walk right", "sprint": "Sprint", "jump": "Jump",
	"crouch": "Crouch", "prone": "Lie down", "fire": "Fire", "aim": "Aim", "reload": "Reload", "hold_breath": "Hold breath (scope)", "zoom_in": "Zoom in (scope)", "zoom_out": "Zoom out (scope)",
	"weapon_1": "Gun 1", "weapon_2": "Gun 2", "weapon_3": "Gun 3", "next_weapon": "Next gun", "previous_weapon": "Previous gun",
	"interact": "Use, buy, pick up", "buy_ammo": "Buy ammo", "buy_lamp": "Buy a gas lamp", "pause": "Pause menu", "god_menu": "God mode menu"}
const SCOPED := ["hold_breath", "zoom_in", "zoom_out"]  ## only work while looking through a scope, so they may
const ON_FOOT := ["sprint", "next_weapon", "previous_weapon"]  ## share a key with these

signal changed

var _file := "user://controls.cfg"
var _own := ConfigFile.new()


func _ready() -> void:
	if "--window" in OS.get_cmdline_user_args():  # a test run: never the player's own keys
		_file = "user://test_controls.cfg"
		DirAccess.remove_absolute(ProjectSettings.globalize_path(_file))
	if not FileAccess.file_exists(_file):
		var copy := FileAccess.open(_file, FileAccess.WRITE)
		if copy:
			copy.store_string(FileAccess.get_file_as_string("res://data/controls.cfg"))
			copy.close()
	elif _own.load(_file) != OK:
		push_warning("controls.cfg has a typing mistake and is ignored")
	for section in Data.controls.get_sections():
		for action in Data.controls.get_section_keys(section):
			InputMap.add_action(action)
			_apply(section, action)


func _apply(section: String, action: String) -> void:
	InputMap.action_erase_events(action)
	var standard: Array = Data.controls.get_value(section, action)
	for binding: String in Bindings.chosen(_own.get_value(section, action, standard), standard):
		InputMap.action_add_event(action, Bindings.make_event(binding))


func bound(action: String) -> Array:
	var standard: Array = Data.controls.get_value("controls", action)
	return Bindings.chosen(_own.get_value("controls", action, standard), standard)


## The key to press, as words for the screen.
func key(action: String) -> String:
	return Bindings.words(bound(action)[0])


func rebind(action: String, binding: String) -> void:
	_own.set_value("controls", action, [binding])
	_save()
	_apply("controls", action)
	changed.emit()


func reset_all() -> void:
	for action: String in NAMES:
		if _own.has_section_key("controls", action):
			_own.erase_section_key("controls", action)
		_apply("controls", action)
	_save()
	changed.emit()


func _save() -> void:
	if _own.save(_file) != OK:
		push_warning("could not save controls.cfg")


## Other actions on the same key that would get in the way.
func clashes(action: String) -> PackedStringArray:
	var out := PackedStringArray()
	for other: String in NAMES:
		if other == action or (action in SCOPED and other in ON_FOOT) or (other in SCOPED and action in ON_FOOT):
			continue
		for b: String in bound(action):
			if b in bound(other):
				out.append(NAMES[other])
				break
	return out
