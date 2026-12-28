extends SceneTree
## Runs every test_* method in tests/test_*.gd.
## godot --headless --path . -s tests/run_tests.gd [-- only=ballistics]

func _init() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		only = arg.trim_prefix("only=")
	var passed := 0
	var failed := 0
	for file in DirAccess.get_files_at("res://tests"):
		if not (file.begins_with("test_") and file.ends_with(".gd") and (only.is_empty() or only in file)):
			continue
		var suite: TestCase = load("res://tests/" + file).new()
		for method in suite.get_method_list():
			if not method.name.begins_with("test_"):
				continue
			suite.failures.clear()
			suite.checks = 0
			suite.call(method.name)
			if suite.checks == 0:
				suite.failures.append("made no checks (script error?)")
			if suite.failures.is_empty():
				passed += 1
				print("  ok    ", method.name)
			else:
				failed += 1
				print("  FAIL  ", method.name, "\n          ", "\n          ".join(suite.failures))
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed or not passed else 0)
