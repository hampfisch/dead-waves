class_name RoofWay
extends RefCounted
## The church's other way up (user, 31 Dec 2026: ladders on its sides, so zombies get on the roof and follow): two iron ladders to the
## eaves, the roof itself as one more level to walk on, and an iron stair from the roof into the tower room.
## Everything here is relative to the building. `Building` asks it for footings and routes; zombies and the player climb by it.

const LADDER := 100  ## a footing on ladder l has y = LADDER + l and z = the height
const STAIR := 200  ## one on iron stair e has y = STAIR + e and z = the share of it climbed
const INF_ := 1e9
const CRAWLER := -2  ## for `route`: takes no ladder. -1 = anybody, 0 or more = already in the queue at that ladder

class Ladder:
	var foot: Vector2
	var top: Vector2
	var out: Vector2  ## where people come from and go to in the open
	var height: float
	var inward: float  ## +1 or -1 along x
	var foot_w: Vector2  ## the same two in the world, exactly as they stand in the routes
	var top_w: Vector2
	var line: Array[Zombie] = []  ## who is on it
	var going_up := true
	var wanted := 0  ## how many more are on their way to it

class Stair:
	var lane: float  ## x of its middle
	var a: Vector2  ## z and height at the bottom
	var b: Vector2
	var end: float
	var door: float
	var level: int
	var side: float
	var bottom: Vector2
	var landing: Vector2
	var inside: Vector2

var level: int  ## the roof's number among the levels
var ladders: Array[Ladder] = []
var stairs: Array[Stair] = []
var _b: Building
var _rect: Rect2
var _half: float
var _eave: float
var _pitch: float
var _holes: Array[Rect2] = []
var _tower: Rect2
var _spots := PackedVector2Array()  ## the places where one can change level: ladders foot and top, iron stairs bottom and door, stair corners
var _levels := PackedInt32Array()
var _far: Array[PackedFloat32Array] = []  ## shortest walk between any two spots: 0 as measured, 1 with the queues at the ladders, 2 for crawlers,
## 3 and 4 for those already in the queue at ladder 0 or 1: they do not go away because of it
var _next: Array[PackedInt32Array] = []
var _queue := PackedFloat32Array([0.0, 0.0])  ## metres a queue is worth, for the other core
var _stale := false


func _init(b: Building) -> void:
	_b = b
	level = b.plan.floors.size()
	var r: Dictionary = b.plan.roof
	_rect = _box(r.rect)
	_half = r.half
	_eave = r.eave
	_pitch = r.pitch
	for h: Array in r.holes:
		_holes.append(_box(h))
	_tower = _box(r.solid[0])
	for d: Dictionary in b.plan.ladders:
		var l := Ladder.new()
		l.foot = Vector2(d.foot[0], d.foot[1])
		l.top = Vector2(d.top[0], d.top[1])
		l.out = Vector2(d.out[0], d.out[1])
		l.height = d.height
		l.inward = signf(l.top.x - l.foot.x)
		l.foot_w = b._world(l.foot)
		l.top_w = b._world(l.top)
		ladders.append(l)
		_add(l.foot, 0)
		_add(l.top, level)
	for d: Dictionary in b.plan.climbs:
		var s := Stair.new()
		s.side = d.side
		s.lane = s.side * (float(d.x[0]) + float(d.x[1])) * 0.5
		s.a = Vector2(d.from[0], d.from[1])
		s.b = Vector2(d.to[0], d.to[1])
		s.end = d.end
		s.door = d.door
		s.level = int(d.level)
		s.bottom = Vector2(s.lane, s.a.x - 0.7)
		s.landing = Vector2(s.lane, s.door)
		s.inside = Vector2(s.side * 2.9, s.door)
		stairs.append(s)
		_add(s.bottom, level)
		_add(s.inside, s.level)
	for k in level:
		_add(b._corner(0, 0), k)
	for i in 5:
		_far.append(PackedFloat32Array())
		_next.append(PackedInt32Array())
	_solve(0, PackedFloat32Array([0.0, 0.0]))
	_solve_queues()
	_solve(2, PackedFloat32Array([INF_, INF_]))


func _solve_queues() -> void:
	_solve(1, _queue)
	_solve(3, PackedFloat32Array([0.0, _queue[1]]))
	_solve(4, PackedFloat32Array([_queue[0], 0.0]))


static func _box(r: Array) -> Rect2:
	return Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1])


func _add(p: Vector2, on: int) -> void:
	_spots.append(p)
	_levels.append(on)


func _corner(k: int) -> int:
	return 2 * ladders.size() + 2 * stairs.size() + k


