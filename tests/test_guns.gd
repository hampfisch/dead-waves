extends TestCase


func _spin(s: GunState, seconds: float) -> void:
	for i in ceili(seconds * 60.0) + 1:
		s.advance(1.0 / 60.0)


func test_starts_with_full_magazine() -> void:
	var s := GunState.new(cfg("rifle"))
	check(s.magazine == 10 and s.reserve == 30, "10 loaded + 30 spare, got %d + %d" % [s.magazine, s.reserve])


func test_bolt_must_cycle_between_shots() -> void:
	var s := GunState.new(cfg("rifle"))
	check(s.fire(), "first shot")
	check(not s.fire(), "cannot fire while working the bolt")
	_spin(s, s.bolt_time)
	check(s.fire(), "second shot after the bolt")


func test_reload_moves_only_what_is_needed() -> void:
	var s := GunState.new(cfg("rifle"))
	check(not s.start_reload(), "full magazine does not reload")
	for i in 3:
		s.fire()
		_spin(s, s.bolt_time)
	check(s.start_reload(), "reload starts")
	check(not s.fire(), "cannot fire while reloading")
	_spin(s, s.reload_time)
	check(s.magazine == 10 and s.reserve == 27, "got %d + %d" % [s.magazine, s.reserve])


func test_total_rounds_are_limited() -> void:
	var s := GunState.new(cfg("rifle"))
	var shots := 0
	for i in 100:
		if s.fire():
			shots += 1
			_spin(s, s.bolt_time)
		elif s.start_reload():
			_spin(s, s.reload_time)
	check(shots == 40, "fired %d rounds" % shots)
	s.add_ammo(4)
	s.start_reload()
	_spin(s, s.reload_time)
	check(s.magazine == 4 and s.reserve == 0, "partial magazine from scavenged rounds")


func test_pistol_never_runs_dry() -> void:
	var s := GunState.new(cfg("pistol"))
	var shots := 0
	for i in 400:
		if s.fire():
			shots += 1
			_spin(s, s.bolt_time)
		elif s.start_reload():
			_spin(s, s.reload_time)
	check(shots > 300 and s.unlimited, "fired %d rounds" % shots)


func test_switching_guns_cancels_a_reload() -> void:
	var s := GunState.new(cfg("rifle"))
	s.fire()
	_spin(s, s.bolt_time)
	s.start_reload()
	_spin(s, 1.0)
	s.interrupt()
	check(s.magazine == 9 and s.reserve == 30 and s.can_fire(), "got %d + %d" % [s.magazine, s.reserve])
