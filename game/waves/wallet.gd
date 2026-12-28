class_name Wallet
extends RefCounted
## The money in one run. Pure rules, no scene access.

var money := 0
var earned := 0
var spins := 0  ## bought in this run
var _cfg: ConfigFile


func _init(cfg: ConfigFile) -> void:
	_cfg = cfg
	reset()


func reset() -> void:
	money = _cfg.get_value("start", "money")
	earned = 0
	spins = 0


func hit(killed: bool) -> void:
	var pay := int(_cfg.get_value("earn", "hit")) + (int(_cfg.get_value("earn", "kill")) if killed else 0)
	money += pay
	earned += pay


func spin_price() -> int:
	return mini(int(_cfg.get_value("box", "price")) + spins * int(_cfg.get_value("box", "price_rise")), _cfg.get_value("box", "highest_price"))


func pay_spin() -> bool:
	if not pay(spin_price()):
		return false
	spins += 1
	return true


## Takes the money and returns true, or leaves it alone if there is not enough.
func pay(price: int) -> bool:
	if money < price:
		return false
	money -= price
	return true


## Picks a gun by weight, never the one already carried.
static func draw(weights: Dictionary, carried: String, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for id: String in weights:
		total += weights[id] if id != carried else 0.0
	var at := rng.randf() * total
	for id: String in weights:
		if id == carried:
			continue
		at -= weights[id]
		if at <= 0.0:
			return id
	return weights.keys()[0 if weights.keys()[0] != carried else 1]
