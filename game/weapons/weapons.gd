class_name Weapons
extends Node3D
## Which gun is in hand, and switching between them: our rifle, the pistol, and one gun from the box.
## The rifle node holds both long guns in turn, so scope, sway and recoil work the same for each.

enum {OWN, SIDEARM, BOX}

var player: Player
var slot := OWN
var box_gun := ""  ## the gun from the box being carried, empty for none
var using_pistol: bool:
	get:
		return slot == SIDEARM

@onready var rifle: Rifle = $Rifle
@onready var pistol: Pistol = $Pistol


func setup(p: Player, b: Bullets) -> void:
	player = p
	for g: Node3D in [rifle, pistol]:
		g.player = p
		g.bullets = b


func reset() -> void:
	rifle.reset()
	pistol.reset()
	box_gun = ""
	slot = OWN
	pistol.active = false
	pistol.stow = 1.0
	rifle.active = true
	rifle.stow = 0.0


func current() -> GunState:
	return pistol.state if slot == SIDEARM else rifle.state


## Carries a new gun from the box, full, in place of the old one.
func give(id: String) -> void:
	if slot == BOX:
		current().interrupt()
	rifle.forget(id)
	box_gun = id
	slot = BOX


func refill() -> void:
	rifle.forget(box_gun)


func _unhandled_input(event: InputEvent) -> void:
	if not player.controls_on:
		return
	if event.is_action_pressed("weapon_1"):
		switch(OWN)
	elif event.is_action_pressed("weapon_2"):
		switch(SIDEARM)
	elif event.is_action_pressed("weapon_3"):
		switch(BOX)
	elif not rifle.scoped:
		var count := 3 if box_gun else 2
		if event.is_action_pressed("next_weapon"):
			switch((slot + 1) % count)
		elif event.is_action_pressed("previous_weapon"):
			switch((slot + count - 1) % count)


func switch(to: int) -> void:
	if to == slot or (to == BOX and not box_gun):
		return
	current().interrupt()
	slot = to
	Sfx.play("mag_out", -14.0, 0.05)


## The old gun goes down before the new one comes up.
func _process(_delta: float) -> void:
	if player.health.is_dead():
		rifle.active = false
		pistol.active = false
		return
	var long_gun := box_gun if slot == BOX else ""
	if slot != SIDEARM and rifle.gun != long_gun and rifle.stow >= 1.0:
		rifle.hold(long_gun)
	rifle.active = slot != SIDEARM and pistol.stow >= 1.0 and rifle.gun == long_gun
	pistol.active = slot == SIDEARM and rifle.stow >= 1.0
