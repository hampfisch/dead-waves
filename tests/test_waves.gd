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
	for w in range(2, 101):
		check(p.size(w) > p.size(w - 1), "wave %d" % w)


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
	for t: Array in [["crawler", 3], ["runner", 5]]:
		check(not p.mix(t[1] - 1).has(t[0]) and p.mix(t[1])[t[0]] > 0, "%s joins at wave %d" % t)
	for w in range(1, 41):
		var n := 0
		for v: int in p.mix(w).values():
			n += v
		check(n == p.size(w) and p.mix(w).shambler > 0, "wave %d: %s" % [w, p.mix(w)])


func test_directions_open_up() -> void:
	var p := _plan()
	for w: Array in [[1, 1], [5, 1], [6, 2], [10, 2], [11, 3], [15, 3]]:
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


func test_groups_come_faster_but_never_too_fast() -> void:
	var p := _plan()
	check(p.gap(5) < p.gap(1), "faster")
	check(p.gap(100) == 3.0, "limit")
