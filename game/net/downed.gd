class_name Downed
extends RefCounted
## What happens to somebody who falls in a game with a friend. Pure rules, no scene access.

enum {UP, DOWN, OUT}

var state := UP
var left := 0.0  ## seconds until nobody can help any more
var help := 0.0  ## how far this player's own help for a fallen friend has got: 1 = done
var _seconds: float
var _work: float


func _init(cfg: ConfigFile) -> void:
	_seconds = cfg.get_value("together", "down_seconds")
	_work = cfg.get_value("together", "help_seconds")


func fall() -> void:
	if state == UP:
		state = DOWN
		left = _seconds
		help = 0.0


func rise() -> void:
	state = UP
	left = 0.0


## Time stands still while somebody is helping. True in the moment it is too late.
func advance(delta: float, helped: bool) -> bool:
	if state != DOWN or helped:
		return false
	left = maxf(0.0, left - delta)
	if left > 0.0:
		return false
	state = OUT
	return true


## Helping a friend: only without a break. True when they can get up.
func lift(delta: float, working: bool) -> bool:
	help = minf(help + delta / _work, 1.0) if working and state == UP else 0.0
	if help < 1.0:
		return false
	help = 0.0
	return true
