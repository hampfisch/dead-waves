class_name Score
extends RefCounted
## Points for one run, and the best results saved on this Mac.

const PATH := "user://best.cfg"

var points := 0
var kills := 0
var headshots := 0
var longest := 0.0
var best_points := 0
var best_wave := 0
var new_best_points := false
var new_best_wave := false
var _cfg: ConfigFile
var _path: String


func _init(cfg: ConfigFile, path := PATH) -> void:
	_cfg = cfg
	_path = path
	var saved := ConfigFile.new()
	if saved.load(_path) == OK:
		best_points = int(saved.get_value("best", "score", 0))
		best_wave = int(saved.get_value("best", "wave", 0))


func reset() -> void:
	points = 0
	kills = 0
	headshots = 0
	longest = 0.0
	new_best_points = false
	new_best_wave = false


## Returns the points this kill earned.
func kill(type: String, head: bool, distance: float) -> int:
	var p: int = _cfg.get_value("kills", type)
	if head:
		p += int(_cfg.get_value("bonus", "headshot"))
		headshots += 1
	p += roundi(maxf(0.0, distance - float(_cfg.get_value("bonus", "distance_starts"))) * float(_cfg.get_value("bonus", "points_per_metre")))
	points += p
	kills += 1
	longest = maxf(longest, distance)
	return p


## Saves whatever is a new record. Safe to call as often as you like.
func record(wave: int) -> void:
	if points <= best_points and wave <= best_wave:
		return
	new_best_points = new_best_points or points > best_points
	new_best_wave = new_best_wave or wave > best_wave
	best_points = maxi(best_points, points)
	best_wave = maxi(best_wave, wave)
	var saved := ConfigFile.new()
	saved.set_value("best", "score", best_points)
	saved.set_value("best", "wave", best_wave)
	saved.save(_path)


static func grouped(n: int) -> String:
	var s := str(n)
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return s
