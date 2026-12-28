extends TestCase


func test_five_a_hit_fifty_a_kill() -> void:
	var w := Wallet.new(cfg("economy"))
	w.hit(false)
	check(w.money == 5, "a hit pays 5")
	w.hit(true)
	check(w.money == 60, "a killing hit pays 5 and 50, have %d" % w.money)
	w.reset()
	check(w.money == 0 and w.earned == 0, "a new run starts at zero")


func test_paying() -> void:
	var w := Wallet.new(cfg("economy"))
	w.money = 499
	check(not w.pay(500) and w.money == 499, "too poor: nothing is taken")
	w.money = 520
	check(w.pay(500) and w.money == 20, "pays exactly the price")


func test_box_is_fair() -> void:
	var guns := cfg("box_guns")
	var weights := {}
	for id in guns.get_sections():
		weights[id] = float(guns.get_value(id, "box/chance"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var seen := {}
	for i in 6000:
		var id := Wallet.draw(weights, PackedStringArray(["uzi"]), rng)
		seen[id] = seen.get(id, 0) + 1
	check(not seen.has("uzi"), "never the gun already carried")
	check(seen.size() == weights.size() - 1, "every other gun comes up")
	var left: float = weights.m40 + weights.m82 + weights.mg42 + weights.bar
	check(absf(seen.m82 / 6000.0 - weights.m82 / left) < 0.02, "the rare one stays rare: %d of 6000" % seen.m82)


func test_first_spin_comes_in_wave_two() -> void:
	var plan := WavePlan.new(cfg("waves"))
	var eco := cfg("economy")
	var a_kill: float = eco.get_value("earn", "kill") + 1.5 * eco.get_value("earn", "hit")
	var one := plan.size(1) * a_kill
	var two := one + plan.size(2) * a_kill
	check(one < eco.get_value("box", "price") and two > eco.get_value("box", "price"), "after wave 1 %.0f, after wave 2 %.0f" % [one, two])


func test_each_spin_costs_more() -> void:
	var w := Wallet.new(cfg("economy"))
	w.money = 1100
	check(w.spin_price() == 500 and w.pay_spin() and w.spin_price() == 600, "500, then 600")
	check(w.pay_spin() and w.money == 0 and w.spin_price() == 700, "both paid in full")
	check(not w.pay_spin() and w.spin_price() == 700, "a spin you cannot afford does not raise the price")
	w.spins = 90
	check(w.spin_price() == 2000, "never above the highest price")
	w.reset()
	check(w.spin_price() == 500, "a new run starts cheap again")


func test_a_headshot_pays_a_hundred() -> void:
	var w := Wallet.new(cfg("economy"))
	w.hit(true, true)
	check(w.money == 100, "a headshot pays 100 all in, have %d" % w.money)


func test_box_with_three_guns_carried() -> void:
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for i in 200:
		seen[Wallet.draw({"a": 1.0, "b": 1.0, "c": 1.0, "d": 1.0, "e": 1.0}, PackedStringArray(["a", "c", "e"]), rng)] = true
	check(seen.size() == 2 and seen.has("b") and seen.has("d"), "only the two guns not carried come up")
