class_name Bindings
extends RefCounted
## Turns names like "W" or "MouseLeft" from a controls file into input events. No game access.

const MOUSE := {"MouseLeft": MOUSE_BUTTON_LEFT, "MouseRight": MOUSE_BUTTON_RIGHT, "MouseMiddle": MOUSE_BUTTON_MIDDLE,
	"WheelUp": MOUSE_BUTTON_WHEEL_UP, "WheelDown": MOUSE_BUTTON_WHEEL_DOWN,
	"Mouse4": MOUSE_BUTTON_XBUTTON1, "Mouse5": MOUSE_BUTTON_XBUTTON2}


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


## The name of a pressed key or button, or "" for anything a controls file cannot name.
static func from_event(event: InputEvent) -> String:
	if event is InputEventMouseButton and event.pressed:
		var found: Variant = MOUSE.find_key(event.button_index)
		return found if found else ""
	if event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.physical_keycode if event.physical_keycode else event.keycode
		var text := OS.get_keycode_string(code)
		return text if text and OS.find_keycode_from_string(text) == code else ""
	return ""


static func words(binding: String) -> String:
	return {"MouseLeft": "Left mouse", "MouseRight": "Right mouse", "MouseMiddle": "Middle mouse", "WheelUp": "Wheel up", "WheelDown": "Wheel down", "Mouse4": "Mouse 4", "Mouse5": "Mouse 5", "Escape": "Esc"}.get(binding, binding)
