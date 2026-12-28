class_name WavePlan
extends RefCounted
## What each wave contains and where it comes from. Pure rules, no scene access.

var _cfg: ConfigFile


func _init(cfg: ConfigFile) -> void:
	_cfg = cfg


func _v(section: String, key: String) -> Variant:
	return _cfg.get_value(section, key)


func size(wave: int) -> int:
	var n := wave - 1
	return int(_v("size", "first_wave")) + floori(float(_v("size", "added_per_wave")) * n + float(_v("size", "growth")) * n * n)


## Zombie types in this wave and how many of each: {"shambler": 9}. The first type fills what is left over.
func mix(wave: int) -> Dictionary:
	var open := []
	var total := 0.0
	for type in _cfg.get_section_keys("types"):
		if wave >= _v("types", type)[0]:
			open.append(type)
			total += _v("types", type)[1]
	var left := size(wave)
	var out := {open[0]: 0}
	for i in range(1, open.size()):
		var n := maxi(1, roundi(size(wave) * float(_v("types", open[i])[1]) / total))
		out[open[i]] = n
		left -= n
	out[open[0]] = left
	return out


## Rifle rounds a decent shot needs for the whole wave.
func rounds_needed(wave: int) -> int:
	var types := mix(wave)
	var n := 0.0
	for type: String in types:
		n += types[type] * float(_v("types", type)[3])
	return ceili(n)


## The wave cut into groups that arrive together: [["shambler", 3], ...].
func groups(wave: int, rng: RandomNumberGenerator) -> Array:
	var range_: Array = _v("timing", "group_size")
	var more := float(_v("timing", "group_growth")) * (wave - 1)
	var out := []
	var types := mix(wave)
	for type: String in types:
		var left: int = types[type]
		while left > 0:
			var n := mini(mini(left, rng.randi_range(int(range_[0] + more), int(range_[1] + more))), int(_v("types", type)[2]))
			out.append([type, n])
			left -= n
	for i in range(out.size() - 1, 0, -1):  # shuffled with our own generator, so tests can repeat it
		var j := rng.randi_range(0, i)
		var t: Array = out[i]
		out[i] = out[j]
		out[j] = t
	return out


func gap(wave: int) -> float:
	return maxf(_v("timing", "shortest_gap"), float(_v("timing", "seconds_between_groups")) - float(_v("timing", "quicker_per_wave")) * (wave - 1))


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
