class_name Health
extends RefCounted
## The player's health: drops when hit, heals after a quiet spell. No scene access.

var maximum: float
var value: float
var god := false
var _quiet := 0.0
var _delay: float
var _rate: float


func _init(cfg: ConfigFile) -> void:
	maximum = cfg.get_value("health", "maximum")
	_delay = cfg.get_value("health", "regen_delay")
	_rate = cfg.get_value("health", "regen_per_second")
	value = maximum


## A perk: more health, and all of it at once.
func grow(factor: float) -> void:
	maximum *= factor
	value = maximum


func is_dead() -> bool:
	return value <= 0.0


## Returns true if this hit was the fatal one.
func hurt(damage: float) -> bool:
	if is_dead() or god:
		return false
	_quiet = 0.0
	value = maxf(0.0, value - damage)
	return is_dead()


## Helped up by a friend.
func get_up(part: float) -> void:
	value = maximum * part
	_quiet = 0.0


func advance(delta: float) -> void:
	if is_dead():
		return
	_quiet += delta
	if _quiet > _delay:
		value = minf(maximum, value + _rate * delta)


func share() -> float:
	return value / maximum
