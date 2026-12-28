extends Node
## Builds the input map from data/controls.cfg.

const MOUSE := {"MouseLeft": MOUSE_BUTTON_LEFT, "MouseRight": MOUSE_BUTTON_RIGHT, "MouseMiddle": MOUSE_BUTTON_MIDDLE,
	"WheelUp": MOUSE_BUTTON_WHEEL_UP, "WheelDown": MOUSE_BUTTON_WHEEL_DOWN}


func _ready() -> void:
	for section in Data.controls.get_sections():
		for action in Data.controls.get_section_keys(section):
			InputMap.add_action(action)
			for binding: String in Data.controls.get_value(section, action):
				InputMap.action_add_event(action, make_event(binding))


static func make_event(binding: String) -> InputEvent:
	if MOUSE.has(binding):
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE[binding]
		return button
	var key := InputEventKey.new()
	key.physical_keycode = OS.find_keycode_from_string(binding)
	if key.physical_keycode == KEY_NONE:
		push_error("Unknown key '%s' in data/controls.cfg" % binding)
	return key
