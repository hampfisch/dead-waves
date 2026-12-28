class_name Wind
extends RefCounted
## Slowly drifting wind. `velocity` is where the air is going, in metres per second.

var velocity := Vector3.ZERO
var speed := 0.0
var frozen := false
var _time := 0.0
var _noise := FastNoiseLite.new()
var _cfg: ConfigFile


func _init(cfg: ConfigFile, noise_seed := randi()) -> void:
	_cfg = cfg
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.fractal_type = FastNoiseLite.FRACTAL_NONE
	_noise.frequency = 1.0
	_noise.seed = noise_seed
	advance(0.0)


func advance(delta: float) -> void:
	if frozen:
		return
	_time += delta
	var t: float = _time / _cfg.get_value("wind", "seconds_per_change")
	var lo: float = _cfg.get_value("wind", "min_speed")
	var hi: float = _cfg.get_value("wind", "max_speed")
	speed = lerpf(lo, hi, smoothstep(-0.8, 0.8, _noise.get_noise_1d(t * 0.5)))
	var degrees: float = _cfg.get_value("wind", "starting_direction_degrees")
	degrees += _noise.get_noise_1d(t * 0.35 + 500.0) * float(_cfg.get_value("wind", "direction_wander_degrees"))
	velocity = Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees)) * speed