## All shortest ways between the spots, with this many metres added to each ladder.
func _solve(which: int, extra: PackedFloat32Array) -> void:
	var n := _spots.size()
	var far := PackedFloat32Array()
	var next := PackedInt32Array()
	far.resize(n * n)
	next.resize(n * n)
	far.fill(INF_)
	next.fill(-1)
	var link := func(i: int, j: int, d: float) -> void:
		far[i * n + j] = d
		far[j * n + i] = d
		next[i * n + j] = j
		next[j * n + i] = i
	for i in n:
		far[i * n + i] = 0.0
		next[i * n + i] = i
		for j in range(i + 1, n):
			if _levels[i] == _levels[j]:
				link.call(i, j, _between(_levels[i], _spots[i], _spots[j]))
	for l in ladders.size():
		link.call(2 * l, 2 * l + 1, ladders[l].height * float(Data.zombies.get_value("ladder", "worth")) + extra[l])
	for e in stairs.size():
		var o := 2 * ladders.size() + 2 * e
		link.call(o, o + 1, 7.0)
	for k in level - 1:
		link.call(_corner(k), _corner(k + 1), _flight())
	for k in n:
		for i in n:
			var one := far[i * n + k]
			if one < INF_:
				for j in n:
					var d := one + far[k * n + j]
					if d < far[i * n + j] - 0.001:
						far[i * n + j] = d
						next[i * n + j] = next[i * n + k]
	_far[which] = far
	_next[which] = next


func _flight() -> float:
	return 8.0 * (_b._w - _b._lane)


## Metres between two places on one level. On the ground the walls count: one goes round by a door.
func _between(on: int, a: Vector2, b: Vector2) -> float:
	if on == 0:
		var ia := _b._within(a, 0.0)
		if ia != _b._within(b, 0.0):
			var o := b if ia else a
			var i := a if ia else b
			var best := INF_
			for w: Array in _b.plan.ways_in:
				best = minf(best, o.distance_to(Vector2(w[0], w[1])) + Vector2(w[0], w[1]).distance_to(Vector2(w[2], w[3])) + Vector2(w[2], w[3]).distance_to(i))
			return best
	return a.distance_to(b)


# ---------------------------------------------------------------- standing on it

func over(p: Vector2) -> bool:
	return _rect.has_point(p) and not _tower.has_point(p) and not Building._in(_holes, p)


func height(p: Vector2) -> float:
	return _eave + (_half - absf(p.x)) * _pitch


## Which way up is on the roof, in the world.
func normal(p: Vector2) -> Vector3:
	return (_b.basis * Vector3(signf(p.x) * _pitch, 1.0, 0)).normalized()


## The iron stair under this place: its number and the share climbed; -1 for none.
func _on_stair(p: Vector2) -> Vector2:
	for e in stairs.size():
		var s := stairs[e]
		var x := p.x * s.side
		if x > (3.45 if p.y > s.b.x else 3.75) and x < 5.0 and p.y > s.a.x and p.y < s.end:
			return Vector2(e, clampf((p.y - s.a.x) / (s.b.x - s.a.x), 0.0, 1.0))
	return Vector2(-1, 0)


func _stair_height(p: Vector2, at: Vector2) -> float:
	var s := stairs[int(at.x)]
	var y := lerpf(s.a.y, s.b.y, at.y)
	return maxf(y, height(p)) if absf(p.x) > 3.75 else y


## What somebody up here stands on, like `Building._footing`; x = INF when it is something below the roof.
func footing(p: Vector2, top: float) -> Vector3:
	var at := _on_stair(p)
	if at.x >= 0.0:
		var y := _stair_height(p, at)
		if y <= top:
			return Vector3(y, -1, level)
	if over(p):
		var y := height(p)
		if y <= top:
			return Vector3(y, -1, level)
	return Vector3(INF, 0, 0)


## On the narrow parts the lane decides, not the grid: 0 = not on one, 1 = free, -1 = shut.
func lane(p: Vector2, y: float) -> int:
	for s in stairs:
		var x := p.x * s.side
		if x > 3.45 and x < 5.0 and p.y > s.a.x - 1.0 and p.y < s.end and y > s.a.y - 1.2:
			if p.y > s.b.x + 0.1 and x < 4.0:
				return 1 if absf(p.y - s.door) < 0.42 else -1
			if p.y > s.a.x - 0.6:
				return 1 if x > 4.0 and x < 4.75 and p.y < s.end - 0.3 else -1
	return 0


