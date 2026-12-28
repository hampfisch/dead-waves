extends TestCase

const FILE := "user://test_best.cfg"


func _new() -> Score:
	return Score.new(cfg("score"), FILE)


func test_kill_points() -> void:
	var s := _new()
	check(s.kill("shambler", false, 20.0) == 100, "plain kill")
	check(s.kill("shambler", true, 20.0) == 150, "headshot")
	check(s.kill("shambler", true, 300.0) == 250, "headshot at 300 m")
	check(s.points == 500 and s.kills == 3 and s.headshots == 2 and s.longest == 300.0, "totals")


func test_bests_survive_a_relaunch() -> void:
	DirAccess.remove_absolute(FILE)
	var s := _new()
	s.kill("shambler", true, 300.0)
	s.record(4)
	check(s.new_best_points and s.new_best_wave, "first run sets both")
	var next := _new()
	check(next.best_points == 250 and next.best_wave == 4, "read back %d, wave %d" % [next.best_points, next.best_wave])
	next.kill("shambler", false, 10.0)
	next.record(6)
	check(next.best_points == 250 and next.best_wave == 6 and not next.new_best_points and next.new_best_wave, "each record stands alone")
	next.reset()
	next.record(2)
	check(_new().best_wave == 6, "a worse run changes nothing")
	DirAccess.remove_absolute(FILE)


func test_number_format() -> void:
	check(Score.grouped(950) == "950" and Score.grouped(12450) == "12,450" and Score.grouped(1234567) == "1,234,567", "thousands")
