class_name GunBox
extends Node3D
## The crate beside the highway that sells a random gun, and ammo for the one you carry. Red signal smoke marks it.

enum {CLOSED, SPIN, OFFER}

const SCALE := 1.35
const TOP := 0.46 * SCALE

var state := CLOSED
var result := ""
var home: Vector3
var _t := 0.0
var _tick := 0.0
var _shown := ""
var _note := ""
var _note_t := 0.0
var _game: Game
var _rng := RandomNumberGenerator.new()
var _guns := {}
var _slot := Node3D.new()
var _label := Label3D.new()
var _smoke: GPUParticles3D


func setup(game: Game) -> void:
	_game = game
	home = _find_spot()
	position = home
	var road: PackedVector3Array = game._road
	var near := 0
	for i in road.size():
		if road[i].distance_to(position) < road[near].distance_to(position):
			near = i
	var along := road[mini(near + 1, road.size() - 1)] - road[maxi(near - 1, 0)]
	var up := Ground.normal(position.x, position.z)
	var side := (along - up * along.dot(up)).normalized()
	basis = Basis(side, up, side.cross(up))
	var crate: Node3D = preload("res://assets/models/baked/ammo_crate.glb").instantiate()
	crate.scale = Vector3.ONE * SCALE
	add_child(crate)
	var body := StaticBody3D.new()
	body.name = "MetalBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(1.24, 0.46, 0.52) * SCALE
	shape.position.y = TOP * 0.5
	body.add_child(shape)
	add_child(body)
	add_child(_slot)
	for id in BoxGuns.ids():
		var g := BoxGuns.build(id, 1, false)
		g.rotation.y = PI / 2.0  # lies along the crate
		g.visible = false
		_slot.add_child(g)
		_guns[id] = g
	_label.position = Vector3(0, TOP + 0.95, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.0016
	_label.font_size = 72
	_label.outline_size = 28
	_label.outline_modulate = Color(0, 0, 0, 0.75)
	_label.modulate = Color(1.0, 0.98, 0.92)
	add_child(_label)
	_smoke = Gore.emitter(240, 12.0, Vector2(4.0, 6.0), -0.12, 0.05, Vector2(0.10, 1.0), 0.06, Color(0.50, 0.012, 0.01), 1.0)
	_smoke.position = Vector3(-3.2, 0.1, -0.6)
	var m := _smoke.process_material as ParticleProcessMaterial
	m.direction = Vector3.UP
	m.spread = 6.0
	m.initial_velocity_min = 1.7
	m.initial_velocity_max = 2.3
	add_child(_smoke)
	_smoke.emitting = true
	clear()


func _v(key: String) -> float:
	return Data.economy.get_value("box", key)


## Beside the road, clear of wrecks, as close as possible to the wanted distance from the hill.
func _find_spot() -> Vector3:
	var hill := Vector2(_game.spawn.x, _game.spawn.z)
	var road := _game._road
	var best := Vector2.ZERO
	var best_miss := 1e9
	for i in range(1, road.size() - 1):
		var along := (road[i + 1] - road[i - 1]).normalized()
		for off: float in [5.6, -5.6, 7.0, -7.0]:
			var p := Vector2(road[i].x - along.z * off, road[i].z + along.x * off)
			var miss := absf(p.distance_to(hill) - _v("road_distance"))
			if miss >= best_miss or Ground.normal(p.x, p.y).y < 0.96:
				continue
			var clear_ := true
			for a in 12:
				var q := p + Vector2.from_angle(TAU * a / 12.0) * (1.2 if a % 2 else 2.4)
				clear_ = clear_ and not _game.horde.paths.blocked(q.x, q.y)
			if clear_:
				best_miss = miss
				best = p
	return Vector3(best.x, Ground.height(best.x, best.y) - 0.03, best.y)


func clear() -> void:
	state = CLOSED
	result = ""
	_note_t = 0.0
	_show("")


func in_reach() -> bool:
	return global_position.distance_to(_game.player.global_position) < _v("reach")


## The E key. Returns false if the player is not at the box.
func use() -> bool:
	if not in_reach():
		return false
	if state == CLOSED:
		if _game.waves.wallet.pay_spin():
			result = Wallet.draw(BoxGuns.weights(), _game.weapons.guns, _rng)
			state = SPIN
			_t = 0.0
			_tick = 0.0
			Sfx.play("ammo_pickup", -2.0)
		else:
			_say("$%d NEEDED" % _game.waves.wallet.spin_price())
	elif state == OFFER:
		_game.weapons.give(result)
		Sfx.play("ammo_pickup", -2.0)
		clear()
	return true


## The F key: fills up the gun in hand.
func buy_ammo() -> void:
	var id := _game.weapons.held
	if not in_reach() or not _game.weapons.ready_() or state != CLOSED:
		return
	var price := BoxGuns.refill_price(id)
	if _game.rifle.is_full(id):
		_say("AMMO FULL")
	elif _game.waves.wallet.pay(price):
		_game.weapons.refill()
		Sfx.play("ammo_pickup", -2.0)
	else:
		_say("$%d NEEDED" % price)


func _say(what: String) -> void:
	_note = what
	_note_t = 1.3
	Sfx.play("dry_fire")


func _show(id: String) -> void:
	_shown = id
	for g: String in _guns:
		(_guns[g] as Node3D).visible = g == id


func _process(delta: float) -> void:
	var wind := _game.wind.velocity
	(_smoke.process_material as ParticleProcessMaterial).gravity = Vector3(wind.x * 0.05, 0.05, wind.z * 0.05)
	_t += delta
	_note_t -= delta
	if state == SPIN:
		var k := clampf(_t / _v("spin_seconds"), 0.0, 1.0)
		_slot.position.y = TOP + lerpf(0.0, 0.42, smoothstep(0.0, 0.8, k))
		_tick -= delta
		if k >= 1.0:
			state = OFFER
			_t = 0.0
			_show(result)
			Sfx.play_at("bolt", global_position, 4.0)
		elif _tick <= 0.0:
			_tick = lerpf(0.06, 0.42, k * k)
			var all := _guns.keys()
			_show(all[(all.find(_shown) + 1) % all.size()])
			Sfx.play_at("dry_fire", global_position, -2.0)
	elif state == OFFER and _t > _v("offer_seconds"):
		clear()
	_label.position.y = TOP + (0.36 if state == CLOSED else 0.82)
	_label.visible = global_position.distance_to(_game.player.global_position) < 16.0
	if _label.visible:
		_label.text = _words()


func _words() -> String:
	if _note_t > 0.0:
		return _note
	if state == SPIN:
		return ""
	if state == OFFER:
		var words := "%s   E" % BoxGuns.title(result)
		return words + "\nTRADES YOUR %s" % BoxGuns.title(_game.weapons.held) if _game.weapons.full_hands() else words
	var id := _game.weapons.held
	return "RANDOM GUN  $%d   E\n%s AMMO  $%d   F" % [_game.waves.wallet.spin_price(), BoxGuns.title(id), BoxGuns.refill_price(id)]