## As `footing`, but a place on a ladder or an iron stair says so.
func place(p: Vector2, y: float, f: Vector3) -> Vector3:
	for l in ladders.size():
		var d := ladders[l]
		if absf(p.y - d.foot.y) < 0.5 and absf(p.x - d.foot.x) < 0.45 and y > 0.9:
			return Vector3(y, LADDER + l, clampf(y, 0.0, d.height))
	if f.y < 0.0 and int(f.z) == level:
		var at := _on_stair(p)
		if at.x >= 0.0:
			return Vector3(f.x, STAIR + int(at.x), at.y)
	return f


# ---------------------------------------------------------------- the way

## The spots somebody at `p` can start from or arrive at, and how far each is: pairs of number and metres.
func _doors(p: Vector2, f: Vector3) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var y := int(f.y)
	if y >= STAIR:
		var o := 2 * ladders.size() + 2 * (y - STAIR)
		out = [Vector2(o, f.z * 7.0), Vector2(o + 1, (1.0 - f.z) * 5.0 + 2.0)]
	elif y >= LADDER:
		out = [Vector2(2 * (y - LADDER), f.z), Vector2(2 * (y - LADDER) + 1, ladders[y - LADDER].height - f.z)]
	elif y >= 0:
		out = [Vector2(_corner(y), f.z * 0.25 * _flight()), Vector2(_corner(y + 1), (4.0 - f.z) * 0.25 * _flight())]
	else:
		for i in _spots.size():
			if _levels[i] == int(f.z):
				out.append(Vector2(i, _between(int(f.z), p, _spots[i])))
	return out


## The cheapest pair of spots between two places: x, y the spots, z metres.
func _best(which: int, a: Vector2, fa: Vector3, b: Vector2, fb: Vector3) -> Vector3:
	var best := Vector3(-1, -1, INF_)
	var n := _spots.size()
	var ends := _doors(b, fb)
	for s in _doors(a, fa):
		var i := int(s.x)
		for t in ends:
			var j := int(t.x)
			var d := s.y + t.y + _far[which][i * n + j]
			if d < best.z:
				best = Vector3(i, j, d)
	return best


func _same(fa: Vector3, fb: Vector3) -> bool:
	return fa.y < 0.0 and fb.y < 0.0 and fa.z == fb.z


func length(a: Vector2, fa: Vector3, b: Vector2, fb: Vector3) -> float:
	if _same(fa, fb) or (fa.y >= LADDER and fa.y == fb.y):
		return a.distance_to(b)
	if fa.y >= 0.0 and fa.y == fb.y:
		return absf(fb.z - fa.z) * 0.25 * _flight()
	return _best(0, a, fa, b, fb).z


## True when `Building`'s own way of walking knows nothing of this trip.
func leads(fa: Vector3, fb: Vector3) -> bool:
	return not _same(fa, fb) and not (fa.y >= 0.0 and fa.y == fb.y and fa.y < LADDER)


