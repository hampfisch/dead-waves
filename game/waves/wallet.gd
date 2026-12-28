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


func hit(killed: bool, head := false) -> void:
	var pay := int(_cfg.get_value("earn", "hit")) + (int(_cfg.get_value("earn", "kill")) if killed else 0)
	if head:
		pay = _cfg.get_value("earn", "headshot")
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


## Picks a gun by weight, never one already carried.
static func draw(weights: Dictionary, carried: PackedStringArray, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for id: String in weights:
		total += weights[id] if id not in carried else 0.0
	var last := ""
	var at := rng.randf() * total
	for id: String in weights:
		if id in carried:
			continue
		last = id
		at -= weights[id]
		if at <= 0.0:
			return id
	return last
