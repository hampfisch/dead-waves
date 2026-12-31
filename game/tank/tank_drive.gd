class_name TankDrive
extends RefCounted
## How the tank gathers speed, brakes, turns and reloads. Pure rules, no scene access, so tests and the game share it.

const HALF_TREAD := 1.054  ## metres from the middle of the tank to the middle of a track

var speed := 0.0  ## metres per second, forwards positive
var turn := 0.0  ## radians per second, to the left positive
var pull := 0.0  ## acceleration right now, for rocking the hull
var reload := 0.0  ## seconds until the gun is ready
var shells := 0
var _cfg: ConfigFile


func _init(cfg: ConfigFile) -> void:
	_cfg = cfg
	restock()


func v(section: String, key: String) -> float:
	return _cfg.get_value(section, key)


## throttle and steer from -1 to 1 (steer: left positive). climb = sine of the slope ahead, uphill positive.
func advance(delta: float, throttle: float, steer: float, brake: bool, climb: float, on_road: bool) -> void:
	reload = maxf(0.0, reload - delta)
	var before := speed
	var top := v("drive", "road_speed" if on_road else "sand_speed")
	var steepest := sin(deg_to_rad(v("drive", "steepest_climb")))
	if brake or (throttle != 0.0 and speed * throttle < -0.05):
		speed = move_toward(speed, 0.0, v("drive", "brake") * delta)
	elif throttle != 0.0:
		var limit := top if throttle > 0.0 else v("drive", "reverse_speed")
		limit *= 1.0 - 0.25 * absf(steer)  # turning drags
		limit *= clampf(1.0 - climb * signf(throttle) / steepest, 0.0, 1.15)
		var want := throttle * limit
		if absf(want) >= absf(speed):
			speed = move_toward(speed, want, v("drive", "pull") * delta * clampf(1.2 - absf(speed) / top, 0.25, 1.0))
		else:
			speed = move_toward(speed, want, 2.0 * v("drive", "coast") * delta)
	else:
		speed = move_toward(speed, 0.0, v("drive", "coast") * delta)
	# one track slows and the tank swings round it. Standing still, the inner track is locked and the outer one creeps
	var spot := deg_to_rad(v("drive", "standing_turn"))
	var rate := maxf(absf(speed) / v("drive", "turning_radius"), spot)
	rate = minf(rate, 4.0 / maxf(absf(speed), 0.1))
	var goal := 0.0 if brake else steer * rate * (-1.0 if speed < -0.3 else 1.0)
	turn = lerpf(turn, goal, 1.0 - exp(-delta * 5.0))
	if absf(turn) < 0.002 and goal == 0.0:
		turn = 0.0
	if throttle == 0.0 and not brake and steer != 0.0 and absf(speed) < spot * HALF_TREAD:
		speed = move_toward(speed, absf(turn) * HALF_TREAD, 1.5 * delta)
	pull = lerpf(pull, (speed - before) / maxf(delta, 0.001), 1.0 - exp(-delta * 9.0))


func left_track() -> float:
	return speed - turn * HALF_TREAD


func right_track() -> float:
	return speed + turn * HALF_TREAD


func ready_to_fire() -> bool:
	return reload <= 0.0 and shells > 0


func restock() -> void:
	shells = int(v("gun", "shells"))


## Returns true if the gun went off.
func fire() -> bool:
	if not ready_to_fire():
		return false
	shells -= 1
	reload = v("gun", "reload_time")
	return true


## 0 just fired, 1 ready.
func loaded() -> float:
	if shells <= 0:
		return 0.0
	return 1.0 - reload / v("gun", "reload_time")


## Damage of a blast to somebody this far from it. Inside the kill radius it is more than anybody has.
func blast_damage(distance: float) -> float:
	var sure := v("blast", "kill_radius")
	var far := v("blast", "hurt_radius")
	if distance <= sure:
		return 9999.0
	return v("blast", "damage") * clampf(1.0 - (distance - sure) / (far - sure), 0.0, 1.0)
