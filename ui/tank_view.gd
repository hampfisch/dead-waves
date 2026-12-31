class_name TankView
extends Control
## What the crew sees on screen: a dot where the player looks, a ring where the gun really points that fills as the
## next shell is loaded, and the gunner's sight with its fixed range marks. No predicted impact point is ever drawn.

const PAPER := Color(1.0, 0.97, 0.9, 0.9)

var game: Game
var _edge := ColorRect.new()
var _lines := Control.new()
var _above := ColorRect.new()  ## daylight falling in when a zombie lifts the lids
var _body := 0.0  ## how much of the light its body blocks
var _ranges := {}  ## hundreds of metres -> how far below the crosshair its mark is cut, as a slope


func setup(g: Game) -> void:
	game = g
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c: Control in [_edge, _above, _lines]:
		c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_edge.material = ShaderMaterial.new()
	(_edge.material as ShaderMaterial).shader = load("res://ui/scope_edge.gdshader")
	_edge.visible = false
	_above.material = ShaderMaterial.new()
	(_above.material as ShaderMaterial).shader = load("res://ui/hatch_light.gdshader")
	_above.visible = false
	_lines.draw.connect(_draw_lines)
	for hundreds in [2, 3, 4]:
		_ranges[hundreds] = -game.tank.flight.solve(hundreds * 100.0).offset.y / (hundreds * 100.0)


func _process(delta: float) -> void:
	visible = game.tank.manned and game.playing
	if not visible:
		return
	_edge.visible = game.tank.sighting
	(_edge.material as ShaderMaterial).set_shader_parameter("aspect", size.x / size.y)
	var falling: bool = game.tank.boarders.any(func(z: Zombie) -> bool: return z.aboard == Zombie.FALLING_IN)
	_above.visible = game.tank.sighting and game.tank.prised > 0.01
	var m := _above.material as ShaderMaterial
	m.set_shader_parameter("open", game.tank.prised)
	m.set_shader_parameter("day", game.day.day)
	_body = move_toward(_body, 1.0 if falling else 0.35 if game.tank.prised > 0.01 else 0.0, delta * 1.1)
	m.set_shader_parameter("body", _body)
	_lines.queue_redraw()


func _draw_lines() -> void:
	var tank := game.tank
	var c := size * 0.5
	var cam := game.player.camera
	var loaded := tank.drive.loaded()
	if not tank.sighting:
		_lines.draw_circle(c, 2.0, Color(0, 0, 0, 0.5), true, -1.0, true)
		_lines.draw_circle(c, 1.3, PAPER, true, -1.0, true)
		var ahead := tank.rig.shield.global_position + tank.bore() * maxf(30.0, tank.rig.shield.global_position.distance_to(tank.aim_point))
		if cam.is_position_behind(ahead):
			return
		var view := Vector2(game.get_viewport().get_visible_rect().size)
		var p := cam.unproject_position(ahead) * size / view
		_lines.draw_arc(p, 13.0, 0, TAU, 40, Color(0, 0, 0, 0.35), 4.0, true)
		_lines.draw_arc(p, 13.0, 0, TAU, 40, Color(PAPER, 0.25 if loaded < 1.0 else 0.9), 1.6, true)
		if loaded < 1.0:
			_lines.draw_arc(p, 13.0, -PI / 2, -PI / 2 + TAU * loaded, 40, PAPER, 2.2, true)
		return
	var ink := Color(0.02, 0.02, 0.02, 0.95).lerp(Color(0.95, 0.16, 0.08, 0.80), 1.0 - game.day.day)  # lit red in the dark
	var slope := size.y * 0.5 / tan(deg_to_rad(cam.fov) * 0.5)
	var mil := slope * 0.001
	var r := size.y * ScopeView.RADIUS
	_lines.draw_line(c + Vector2(-r * 0.9, 0), c + Vector2(-mil * 3.0, 0), ink, 1.4, true)
	_lines.draw_line(c + Vector2(mil * 3.0, 0), c + Vector2(r * 0.9, 0), ink, 1.4, true)
	_lines.draw_line(c + Vector2(0, -mil * 5.0), c + Vector2(0, mil * 45.0), ink, 1.4, true)
	for i in range(1, 6):
		for s: float in [-1.0, 1.0]:
			_lines.draw_line(c + Vector2(s * i * 10.0 * mil, -5), c + Vector2(s * i * 10.0 * mil, 5), ink, 1.4, true)
	var font := get_theme_default_font()
	for h: int in _ranges:
		var y: float = c.y + _ranges[h] * slope
		_lines.draw_line(Vector2(c.x - 14, y), Vector2(c.x + 14, y), ink, 1.4, true)
		_lines.draw_string(font, Vector2(c.x + 20, y + 5), str(h * 100), HORIZONTAL_ALIGNMENT_LEFT, -1, 19, ink)
	# where the player wants the gun, while the turret is still coming round
	var look := -Basis.from_euler(Vector3(game.player.pitch, game.player.yaw, 0)).z
	var far := cam.global_position + look * 100.0
	if tank.off_target > 0.002 and not cam.is_position_behind(far):
		var view := Vector2(game.get_viewport().get_visible_rect().size)
		var p := (cam.unproject_position(far) * size / view - c).limit_length(r * 0.93) + c
		_lines.draw_arc(p, 6.0, 0, TAU, 24, Color(0.8, 0.08, 0.04), 1.6, true)
	if loaded < 1.0:
		_lines.draw_arc(c, r * 0.965, PI * 0.5 - 0.35, PI * 0.5 - 0.35 + 0.7 * loaded, 40, PAPER, 3.0, true)
