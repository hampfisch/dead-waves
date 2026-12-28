extends Control
## Small diagonal ticks around the crosshair; larger and red for headshots.

var _t := 0.0
var _head := false


func flash(head: bool) -> void:
	_t = 1.0
	_head = head


func _process(delta: float) -> void:
	if _t > 0.0:
		_t = maxf(0.0, _t - delta * (2.2 if _head else 3.4))
		queue_redraw()


func _draw() -> void:
	if _t <= 0.0:
		return
	var c := size * 0.5
	var colour := Color(1.0, 0.24, 0.16, _t) if _head else Color(1, 1, 1, _t)
	var a := 9.0 + (1.0 - _t) * 3.0
	var b := a + (13.0 if _head else 8.0)
	for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var n := d.normalized()
		draw_line(c + n * a, c + n * b, Color(0, 0, 0, _t * 0.5), 5.0 if _head else 4.0, true)
		draw_line(c + n * a, c + n * b, colour, 3.0 if _head else 2.0, true)
