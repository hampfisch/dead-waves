class_name Casino
extends Control
## The horror casino: money bursts out as you earn it and flies into a rolling counter ringed with sick little bulbs,
## and every turret has its own line at the side. A broken one turns red and falls to pieces, and is swept up after the wave.

const GOLD := Color(0.93, 0.71, 0.27)
const DULL := Color(0.50, 0.35, 0.13)
const BLOOD := Color(0.80, 0.05, 0.04)
const BONE := Color(0.95, 0.91, 0.81)
const VELVET := Color(0.085, 0.008, 0.010, 0.80)
const POPS := 28
const COINS := 90
const FLY := 0.52  ## seconds before a pop leaves for the counter
const LIFE := 0.86
const REEL := 34
const EDGE := 10.0  ## how far the turret list keeps from the left edge (user, 28 Dec 2026: off to the side)
const SEE_THROUGH := 0.13  ## how solid its plates are, so zombies show through (user, 28 and 30 Dec 2026)
const LETTERS := 0.55  ## and its numbers; a broken turret still shows up in full red
const LIST_SIZE := 0.68  ## 1.0 = as big as it was until 30 Dec 2026
const COLUMN := 13  ## turrets in one column of the list
const ROMAN := ["0", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI", "XXII", "XXIII", "XXIV", "XXV"]


class Pop:
	var t := 99.0
	var amount := 0
	var why := ""
	var at := Vector2.ZERO
	var lean := 0.0
	var text := ""
	var from := Vector2.ZERO  ## where a turret's money starts out, if it is that


class Coin:
	var t := 99.0
	var at := Vector2.ZERO
	var v := Vector2.ZERO
	var spin := 0.0
	var blood := false


class Row:
	var book: Turrets.Book
	var shown := 0.0
	var bump := 0.0
	var dead := 0.0  ## seconds since it broke
	var gone := 0.0  ## seconds since it was swept away
	var y := 0.0
	var pay := 0
	var pay_t := 9.0


var _game: Game
var _pops: Array[Pop] = []
var _coins: Array[Coin] = []
var _rows: Array[Row] = []
var _reel := Control.new()
var _shown := 0.0
var _bump := 0.0
var _rush := 0.0  ## how excited the bulbs are
var _clock := 0.0
var _quiet := 0.0
var _streak := 0.0
var _slot := 0
var _font: Font
var _new_perks := {}  ## seconds since each was bought
var _held := 0  ## paid already but still flying to the counter


func setup(game: Game) -> void:
	_game = game
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_font = get_theme_default_font()
	for i in POPS:
		_pops.append(Pop.new())
	for i in COINS:
		_coins.append(Coin.new())
	_reel.clip_contents = true
	_reel.mouse_filter = MOUSE_FILTER_IGNORE
	_reel.draw.connect(_draw_reel)
	add_child(_reel)
	game.waves.wallet.paid.connect(_on_paid)
	game.turrets.paid_out.connect(_on_paid_out)
	game.perks.bought.connect(func(id: String) -> void: _new_perks[id] = 0.0)


func _on_paid(amount: int, why: String) -> void:
	if why == "turret":
		return  # shown on the turret's own line
	# fast guns: hits right after each other add up in one number, like a slot machine paying out
	var latest := _pops[posmod(_slot - 1, POPS)]
	if why == "hit" and latest.why == "hit" and latest.t < 0.30:
		latest.amount += amount
		latest.t = minf(latest.t, 0.04)
		latest.text = "+$%d" % latest.amount
		return
	var p := _claim()
	p.t = 0.0
	p.amount = amount
	p.why = why
	p.text = "+$%d" % amount
	p.lean = randf_range(-0.16, 0.16)
	p.at = Vector2(randf_range(80.0, 150.0), randf_range(-70.0, 50.0) if why == "hit" else randf_range(-110.0, 20.0))
	if why == "head":
		Sfx.play("jackpot", -9.0, 0.03)
	elif why == "kill":
		_ring()


## The oldest amount makes room; if it was a turret's money still on its way, that counts as arrived.
func _claim() -> Pop:
	var p := _pops[_slot]
	_slot = (_slot + 1) % POPS
	if p.why == "turret" and p.t < LIFE:
		_held -= p.amount
	return p


## A turret's takings leave its line and fly to the counter, one turret after the other.
func _on_paid_out(book: Turrets.Book, amount: int) -> void:
	var waiting := _pops.filter(func(q: Pop) -> bool: return q.why == "turret" and q.t < LIFE).size()
	var p := _claim()
	p.t = -0.55 - waiting * 0.22
	p.amount = amount
	p.why = "turret"
	p.text = "+$%d" % amount
	p.lean = 0.0
	_held += amount
	p.from = Vector2(210.0, size.y * 0.5)
	for r in _rows:
		if r.book == book:
			var at := _row_at(r) + Vector2(176.0, 18.0)
			p.from = Vector2(EDGE + (at.x - EDGE) * _shrink(), size.y * 0.5 + (at.y - size.y * 0.5) * _shrink())


func _ring() -> void:
	if _quiet > 0.0:
		return
	_quiet = 0.05
	_streak = minf(_streak + 1.0, 8.0)
	Sfx.play("coin", -11.0, 0.02, 1.0 + _streak * 0.045)


func _plate() -> Rect2:
	var digits := maxi(3, str(int(maxf(_shown, _game.waves.wallet.money))).length())
	var wide := _cell() * digits + 48.0
	return Rect2(size.x - 34.0 - wide, size.y - 118.0, wide, 46.0)


func _cell() -> float:
	return _font.get_string_size("0", HORIZONTAL_ALIGNMENT_LEFT, -1, REEL).x + 5.0


func _throw_coins(n: int, blood: int) -> void:
	var r := _plate()
	for c in _coins:
		if n + blood <= 0:
			return
		if c.t < 1.1:
			continue
		c.blood = blood > 0
		if blood > 0:
			blood -= 1
		else:
			n -= 1
		c.t = randf_range(-0.08, 0.0)
		c.at = r.position + Vector2(randf() * r.size.x, 6.0)
		c.v = Vector2(randf_range(-130.0, 90.0), randf_range(-330.0, -150.0))
		c.spin = randf() * TAU


func _process(delta: float) -> void:
	if not _game:
		return
	_clock += delta
	_quiet -= delta
	_streak = maxf(0.0, _streak - delta * 2.0)
	var money := maxf(0.0, float(_game.waves.wallet.money - _held))
	var gap := absf(money - _shown)
	_shown = money if gap > 20000.0 else move_toward(_shown, money, delta * maxf(gap * 5.0, 25.0))
	_bump = move_toward(_bump, 0.0, delta * 5.0)
	_rush = move_toward(_rush, 0.0, delta * 0.9)
	for p in _pops:
		var before := p.t
		p.t += delta
		if before < 0.0 and p.t >= 0.0 and p.why == "turret":
			_ring()
		if before < LIFE and p.t >= LIFE:
			if p.why == "turret":
				_held -= p.amount
				Sfx.play("jackpot", -11.0, 0.04)
			_bump = 1.0
			_rush = minf(_rush + (0.08 if p.why == "hit" else (0.8 if p.why == "kill" else 1.5)), 2.0)
			if p.why != "hit":
				_throw_coins(5 if p.why == "kill" else 13, 0 if p.why == "kill" else 5)
	for c in _coins:
		if c.t < 1.1:
			c.t += delta
			if c.t > 0.0:
				c.v.y += 900.0 * delta
				c.at += c.v * delta
				c.spin += delta * 14.0
	for id: String in _new_perks:
		_new_perks[id] += delta
	_work_rows(delta)
	var r := _plate()
	_reel.position = r.position + Vector2(34.0, 4.0)
	_reel.size = r.size - Vector2(42.0, 8.0)
	_reel.queue_redraw()
	queue_redraw()


func _work_rows(delta: float) -> void:
	for b in _game.turrets.books:
		if not _rows.any(func(r: Row) -> bool: return r.book == b):
			var r := Row.new()
			r.book = b
			r.y = _rows.size()
			_rows.append(r)
	var place := 0
	for i in range(_rows.size() - 1, -1, -1):
		var r := _rows[i]
		if r.book not in _game.turrets.books:
			r.gone += delta
			if r.gone > 0.7:
				_rows.remove_at(i)
	for r in _rows:
		r.y = move_toward(r.y, place, delta * 5.0)
		place += 1
		r.shown = move_toward(r.shown, r.book.earned, delta * maxf(absf(r.book.earned - r.shown) * 6.0, 20.0))
		r.bump = move_toward(r.bump, 0.0, delta * 4.0)
		r.pay_t += delta
		if r.book.dead:
			r.dead += delta
		if r.book.fresh > 0:
			r.pay = r.book.fresh + (r.pay if r.pay_t < 0.35 else 0)
			r.pay_t = 0.0
			r.book.fresh = 0
			r.bump = 1.0
			_rush = minf(_rush + 0.25, 2.0)
			_ring()


# ---------------------------------------------------------------- drawing

func _words(text: String, at: Vector2, px: int, colour: Color, edge := 5) -> void:
	draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge, Color(0.03, 0.0, 0.0, colour.a * 0.85))
	draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, colour)


