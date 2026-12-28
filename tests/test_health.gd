extends TestCase


func test_heals_only_after_a_quiet_spell() -> void:
	var h := Health.new(cfg("player"))
	h.hurt(50.0)
	h.advance(4.9)
	near(h.value, 50.0, 0.001, "no healing yet")
	h.advance(0.2)
	check(h.value > 50.0, "healing after five seconds")
	h.hurt(10.0)
	var v := h.value
	h.advance(1.0)
	near(h.value, v, 0.001, "a new hit restarts the wait")
	for i in 600:
		h.advance(1.0 / 60.0)
	near(h.value, h.maximum, 0.001, "never above full")


func test_death_is_reported_once_and_is_final() -> void:
	var h := Health.new(cfg("player"))
	check(not h.hurt(60.0), "alive")
	check(h.hurt(60.0), "fatal hit")
	check(not h.hurt(60.0), "not reported again")
	h.advance(60.0)
	check(h.is_dead(), "the dead do not heal")


func test_god_mode() -> void:
	var h := Health.new(cfg("player"))
	h.god = true
	check(not h.hurt(1e6) and h.value == h.maximum, "nothing hurts")
