class_name Weapons
extends Node3D
## Which gun is in hand, and switching between them.

var player: Player
var using_pistol := false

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
	using_pistol = false
	pistol.active = false
	pistol.stow = 1.0
	rifle.active = true
	rifle.stow = 0.0


func current() -> GunState:
	return pistol.state if using_pistol else rifle.state


func _unhandled_input(event: InputEvent) -> void:
	if not player.controls_on:
		return
	if event.is_action_pressed("weapon_1"):
		switch(false)
	elif event.is_action_pressed("weapon_2"):
		switch(true)
	elif not rifle.scoped and (event.is_action_pressed("next_weapon") or event.is_action_pressed("previous_weapon")):
		switch(not using_pistol)


func switch(to_pistol: bool) -> void:
	if to_pistol == using_pistol:
		return
	current().interrupt()
	using_pistol = to_pistol
	Sfx.play("mag_out", -14.0, 0.05)


## The old gun goes down before the new one comes up.
func _process(_delta: float) -> void:
	if player.health.is_dead():
		rifle.active = false
		pistol.active = false
		return
	rifle.active = not using_pistol and pistol.stow >= 1.0
	pistol.active = using_pistol and rifle.stow >= 1.0