func _draw() -> void:
	var r := _plate()
	var middle := r.get_center()
	var pulse := 1.0 + 0.09 * _bump * _bump
	draw_set_transform(middle * (1.0 - pulse), 0.0, Vector2.ONE * pulse)
	draw_rect(r, VELVET)
	draw_rect(r, DULL.lerp(GOLD, clampf(_rush, 0.0, 1.0)), false, 1.6, true)
	_words("$", r.position + Vector2(13.0, 35.0), REEL, GOLD)
	_bulbs(r)
	draw_set_transform(Vector2.ZERO)
	_draw_rows()
	_draw_perks(r)
	for c in _coins:
		if c.t < 0.0 or c.t >= 1.1:
			continue
		var a := clampf((1.1 - c.t) * 3.0, 0.0, 1.0)
		if c.blood:
			draw_circle(c.at, 2.6, Color(BLOOD * 0.8, a), true, -1.0, true)
			continue
		draw_set_transform(c.at, 0.3, Vector2(maxf(absf(cos(c.spin)), 0.12), 1.0))
		draw_circle(Vector2.ZERO, 5.5, Color(DULL, a), true, -1.0, true)
		draw_circle(Vector2.ZERO, 4.0, Color(GOLD.lerp(BONE, maxf(0.0, sin(c.spin)) * 0.6), a), true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
	for p in _pops:
		if p.t >= 0.0 and p.t < LIFE:
			_draw_pop(p, middle)


func _draw_pop(p: Pop, goal: Vector2) -> void:
	var px := 26 if p.why == "hit" else (34 if p.why == "turret" else (40 if p.why == "kill" else 56))
	var pop := clampf(p.t / 0.13, 0.0, 1.0)
	var grown := pop * (1.0 + 0.5 * sin(pop * PI))
	var fly := clampf((p.t - FLY) / (LIFE - FLY), 0.0, 1.0)
	fly *= fly
	var home := p.from + Vector2(40.0 * minf(p.t / FLY, 1.0), 0) if p.why == "turret" else size * 0.5 + p.at + Vector2(0, -26.0 * minf(p.t / FLY, 1.0))
	var at := home.lerp(goal, fly) + Vector2(0, -90.0 * sin(fly * PI) * 0.6)
	var shake := Vector2(sin(p.t * 90.0), cos(p.t * 77.0)) * 3.0 * maxf(0.0, 1.0 - p.t * 4.0) if p.why == "head" else Vector2.ZERO
	var colour := BONE if p.why == "hit" else GOLD
	if p.why == "head":
		colour = BLOOD.lerp(GOLD, 0.5 + 0.5 * sin(p.t * 38.0))
	elif p.why == "kill":
		colour = GOLD.lerp(BONE, maxf(0.0, 1.0 - p.t * 5.0))
	draw_set_transform(at + shake, p.lean * (1.0 - fly), Vector2.ONE * maxf(grown * lerpf(1.0, 0.45, fly), 0.01))
	var wide := _font.get_string_size(p.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_words(p.text, Vector2(-wide * 0.5, px * 0.35), px, colour, 5 if p.why == "hit" else 8)
	if p.why == "head" and fly <= 0.0:
		var w := _font.get_string_size("Headshot", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_words("Headshot", Vector2(-w * 0.5, px * 0.35 + 25.0), 24, BLOOD.lerp(BONE, 0.25), 6)
	draw_set_transform(Vector2.ZERO)


## Little lamps round the counter. They limp along when nothing happens and race when the money comes in. One is dead.
func _bulbs(r: Rect2) -> void:
	var across := int(r.size.x / 15.0)
	var n := across * 2 + 4
	for i in n:
		var at: Vector2
		if i < across:
			at = r.position + Vector2((i + 0.5) * r.size.x / across, 0.0)
		elif i < across + 2:
			at = r.position + Vector2(r.size.x, r.size.y * (0.33 + 0.34 * (i - across)))
		elif i < across * 2 + 2:
			at = r.end - Vector2((i - across - 2 + 0.5) * r.size.x / across, 0.0)
		else:
			at = r.position + Vector2(0.0, r.size.y * (0.67 - 0.34 * (i - across * 2 - 2)))
		var lit := 0.16 + 0.10 * sin(_clock * 1.3 + i * 2.1)
		if _rush > 0.0:
			lit = maxf(lit, minf(_rush, 1.0) if posmod(i + int(_clock * 14.0), 3) == 0 else 0.1)
		if i == 4:
			lit = 0.02
		elif i == n - 5 and fmod(_clock * 7.0, 5.0) > 4.2:
			lit = 0.05
		var c := BLOOD.lerp(GOLD, 0.35 + 0.65 * lit)
		draw_circle(at, 5.5, Color(c, lit * 0.28), true, -1.0, true)
		draw_circle(at, 2.3, Color(c * (0.3 + 0.9 * lit), 0.95), true, -1.0, true)


func _draw_reel() -> void:
	var value := _shown
	var digits := maxi(3, str(int(maxf(_shown, _game.waves.wallet.money))).length())
	var cell := _cell()
	var high := _reel.size.y
	var carry := fmod(value, 1.0)
	for i in digits:
		var place := pow(10.0, i)
		var whole := floorf(value / place)
		var digit := int(fmod(whole, 10.0))
		var roll := carry
		carry = roll if digit == 9 else 0.0  # the next wheel turns only while this one goes from 9 to 0
		var x := _reel.size.x - (i + 1) * cell
		var faint := whole <= 0.0 and i > 0
		for k in 2:
			var s := str((digit + k) % 10)
			var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, REEL).x
			_reel.draw_string(_font, Vector2(x + (cell - w) * 0.5, 31.0 + (k - roll) * high), s, HORIZONTAL_ALIGNMENT_LEFT, -1, REEL,
				Color(DULL, 0.35) if faint else GOLD.lerp(BONE, 0.35 + 0.5 * _bump))
		if i:
			_reel.draw_line(Vector2(x + cell, 3), Vector2(x + cell, high - 3), Color(0, 0, 0, 0.45), 1.0)


## What the player has bought from the machines: one round enamel badge each, above the money.
func _draw_perks(plate: Rect2) -> void:
	const R := 23.0
	var n := Perks.owned.size()
	for i in n:
		var id := Perks.owned[i]
		var t: float = _new_perks.get(id, 9.0)
		var pop := clampf(t / 0.22, 0.0, 1.0)
		var grown := pop * (1.0 + 1.3 * sin(pop * PI)) + 0.6 * exp(-t * 3.0) * pop
		var at := Vector2(plate.end.x - R - 2.0 - (n - 1 - i) * (R * 2.0 + 10.0), plate.position.y - R - 26.0)
		draw_set_transform(at, 0.25 * exp(-t * 4.0) * sin(t * 30.0), Vector2.ONE * maxf(grown, 0.01))
		var paint := Perks.colour(id)
		draw_circle(Vector2(0, 1.5), R + 3.5, Color(0, 0, 0, 0.45), true, -1.0, true)
		draw_circle(Vector2.ZERO, R + 1.5, DULL.lerp(GOLD, 0.45 + 0.25 * sin(_clock * 1.7 + i)), true, -1.0, true)
		draw_circle(Vector2.ZERO, R - 1.5, Color(0.05, 0.01, 0.01), true, -1.0, true)
		draw_circle(Vector2.ZERO, R - 3.0, paint * 0.75 + Color(0, 0, 0, 1.0), true, -1.0, true)
		draw_arc(Vector2.ZERO, R - 6.0, PI * 1.1, PI * 1.75, 16, Color(1, 1, 1, 0.16), 3.0, true)
		_emblem(id)
		draw_set_transform(Vector2.ZERO)
		if t < 4.5 and i == n - 1:  # its name, for a few seconds
			var fade := clampf(t * 4.0, 0.0, 1.0) * clampf((4.5 - t) * 2.0, 0.0, 1.0)
			var title: String = Data.perks.get_value(id, "name")
			var does: String = Data.perks.get_value(id, "does")
			for line: Array in [[title, 34, -58.0, GOLD], [does, 20, -34.0, BONE]]:
				var w := _font.get_string_size(line[0], HORIZONTAL_ALIGNMENT_LEFT, -1, line[1]).x
				_words(line[0], Vector2(plate.end.x - w, at.y + float(line[2])), line[1], Color(line[3], fade), 6)


## The same emblems as on the machines, drawn in a circle 34 across.
func _emblem(id: String) -> void:
	match id:
		"health":
			var drop := PackedVector2Array()
			for i in 24:
				var a := TAU * i / 24.0
				drop.append(Vector2(10.5 * sin(a) * pow(sin(a / 2.0), 1.5), 2.0 - 14.0 * cos(a)))
			draw_colored_polygon(drop, BONE)
		"reload":
			draw_arc(Vector2.ZERO, 10.5, deg_to_rad(10.0), deg_to_rad(300.0), 28, BONE, 3.6, true)
			draw_colored_polygon(PackedVector2Array([Vector2(1.5, -4.0), Vector2(6.0, -16.0), Vector2(13.5, -6.0)]), BONE)
			draw_circle(Vector2.ZERO, 3.4, BONE, true, -1.0, true)
		"ammo":
			for x: float in [-8.0, 0.0, 8.0]:
				draw_colored_polygon(PackedVector2Array([Vector2(x - 2.8, 11), Vector2(x - 2.8, -4), Vector2(x - 1.8, -9), Vector2(x, -13), Vector2(x + 1.8, -9), Vector2(x + 2.8, -4), Vector2(x + 2.8, 11)]), BONE)
				draw_rect(Rect2(x - 3.5, 10.0, 7.0, 2.6), BONE)
		"rate":
			draw_colored_polygon(PackedVector2Array([Vector2(3.5, -15), Vector2(-8.5, 1.6), Vector2(-1.7, 1.6), Vector2(-4.4, 15), Vector2(8.7, -3.2), Vector2(1.5, -3.2)]), BONE)
		"strength":
			draw_circle(Vector2(0, -3.0), 10.5, BONE, true, -1.0, true)
			draw_rect(Rect2(-5.6, 4.0, 11.2, 9.0), BONE)
			for x: float in [-4.2, 4.2]:
				draw_circle(Vector2(x, -2.6), 3.1, Color(0.05, 0.02, 0.02), true, -1.0, true)
			draw_colored_polygon(PackedVector2Array([Vector2(0, 0.6), Vector2(-1.7, 4.0), Vector2(1.7, 4.0)]), Color(0.05, 0.02, 0.02))
			for x: float in [-2.4, 0.0, 2.4]:
				draw_line(Vector2(x, 8.0), Vector2(x, 13.0), Color(0.05, 0.02, 0.02), 1.0)


## Twenty-five turrets have to fit too: a long list gets smaller.
func _shrink() -> float:
	return clampf((size.y - 330.0) / maxf(minf(_rows.size(), COLUMN) * 44.0, 1.0), 0.45, 1.0) * LIST_SIZE


## Where a line of the list stands before shrinking. After COLUMN lines a second column begins.
func _row_at(r: Row) -> Vector2:
	var column := floorf((r.y + 0.001) / COLUMN)
	return Vector2(EDGE + column * 172.0, size.y * 0.5 - minf(_rows.size(), COLUMN) * 21.0 + (r.y - column * COLUMN) * 44.0)


func _place(at: Vector2, turn: float, grown: Vector2) -> void:
	var k := _shrink()
	draw_set_transform(Vector2(EDGE + (at.x - EDGE) * k, size.y * 0.5 + (at.y - size.y * 0.5) * k), turn, grown * k)


func _draw_rows() -> void:
	if _rows.is_empty():
		return
	for r in _rows:
		var b := r.book
		var out := clampf(r.gone / 0.6, 0.0, 1.0)
		var at := _row_at(r) - Vector2(out * out * 220.0, 0.0)
		var fade := 1.0 - out
		var red := clampf(r.dead / 0.18, 0.0, 1.0)
		var fall := clampf((r.dead - 0.45) / 0.5, 0.0, 1.0)
		var drop := fall * fall
		if r.dead > 0.0 and r.dead < 0.55:
			at += Vector2(sin(r.dead * 95.0), cos(r.dead * 83.0)) * 4.0 * (1.0 - r.dead)
		var tint := GOLD.lerp(BLOOD, red)
		var dim := 0.5 if b.carried else 1.0
		var ink := lerpf(LETTERS, 1.0, red) * fade * dim
		var pulse := 1.0 + 0.10 * r.bump * r.bump
		_place(at + Vector2(0, drop * 9.0), drop * 0.13, Vector2(pulse, pulse * (1.0 - drop * 0.35)))
		draw_rect(Rect2(0, 0, 158, 36), Color(VELVET.lerp(Color(0.35, 0.0, 0.0, 0.85), red * (1.0 - drop * 0.6)), lerpf(SEE_THROUGH, 0.78, red) * fade * dim))
		draw_rect(Rect2(0, 0, 158, 36), Color(DULL.lerp(BLOOD, red), lerpf(0.20, 1.0, red) * fade * dim), false, 1.4, true)
		if not b.dead:
			draw_rect(Rect2(7, 31, 144, 2), Color(0, 0, 0, 0.3 * dim))
			draw_rect(Rect2(7, 31, 144 * b.share, 2), Color(BLOOD.lerp(GOLD, b.share), lerpf(1.0, LETTERS, b.share) * dim))
		# the letters come loose one by one and end up in a heap
		var text: String = (ROMAN[b.number] if b.number < ROMAN.size() else str(b.number)) + "."
		_loose(text, at + Vector2(10, 26), 25, Color(tint, ink), drop, r, 0)
		var sum := "$%d" % int(r.shown)
		var w := _font.get_string_size(sum, HORIZONTAL_ALIGNMENT_LEFT, -1, 27).x
		_loose(sum, at + Vector2(148 - w, 27), 27, Color(BONE.lerp(BLOOD, red), ink), drop, r, 9)
		if r.pay_t < 0.9:
			var k := r.pay_t / 0.9
			_place(at + Vector2(168.0 + 34.0 * (1.0 - pow(1.0 - k, 3.0)), 27.0), -0.06, Vector2.ONE * (1.0 + 0.4 * maxf(0.0, 1.0 - k * 6.0)))
			_words("+$%d" % r.pay, Vector2.ZERO, 27, Color(GOLD, clampf((1.0 - k) * 2.5, 0.0, 1.0) * 0.75))
	draw_set_transform(Vector2.ZERO)


func _loose(text: String, at: Vector2, px: int, colour: Color, drop: float, r: Row, seed_: int) -> void:
	var x := 0.0
	for i in text.length():
		var s := text[i]
		var odd := sin((i + seed_) * 12.9 + r.book.number * 4.1)
		var late := clampf(drop * 1.5 - 0.06 * i, 0.0, 1.0)
		_place(at + Vector2(x + odd * 9.0 * late, late * (9.0 + 5.0 * absf(odd))), odd * 1.5 * late, Vector2.ONE)
		_words(s, Vector2.ZERO, px, colour, 4)
		x += _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func reset() -> void:
	_rows.clear()
	_shown = _game.waves.wallet.money
	_held = 0
	for p in _pops:
		p.t = 99.0
	_new_perks.clear()
