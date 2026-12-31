class_name Wounds
extends RefCounted
## What a zombie has left: health, which parts are gone, and what that does to it.
## No scene access, so tests and the game share it.

## Same order as tools/cut_zombie.py. An upper part takes everything below it when it goes.
enum {TORSO, HEAD, ARM_L, FOREARM_L, ARM_R, FOREARM_R, LEG_L, SHIN_L, LEG_R, SHIN_R, PARTS}

const ZONE := ["torso", "head", "arm", "arm", "arm", "arm", "leg", "leg", "leg", "leg"]
const LIMB_OF := [TORSO, HEAD, ARM_L, ARM_L, ARM_R, ARM_R, LEG_L, LEG_L, LEG_R, LEG_R]

var health: float
var dead := false
var crawling := false
var gone := 0  ## one bit per missing part
var _limb_damage := PackedFloat32Array()
var _cfg: ConfigFile
var _type: String


func _init(cfg: ConfigFile, type: String) -> void:
	_cfg = cfg
	reset(type)


func reset(type := _type) -> void:
	_type = type
	health = _cfg.get_value(_type, "health")
	dead = false
	crawling = _cfg.get_value(_type, "starts_crawling")
	gone = 0
	_limb_damage.resize(PARTS)
	_limb_damage.fill(0.0)


func has(part: int) -> bool:
	return gone & (1 << part) == 0


## Applies a hit. Returns {lost: part that came off or -1, killed, staggered, began_crawling}.
func hit(part: int, damage: float) -> Dictionary:
	var out := {"lost": -1, "killed": false, "staggered": false, "began_crawling": false}
	if dead or not has(part):
		return out
	var zone: String = ZONE[part]
	var dealt: float = damage * float(_cfg.get_value("zones", zone))
	health -= dealt
	if part == HEAD:
		if health <= 0.0:  # the last bullet hit the head: that is a headshot, and the head bursts
			sever(HEAD)
			out.lost = HEAD
	elif zone != "torso":
		_limb_damage[LIMB_OF[part]] += damage
		if _limb_damage[LIMB_OF[part]] >= float(_cfg.get_value(_type, zone + "_health")):
			sever(part)
			_limb_damage[LIMB_OF[part]] = 0.0
			out.lost = part
	if health <= 0.0:
		dead = true
		out.killed = true
	elif zone == "leg" and out.lost >= 0 and not crawling:
		crawling = true
		out.began_crawling = true
	elif dealt >= float(_cfg.get_value("wounds", "stagger_damage")):
		out.staggered = true
	return out


## Takes a part off, and what hangs on it.
func sever(part: int) -> void:
	gone |= 1 << part
	if part in [ARM_L, ARM_R, LEG_L, LEG_R]:
		gone |= 1 << (part + 1)


## Losing a hand counts the same as losing the whole arm.
func attack_damage() -> float:
	var d: float = _cfg.get_value(_type, "attack_damage")
	for hand: int in [FOREARM_L, FOREARM_R]:
		if not has(hand):
			d *= float(_cfg.get_value("wounds", "lost_arm_damage"))
	return d
