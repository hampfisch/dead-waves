class_name WavePlan
extends RefCounted
## What each wave contains and where it comes from. Pure rules, no scene access.

var _cfg: ConfigFile
var players := 1  ## in this run


func _init(cfg: ConfigFile) -> void:
	_cfg = cfg


func _v(section: String, key: String) -> Variant:
	return _cfg.get_value(section, key)


func size(wave: int) -> int:
	var more := 1.0 + float(_v("size", "per_friend")) * (players - 1)
	return mini(roundi(float(_v("size", "first_wave")) * pow(float(_v("size", "growth")), wave - 1) * more), _v("size", "largest"))


## How many come at once when the wave begins.
func opening(wave: int) -> int:
	return ceili(size(wave) * float(_v("size", "opening_share")))


## Health of this wave's zombies, times what their type starts with.
func toughness(wave: int) -> float:
	return pow(float(_v("size", "health_growth")), maxi(wave, 1) - 1)


## Zombie types in this wave and how many of each: {"shambler": 9}. The first type fills what is left over.
func mix(wave: int) -> Dictionary:
	var kinds := _cfg.get_section_keys("types")
	var left := size(wave)
	var out := {kinds[0]: 0}
	for i in range(1, kinds.size()):
		var t: Array = _v("types", kinds[i])
		if wave >= t[0]:
			var n := maxi(1, roundi(size(wave) * minf(float(t[1]) + float(t[2]) * (wave - t[0]), t[3])))
			out[kinds[i]] = n
			left -= n
	out[kinds[0]] = left
	return out


## Rifle rounds a decent shot needs for their share of the whole wave: each player finds crates of their own.
func rounds_needed(wave: int) -> int:
	var types := mix(wave)
	var n := 0.0
	for type: String in types:
		n += types[type] * float(_v("types", type)[5])
	return ceili(n / players)


## The wave cut into groups that arrive together: [["shambler", 3], ...].
func groups(wave: int, rng: RandomNumberGenerator) -> Array:
	var range_: Array = _v("timing", "group_size")
	var more := minf(pow(float(_v("timing", "group_growth")), wave - 1), _v("timing", "most_group_growth"))
	var out := []
	var types := mix(wave)
	for type: String in types:
		var left: int = types[type]
		while left > 0:
			var n := mini(mini(left, rng.randi_range(int(range_[0] * more), int(range_[1] * more))), int(_v("types", type)[4] * more))
			out.append([type, n])
			left -= n
	for i in range(out.size() - 1, 0, -1):  # shuffled with our own generator, so tests can repeat it
		var j := rng.randi_range(0, i)
		var t: Array = out[i]
		out[i] = out[j]
		out[j] = t
	return out


func release_within(wave: int) -> float:
	return _v("timing", "release_within_early" if wave <= int(_v("timing", "early_waves")) else "release_within")


## After the rush the rest trickle in, evenly until the time is up: [how many now, seconds until the next].
func trickle(left: int, seconds_left: float) -> Array:
	var few: int = _v("timing", "fewest_together")
	var lots := clampi(ceili(float(left) / few), 1, maxi(1, floori(seconds_left / float(_v("timing", "seconds_between_arrivals")))))
	return [mini(left, maxi(few, ceili(float(left) / lots))), maxf(seconds_left, 0.0) / lots]


## Sides open in this wave: [[compass direction, width], ...] in degrees.
func sides(wave: int) -> Array:
	var out := []
	for side in _cfg.get_section_keys("directions"):
		var s: Array = _v("directions", side)
		if wave >= s[0]:
			if s[2] >= 360:
				return [[s[1], s[2]]]
			out.append([s[1], s[2]])
	return out


## A compass direction in degrees for one group.
func direction(wave: int, rng: RandomNumberGenerator) -> float:
	var all := sides(wave)
	var s: Array = all[rng.randi_range(0, all.size() - 1)]
	return fposmod(float(s[0]) + rng.randf_range(-0.5, 0.5) * float(s[1]), 360.0)


## Crates needed so that rounds in hand plus rounds on the map can clear the wave.
func crates(wave: int, rounds_in_hand: int) -> int:
	var short := rounds_needed(wave) - rounds_in_hand
	return clampi(ceili(float(short) / int(_v("ammo", "rounds_per_crate"))), _v("ammo", "fewest_crates"), _v("ammo", "most_crates"))


## Rounds in one crate. Grows when a big wave would need more crates than the map may hold.
func crate_rounds(wave: int, rounds_in_hand: int) -> int:
	var short := rounds_needed(wave) - rounds_in_hand
	return maxi(_v("ammo", "rounds_per_crate"), ceili(float(short) / crates(wave, rounds_in_hand)))
