class_name Crates
extends Node3D
## Ammo crates: a fixed pool, moved to new spots before every wave.

const SCENE := preload("res://assets/models/ammo_crate.tscn")

var _game: Game
var _road: PackedVector3Array
var _crates: Array[Node3D] = []


func setup(game: Game) -> void:
	_game = game
	_road = game.get_node("Desert/Road").get_meta("line")
	for i in int(_v("most_crates")):
		var c: Node3D = SCENE.instantiate()
		add_child(c)
		_crates.append(c)
	clear_all()


func _v(key: String) -> Variant:
	return Data.waves.get_value("ammo", key)


func clear_all() -> void:
	for c in _crates:
		_put_away(c)


func _put_away(c: Node3D) -> void:
	c.visible = false
	c.position = Vector3(0, -300, 0)


func on_map() -> Array[Node3D]:
	return _crates.filter(func(c: Node3D) -> bool: return c.visible)


## A crate the player is standing near stays put; all others move.
func restock(plan: WavePlan, wave: int, rounds_in_hand: int) -> void:
	var here := _game.player.global_position
	var old := PackedVector2Array()
	var hand := rounds_in_hand
	for c in on_map():
		if c.position.distance_to(here) < 25.0:
			hand += int(c.get_meta("rounds"))
			continue
		old.append(Vector2(c.position.x, c.position.z))
		_put_away(c)
	var free := _crates.filter(func(c: Node3D) -> bool: return not c.visible)
	var want := mini(plan.crates(wave, hand), free.size())
	var rounds := plan.crate_rounds(wave, hand)
	for i in want:
		var on_road := i < maxi(1, roundi(want * float(_v("highway_share"))))
		_place(free[i], _spot(on_road, old), rounds)


func _place(c: Node3D, at: Vector2, rounds: int) -> void:
	var up := Ground.normal(at.x, at.y)
	var side := up.cross(Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)).normalized()
	c.transform = Transform3D(Basis(side, up, side.cross(up)), Vector3(at.x, Ground.height(at.x, at.y) - 0.02, at.y))
	c.set_meta("rounds", rounds)
	_label(c)
	c.visible = true


## Rounds in a crate suit the gun in hand: a machine gun gets a belt where the sniper rifle gets a handful.
func _amount(c: Node3D) -> int:
	return maxi(1, roundi(int(c.get_meta("rounds")) * BoxGuns.crate_share(_game.weapons.held)))


func _label(c: Node3D) -> void:
	(c.get_node("Label") as Label3D).text = "+%d   %s" % [_amount(c), Controls.key("interact")]


func _process(_delta: float) -> void:
	for c in _crates:
		if c.visible and c.position.distance_squared_to(_game.player.global_position) < 900.0:
			_label(c)


func _spot(on_road: bool, old: PackedVector2Array) -> Vector2:
	var hill := Vector2(_game.spawn.x, _game.spawn.z)
	var best := Vector2.ZERO
	var best_room := -1.0
	for attempt in 40:
		var p: Vector2
		if on_road:
			var i := randi_range(1, _road.size() - 2)
			var along := (_road[i + 1] - _road[i - 1]).normalized()
			var off := randf_range(5.0, 9.0) * (1.0 if randf() < 0.5 else -1.0)
			p = Vector2(_road[i].x - along.z * off, _road[i].z + along.x * off)
		else:
			p = hill + Vector2.from_angle(randf() * TAU) * randf_range(_v("nearest"), _v("farthest"))
		var d := p.distance_to(hill)
		if d < float(_v("nearest")) or d > float(_v("farthest")) or _game.horde.paths.blocked(p.x, p.y) or Ground.normal(p.x, p.y).y < 0.9:
			continue
		var room := p.distance_to(Vector2(_game.box.home.x, _game.box.home.z)) + 25.0
		for c in on_map():
			room = minf(room, p.distance_to(Vector2(c.position.x, c.position.z)))
		for o in old:
			room = minf(room, p.distance_to(o))
		if room > best_room:
			best_room = room
			best = p
		if room > 45.0:
			break
	return best


## Rounds picked up, or 0 if no crate is in reach.
func take(from: Vector3) -> int:
	for c in on_map():
		if c.position.distance_to(from) < float(_v("pickup_reach")):
			_put_away(c)
			return _amount(c)
	return 0
