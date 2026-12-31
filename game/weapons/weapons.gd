class_name Weapons
extends Node3D
## The guns being carried, at most three, and switching between them. The one Rifle node holds each in turn,
## so scope, sway and recoil work the same for all of them.

const MOST := 3

var player: Player
var guns := PackedStringArray()
var slot := 0
var held: String:  ## the gun chosen, which may still be on its way up
	get:
		return guns[slot]

var climbing := ClimbHands.new()
var _aside := []  ## guns and slot, while lying on the ground with only a pistol

@onready var rifle: Rifle = $Rifle


func setup(p: Player, b: Bullets) -> void:
	player = p
	rifle.player = p
	climbing.player = p
	add_child(climbing)
	rifle.bullets = b
	reset()


func reset() -> void:
	_aside = []
	guns = PackedStringArray([Data.economy.get_value("start", "gun")])
	slot = 0
	rifle.reset(held)
	rifle.active = true
	rifle.stow = 0.0


## Down in a game with a friend: a pistol is all there is, their own or a loaded one.
func lie_down() -> void:
	if _aside:
		return
	_aside = [guns.duplicate(), slot]
	rifle.state.interrupt()
	var pistol: String = Data.player.get_value("together", "pistol")
	if pistol not in guns or rifle.rounds_in(pistol) < 8:
		rifle.forget(pistol)
	guns = PackedStringArray([pistol])
	slot = 0


func get_up() -> void:
	if not _aside:
		return
	rifle.state.interrupt()
	var pistol := guns[0]
	guns = _aside[0]
	slot = _aside[1]
	_aside = []
	if pistol not in guns:
		rifle.forget(pistol)


func current() -> GunState:
	return rifle.state


## True once the chosen gun is the one in hand.
func ready_() -> bool:
	return rifle.gun == held


func full_hands() -> bool:
	return guns.size() >= MOST


## Adds a full gun, or trades the one in hand for it when already carrying three.
func give(id: String) -> void:
	rifle.state.interrupt()
	rifle.forget(id)
	if id in guns:
		slot = guns.find(id)
	elif full_hands():
		guns[slot] = id
	else:
		guns.append(id)
		slot = guns.size() - 1


func refill() -> void:
	rifle.forget(held)


## Max ammo.
func fill_spares() -> void:
	for id in guns:
		rifle.fill_spare(id)


## Rounds carried, counted as rounds of the starting gun.
func rounds() -> int:
	var n := 0.0
	for id in guns:
		n += rifle.rounds_in(id) / BoxGuns.crate_share(id)
	return roundi(n)


func _unhandled_input(event: InputEvent) -> void:
	if not player.controls_on or player.floored or player.vehicle or player.hands_full or player.climbing():
		return
	for i in MOST:
		if event.is_action_pressed("weapon_%d" % (i + 1)):
			switch(i)
			return
	if not rifle.scoped:
		if event.is_action_pressed("next_weapon"):
			switch((slot + 1) % guns.size())
		elif event.is_action_pressed("previous_weapon"):
			switch((slot + guns.size() - 1) % guns.size())


func switch(to: int) -> void:
	if to == slot or to >= guns.size():
		return
	rifle.state.interrupt()
	slot = to
	Sfx.play("mag_out", -14.0, 0.05)


## The old gun goes down before the new one comes up.
func _process(_delta: float) -> void:
	if (player.health.is_dead() and not player.floored) or player.vehicle or player.hands_full or player.climbing():
		rifle.active = false
		return
	if not ready_() and rifle.stow >= 1.0:
		rifle.hold(held)
	rifle.active = ready_()
