class_name Crosshair
extends Control
## Four faint ticks for firing from the hip. They stand as far apart as the shots can scatter, and fade as you raise the
## sights. They mark where you look, never where a bullet will land.

var _game: Game
var _seen := 0.0
var _gap := 0.0


func setup(game: Game) -> void:
	_game = game
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	var p := _game.player
	var on := _game.rifle.visible and not p.vehicle and not p.hands_full and (not p.health.is_dead() or p.floored)
	var seen := (1.0 - smoothstep(0.0, 0.45, _game.rifle._aim)) * float(Data.player.get_value("crosshair", "strength")) if on else 0.0
	var gap := tan(deg_to_rad(_game.rifle._v("handling", "hipfire_spread_degrees"))) / tan(deg_to_rad(p.camera.fov) * 0.5) * size.y * 0.5
	if absf(seen - _seen) > 0.002 or absf(gap - _gap) > 0.25:
		_seen = seen
		_gap = gap
		queue_redraw()


func _draw() -> void:
	if _seen <= 0.0:
		return
	var unit := size.y / 900.0
	var length := float(Data.player.get_value("crosshair", "length")) * unit
	var middle := size * 0.5
	for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
		var from := middle + d * _gap
		draw_line(from, from + d * length, Color(0, 0, 0, _seen * 0.45), 3.4 * unit, true)  # a dark edge, to show on pale sand
		draw_line(from + d * unit, from + d * (length - unit), Color(1, 1, 1, _seen), 1.4 * unit, true)
