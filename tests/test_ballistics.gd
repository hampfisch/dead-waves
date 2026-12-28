extends TestCase

var b := Ballistics.new(cfg("rifle"))


func test_zero_lands_on_crosshair() -> void:
	near(b.solve(b.zero_distance).offset.y, 0.0, 0.002, "height at zero distance")


func test_drop_matters_at_game_distances() -> void:
	var previous := 0.01
	for d in [150.0, 200.0, 300.0, 400.0, 450.0]:
		var drop: float = b.solve(d).offset.y
		check(drop < previous, "drop must grow with distance (%d m)" % d)
		previous = drop
	check(b.solve(300.0).offset.y < -0.3, "a 300 m headshot must need holdover")
	check(b.solve(450.0).offset.y < -1.0, "450 m drop must be over 1 m")
	check(b.solve(450.0).offset.y > -5.0, "450 m drop must stay on the reticle")


func test_wind_pushes_the_right_way() -> void:
	var right: float = b.solve(400.0, Vector3(5, 0, 0)).offset.x
	var left: float = b.solve(400.0, Vector3(-5, 0, 0)).offset.x
	check(right > 0.23, "5 m/s crosswind must miss a body centre at 400 m, got %.2f" % right)
	near(right, -left, 0.001, "wind is symmetric")
	check(absf(b.solve(400.0, Vector3(0, 0, 5)).offset.x) < 0.001, "headwind causes no side drift")


func test_travel_time_and_drag() -> void:
	var hit := b.solve(450.0)
	check(hit.time > 450.0 / b.muzzle_velocity, "drag slows the bullet")
	check(hit.time > 0.5 and hit.time < 1.2, "450 m flight time is %.2f s" % hit.time)
	check(hit.speed < b.muzzle_velocity * 0.9, "speed drops with distance")


func test_vacuum_matches_textbook() -> void:
	var c := cfg("rifle")
	c.set_value("ballistics", "drag", 0.0)
	c.set_value("ballistics", "gravity_multiplier", 1.0)
	var v := Ballistics.new(c)
	var hit := v.solve(400.0, Vector3.ZERO, 0.0)
	var t := 400.0 / v.muzzle_velocity
	near(hit.offset.y, -0.5 * Ballistics.GRAVITY * t * t, 0.002, "vacuum drop")


func test_step_size_does_not_change_result() -> void:
	var c := cfg("rifle")
	c.set_value("ballistics", "step", 0.0005)
	near(b.solve(450.0).offset.y, Ballistics.new(c).solve(450.0).offset.y, 0.005, "coarse vs fine step")


func test_wind_changes_gradually() -> void:
	for s in 5:
		var w := Wind.new(cfg("wind"), s)
		var lowest := 99.0
		var highest := 0.0
		var worst := 0.0
		for i in 6000:
			var before := w.velocity
			w.advance(0.1)
			worst = maxf(worst, before.distance_to(w.velocity) * 10.0)
			lowest = minf(lowest, w.speed)
			highest = maxf(highest, w.speed)
		check(worst < 0.6, "seed %d changes %.2f m/s per second" % [s, worst])
		check(highest - lowest > 1.5, "seed %d barely changes" % s)
