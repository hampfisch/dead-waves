class_name WaveShow
extends Control
## The start of a new level: strings of firecrackers go off, the number slams into the middle of the screen, flashes and
## flies to its place at the bottom left. The turrets that lived hand over their money meanwhile (Casino).

const HIT := 0.16
const HOLD := 1.75
const LAND := 2.35
const OVER := 3.4
const SPARKS := 260
const PLACE := Vector2(36.0, -32.0)  ## from the bottom left corner; the same as the Wave label in hud.tscn
const SMALL := 27.0
const BIG := 176.0


class Spark:
	var t := 9.0
	var life := 0.5
	var at := Vector2.ZERO
	var v := Vector2.ZERO
	var red := false


var landed := true  ## the label may show again
var _t := 99.0
var _text := ""
var _sparks: Array[Spark] = []
var _next := 0
var _bangs: Array[Dictionary] = []
var _font: Font
var _rng := RandomNumberGenerator.new()


func setup() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font = get_theme_default_font()
	for i in SPARKS:
		_sparks.append(Spark.new())


func play(wave: int) -> void:
	_text = "Wave %d" % wave
	_t = 0.0
	landed = false
	visible = true
	_bangs.clear()
	for side: float in [-1.0, 1.0]:  # two strings hanging beside the number burn from the bottom up
		for i in 13:
			_bangs.append({"at": Vector2(side * _rng.randf_range(250.0, 330.0), 150.0 - i * 25.0 + _rng.randf_range(-9, 9)), "t": 0.10 + i * 0.095 + _rng.randf_range(0.0, 0.05), "gone": false, "big": i == 12})
	Sfx.play("firecrackers", -5.0, 0.03)
	Sfx.play("wave_slam", -4.0, 0.0)


func stop() -> void:
	_t = 99.0
	landed = true
	visible = false


func _process(delta: float) -> void:
	if _t > OVER:
		visible = false
		return
	_t += delta
	landed = _t >= LAND
	var middle := size * Vector2(0.5, 0.42)
	for b in _bangs:
		if not b.gone and _t >= b.t:
			b.gone = true
			_burst(middle + b.at, 24 if b.big else 9, 1.6 if b.big else 1.0)
	for s in _sparks:
		if s.t < s.life:
			s.t += delta
			s.v.y += 520.0 * delta
			s.v *= exp(-delta * 2.6)
			s.at += s.v * delta
	queue_redraw()


func _burst(at: Vector2, n: int, power: float) -> void:
	for i in n:
		var s := _sparks[_next]
		_next = (_next + 1) % SPARKS
		s.t = 0.0
		s.life = _rng.randf_range(0.25, 0.75) * power
		s.at = at
		s.v = Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(90.0, 460.0) * power
		s.red = _rng.randf() < 0.35


func _draw() -> void:
	if _t > OVER:
		return
	var middle := size * Vector2(0.5, 0.42)
	for b in _bangs:
		var since: float = _t - b.t
		if since < 0.0:  # a red paper tube with a fuse
			var c: Vector2 = middle + b.at
			var a := clampf(_t * 9.0, 0.0, 1.0)
			draw_line(c, c + Vector2(-signf(b.at.x) * 15.0, -9.0), Color(0.62, 0.03, 0.03, a), 6.0, true)
			draw_line(c, c + Vector2(0, -25.0), Color(0.45, 0.36, 0.2, a), 1.2, true)
		elif since < 0.09:
			var r := (26.0 if not b.big else 60.0) * (1.0 - since * 5.0)
			draw_circle(middle + b.at, r * 1.8, Color(1.0, 0.55, 0.15, 0.22), true, -1.0, true)
			draw_circle(middle + b.at, r * 0.6, Color(1.0, 0.95, 0.8, 0.95), true, -1.0, true)
	for s in _sparks:
		if s.t < s.life:
			var a := 1.0 - s.t / s.life
			var c := Casino.BLOOD.lerp(Color(1, 0.3, 0.1), 0.5) if s.red else Casino.GOLD.lerp(Casino.BONE, a)
			draw_line(s.at, s.at - s.v * 0.035, Color(c, a), 2.2, true)
	if _t >= LAND:
		return
	var fly := clampf((_t - HOLD) / (LAND - HOLD), 0.0, 1.0)
	fly = fly * fly * (3.0 - 2.0 * fly)
	var px := lerpf(BIG, SMALL, fly)
	var slam := clampf(_t / HIT, 0.0, 1.0)
	var grow := lerpf(2.6, 1.0, slam * slam) * (1.0 + 0.05 * maxf(0.0, 1.0 - absf(_t - HIT - 0.05) * 12.0))
	var wide := _font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(BIG)).x * px / BIG
	var from := middle + Vector2(-wide * 0.5, px * 0.33)
	var at := from.lerp(Vector2(PLACE.x, size.y + PLACE.y), fly)
	var shake := Vector2(sin(_t * 97.0), cos(_t * 81.0)) * 9.0 * maxf(0.0, 1.0 - absf(_t - HIT) * 4.0) * slam
	var colour := Casino.BLOOD.lerp(Casino.GOLD, 0.5 + 0.5 * sin(_t * 26.0)) if _t < 1.2 else Casino.GOLD
	colour = colour.lerp(Color.WHITE, maxf(maxf(0.0, 1.0 - absf(_t - HIT) * 7.0), fly))
	var scale_ := px / BIG * grow
	draw_set_transform(at + shake + Vector2(wide * 0.5, -px * 0.3) * (1.0 - grow), 0.0, Vector2.ONE * scale_)
	draw_string_outline(_font, Vector2.ZERO, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(BIG), 30, Color(0.05, 0.0, 0.0, 0.9 * slam))
	draw_string(_font, Vector2.ZERO, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(BIG), Color(colour, slam))
	draw_set_transform(Vector2.ZERO)
