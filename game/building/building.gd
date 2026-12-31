class_name Building
extends Node3D
## One building one can walk through: its shell, the bought barriers if it has any, and the floor plan zombies walk by.
## Two of them: the old brick works, three storeys with a deck on top and an engine hall (tools/make_building.py, world/building/layout.json)
## and the shot-up church across the highway (tools/make_church.py, world/building/church.json). Model and plan come from the same script.
## Positions with an l in front are relative to the building. Stairs t runs 0 to 4, one for each corner passed.

const CELL := 0.5
const STAIRS := 3  ## stairs of the first building, with a barrier at the top of each
const BODY := 0.3  ## room a zombie needs beside a wall
const FENCE := 32  ## physics layer that stops only the player: handrails and turrets

var reach := Vector2(19.0, 12.0)  ## the plan covers this much around the middle, with an apron outside the walls
var cols := 76
var rows := 48
var levels := 4  ## floors one can stand on, the open top included
var wide := 0.0  ## nothing of the plan is farther from the middle than this
var opened: Array[bool] = []
var plan: Dictionary
var _game: Game
var _solid: Array[PackedByteArray] = []
var _grids: Array[AStarGrid2D] = []
var _half: Vector2
var _storey: float
var _wells: Array[Vector3] = []
var _w: float
var _cos := 1.0
var _sin := 0.0
var _at: Vector3  ## the same as position, but may be read on another core
var _q: float
var _stairs := PackedInt32Array()
var _barriers: Array[Node3D] = []
var _labels: Array[Label3D] = []
var _falling := PackedFloat32Array()
var _lane := 0.75  ## half the width of the stairs
var _free := PackedByteArray()  ## the same as opened, for the other core
var _floors: Array[Array] = []  ## what each level covers, terraces included: a list of rectangles
var _rooms: Array[Array] = []  ## inside the outer walls of each storey
var _wings: Array[Rect2] = []  ## rooms on the ground floor outside the main walls: the engine hall
var _middle := Vector2.ZERO  ## where the middle of the plan lies, when it reaches further to one side
var up_top: RoofWay  ## ladders, roof and iron stairs, where a building has them
var _changed := false
var _note := ""
var _note_t := 0.0


func setup(game: Game, file := "layout") -> void:
	_game = game
	plan = JSON.parse_string(FileAccess.get_file_as_string("res://world/building/%s.json" % file))
	_half = Vector2(plan.half[0], plan.half[1])
	_storey = plan.storey
	_w = plan.well_half
	_q = _w - float(plan.flight)
	_lane = float(plan.flight) * 0.5
	levels = plan.floors.size()
	if plan.has("reach"):
		reach = Vector2(plan.reach[0], plan.reach[1])
		cols = int(reach.x * 2.0 / CELL)
		rows = int(reach.y * 2.0 / CELL)
	if plan.has("middle"):
		_middle = Vector2(plan.middle[0], plan.middle[1])
	if plan.has("wings"):
		_wings = _rects(plan.wings)
	wide = reach.length() + _middle.length()
	for w: Array in plan.wells:
		_wells.append(Vector3(w[0], w[1], w[2]))
	for s: float in plan.stairs:
		_stairs.append(int(s))
		opened.append(not plan.has("barrier"))
		_free.append(1 if opened[-1] else 0)
		_falling.append(-1.0)
	for r: Array in plan.floors:
		_floors.append(_rects(r))
	for r: Array in plan.storeys:
		_rooms.append(_rects(r))
	var x: float = plan.at[0]
	var z: float = plan.at[1]
	position = Vector3(x, Ground.height(x, z) + 0.06, z)
	rotation.y = plan.yaw
	_cos = cos(rotation.y)
	_sin = sin(rotation.y)
	_at = position
	_build()
	_plan_floors()
	if plan.has("roof"):
		up_top = RoofWay.new(self)
	var shut: Array[Rect2] = [Rect2(-_half, _half * 2.0).grow(1.0)]
	for r in _wings:
		shut.append(r.grow(1.0))
	for r: Array in plan.get("yard", []):
		shut.append(Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).grow(0.6))
	game.horde.paths.close(func(p: Vector2) -> bool: return _in(shut, _turned(p.x, p.y)))
	if plan.has("barrier"):
		for k in _stairs.size():
			_make_barrier(k)


