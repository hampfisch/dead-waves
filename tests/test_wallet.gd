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
	check(seen.has("m9") and seen.has("spas12"), "the pistol and the shotgun are in it too")
	check(seen.size() == weights.size() - 1, "every other gun comes up")
	var left := 0.0
	for id: String in weights:
		left += weights[id] if id != "uzi" else 0.0
	check(absf(seen.m82 / 6000.0 - weights.m82 / left) < 0.02, "the rare one stays rare: %d of 6000" % seen.m82)


func test_first_spin_comes_by_wave_four() -> void:
	var plan := WavePlan.new(cfg("waves"))
	var eco := cfg("economy")
	var a_kill: float = eco.get_value("earn", "kill") + 1.5 * eco.get_value("earn", "hit")
	var two := (plan.size(1) + plan.size(2)) * a_kill
	var four := two + (plan.size(3) + plan.size(4)) * a_kill
	check(two < eco.get_value("box", "price") and four > eco.get_value("box", "price"), "after wave 2 %.0f, after wave 4 %.0f" % [two, four])


func test_every_spin_costs_the_same() -> void:
	var w := Wallet.new(cfg("economy"))
	w.money = 3000
	check(w.spin_price() == 1500 and w.pay_spin() and w.spin_price() == 1500, "1500, then 1500")
	check(w.pay_spin() and w.money == 0, "both paid in full")
	check(not w.pay_spin(), "no spin without the money")


func test_a_headshot_pays_a_hundred() -> void:
	var w := Wallet.new(cfg("economy"))
	w.hit(true, true)
	check(w.money == 100, "a headshot pays 100 all in, have %d" % w.money)


func test_a_head_hit_it_survives_pays_a_plain_hit() -> void:
	var w := Wallet.new(cfg("economy"))
	var why := []
	w.paid.connect(func(_a: int, k: String) -> void: why.append(k))
	w.hit(false, true)
	check(w.money == 5, "a head hit that does not kill pays 5, have %d" % w.money)
	w.hit(true, true)
	check(w.money == 105 and why == ["hit", "head"], "the killing one then pays 100, have %d" % w.money)


func test_box_with_three_guns_carried() -> void:
	var rng := RandomNumberGenerator.new()
	var seen := {}
	for i in 200:
		seen[Wallet.draw({"a": 1.0, "b": 1.0, "c": 1.0, "d": 1.0, "e": 1.0}, PackedStringArray(["a", "c", "e"]), rng)] = true
	check(seen.size() == 2 and seen.has("b") and seen.has("d"), "only the two guns not carried come up")
