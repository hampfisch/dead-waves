class_name Cheats
extends Node
## What the god mode menu can do (user, 29 Dec 2026): for testing without starting over. A run that used any of it sets no records.

const RICH := 99999
const SPEEDS := {"Quarter": 0.25, "Half": 0.5, "Normal": 1.0, "Double": 2.0, "4 times": 4.0}
const TIMES := {"By wave": -1.0, "Noon": 12.0, "Sunset": 18.6, "Night": 24.0, "Sunrise": 30.4}

## The switches: name in here -> words in the menu.
const SWITCHES := {
	"health": "Unlimited health",
	"money": "Unlimited money",
	"spare": "Unlimited spare ammo",
	"magazine": "Never reload",
	"strong": "One hit kills",
	"turrets": "Turrets cannot break",
	"frozen": "Zombies stand still",
	"hold": "No new zombies or waves",
}

var on := {}
var _game: Game


func setup(game: Game) -> void:
	_game = game
	for s: String in SWITCHES:
		on[s] = false


func turn(what: String, yes: bool) -> void:
	on[what] = yes
	_game.waves.tested = true
	match what:
		"health":
			_game.player.health.god = yes
		"frozen":
			_game.horde.frozen = yes
		"hold":
			_game.waves.held = yes


func all_off() -> void:
	for s: String in on:
		if on[s]:
			turn(s, false)
	Engine.time_scale = 1.0
	_game.day.fixed = -1.0


func _process(_delta: float) -> void:
	if not on.values().has(true):
		return
	_game.waves.tested = true  # also after a restart
	if on.money and _game.waves.wallet.money < RICH / 2:
		_game.waves.wallet.money = RICH
	if on.spare or on.magazine:
		for id in _game.weapons.guns:
			_game.rifle.fill_spare(id)
		_game.tank.drive.restock()
	var s := _game.rifle.state
	if on.magazine and s.phase != GunState.RELOADING:
		s.magazine = s.magazine_size


## Straight to a wave, from anywhere, even dead. Guns, money and turrets stay.
func go_to_wave(n: int) -> void:
	come_back()
	_game.waves.skip_to(n)


## Back on your feet where you fell. The zombies right beside you drop dead.
func come_back() -> void:
	if not _game.player.health.is_dead():
		return
	if _game.tank.manned:
		_game.tank.reset()
	_game.player.revive()
	_game.waves.go_on()
	_game.waves.tested = true
	for z in _game.horde.living():
		if z.global_position.distance_to(_game.player.global_position) < 20.0:
			z.collapse()


## Everybody on the map. With `wave` also those still to come, so the wave is over.
func kill_all(wave := false) -> void:
	_game.waves.tested = true
	if wave:
		_game.waves.drop_queue()
	for z in _game.horde.living():
		z.collapse()


func set_money(n: int) -> void:
	_game.waves.tested = true
	_game.waves.wallet.money = clampi(n, 0, 9999999)


func fill_all() -> void:
	_game.waves.tested = true
	for id in _game.weapons.guns:
		_game.rifle.forget(id)
	_game.tank.drive.restock()


func spawn(type: String, n: int) -> void:
	_game.waves.tested = true
	for i in mini(n, _game.horde.spare()):
		_game.horde.spawn_around(15.0, 60.0, _game.player.yaw, 0.6, type)


func perks(yes: bool) -> void:
	_game.waves.tested = true
	if yes:
		for id in Perks.ids():
			_game.perks.give(id)
		return
	var had := Perks.has("health")
	_game.perks.reset()
	if had:
		_game.player.health.grow(1.0 / float(Data.perks.get_value("health", "factor")))
	_game.rifle.apply_perks("")


## A free one, in your hands, to set down where you like.
func turret(kind: String) -> void:
	_game.waves.tested = true
	if not _game.turrets.carrying and not _game.tank.manned:
		_game.turrets.hand_over(kind)


func mend_turrets() -> void:
	_game.waves.tested = true
	for t in _game.turrets.standing():
		t.health = _game.turrets._v("break", "health", t.kind)
		t.book.share = 1.0


func places() -> PackedStringArray:
	return ["Start", "Building", "Deck", "Church", "Belfry", "Tank"]


func take_to(where: String) -> void:
	_game.waves.tested = true
	if _game.tank.manned:
		_game.tank.use()
	var b := _game.building
	var at := _game.spawn
	var facing := _game.spawn_facing
	match where:
		"Building":
			at = b.spot([7.0, 0.0, 0.0, 0]) + Vector3.UP * 0.1
			facing = b.rotation.y
		"Deck":
			at = b.spot([4.0, -4.6, 0.0, 3]) + Vector3.UP * 0.1
			facing = b.rotation.y - PI / 2.0
		"Church":
			at = _game.church.spot([0.0, 19.0, 0.0, 0]) + Vector3.UP * 0.3
			facing = _game.church.rotation.y
		"Belfry":
			at = _game.church.spot([0.6, 9.8, 0.0, 4]) + Vector3.UP * 0.1
			facing = _game.church.rotation.y + PI
		"Tank":
			var side := _game.tank.global_basis.x
			var p := _game.tank.global_position + side * 3.6
			at = Vector3(p.x, Ground.height(p.x, p.z) + 0.1, p.z)
			facing = atan2(side.x, side.z)
	_game.player.place(at, facing)