## A level's shape in the plan: half its length and how far south it reaches, or a list of rectangles x, z, x, z.
func _rects(r: Array) -> Array[Rect2]:
	var out: Array[Rect2] = []
	if r and r[0] is Array:
		for q: Array in r:
			out.append(Rect2(q[0], q[1], q[2] - q[0], q[3] - q[1]))
	else:
		out.append(Rect2(-r[0], -_half.y, r[0] * 2.0, _half.y + r[1]))
	return out


static func _in(rects: Array, p: Vector2) -> bool:
	for r: Rect2 in rects:
		if r.has_point(p):
			return true
	return false


func _build() -> void:
	var glb: Node3D = load("res://assets/models/building/%s.glb" % plan.get("model", "building")).instantiate()
	add_child(glb)
	var mat := material(plan.get("shader", "building"))
	for n: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		if n.name in ["Walls", "Rails", "Metal"]:
			var body := StaticBody3D.new()
			body.name = {"Walls": "RockBody", "Rails": "Fence", "Metal": "MetalBody"}[String(n.name)]
			body.collision_layer = FENCE if n.name == "Rails" else 1
			body.collision_mask = 0
			var cs := CollisionShape3D.new()
			cs.shape = n.mesh.create_trimesh_shape()
			(cs.shape as ConcavePolygonShape3D).backface_collision = true
			body.add_child(cs)
			add_child(body)
			n.get_parent().remove_child(n)
			n.free()
		else:
			n.material_override = mat
			if n.name == "Fine":
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if plan.get("model", "building") == "building":
		_blood_trail()
	_skirt()


## Somebody was dragged up to the deck: the trail shows the way (user, 28 Dec 2026).
func _blood_trail() -> void:
	var trail: Node3D = load("res://assets/models/building/blood_trail.glb").instantiate()
	add_child(trail)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/blood_trail.gdshader")
	mat.set_shader_parameter("grain", load("res://assets/textures/rock_albedo_height.png"))
	for m: MeshInstance3D in trail.find_children("*", "MeshInstance3D", true, false):
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A gentle slope all round, so nobody trips over the edge of the floor slab.
func _skirt() -> void:
	var body := StaticBody3D.new()
	body.name = "Skirt"
	body.collision_layer = FENCE
	body.collision_mask = 0
	var sides := [[Vector3(0, 0, _half.y), 0.0, _half.x], [Vector3(0, 0, -_half.y), PI, _half.x], [Vector3(_half.x, 0, 0), PI / 2, _half.y], [Vector3(-_half.x, 0, 0), -PI / 2, _half.y]]
	for r in _wings:  # not through the main building's own floor: both are level there
		var m := r.get_center()
		sides.append_array([[Vector3(m.x, 0, r.end.y), 0.0, r.size.x * 0.5], [Vector3(m.x, 0, r.position.y), PI, r.size.x * 0.5], [Vector3(r.position.x, 0, m.y), -PI / 2, r.size.y * 0.5]])
	for side: Array in sides:
		var cs := CollisionShape3D.new()
		var ramp := ConvexPolygonShape3D.new()
		var l: float = side[2]
		ramp.points = PackedVector3Array([Vector3(-l, 0, -0.3), Vector3(l, 0, -0.3), Vector3(-l, 0, 0.05), Vector3(l, 0, 0.05), Vector3(-l, -0.12, 0.8), Vector3(l, -0.12, 0.8), Vector3(-l, -0.4, -0.3), Vector3(l, -0.4, -0.3)])
		cs.shape = ramp
		cs.position = side[0]
		cs.rotation.y = side[1]
		body.add_child(cs)
	add_child(body)


