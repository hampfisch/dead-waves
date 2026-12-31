class_name GunBox
extends Node3D
## The crate on the observation deck that sells a random gun, and ammo for the one you carry.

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


func setup(game: Game, where: Vector3, yaw: float) -> void:
	_game = game
	home = where
	position = home
	rotation.y = yaw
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
	clear()


func _v(key: String) -> float:
	return Data.economy.get_value("box", key)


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
			Sfx.play("buy")
		else:
			_say("$%d needed" % _game.waves.wallet.spin_price())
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
		_say("Ammo full")
	elif _game.waves.wallet.pay(price):
		_game.weapons.refill()
		Sfx.play("ammo_pickup", -2.0)
		Sfx.play("buy", -4.0)
	else:
		_say("$%d needed" % price)


func _say(what: String) -> void:
	_note = what
	_note_t = 1.3
	Sfx.play("denied")


func _show(id: String) -> void:
	_shown = id
	for g: String in _guns:
		(_guns[g] as Node3D).visible = g == id


func _process(delta: float) -> void:
	var wind := _game.wind.velocity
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
		var words := "%s   %s" % [BoxGuns.title(result), Controls.key("interact")]
		return words + "\nTrades your %s" % BoxGuns.title(_game.weapons.held) if _game.weapons.full_hands() else words
	var id := _game.weapons.held
	return "Random gun  $%d   %s\n%s ammo  $%d   %s" % [_game.waves.wallet.spin_price(), Controls.key("interact"), BoxGuns.title(id), BoxGuns.refill_price(id), Controls.key("buy_ammo")]
