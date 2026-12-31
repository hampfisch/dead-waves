extends TestCase


func test_player_bindings_win_and_mistakes_fall_back() -> void:
	check(Bindings.chosen(["F", "MouseMiddle"], ["E"]) == ["F", "MouseMiddle"], "own keys")
	for wrong: Variant in [["Nonsense"], [], "F", 5, [3]]:
		check(Bindings.chosen(wrong, ["E"]) == ["E"], "falls back from %s" % [wrong])


func test_pressed_keys_get_names_that_read_back() -> void:
	for b in ["W", "Shift", "Space", "F5", "MouseLeft", "WheelUp", "Mouse4", "Up"]:
		var event := Bindings.make_event(b)
		event.pressed = true
		check(Bindings.from_event(event) == b, "%s comes back as %s" % [b, Bindings.from_event(event)])