static func material(shader := "building") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/shaders/%s.gdshader" % shader)
	for t in ["sand", "rock", "asphalt", "steel"]:
		m.set_shader_parameter(t + "_ah", load("res://assets/textures/%s_albedo_height.png" % t))
	for t: String in ["plaster", "brick"]:
		m.set_shader_parameter(t + "_ah", load("res://assets/textures/%s_albedo_height.png" % t))
		m.set_shader_parameter(t + "_nra", load("res://assets/textures/%s_normal_rough_ao.png" % t))
	m.set_shader_parameter("rock_nra", load("res://assets/textures/rock_normal_rough_ao.png"))
	return m


func _process(delta: float) -> void:
	_note_t -= delta
	var me := _game.player.global_position
	for k in _barriers.size():
		if _falling[k] >= 0.0:
			_falling[k] += delta / float(Data.building.get_value("barriers", "fall_seconds"))
			var f := minf(_falling[k], 1.0)
			_barriers[k].position.y = (k + 1) * _storey - f * f * 2.6
			_barriers[k].rotation = Vector3(sin(f * 40.0) * 0.03 * (1.0 - f), 0, sin(f * 31.0) * 0.05)
			if f >= 1.0:
				_falling[k] = -1.0
				_barriers[k].visible = false
		var near: bool = not opened[k] and _game.playing and absf(_barriers[k].global_position.y - me.y) < 2.4 and _barriers[k].global_position.distance_to(me) < 7.0
		_labels[k].visible = near
		if near:
			_labels[k].text = _note if _note_t > 0.0 else "Clear the way  $%d   %s" % [price(), Controls.key("interact")]


# ---------------------------------------------------------------- barriers

func price() -> int:
	return Data.building.get_value("barriers", "price")


func _make_barrier(k: int) -> void:
	var b := Node3D.new()
	var glb: Node3D = load("res://assets/models/building/barrier.glb").instantiate()
	b.add_child(glb)
	for n: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		n.material_override = material()
	var body := StaticBody3D.new()
	body.name = "RockBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(0.5, 2.5, 1.5)
	cs.position.y = 1.25
	body.add_child(cs)
	b.add_child(body)
	b.position = Vector3(plan.barrier[0], (k + 1) * _storey, plan.barrier[1])  # at the top, across the last step (user, 31 Dec 2026)
	add_child(b)
	_barriers.append(b)
	var label := Label3D.new()
	label.position = b.position + Vector3.UP * 1.6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.pixel_size = 0.0016
	label.font_size = 72
	label.outline_size = 28
	label.outline_modulate = Color(0, 0, 0, 0.75)
	label.modulate = Color(1.0, 0.98, 0.92)
	add_child(label)
	_labels.append(label)


func at_barrier() -> bool:
	var me := _game.player.global_position
	for k in _barriers.size():
		var b := _barriers[k].global_position
		if not opened[k] and absf(b.y - me.y) < 1.5 and Vector2(b.x - me.x, b.z - me.z).length() < float(Data.building.get_value("barriers", "reach")):
			return true
	return false


## The E key. Returns false when no closed barrier is at hand.
func use() -> bool:
	var me := _game.player.global_position
	for k in _barriers.size():
		var b := _barriers[k].global_position
		if opened[k] or absf(b.y - me.y) > 1.5 or Vector2(b.x - me.x, b.z - me.z).length() > float(Data.building.get_value("barriers", "reach")):
			continue
		if _game.waves.wallet.pay(price()):
			open(k)
			Coop.things.tell_barrier(k)
			Sfx.play("buy")
		else:
			_note = "$%d needed" % price()
			_note_t = 1.3
			Sfx.play("denied")
		return true
	return false


