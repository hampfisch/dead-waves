class_name Ballistics
extends RefCounted
## Bullet flight. Pure maths, no scene access, so tests and the game share it.
## Forces: gravity, and drag against the air the bullet moves through (which includes wind).

const GRAVITY := 9.80665

var muzzle_velocity: float
var drag: float
var gravity_multiplier: float
var wind_multiplier: float
var step: float
var max_time: float
var zero_distance: float
var zero_angle := 0.0  ## radians the barrel points above the crosshair


func _init(cfg: ConfigFile) -> void:
	muzzle_velocity = cfg.get_value("ballistics", "muzzle_velocity")
	drag = cfg.get_value("ballistics", "drag")
	gravity_multiplier = cfg.get_value("ballistics", "gravity_multiplier")
	wind_multiplier = cfg.get_value("ballistics", "wind_multiplier")
	step = cfg.get_value("ballistics", "step")
	max_time = cfg.get_value("ballistics", "max_flight_time")
	zero_distance = cfg.get_value("ballistics", "zero_distance")
	zero_angle = _solve_zero()


## Advances one step and returns [new_position, new_velocity].
func advance(pos: Vector3, vel: Vector3, wind: Vector3, dt: float) -> Array[Vector3]:
	var mid := vel + _acceleration(vel, wind) * dt * 0.5
	return [pos + mid * dt, vel + _acceleration(mid, wind) * dt]


func _acceleration(vel: Vector3, wind: Vector3) -> Vector3:
	var air := vel - wind * wind_multiplier
	return Vector3(0, -GRAVITY * gravity_multiplier, 0) - air * air.length() * drag


## Launch velocity for a shooter looking along `basis` (-Z forward).
func launch_velocity(look: Basis) -> Vector3:
	return look * Vector3(0, sin(zero_angle), -cos(zero_angle)) * muzzle_velocity


## Flies to `distance` along -Z from a level shot. Returns {offset (right, up), time, speed}.
func solve(distance: float, wind := Vector3.ZERO, angle := zero_angle) -> Dictionary:
	var pos := Vector3.ZERO
	var vel := Vector3(0, sin(angle), -cos(angle)) * muzzle_velocity
	var t := 0.0
	while t < max_time:
		var next := advance(pos, vel, wind, step)
		if -next[0].z >= distance:
			var f := (distance + pos.z) / (pos.z - next[0].z)
			var hit := pos.lerp(next[0], f)
			return {"offset": Vector2(hit.x, hit.y), "time": t + step * f, "speed": vel.lerp(next[1], f).length()}
		pos = next[0]
		vel = next[1]
		t += step
	return {}


func _solve_zero() -> float:
	var lo := 0.0
	var hi := 0.05
	for i in 40:
		var mid := (lo + hi) * 0.5
		if solve(zero_distance, Vector3.ZERO, mid).offset.y < 0.0:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5
