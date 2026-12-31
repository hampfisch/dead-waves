extends TestCase


func test_falls_and_is_out_after_a_while() -> void:
	var d := Downed.new(cfg("player"))
	check(not d.advance(99.0, false) and d.state == Downed.UP, "time does nothing to somebody on their feet")
	d.fall()
	var most := d.left
	check(most > 10.0, "there is time to help")
	d.advance(most - 1.0, false)
	check(d.state == Downed.DOWN, "still waiting")
	d.advance(20.0, true)
	check(d.state == Downed.DOWN and is_equal_approx(d.left, 1.0), "nobody runs out of time while being helped")
	check(d.advance(1.5, false) and d.state == Downed.OUT, "too late")
	d.fall()
	check(d.state == Downed.OUT, "nobody falls twice")
	d.rise()
	d.fall()
	check(is_equal_approx(d.left, most), "the whole time again")


func test_helping_must_not_be_broken_off() -> void:
	var d := Downed.new(cfg("player"))
	var need: float = cfg("player").get_value("together", "help_seconds")
	check(not d.lift(need * 0.9, true), "not yet")
	d.lift(0.01, false)
	check(not d.lift(need * 0.9, true), "from the start again")
	check(d.lift(need * 0.2, true) and d.help == 0.0, "up")
	d.fall()
	check(not d.lift(need * 2.0, true), "whoever is down helps nobody")