func open(k: int, quiet := false) -> void:
	if opened[k]:
		return
	opened[k] = true
	_falling[k] = 0.0
	_body(k).disabled = true
	_changed = true
	if quiet:  # it fell before this player came
		_falling[k] = -1.0
		_barriers[k].visible = false
		return
	var at_ := _barriers[k].global_position
	Sfx.play_at("barrier_fall", at_ + Vector3.UP, 10.0)
	for i in 4:
		_game.effects.impact(at_ + basis * Vector3(0, 0.3 + i * 0.5, randf_range(-0.6, 0.6)), Vector3.UP, "sand", Vector3.DOWN)


func _body(k: int) -> CollisionShape3D:
	return _barriers[k].get_node("RockBody").get_child(0)


func reset() -> void:
	for k in _barriers.size():
		opened[k] = false
		_falling[k] = -1.0
		_barriers[k].visible = true
		_barriers[k].rotation = Vector3.ZERO
		_barriers[k].position.y = (k + 1) * _storey
		_body(k).disabled = false
	_changed = true


## Tells the path finder about barriers. Only while no search is running on the other core.
func settle() -> void:
	if not _changed:
		return
	_changed = false
	for k in _barriers.size():
		_free[k] = 1 if opened[k] else 0


# ---------------------------------------------------------------- the floor plan

func _plan_floors() -> void:
	for level in levels + (1 if plan.has("roof") else 0):
		var bytes := PackedByteArray()
		bytes.resize(cols * rows)
		_solid.append(bytes)
		var g := AStarGrid2D.new()
		g.region = Rect2i(0, 0, cols, rows)
		g.cell_size = Vector2(CELL, CELL)
		g.offset = Vector2(CELL, CELL) * 0.5 - reach + _middle
		g.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		g.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
		g.update()
		_grids.append(g)
		var t: float = plan.wall
		if level == levels:  # the roof, to its edge
			var r: Array[Rect2] = _rects([plan.roof.rect])
			for i in cols * rows:
				if not r[0].grow(-BODY).has_point(_centre(i)):
					bytes[i] = 1
					g.set_point_solid(Vector2i(i % cols, i / cols))
			_solid[level] = bytes
			for q in _rects(plan.roof.holes) + _rects(plan.roof.solid):
				_fill(level, q.grow(BODY), true)
			for d: Dictionary in plan.climbs:
				_fill(level, Rect2(minf(d.side * d.x[0], d.side * d.x[1]), d.from[0], 1.25, d.end - d.from[0]).grow(BODY), true)
		elif plan.has("walls"):  # drawn wall by wall; past the edge of a floor nobody can stand
			for i in cols * rows:
				var c := _centre(i)
				if level and not (_in(_floors[level], c + Vector2(BODY, BODY)) and _in(_floors[level], c - Vector2(BODY, BODY)) and _in(_floors[level], c + Vector2(BODY, -BODY)) and _in(_floors[level], c - Vector2(BODY, -BODY))):
					bytes[i] = 1
					g.set_point_solid(Vector2i(i % cols, i / cols))
			_solid[level] = bytes
			for r: Array in plan.walls[level]:
				_fill(level, Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).grow(BODY), true)
		elif level:
			var room: Rect2 = _floors[level][0].grow(-t - BODY)
			for i in cols * rows:
				if not room.has_point(_centre(i)):
					bytes[i] = 1
					g.set_point_solid(Vector2i(i % cols, i / cols))
			_solid[level] = bytes
		if level < _rooms.size() and plan.has("openings"):
			var a: Rect2 = _rooms[level][0]
			for r: Rect2 in [Rect2(a.position, Vector2(a.size.x, t)), Rect2(a.position.x, a.end.y - t, a.size.x, t), Rect2(a.position, Vector2(t, a.size.y)), Rect2(a.end.x - t, a.position.y, t, a.size.y)]:
				_fill(level, r.grow(BODY), true)
			for o: Array in plan.openings[level]:
				var hole := Rect2(o[0], o[1], o[2] - o[0], o[3] - o[1])
				_fill(level, hole.grow_individual(-BODY, BODY, -BODY, BODY) if hole.size.x > hole.size.y else hole.grow_individual(BODY, -BODY, BODY, -BODY), false)
		for r: Array in plan.solid[level] if plan.has("solid") else []:
			_fill(level, Rect2(r[0], r[1], r[2] - r[0], r[3] - r[1]).grow(BODY), true)
		# the corner where stairs start or arrive stays open towards its door
		for w in _wells.size() if level < levels else 0:
			if (level < _stairs.size() and _stairs[level] == w) or (level > 0 and _stairs[level - 1] == w):
				var c := _corner(w, 0)
				_fill(level, Rect2(c - Vector2(_lane + 0.2 if _wells[w].z > 0.0 else 0.45, _lane + 0.2), Vector2(_lane + 0.65, 2.0 * _lane + 0.95)), false)
	_changed = true
	settle()


