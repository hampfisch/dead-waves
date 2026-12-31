extends TestCase


func _new() -> Wounds:
	return Wounds.new(cfg("zombies"), "shambler")


func test_a_head_takes_three_times_the_damage() -> void:
	var w := _new()
	var r := w.hit(Wounds.HEAD, 20.0)
	near(w.health, 80.0, 0.01, "20 to the head costs 60")
	check(not r.killed and r.lost == -1 and w.has(Wounds.HEAD), "and does not kill")
	w.hit(Wounds.TORSO, 50.0)
	r = w.hit(Wounds.HEAD, 20.0)
	check(r.killed and w.dead and r.lost == Wounds.HEAD and not w.has(Wounds.HEAD), "the last bullet in the head is a headshot")


func test_body_shots_take_two_rifle_rounds() -> void:
	var w := _new()
	var r := w.hit(Wounds.TORSO, 100.0)
	check(not r.killed and r.staggered and r.lost == -1, "first body shot staggers only")
	check(w.hit(Wounds.TORSO, 100.0).killed, "second one kills")
	check(not w.hit(Wounds.TORSO, 100.0).killed, "a corpse cannot be killed twice")


func test_losing_a_leg_makes_a_crawler() -> void:
	for part: int in [Wounds.LEG_L, Wounds.SHIN_L, Wounds.LEG_R, Wounds.SHIN_R]:
		var w := _new()
		var r := w.hit(part, 100.0)
		check(r.lost == part and r.began_crawling and w.crawling and not w.dead, "part %d" % part)
		check(not w.hit(Wounds.LEG_R if part < Wounds.LEG_R else Wounds.LEG_L, 40.0).began_crawling, "only starts once")


func test_upper_limbs_take_the_lower_part_along() -> void:
	var w := _new()
	w.hit(Wounds.ARM_L, 100.0)
	check(not w.has(Wounds.ARM_L) and not w.has(Wounds.FOREARM_L) and w.has(Wounds.ARM_R), "whole left arm")
	w = _new()
	w.hit(Wounds.SHIN_R, 100.0)
	check(w.has(Wounds.LEG_R) and not w.has(Wounds.SHIN_R), "only the shin")
	var before := w.health
	check(w.hit(Wounds.SHIN_R, 100.0).lost == -1 and w.health == before, "missing parts cannot be hit")


func test_forearm_then_upper_arm() -> void:
	var w := _new()
	w.hit(Wounds.FOREARM_R, 100.0)
	check(w.hit(Wounds.ARM_R, 60.0).lost == Wounds.ARM_R, "the stump comes off too")


func test_lost_arms_weaken_attacks() -> void:
	var w := _new()
	var full := w.attack_damage()
	w.hit(Wounds.FOREARM_L, 50.0)
	near(w.attack_damage(), full * 0.6, 0.01, "one arm")
	w.hit(Wounds.ARM_R, 50.0)
	near(w.attack_damage(), full * 0.36, 0.01, "no arms")


func test_pistol_needs_two_hits_to_take_a_limb() -> void:
	var w := _new()
	check(w.hit(Wounds.SHIN_L, 26.0).lost == -1, "first")
	check(w.hit(Wounds.LEG_L, 26.0).lost == Wounds.LEG_L, "second, anywhere on that leg")


func test_reset_makes_it_whole() -> void:
	var w := _new()
	w.hit(Wounds.LEG_L, 100.0)
	w.hit(Wounds.HEAD, 100.0)
	w.reset()
	check(not w.dead and not w.crawling and w.gone == 0 and w.health == 140.0, "pooled zombies start fresh")
	check(w.hit(Wounds.ARM_L, 30.0).lost == -1, "old limb damage is forgotten")


func test_crawlers_start_low_and_runners_are_weak() -> void:
	var w := Wounds.new(cfg("zombies"), "crawler")
	check(w.crawling and not w.hit(Wounds.LEG_L, 100.0).began_crawling, "already crawling")
	w.reset("runner")
	check(not w.crawling and w.hit(Wounds.TORSO, 100.0).killed, "one body shot stops a runner")
	w.reset("shambler")
	check(not w.crawling and w.health == 140.0, "a pooled body can change type")
