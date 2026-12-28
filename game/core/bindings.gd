class_name Bindings
extends RefCounted
## Turns names like "W" or "MouseLeft" from a controls file into input events. No game access.

const MOUSE := {"MouseLeft": MOUSE_BUTTON_LEFT, "MouseRight": MOUSE_BUTTON_RIGHT, "MouseMiddle": MOUSE_BUTTON_MIDDLE,
	"WheelUp": MOUSE_BUTTON_WHEEL_UP, "WheelDown": MOUSE_BUTTON_WHEEL_DOWN}


## The player's bindings if every one of them is a real key or button, otherwise the standard ones.
static func chosen(own: Variant, standard: Array) -> Array:
	if not own is Array or own.is_empty():
		return standard
	for b: Variant in own:
		if not b is String or not (MOUSE.has(b) or OS.find_keycode_from_string(b) != KEY_NONE):
			return standard
	return own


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