## Something heavy stands here: zombies walk round it.
func block(level: int, r: Rect2) -> void:
	_fill(level, r.grow(BODY * 0.6), true)


func _centre(i: int) -> Vector2:
	return Vector2((i % cols + 0.5) * CELL, (i / cols + 0.5) * CELL) - reach + _middle


func _fill(level: int, r: Rect2, blocked: bool) -> void:
	for i in cols * rows:
		if r.has_point(_centre(i)):
			_solid[level][i] = 1 if blocked else 0
			_grids[level].set_point_solid(Vector2i(i % cols, i / cols), blocked)


func _cell(p: Vector2) -> Vector2i:
	var q := p - _middle + reach
	return Vector2i(clampi(int(q.x / CELL), 0, cols - 1), clampi(int(q.y / CELL), 0, rows - 1))


func _shut(level: int, p: Vector2) -> bool:
	var c := _cell(p)
	return _solid[level][c.y * cols + c.x] != 0


## Middle of stair corner i of a well.
func _corner(w: int, i: int) -> Vector2:
	var c := _wells[w]
	var m := _w - _lane
	var o: Vector2 = [Vector2(m, m), Vector2(m, -m), Vector2(-m, -m), Vector2(-m, m)][i % 4]
	return Vector2(c.x + c.z * o.x, c.y + o.y)


## A place given in the plan: x, z, yaw, storey.
func spot(p: Array) -> Vector3:
	return to_global(Vector3(p[0], p[3] * _storey, p[1]))


## Which well this lies in, or -1.
func _well(p: Vector2) -> int:
	for w in _wells.size():
		if absf(p.x - _wells[w].x) <= _w and absf(p.y - _wells[w].y) <= _w:
			return w
	return -1


## How far round the stairs, 0 to 4; -1 in the open middle.
func _round(w: int, p: Vector2) -> float:
	var c := _wells[w]
	var a := (p.x - c.x) * c.z
	var b := p.y - c.y
	if absf(a) < _q and absf(b) < _q:
		return -1.0
	if a >= _q and b >= _q:
		return 0.0
	if a >= _q:
		return clampf((_q - b) / (2.0 * _q), 0.0, 1.0)
	if b <= -_q:
		return 1.0 + clampf((_q - a) / (2.0 * _q), 0.0, 1.0)
	if a <= -_q:
		return 2.0 + clampf((b + _q) / (2.0 * _q), 0.0, 1.0)
	return 3.0 + clampf((a + _q) / (2.0 * _q), 0.0, 1.0)


