extends TestCase


func _plan() -> WavePlan:
	return WavePlan.new(cfg("waves"))


func _rng() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 11
	return r


func test_every_wave_is_bigger_than_the_last() -> void:
	var p := _plan()
	check(p.size(1) == 6, "wave 1 has %d" % p.size(1))
	for w in range(2, 16):
		check(absf(float(p.size(w)) / p.size(w - 1) - 1.5) < 0.08, "wave %d has half as many again: %d after %d" % [w, p.size(w), p.size(w - 1)])
	check(p.size(2) == 9 and p.size(10) == 231, "wave 2 has 9, wave 10 has %d" % p.size(10))
	check(p.size(100) == 2000, "there is a limit")


func test_the_opening_rush_grows() -> void:
	var p := _plan()
	for w in range(1, 16):
		check(p.opening(w) <= p.size(w) and p.opening(w + 1) > p.opening(w), "wave %d opens with %d of %d" % [w, p.opening(w), p.size(w)])
		check(absi(p.opening(w) * 2 - p.size(w)) <= 1, "half of wave %d rushes in" % w)


func test_zombies_get_a_quarter_tougher() -> void:
	var p := _plan()
	check(p.toughness(1) == 1.0 and absf(p.toughness(2) - 1.25) < 0.001 and absf(p.toughness(3) - 1.5625) < 0.001, "25 percent on top of each other")


func test_groups_add_up_to_the_wave() -> void:
	var p := _plan()
	var r := _rng()
	for w in range(1, 41):
		var n := 0
		for g: Array in p.groups(w, r):
			check(g[1] > 0, "no empty groups")
			n += g[1]
		check(n == p.size(w), "wave %d: %d of %d" % [w, n, p.size(w)])


func test_types_join_at_their_wave() -> void:
	var c := cfg("waves")
	var p := WavePlan.new(c)
	for t: Array in [["runner", 3]]:
		check(not p.mix(t[1] - 1).has(t[0]) and p.mix(t[1])[t[0]] > 0, "%s joins at wave %d" % t)
	for w in range(1, 41):
		var n := 0
		for v: int in p.mix(w).values():
			n += v
		check(not p.mix(w).has("crawler") and (w < 4 or float(p.mix(w).runner) / n >= float(p.mix(w - 1).runner) / p.size(w - 1) - 0.05), "more and more runners, no crawlers: wave %d" % w)
		check(n == p.size(w) and p.mix(w).shambler > 0, "wave %d: %s" % [w, p.mix(w)])


func test_directions_open_up() -> void:
	var p := _plan()
	for w: Array in [[1, 1], [2, 1], [3, 2], [4, 2], [5, 3], [7, 3]]:
		check(p.sides(w[0]).size() == w[1], "wave %d has %d sides" % [w[0], p.sides(w[0]).size()])
	var r := _rng()
	var quarters := {}
	for i in 200:
		var d := p.direction(1, r)
		check(absf(wrapf(d - 14.0, -180.0, 180.0)) <= 22.01, "early waves keep to the highway: %.0f" % d)
		quarters[int(p.direction(16, r) / 90.0)] = true
	check(quarters.size() == 4, "all around from wave 16")


func test_enough_ammo_for_a_decent_shot() -> void:
	var p := _plan()
	for w in range(1, 61):
		for hand: int in [0, 7, 40]:
			var total := hand + p.crates(w, hand) * p.crate_rounds(w, hand)
			check(total >= p.rounds_needed(w) and total >= p.size(w) * 1.7, "wave %d with %d in hand: %d rounds for %d zombies" % [w, hand, total, p.size(w)])
			check(p.crates(w, hand) >= 2 and p.crates(w, hand) <= 8, "crate count")


func test_the_rest_trickle_in_over_minutes() -> void:
	var p := _plan()
	check(p.release_within(5) == 180.0 and p.release_within(6) == 300.0, "three minutes up to wave 5, then five")
	for w in range(1, 17):
		var left := p.size(w) - p.opening(w)
		var time := p.release_within(w)
		time -= p.trickle(left, time)[1]
		var biggest := 0
		var arrivals := 0
		var all := left
		while left > 0 and time > -1.0:
			var lot := p.trickle(left, time)
			check(lot[0] >= mini(3, left), "wave %d never sends a lone one early" % w)
			biggest = maxi(biggest, lot[0])
			left -= lot[0]
			time -= lot[1]
			arrivals += 1
		check(left == 0 and time > -0.01, "wave %d: all %d out in time, %.0f s to spare" % [w, all, time])
		check(biggest <= maxi(4, ceili(all / 15.0)), "wave %d: evenly, at most %d together" % [w, biggest])


func test_two_players_meet_half_as_many_again() -> void:
	var one := _plan()
	var two := _plan()
	two.players = 2
	for w in range(1, 14):
		check(absf(two.size(w) - one.size(w) * 1.5) <= 1.0, "wave %d: %d for two, %d for one" % [w, two.size(w), one.size(w)])
		check(is_equal_approx(two.toughness(w), one.toughness(w)), "with the same health")
		var n := 0
		for g: Array in two.groups(w, _rng()):
			n += g[1]
		check(n == two.size(w), "all of them come")
	check(two.rounds_needed(8) < one.rounds_needed(8), "each needs fewer rounds than somebody alone")
