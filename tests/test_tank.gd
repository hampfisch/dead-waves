extends TestCase


func _drive(d: TankDrive, seconds: float, throttle: float, steer := 0.0, brake := false, climb := 0.0, road := true) -> void:
	for i in roundi(seconds * 60.0):
		d.advance(1.0 / 60.0, throttle, steer, brake, climb, road)


func test_tank_reaches_road_speed_and_no_more() -> void:
	var d := TankDrive.new(cfg("tank"))
	_drive(d, 2.0, 1.0)
	check(d.speed > 2.0 and d.speed < 8.0, "it is heavy: %.1f m/s after 2 s" % d.speed)
	_drive(d, 20.0, 1.0)
	check(absf(d.speed - 11.6) < 0.2, "26 mph, got %.1f m/s" % d.speed)
	_drive(d, 8.0, 1.0, 0.0, false, 0.0, false)
	check(absf(d.speed - 8.0) < 0.2, "slower on sand, got %.1f" % d.speed)


func test_tank_brakes_and_reverses() -> void:
	var d := TankDrive.new(cfg("tank"))
	_drive(d, 10.0, 1.0)
	_drive(d, 3.0, 0.0, 0.0, true)
	check(d.speed == 0.0, "stopped, %.2f" % d.speed)
	_drive(d, 6.0, -1.0)
	check(absf(d.speed + 3.2) < 0.1, "reverse %.2f" % d.speed)


func test_tracks_run_at_different_speeds_in_a_turn() -> void:
	var d := TankDrive.new(cfg("tank"))
	_drive(d, 8.0, 0.5, 1.0)
	check(d.turn > 0.0 and d.left_track() < d.right_track(), "left turn: left %.2f right %.2f" % [d.left_track(), d.right_track()])
	var s := TankDrive.new(cfg("tank"))
	_drive(s, 2.0, 0.0, -1.0)
	check(s.turn < -0.3 and absf(s.right_track()) < 0.12 and s.left_track() > 0.5, "on the spot the inner track is locked: left %.2f right %.2f" % [s.left_track(), s.right_track()])


func test_tank_cannot_climb_a_wall() -> void:
	var d := TankDrive.new(cfg("tank"))
	_drive(d, 10.0, 1.0, 0.0, false, sin(deg_to_rad(20.0)), false)
	check(d.speed > 1.0 and d.speed < 5.0, "crawls up 20 degrees at %.1f" % d.speed)
	_drive(d, 10.0, 1.0, 0.0, false, sin(deg_to_rad(33.0)), false)
	check(d.speed < 0.05, "33 degrees is too steep, %.2f" % d.speed)


func test_twenty_shells_that_take_time() -> void:
	var d := TankDrive.new(cfg("tank"))
	var shots := 0
	for i in 60 * 120:
		d.advance(1.0 / 60.0, 0.0, 0.0, false, 0.0, true)
		if d.fire():
			shots += 1
	check(shots == 20, "20 shells in two minutes, got %d" % shots)
	_drive(d, 30.0, 0.0, 0.0, false, 0.0, true)
	check(d.shells == 0 and not d.fire(), "then it is empty")
	d.restock()
	check(d.shells == 20 and d.fire(), "max ammo fills it")


func test_blast_fades_with_distance() -> void:
	var d := TankDrive.new(cfg("tank"))
	check(d.blast_damage(4.9) > 1000.0, "nobody survives close by")
	check(d.blast_damage(6.0) > d.blast_damage(9.0) and d.blast_damage(9.0) > 0.0, "less farther out")
	check(d.blast_damage(11.5) == 0.0, "nothing beyond the edge")
