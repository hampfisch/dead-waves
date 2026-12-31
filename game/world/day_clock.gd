class_name DayClock
extends RefCounted
## Which hour each wave is fought at and how high the sun stands then. Pure rules, no scene access; d is daylight.cfg.


static func hour_of(wave: int, d: ConfigFile) -> float:
	return float(d.get_value("clock", "first_hour")) + float(d.get_value("clock", "hours_per_wave")) * (maxi(wave, 1) - 1)


## Degrees above the horizon.
static func sun_height(at: float, d: ConfigFile) -> float:
	var rise: float = d.get_value("clock", "sunrise")
	var light := float(d.get_value("clock", "sunset")) - rise
	var h := fposmod(at - rise, 24.0)
	var top: float = d.get_value("sun", "highest")
	return top * sin(PI * h / light) if h <= light else -top * 0.6 * sin(PI * (h - light) / (24.0 - light))


## "10 pm"
static func words(at: float) -> String:
	var h := roundi(at) % 24
	return "High noon" if h == 12 else ("Midnight" if h == 0 else "%d %s" % [(h - 1) % 12 + 1, "am" if h < 12 else "pm"])
