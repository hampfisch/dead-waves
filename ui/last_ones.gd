class_name LastOnes
extends Control
## When nothing but crawlers is left of a wave, a faint red arrow shows the way to the nearest one.

var target: Zombie
var _game: Game
var _clock := 0.0
var _shown := 0.0


func setup(game: Game) -> void:
	_game = game
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _find() -> Zombie:
	var w := _game.waves
	if w.state != WaveLoop.FIGHT or w.left_queued() > 0:
		return null
	var best: Zombie = null
	var me := _game.player.global_position
	for z in _game.horde.living():
		if not z.wounds.crawling:
			return null
		if not best or z.global_position.distance_squared_to(me) < best.global_position.distance_squared_to(me):
			best = z
	return best


func _process(delta: float) -> void:
	if not _game:
		return
	_clock -= delta
	if _clock <= 0.0:
		_clock = 0.2
		target = _find()
	if target and not target.alive():
		target = null
	_shown = move_toward(_shown, 1.0 if target else 0.0, delta * 2.0)
	visible = _shown > 0.0
	if visible:
		queue_redraw()


func _draw() -> void:
	if not target:
		return
	_show_way(target.global_position + Vector3.UP * 0.75, Color(Casino.BLOOD, (0.42 + 0.10 * sin(Time.get_ticks_msec() * 0.005)) * _shown))


## Over it when it is on the screen, else towards it.
func _show_way(over: Vector3, colour: Color) -> void:
	var cam := _game.get_viewport().get_camera_3d()
	if not cam.is_position_behind(over):
		var at := cam.unproject_position(over) * size / Vector2(_game.get_viewport().get_visible_rect().size)
		if Rect2(Vector2.ZERO, size).grow(-30.0).has_point(at):
			_arrow(at + Vector2(0, -20.0), PI, 0.7, colour)
			return
	var way := (over - cam.global_position) * cam.global_basis
	var turn := atan2(way.x, -way.z)
	_arrow(size * 0.5 + Vector2(sin(turn), -cos(turn)) * size.y * 0.36, turn, 1.0, colour)


func _arrow(at: Vector2, turn: float, big: float, colour: Color) -> void:
	draw_set_transform(at, turn, Vector2.ONE * big)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -20), Vector2(17, 14), Vector2(0, 5)]), colour)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -20), Vector2(0, 5), Vector2(-17, 14)]), colour)
	draw_polyline(PackedVector2Array([Vector2(0, -20), Vector2(17, 14), Vector2(0, 5), Vector2(-17, 14), Vector2(0, -20)]), Color(0.08, 0, 0, colour.a * 0.9), 1.4, true)
	draw_set_transform(Vector2.ZERO)
