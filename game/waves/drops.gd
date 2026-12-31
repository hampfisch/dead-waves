class_name Drops
extends Node3D
## Max ammo: now and then a killed zombie leaves a green-lit crate. Walking over it fills every gun carried.

const POOL := 2
const GREEN := Color(0.25, 1.0, 0.35)

var in_wave := 0  ## dropped so far in this wave
var _wave := -1
var _game: Game
var _rng := RandomNumberGenerator.new()
var _pool: Array[Node3D] = []


func setup(game: Game) -> void:
	_game = game
	for i in POOL:
		var d := Node3D.new()
		var crate: Node3D = preload("res://assets/models/baked/ammo_crate.glb").instantiate()
		crate.name = "Crate"
		crate.scale = Vector3.ONE * 0.55
		d.add_child(crate)
		var beam := MeshInstance3D.new()
		beam.name = "Beam"
		var shape := CylinderMesh.new()
		shape.top_radius = 0.10
		shape.bottom_radius = 0.10
		shape.height = 16.0
		shape.radial_segments = 12
		shape.rings = 1
		shape.cap_top = false
		shape.cap_bottom = false
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var fade := Gradient.new()  # strong at the crate, gone at the top
		fade.set_color(0, Color(GREEN, 0.0))
		fade.set_color(1, Color(GREEN, 0.6))
		var ramp := GradientTexture2D.new()
		ramp.gradient = fade
		ramp.width = 4
		ramp.fill_to = Vector2(0, 0.5)  # a cylinder's side uses the upper half of its picture
		mat.albedo_texture = ramp
		shape.material = mat
		beam.mesh = shape
		beam.position.y = 8.0
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.add_child(beam)
		var label := Label3D.new()
		label.name = "Label"
		label.text = "Max Ammo"
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.0022
		label.font_size = 72
		label.outline_size = 28
		label.outline_modulate = Color(0, 0, 0, 0.75)
		label.modulate = Color(0.75, 1.0, 0.78)
		label.position.y = 1.15
		d.add_child(label)
		add_child(d)
		_pool.append(d)
	clear_all()
	game.horde.killed.connect(_on_killed)


func _v(key: String) -> float:
	return Data.economy.get_value("max_ammo", key)


func clear_all() -> void:
	_wave = -1
	in_wave = 0
	for d in _pool:
		_put_away(d)


func _put_away(d: Node3D) -> void:
	d.visible = false
	d.position = Vector3(0, -300, 0)


func on_map() -> Array[Node3D]:
	return _pool.filter(func(d: Node3D) -> bool: return d.visible)


func _on_killed(z: Zombie, _head: bool, _distance: float) -> void:
	if not Coop.is_guest():  # the host throws the dice for everybody
		consider(z)


func consider(z: Zombie) -> void:
	if _game.waves.state != WaveLoop.FIGHT:
		return
	if _game.waves.wave != _wave:
		_wave = _game.waves.wave
		in_wave = 0
	if in_wave < int(_v("most_per_wave")) and _rng.randf() < _v("chance"):
		drop(z.global_position)


func drop(at: Vector3) -> void:
	for i in POOL:
		if not _pool[i].visible:
			var here := Vector3(at.x, Ground.below(at.x, at.z, at.y), at.z)
			appear(i, here, _v("seconds"))
			in_wave += 1
			Coop.things.tell_drop(i, here, _v("seconds"))
			return


func appear(i: int, at: Vector3, left: float) -> void:
	_pool[i].position = at
	_pool[i].set_meta("left", left)
	_pool[i].visible = true
	Sfx.play_at("ammo_pickup", at, 6.0)


## Everybody's guns and the tank, wherever they are.
func fill_up(i: int) -> void:
	_put_away(_pool[i])
	_game.weapons.fill_spares()
	_game.tank.drive.restock()  # wherever it stands
	_game.hud.announce("Max Ammo", Color(0.75, 1.0, 0.78))
	Sfx.play("max_ammo")


func _process(delta: float) -> void:
	var player := _game.player.global_position
	for i in POOL:
		var d := _pool[i]
		if not d.visible:
			continue
		var left: float = float(d.get_meta("left")) - delta
		d.set_meta("left", left)
		var crate := d.get_node("Crate") as Node3D
		crate.rotation.y += delta * 1.2
		crate.position.y = 0.35 + sin(left * 2.2) * 0.06
		# blinks near the end, faster and faster
		(d.get_node("Beam") as Node3D).visible = left > 10.0 or fmod(left, 0.8 if left > 4.0 else 0.35) > 0.17
		(d.get_node("Label") as Node3D).visible = d.position.distance_squared_to(player) < 1600.0
		if left <= 0.0:
			_put_away(d)
		elif _game.playing and not _game.player.health.is_dead() and absf(d.position.y - player.y) < 2.2 and Vector2(d.position.x - player.x, d.position.z - player.z).length() < _v("reach") + (1.6 if _game.player.vehicle else 0.0):
			if Coop.on():
				_put_away(d)
				d.visible = Coop.is_host()  # until the host has counted it
				Coop.things.take_drop(i)
			else:
				fill_up(i)
