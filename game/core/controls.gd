extends Node
## Builds the input map from data/controls.cfg. Files inside the finished app cannot be edited, so players get
## their own copy next to the saved settings; whatever it says wins, and a mistake in it falls back to the default.

const PLAYER_FILE := "user://controls.cfg"


func _ready() -> void:
	var own := ConfigFile.new()
	if not FileAccess.file_exists(PLAYER_FILE):
		var copy := FileAccess.open(PLAYER_FILE, FileAccess.WRITE)
		if copy:
			copy.store_string(FileAccess.get_file_as_string("res://data/controls.cfg"))
			copy.close()
	elif own.load(PLAYER_FILE) != OK:
		push_warning("controls.cfg has a typing mistake and is ignored")
	for section in Data.controls.get_sections():
		for action in Data.controls.get_section_keys(section):
			InputMap.add_action(action)
			var standard: Array = Data.controls.get_value(section, action)
			for binding: String in Bindings.chosen(own.get_value(section, action, standard), standard):
				InputMap.action_add_event(action, Bindings.make_event(binding))
