extends TestCase


func test_player_bindings_win_and_mistakes_fall_back() -> void:
	check(Bindings.chosen(["F", "MouseMiddle"], ["E"]) == ["F", "MouseMiddle"], "own keys")
	for wrong: Variant in [["Nonsense"], [], "F", 5, [3]]:
		check(Bindings.chosen(wrong, ["E"]) == ["E"], "falls back from %s" % [wrong])
