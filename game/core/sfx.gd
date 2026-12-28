extends Node
## Plays sounds by name from pools made at startup. Swap a sound by replacing its
## file in assets/sounds; files ending in _1, _2... are picked at random.

const DIR := "res://assets/sounds/"
const SPEED_OF_SOUND := 343.0

var _streams := {}
var _flat: Array[AudioStreamPlayer] = []
var _spatial: Array[AudioStreamPlayer3D] = []
var _next_flat := 0
var _next_spatial := 0
var _delayed: Array[Dictionary] = []
var _loop := AudioStreamPlayer.new()
var _quitting := false
var listener: Camera3D  ## the player's camera; also where 3D sounds are placed


func _ready() -> void:
	for file in ResourceLoader.list_directory(DIR):
		if file.get_extension() not in ["wav", "ogg", "mp3"]:
			continue
		var key := file.get_basename()
		var tail := key.get_slice("_", key.get_slice_count("_") - 1)
		if tail.is_valid_int():
			key = key.trim_suffix("_" + tail)
		_streams.get_or_add(key, []).append(load(DIR + file))
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_flat.append(p)
	for i in 16:
		var p := AudioStreamPlayer3D.new()
		p.unit_size = 14.0
		p.max_distance = 900.0
		p.attenuation_filter_cutoff_hz = 9000.0
		add_child(p)
		_spatial.append(p)
	add_child(_loop)
	var limiter := AudioEffectHardLimiter.new()  # many loud guns at once stay clean instead of distorting
	limiter.ceiling_db = -0.5
	AudioServer.add_bus_effect(0, limiter)


## 3D players must live in the same 3D world as the camera.
func attach(camera: Camera3D, world: Node3D) -> void:
	listener = camera
	for p in _spatial:
		p.reparent(world, false)


func play(key: String, volume_db := 0.0, vary := 0.0) -> void:
	if _quitting:
		return
	for i in _flat.size():  # a silent one if there is any, so fast guns do not cut each other off
		if not _flat[_next_flat].playing:
			break
		_next_flat = (_next_flat + 1) % _flat.size()
	var p := _flat[_next_flat]
	_next_flat = (_next_flat + 1) % _flat.size()
	p.stream = _streams[key].pick_random()
	p.volume_db = volume_db
	p.pitch_scale = 1.0 + randf_range(-vary, vary)
	p.play()


## Positional sound that arrives late, as sound really does over distance.
func play_at(key: String, position: Vector3, volume_db := 0.0, vary := 0.05, pitch := 1.0) -> void:
	var cam := listener
	var delay := cam.global_position.distance_to(position) / SPEED_OF_SOUND if cam else 0.0
	_delayed.append({"key": key, "at": position, "db": volume_db, "vary": vary, "t": delay, "pitch": pitch})


func loop(key: String, volume_db: float) -> void:
	var s: AudioStreamWAV = _streams[key][0]
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = int(s.get_length() * s.mix_rate)
	_loop.stream = s
	_loop.volume_db = volume_db
	_loop.play()


## Silence everything and let the audio thread let go, then quit without leftovers.
func quit_game(code := 0) -> void:
	_quitting = true
	set_process(false)
	_delayed.clear()
	for p in _flat:
		p.stop()
		p.stream = null
	for p in _spatial:
		p.stop()
		p.stream = null
	_loop.stop()
	_loop.stream = null
	await get_tree().create_timer(0.15, true, false, true).timeout
	get_tree().quit(code)


func set_loop_volume(volume_db: float) -> void:
	_loop.volume_db = volume_db


func _process(delta: float) -> void:
	for i in range(_delayed.size() - 1, -1, -1):
		var d := _delayed[i]
		d.t -= delta
		if d.t <= 0.0:
			_delayed.remove_at(i)
			var p := _spatial[_next_spatial]
			_next_spatial = (_next_spatial + 1) % _spatial.size()
			p.stream = _streams[d.key].pick_random()
			p.global_position = d.at
			p.volume_db = d.db
			p.pitch_scale = d.pitch * (1.0 + randf_range(-d.vary, d.vary))
			p.play()