## What somebody at height y stands on: x = height, y = stairs (-1 = a floor), z = how far up them, or the level.
func _footing(p: Vector2, y: float) -> Vector3:
	var top := y + 0.7
	if up_top and top > 9.0:
		var high := up_top.footing(p, top)
		if high.x != INF:
			return high
	var w := _well(p)
	if w >= 0:
		var t := _round(w, p)
		var best := Vector3(INF, -1, 0)
		var lowest := Vector3(INF, -1, 0)
		for level in levels:
			var starts := level < _stairs.size() and _stairs[level] == w
			var ends := level > 0 and _stairs[level - 1] == w
			var here := Vector3(level * _storey, -1, level)
			if ends and t != 0.0 and not (starts and t > 0.0):
				continue  # the hole above the stairs
			if starts and t > 0.0:
				here = Vector3((level + t * 0.25) * _storey, level, t)
			if here.x <= top and (best.x == INF or here.x > best.x):
				best = here
			if here.x < lowest.x:
				lowest = here
		return best if best.x != INF else lowest
	for level in range(clampi(floori(top / _storey), 0, levels - 1), -1, -1):
		if _in(_floors[level], p):  # past the edge of a terrace the next one below counts
			return Vector3(level * _storey, -1, level)
	return Vector3(-0.06, -1, 0)


func _local(p: Vector3) -> Vector2:
	return _turned(p.x, p.z)


func _turned(x: float, z: float) -> Vector2:
	var d := Vector2(x - _at.x, z - _at.z)
	return Vector2(_cos * d.x - _sin * d.y, _sin * d.x + _cos * d.y)


## Close enough that the plan here knows better than the desert's grid.
func near(x: float, z: float) -> bool:
	var p := _turned(x, z) - _middle
	return absf(p.x) < reach.x - 0.3 and absf(p.y) < reach.y - 0.3


func inside(p: Vector3) -> bool:
	var q := _local(p)
	return _within(q, 0.0)


## Inside the outer walls on the ground, or this much outside them.
func _within(q: Vector2, more: float) -> bool:
	if absf(q.x) < _half.x + more and absf(q.y) < _half.y + more:
		return true
	for r in _wings:
		if r.grow(more).has_point(q):
			return true
	return false


## Under a roof, not on a terrace or the deck.
func indoors(p: Vector3) -> bool:
	var q := _local(p)
	var f := _footing(q, p.y - _at.y)
	var level := int(f.z if f.y < 0.0 else f.y)
	return level < _rooms.size() and _in(_rooms[level], q)


func floor_at(x: float, z: float, y: float) -> float:
	return _at.y + _footing(_turned(x, z), y - _at.y).x


## Which way up is where somebody at height y stands.
func up_at(x: float, z: float, y: float) -> Vector3:
	if up_top and y - _at.y > 9.0:
		var p := _turned(x, z)
		var f := _footing(p, y - _at.y)
		if f.y < 0.0 and int(f.z) == levels and up_top._on_stair(p).x < 0.0:
			return up_top.normal(p)
	return Vector3.UP


## True where a walker standing at height y cannot go.
func stops(x: float, z: float, y: float) -> bool:
	var p := _turned(x, z)
	var f := _footing(p, y - _at.y)
	if up_top and f.x > 9.0:
		var lane := up_top.lane(p, f.x)
		if lane:
			return lane < 0
	if f.y < 0.0:
		return _shut(int(f.z), p)
	if not opened[int(f.y)] and f.z > 3.7:
		return true  # the barrier at the top
	var c := _wells[_stairs[int(f.y)]]
	var out := maxf(absf(p.x - c.x), absf(p.y - c.y))
	return out < _q + 0.2 or out > _w - 0.25


## Along the wall as far as it goes, when the step from `now` to `at` is stopped.
func slide(now: Vector2, at: Vector2, y: float) -> Vector2:
	var a := _turned(now.x, now.y)
	var b := _turned(at.x, at.y)
	for p: Vector2 in [Vector2(b.x, a.y), Vector2(a.x, b.y)]:
		var q := _world(p)
		if p.distance_squared_to(a) > 1e-8 and not stops(q.x, q.y, y):
			return q
	return now


# ---------------------------------------------------------------- finding the way. Runs on another core

