class_name GunState
extends RefCounted
## Ammo and timing rules shared by the rifle and the pistol. No scene access.

enum {READY, BOLTING, RELOADING}

var magazine_size: int
var magazine: int
var reserve: int
var phase := READY
var phase_time := 0.0
var bolt_time: float
var reload_time: float
var _late := 0.0  ## how far past the end of the last shot we are, so fast guns keep their true rate
var unlimited := false  ## spare ammo never runs out


func _init(cfg: ConfigFile) -> void:
	magazine_size = cfg.get_value("ammo", "magazine_size")
	bolt_time = cfg.get_value("handling", "bolt_time")
	reload_time = cfg.get_value("handling", "reload_time")
	unlimited = cfg.get_value("ammo", "unlimited_reserve", false)
	var total: int = cfg.get_value("ammo", "starting_rounds", magazine_size)
	magazine = mini(magazine_size, total)
	reserve = total - magazine


func can_fire() -> bool:
	return phase == READY and magazine > 0


func fire() -> bool:
	if not can_fire():
		return false
	magazine -= 1
	phase = BOLTING
	phase_time = _late
	_late = 0.0
	return true


func start_reload() -> bool:
	if phase != READY or magazine == magazine_size or (reserve == 0 and not unlimited):
		return false
	phase = RELOADING
	phase_time = 0.0
	return true


## Putting the gun away stops a reload halfway: no rounds are gained or lost.
func interrupt() -> void:
	if phase == RELOADING:
		phase = READY
		phase_time = 0.0


func add_ammo(rounds: int) -> void:
	reserve += rounds


## Returns the phase that just finished, or READY if none did.
func advance(delta: float) -> int:
	_late = 0.0
	if phase == READY:
		return READY
	phase_time += delta
	if phase_time < (bolt_time if phase == BOLTING else reload_time):
		return READY
	var done := phase
	if done == BOLTING:
		_late = minf(phase_time - bolt_time, bolt_time)
	if done == RELOADING:
		var moved := magazine_size - magazine
		if not unlimited:
			moved = mini(moved, reserve)
			reserve -= moved
		magazine += moved
	phase = READY
	phase_time = 0.0
	return done


func progress() -> float:
	if phase == READY:
		return 0.0
	return phase_time / (bolt_time if phase == BOLTING else reload_time)