func route(paths: Paths, from: Vector3, to: Vector3, a: Vector2, fa: Vector3, b: Vector2, fb: Vector3, who: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	if fa.y >= STAIR and fa.y == fb.y:
		out.append(_b._world(b))
		return out
	if _stale and who != CRAWLER:
		_stale = false
		_solve_queues()
	var which := 2 if who == CRAWLER else 1 if who < 0 else 3 + who
	var best := _best(which, a, fa, b, fb)
	if best.x < 0.0:
		return out
	var i := int(best.x)
	var last := int(best.y)
	var n := _spots.size()
	var y := int(fa.y)
	if y >= STAIR:
		var s := stairs[y - STAIR]
		if i % 2 == 1 and absf(a.x) > 3.9:
			out.append(_b._world(s.landing))
		out.append(_b._world(_spots[i]))
	elif y >= LADDER:
		out.append(_b._world(_spots[i]))
	elif y >= 0:
		_b._climb(out, y, fa.z, 0.0 if i == _corner(y) else 4.0)
	elif not _b.near(from.x, from.z):  # from out in the desert
		var gate := ladders[i / 2].out if i < 2 * ladders.size() else _b._door(a, _spots[i])
		out = paths.find(Vector2(from.x, from.z), _b._world(gate))
		out.append(_b._world(gate))
		_b._cross(out, 0, gate, _spots[i])
	else:
		_b._cross(out, int(fa.z), a, _spots[i])
	while i != last:
		var j := _next[which][i * n + last]
		if _levels[i] == _levels[j]:
			if _spots[i].distance_to(_spots[j]) > 0.9 and not _b._cross(out, _levels[i], _spots[i], _spots[j]):
				return out
		elif i >= _corner(0):
			var up := j > i
			_b._climb(out, mini(i, j) - _corner(0), 0.0 if up else 4.0, 4.0 if up else 0.0)
		elif i >= 2 * ladders.size():
			out.append(_b._world(stairs[(i - 2 * ladders.size()) / 2].landing))
			out.append(_b._world(_spots[j]))
		else:  # the other end of a ladder
			out.append(_b._world(_spots[j]))
			if who != i / 2 and _b.near(from.x, from.z):  # one more in that queue: the next to ask knows it already
				_queue[i / 2] += float(Data.zombies.get_value("ladder", "queue_worth"))
				_stale = true
		i = j
	y = int(fb.y)
	if y >= STAIR:
		if i % 2 == 1:
			out.append(_b._world(stairs[y - STAIR].landing))
		out.append(_b._world(b))
	elif y >= LADDER:  # up or down to whoever hangs there
		out.append(_b._world(_spots[i ^ 1]))
	elif y >= 0:
		_b._climb(out, y, 0.0 if i == _corner(y) else 4.0, fb.z)
		out.append(_b._world(b))
	elif not _b.near(to.x, to.z):
		var gate := ladders[i / 2].out if i < 2 * ladders.size() else _b._door(b, _spots[i])
		_b._cross(out, 0, _spots[i], gate)
		out.append_array(paths.find(_b._world(gate), Vector2(to.x, to.z)))
	elif _b._cross(out, int(fb.z), _spots[i], b):
		out.append(_b._world(b))
	return out


# ---------------------------------------------------------------- climbing

## Once in a while: how long the queue at each ladder is. Only while no search is running on the other core.
func count(crowd: Array[Zombie]) -> void:
	var before := _queue.duplicate()
	for l in ladders.size():
		var d := ladders[l]
		d.wanted = 0
		for z in crowd:
			if z.state != Zombie.LADDER and z.alive() and z.flat().distance_squared_to(d.foot_w) < 900.0 and z.path.has(d.top_w):
				d.wanted += 1
		_queue[l] = d.wanted * float(Data.zombies.get_value("ladder", "queue_worth"))
	_stale = _stale or _queue != before


## The ladder somebody whose next corner is `next` has to climb from where it stands, or -1.
func ladder_from(at: Vector2, y: float, next: Vector2) -> int:
	for l in ladders.size():
		var d := ladders[l]
		if next == d.top_w and at.distance_squared_to(d.foot_w) < 0.7 and y - _b._at.y < 1.0:
			return l
		if next == d.foot_w and at.distance_squared_to(d.top_w) < 0.7 and y - _b._at.y > d.height - 1.0:
			return l
	return -1


## Takes hold of ladder l, if there is room and nobody is coming the other way.
func take_hold(l: int, z: Zombie, up: bool) -> bool:
	var d := ladders[l]
	_prune(d)
	if d.line and d.going_up != up:
		return false
	var gap: float = Data.zombies.get_value("ladder", "gap")
	for o in d.line:
		if (o.rung if up else d.height - o.rung) < gap and not o.over_the_top(up):
			return false
	d.going_up = up
	d.line.append(z)
	return true


## The ladder somebody is queuing for: on its way to it and not far off. -1 for none.
func queue_of(z: Zombie) -> int:
	for l in ladders.size():
		if z.flat().distance_squared_to(ladders[l].foot_w) < 256.0 and z.path.has(ladders[l].top_w):
			return l
	return -1


func _prune(d: Ladder) -> void:
	for i in range(d.line.size() - 1, -1, -1):
		if d.line[i].state != Zombie.LADDER:
			d.line.remove_at(i)


## How far this one may climb before it runs into the next.
func room(l: int, z: Zombie, up: bool) -> float:
	var gap: float = Data.zombies.get_value("ladder", "gap")
	var free := INF_
	for o in ladders[l].line:
		if o != z and o.state == Zombie.LADDER and not o.over_the_top(true):
			var d := o.rung - z.rung if up else z.rung - o.rung
			if d > 0.0 or (d == 0.0 and o.slot < z.slot):
				free = minf(free, d - gap)
	return free


## The ladder within the player's reach: at its foot, anywhere on the way up, or at the top. -1 for none.
func ladder_near(p: Vector3) -> int:
	for l in ladders.size():
		var d := ladders[l]
		if absf(p.z - d.foot.y) > 0.45:
			continue
		var x := (p.x - d.foot.x) * d.inward  # metres inwards of the rungs' climber
		if p.y < d.height - 0.3 and absf(x) < 0.5:
			return l
		if p.y >= d.height - 0.3 and p.y < d.height + 0.7 and x > 0.55 and x < 1.1:
			return l
	return -1