## Corners to walk through from one place to another, when either is near the building.
func route(paths: Paths, from: Vector3, to: Vector3, who := -1) -> PackedVector2Array:
	var a := _local(from)
	var b := _local(to)
	var far_a := not near(from.x, from.z)
	var far_b := not near(to.x, to.z)
	var fa := _footing(a, from.y - _at.y)
	var fb := _footing(b, to.y - _at.y)
	if up_top:
		var pa := up_top.place(a, from.y - _at.y, fa)
		var pb := up_top.place(b, to.y - _at.y, fb)
		if up_top.leads(pa, pb):
			return up_top.route(paths, from, to, a, pa, b, pb, who)
	var flat_from := Vector2(from.x, from.z)
	var flat_to := Vector2(to.x, to.z)
	var out := PackedVector2Array()
	if far_a and far_b:
		return paths.find(flat_from, flat_to)
	if far_a:
		if not _within(b, 0.0):
			out = paths.find(flat_from, flat_to)
			if out[-1] != flat_to:
				out.append(flat_to)
			return out
		var door := _door(a, b if fb.y < 0.0 and fb.z == 0.0 else _corner(_stairs[0], 0))
		out = paths.find(flat_from, _world(door))
		out.append(_world(door))
		_walk(out, door, Vector3(0, -1, 0), b, fb)
		return out
	if far_b:
		var door := _door(b, a if fa.y < 0.0 and fa.z == 0.0 else _corner(_stairs[0], 0))
		if _within(a, 0.3):
			_walk(out, a, fa, door, Vector3(0, -1, 0))
			out.append_array(paths.find(_world(door), flat_to))
			return out
		return paths.find(flat_from, flat_to)
	_walk(out, a, fa, b, fb)
	return out


## How far somebody really has to walk from `a` to `b`, stairs and all, when one of them is on another floor. `a` and `b` are
## `_local` places, `fa` and `fb` what they stand on. It shrinks all the way there, so nobody turns round half way.
func walk_length(a: Vector2, fa: Vector3, b: Vector2, fb: Vector3) -> float:
	if up_top:
		return up_top.length(a, fa, b, fb)
	var ha := fa.z if fa.y < 0.0 else fa.y + fa.z * 0.25  # storeys up
	var hb := fb.z if fb.y < 0.0 else fb.y + fb.z * 0.25
	if absf(ha - hb) < 0.2:
		return a.distance_to(b)
	if ha > hb:  # as long one way as the other
		var p := a; a = b; b = p
		var f := fa; fa = fb; fb = f
		var h := ha; ha = hb; hb = h
	var flight := 8.0 * (_w - _lane)
	if fa.y >= 0.0 and fa.y == fb.y:
		return (fb.z - fa.z) * 0.25 * flight
	var length := (hb - ha) * flight
	var at_ := a
	var level := int(fa.z)
	if fa.y >= 0.0:
		at_ = _corner(_stairs[int(fa.y)], 0)
		level = int(fa.y) + 1
	var top := int(fb.z) if fb.y < 0.0 else int(fb.y) + 1
	while level < top:
		var foot := _corner(_stairs[level], 0)
		length += at_.distance_to(foot)
		at_ = foot
		level += 1
	return length + (at_.distance_to(b) if fb.y < 0.0 else 0.0)


## What somebody at `p` stands on, see `_footing`.
func footing(p: Vector3) -> Vector3:
	var q := _local(p)
	var f := _footing(q, p.y - _at.y)
	return up_top.place(q, p.y - _at.y, f) if up_top else f


func _world(p: Vector2) -> Vector2:
	return Vector2(_cos * p.x + _sin * p.y + _at.x, -_sin * p.x + _cos * p.y + _at.z)


## The place in front of the door that suits a trip from outside to `to`.
func way_in(from: Vector3, to: Vector3) -> Vector2:
	var b := _local(to)
	var fb := _footing(b, to.y - _at.y)
	return _world(_door(_local(from), b if fb.y < 0.0 and fb.z == 0.0 else _corner(_stairs[0], 0)))


