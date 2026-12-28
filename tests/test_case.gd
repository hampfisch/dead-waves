class_name TestCase
extends RefCounted

var failures: PackedStringArray = []
var checks := 0


func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures.append(message)


func near(a: float, b: float, tolerance: float, message: String) -> void:
	check(absf(a - b) <= tolerance, "%s: got %.4f, wanted %.4f" % [message, a, b])


func cfg(file: String) -> ConfigFile:
	var c := ConfigFile.new()
	c.load("res://data/%s.cfg" % file)
	return c
