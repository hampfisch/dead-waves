class_name DayTime
extends Node
## Moves the sun two hours on for every wave, brings the dusk, the moon and the dawn, and darkens the building's
## inside for somebody looking in. The colours of the sky are in world/shaders/sky.gdshader, which reads the same numbers.

var hour := 12.0  ## counts on past 24, so it never runs backwards
var height := 50.0  ## of the sun, degrees
var day := 1.0  ## 1 broad daylight, 0 night
var fixed := -1.0  ## god mode: an hour to stay at
var inside := 0.0  ## 1 once the eyes are used to being indoors
var _shown := -1.0
var _game: Game


func setup(game: Game) -> void:
	_game = game
	jump(1)


func _v(section: String, key: String) -> float:
	return Data.daylight.get_value(section, key)


func jump(wave: int) -> void:
	hour = DayClock.hour_of(wave, Data.daylight)
	_shown = -1.0
	_light()


func _process(delta: float) -> void:
	if not _game:
		return
	var goal := fixed if fixed >= 0.0 else DayClock.hour_of(_game.waves.shown(), Data.daylight)
	if absf(goal - hour) > 2.5:
		hour = goal
		_shown = -1.0
	hour = move_toward(hour, goal, delta * _v("clock", "hours_per_wave") / _v("clock", "seconds_to_move"))
	_light()
	var there := 1.0 if _game.buildings.indoors(_game.player.camera.global_position) else 0.0
	inside = move_toward(inside, there, delta / _v("indoors", "eye_seconds"))
	Sfx.set_echo(inside)
	RenderingServer.global_shader_parameter_set("indoor_eyes", lerpf(_v("indoors", "from_outside"), 1.0, smoothstep(0.0, 1.0, inside)))


func _light() -> void:
	if is_equal_approx(_shown, hour):
		return
	_shown = hour
	height = DayClock.sun_height(hour, Data.daylight)
	var turn := deg_to_rad(_v("sun", "noon_direction") + _v("sun", "degrees_per_hour") * (fposmod(hour - _v("clock", "sunrise"), 24.0) - (12.0 - _v("clock", "sunrise"))))
	var el := deg_to_rad(height)
	var to_sun := Vector3(sin(turn) * cos(el), sin(el), -cos(turn) * cos(el))
	var moon_turn := deg_to_rad(_v("moon", "direction"))
	var moon_el := deg_to_rad(_v("moon", "height"))
	var to_moon := Vector3(sin(moon_turn) * cos(moon_el), sin(moon_el), -cos(moon_turn) * cos(moon_el))
	day = smoothstep(-7.0, 16.0, height)
	var gold := 1.0 - smoothstep(6.0, 34.0, height)  # how low and red the sun is
	var sun := _game.sun
	var env := _game.environment
	if height > 0.0:
		sun.look_at_from_position(to_sun, Vector3.ZERO)
		sun.light_color = Color(1.0, 0.94, 0.85).lerp(Color(1.0, 0.50, 0.20), gold)
		sun.light_energy = _v("sun", "strength") * smoothstep(0.0, 9.0, height) * lerpf(1.0, 0.72, gold)
	else:
		sun.look_at_from_position(to_moon, Vector3.ZERO)
		sun.light_color = Color(0.56, 0.70, 1.0)
		sun.light_energy = _v("moon", "strength") * smoothstep(0.0, -9.0, height)
	# the sky's own light: the scanned noon sky by day, a plain faint blue by night
	var dusk := clampf(1.0 - absf(height - 3.0) / 14.0, 0.0, 1.0)
	env.ambient_light_color = Color(0.36, 0.48, 0.80).lerp(Color(0.95, 0.60, 0.48), dusk)
	env.ambient_light_sky_contribution = day * day
	env.ambient_light_energy = lerpf(_v("moon", "sky_light"), 0.55, day)
	env.background_energy_multiplier = 1.0
	var haze := Color(0.012, 0.018, 0.034).lerp(Color(0.86, 0.80, 0.70), day).lerp(Color(0.78, 0.38, 0.20), dusk * 0.62)
	env.fog_light_color = haze
	env.fog_light_energy = lerpf(0.9, 1.3, day)
	env.fog_sun_scatter = 0.08 + dusk * 0.12 if height > 0.0 else 0.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if day > 0.6 else Environment.REFLECTION_SOURCE_DISABLED
	((_game.shimmer.mesh as QuadMesh).material as ShaderMaterial).set_shader_parameter("strength", smoothstep(8.0, 40.0, height))
	RenderingServer.global_shader_parameter_set("sun_way", to_sun)
	RenderingServer.global_shader_parameter_set("moon_way", to_moon)
	RenderingServer.global_shader_parameter_set("daylight", day)
	RenderingServer.global_shader_parameter_set("dusk", dusk)
	RenderingServer.global_shader_parameter_set("off_noon", smoothstep(0.0, 0.7, absf(hour - 12.0)) if fposmod(hour, 24.0) != 12.0 else 0.0)