## The way in that makes the shortest trip.
func _door(outside: Vector2, goal: Vector2) -> Vector2:
	var best := INF
	var door := Vector2.ZERO
	for w: Array in plan.ways_in:
		var o := Vector2(w[0], w[1])
		var i := Vector2(w[2], w[3])
		var trip := outside.distance_to(o) + i.distance_to(goal)
		if trip < best:
			best = trip
			door = o
	return door


func _walk(out: PackedVector2Array, a: Vector2, fa: Vector3, b: Vector2, fb: Vector3) -> void:
	var at_ := a
	var level := int(fa.z)
	var goal := int(fb.z)
	if fb.y >= 0.0:
		goal = int(fb.y)
		if fa.y == fb.y:
			_climb(out, int(fa.y), fa.z, fb.z)
			out.append(_world(b))
			return
		if (fa.y if fa.y >= 0.0 else fa.z - 0.5) >= fb.y:
			goal += 1  # comes from above
	if fa.y >= 0.0:
		var k := int(fa.y)
		level = k + 1 if goal > k else k
		if goal > k and not _free[k]:
			_climb(out, k, fa.z, 3.0)
			return  # the barrier at the top
		_climb(out, k, fa.z, 4.0 if goal > k else 0.0)
		at_ = _corner(_stairs[k], 0)
	while level != goal:
		var up := goal > level
		var k := level if up else level - 1
		var foot := _corner(_stairs[k], 0)
		# already at the corner: walk on. Sending two back to the very same spot made them shove each other for ever
		if at_.distance_to(foot) > 0.9 and not _cross(out, level, at_, foot):
			return
		if not _free[k]:
			return
		_climb(out, k, 0.0 if up else 4.0, 4.0 if up else 0.0)
		at_ = foot
		level += 1 if up else -1
	if fb.y >= 0.0:
		var k := int(fb.y)
		if _cross(out, level, at_, _corner(_stairs[k], 0)):
			_climb(out, k, 0.0 if level == k else 4.0, fb.z)
			out.append(_world(b))
	elif _cross(out, level, at_, b):
		out.append(_world(b))


## Stair corners strictly between two places on the same stairs, and the end if it is a corner.
func _climb(out: PackedVector2Array, k: int, from: float, to: float) -> void:
	if to > from:
		for i in range(floori(from) + 1, floori(to) + 1):
			out.append(_world(_corner(_stairs[k], i)))
	else:
		for i in range(ceili(from) - 1, ceili(to) - 1, -1):
			out.append(_world(_corner(_stairs[k], i)))


## Across one floor. Returns false if something shuts the way; then it leads as near as it can.
func _cross(out: PackedVector2Array, level: int, from: Vector2, to: Vector2) -> bool:
	if _clear(level, from, to):
		out.append(_world(to))
		return true
	var way := _grids[level].get_point_path(_open_near(level, from), _open_near(level, to), true)
	if way.is_empty():
		return false
	var at_ := from
	var i := 0
	while i < way.size():
		var j := i
		while j + 1 < way.size() and _clear(level, at_, way[j + 1]):
			j += 1
		at_ = way[j]
		out.append(_world(at_))
		i = j + 1
	return at_.distance_to(to) < 1.6


func _clear(level: int, a: Vector2, b: Vector2) -> bool:
	var steps := ceili(a.distance_to(b) / 0.2)
	for i in range(1, steps + 1):
		if _shut(level, a.lerp(b, float(i) / steps)):
			return false
	return true


func _open_near(level: int, p: Vector2) -> Vector2i:
	var c := _cell(p)
	var best := c
	var least := INF
	for y in range(-4, 5):
		for x in range(-4, 5):
			var q := c + Vector2i(x, y)
			if q.x < 0 or q.y < 0 or q.x >= cols or q.y >= rows or _solid[level][q.y * cols + q.x]:
				continue
			var d := _centre(q.y * cols + q.x).distance_squared_to(p)
			if d < least:
				least = d
				best = q
	return best
