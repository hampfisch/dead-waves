class_name WallGun
extends Node3D
## A gun hanging on the building's ground floor wall, always for sale. Whoever has one already buys ammo for it here,
## whichever gun is in hand. The Uzi hangs on the ground floor, the shotgun beside it, the M4 one floor up (user, 28 Dec 2026).

var section := "wall_gun"  ## of economy.cfg
var id := ""
var _game: Game
var _tag := Label3D.new()
var _note := ""
var _note_t := 0.0


func _v(key: String) -> Variant:
	return Data.economy.get_value(section, key)


func setup(game: Game) -> void:
	_game = game
	id = _v("gun")
	var at: Array = _v("at")
	position = Vector3(at[0], float(at[3]) * game.building._storey, at[1])
	rotation.y = deg_to_rad(at[2])
	add_child(load("res://assets/models/lamp/gun_board.glb").instantiate())
	var gun := BoxGuns.build(id, 0, false)
	gun.rotation.y = PI / 2.0  # flat along the wall
	add_child(gun)
	var box := AABB()
	for m: MeshInstance3D in gun.find_children("*", "MeshInstance3D", true, false):
		var b := _within(m) * m.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	gun.position += Vector3(0, 1.52, 0.105) - box.get_center()
	var shine := OmniLight3D.new()
	shine.position = Vector3(0, 1.95, 0.55)
	shine.light_color = Color(1.0, 0.66, 0.32)
	shine.light_energy = 0.7
	shine.omni_range = 3.0
	add_child(shine)
	_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_tag.pixel_size = 0.0016
	_tag.font_size = 60
	_tag.outline_size = 24
	_tag.outline_modulate = Color(0, 0, 0, 0.75)
	_tag.modulate = Color(1.0, 0.98, 0.92)
	_tag.position = Vector3(0, 1.9, 0.2)
	add_child(_tag)


func _within(n: Node3D) -> Transform3D:
	var t := Transform3D()
	while n != self:
		t = n.transform * t
		n = n.get_parent()
	return t


func _away() -> float:
	var d := global_position - _game.player.global_position
	if to_local(_game.player.global_position).z < 0.0:
		return 1e6  # behind the wall it hangs on
	return Vector2(d.x, d.z).length() if absf(d.y) < 1.5 else 1e6


## Two boards hang side by side: only the nearer one answers.
func in_reach() -> bool:
	var away := _away()
	return away < float(_v("reach")) and _game.wall_guns.all(func(g: WallGun) -> bool: return g == self or g._away() > away)


## The E key. Returns false if the player is not at the board.
func use() -> bool:
	if not in_reach():
		return false
	if id in _game.weapons.guns:
		buy_ammo()
	elif not _game.waves.wallet.pay(_v("price")):
		_say("$%d needed" % _v("price"))
	else:
		_game.weapons.give(id)
		Sfx.play("buy", -4.0)
		Sfx.play("ammo_pickup", -2.0)
	return true


## The F key. Returns false if there is nothing to refill here.
func buy_ammo() -> bool:
	if not in_reach() or id not in _game.weapons.guns:
		return false
	if _game.rifle.is_full(id):
		_say("Ammo full")
	elif _game.waves.wallet.pay(_v("ammo")):
		_game.rifle.forget(id)
		Sfx.play("ammo_pickup", -2.0)
		Sfx.play("buy", -4.0)
	else:
		_say("$%d needed" % _v("ammo"))
	return true


func _say(what: String) -> void:
	_note = what
	_note_t = 1.3
	Sfx.play("denied")


func _process(delta: float) -> void:
	_note_t -= delta
	_tag.visible = _game.playing and global_position.distance_to(_game.player.global_position) < 6.0
	if not _tag.visible:
		return
	var title := BoxGuns.title(id)
	if _note_t > 0.0:
		_tag.text = _note
	elif id in _game.weapons.guns:
		_tag.text = "%s ammo  $%d   %s" % [title, _v("ammo"), Controls.key("buy_ammo")]
	else:
		_tag.text = "%s  $%d   %s" % [title, _v("price"), Controls.key("interact")]
		if _game.weapons.full_hands():
			_tag.text += "\nTrades your " + BoxGuns.title(_game.weapons.held)
