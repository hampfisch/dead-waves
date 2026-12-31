class_name Lamps
extends Node3D
## Gas lamps the player buys between waves and sets down anywhere. All are made at startup and wait under the map.

const HEAD := 2.55  ## metres from the ground to the flame


class Lamp:
	var node: Node3D
	var light: OmniLight3D
	var mantle: StandardMaterial3D
	var halo: MeshInstance3D
	var hiss: AudioStreamPlayer3D
	var up := false
	var glow := 0.0
	var beat := 0.0


var carrying := false
var bought := 0
var _all: Array[Lamp] = []
var _ghost: Node3D
var _ghost_mat := StandardMaterial3D.new()
var _hint := Label3D.new()
var _rack: Node3D
var _tag := Label3D.new()
var _tag_note := ""
var _tag_t := 0.0
var _hint_t := 0.0
var _ok := false
var _spot := Transform3D()
var _game: Game


func _v(section: String, key: String) -> float:
	return Data.lamps.get_value(section, key)


func setup(game: Game) -> void:
	_game = game
	var halo := StandardMaterial3D.new()
	halo.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	halo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	halo.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	halo.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	halo.albedo_texture = Effects.puff()
	halo.disable_fog = true
	var c: Array = Data.lamps.get_value("light", "colour")
	for i in int(_v("shop", "most")):
		var l := Lamp.new()
		l.node = load("res://assets/models/lamp/gas_lamp.glb").instantiate()
		var mantle := l.node.find_child("Mantle", true, false) as MeshInstance3D
		l.mantle = StandardMaterial3D.new()
		l.mantle.albedo_color = Color(0.8, 0.78, 0.7)
		l.mantle.emission_enabled = true
		l.mantle.emission = Color(1.0, 0.72, 0.38)
		l.mantle.emission_energy_multiplier = 0.0
		mantle.material_override = l.mantle
		l.light = OmniLight3D.new()
		l.light.position.y = HEAD
		l.light.light_color = Color(c[0], c[1], c[2])
		l.light.omni_range = _v("light", "reach")
		l.light.omni_attenuation = 1.15
		l.light.light_specular = 0.3
		l.light.light_energy = 0.0
		l.light.visible = false
		l.node.add_child(l.light)
		l.halo = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(1.5, 1.5)
		q.material = halo.duplicate()
		l.halo.mesh = q
		l.halo.position.y = HEAD
		l.halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		l.halo.visible = false
		l.node.add_child(l.halo)
		l.hiss = Sfx.make_loop_3d("lamp_hiss")
		l.hiss.unit_size = 1.6
		l.hiss.max_distance = 22.0
		l.hiss.position.y = HEAD
		l.node.add_child(l.hiss)
		l.beat = randf() * 9.0
		add_child(l.node)
		_all.append(l)
	_ghost = load("res://assets/models/lamp/gas_lamp.glb").instantiate()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for n: MeshInstance3D in _ghost.find_children("*", "MeshInstance3D", true, false):
		n.material_override = _ghost_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ghost)
	_hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_hint.no_depth_test = true
	_hint.pixel_size = 0.0016
	_hint.font_size = 84
	_hint.outline_size = 28
	_hint.outline_modulate = Color(0, 0, 0, 0.75)
	_hint.modulate = Color(1.0, 0.9, 0.7)
	add_child(_hint)
	_rack = load("res://assets/models/lamp/lamp_rack.glb").instantiate()
	var at: Array = Data.lamps.get_value("wall", "at")
	_rack.position = Vector3(at[0], 0, at[1])
	_rack.rotation.y = deg_to_rad(at[2])
	var shine := OmniLight3D.new()
	shine.position = Vector3(0, 1.7, 0.45)
	shine.light_color = Color(c[0], c[1], c[2])
	shine.light_energy = 0.9
	shine.omni_range = 5.0
	_rack.add_child(shine)
	_tag = _hint.duplicate()
	_tag.position = Vector3(0, 2.32, 0.2)
	_rack.add_child(_tag)
	game.building.add_child(_rack)
	reset()


func reset() -> void:
	carrying = false
	bought = 0
	_ghost.visible = false
	_hint.visible = false
	for l in _all:
		_put_away(l)


func _put_away(l: Lamp) -> void:
	l.up = false
	l.glow = 0.0
	l.node.visible = false
	l.node.position = Vector3(0, -300, 0)
	l.light.visible = false
	l.halo.visible = false
	l.hiss.stop()


func standing() -> Array[Lamp]:
	return _all.filter(func(l: Lamp) -> bool: return l.up)


func price() -> int:
	return int(_v("shop", "price")) + bought * int(_v("shop", "price_rise"))


## With the key, anywhere, in the break between waves.
func on_sale() -> bool:
	return _game.waves.state == WaveLoop.BREAK and _game.waves.wave > 0 and _free_hands() and standing().size() < _all.size()


func _free_hands() -> bool:
	return not carrying and not _game.turrets.carrying and not _game.tank.manned and not _game.player.floored


## Beside the board on the building's wall, at any time.
func at_wall() -> bool:
	var d := _rack.global_position - _game.player.global_position
	return _rack.to_local(_game.player.global_position).z > 0.0 and absf(d.y) < 1.5 and Vector2(d.x, d.z).length() < float(Data.lamps.get_value("wall", "reach"))


## The L key, or E at the board on the wall.
func buy(at_board := false) -> bool:
	if not at_board and not on_sale():
		return false
	if at_board and standing().size() >= _all.size():
		_say("No more than %d" % _all.size())
		return false
	if not _game.waves.wallet.pay(price()):
		if at_board:
			_say("$%d needed" % price())
		else:
			_game.hud.announce("$%d needed for a gas lamp" % price())
		Sfx.play("denied")
		return false
	bought += 1
	Sfx.play("buy")
	_take()
	return true


func _say(what: String) -> void:
	_tag_note = what
	_tag_t = 1.6


func _take() -> void:
	carrying = true
	_hint_t = 5.0
	_game.player.hands_full = not _game.player.floored


func _nearest() -> Lamp:
	for l in _all:
		if l.up and l.node.global_position.distance_to(_game.player.global_position) < _v("place", "pick_up_reach"):
			return l
	return null


## The E key: set down the one carried, or pick one up.
func use() -> bool:
	if carrying:
		place()
		return true
	if at_wall():
		buy(true)
		return true
	var l := _nearest()
	if not l:
		return false
	if Coop.is_guest():
		Coop.things.ask_lift_lamp(l)
		return true
	Coop.things.tell_lamp_gone(l)
	_put_away(l)
	_take()
	Sfx.play("mag_out", -2.0)
	return true


func _aim() -> void:
	_game.turrets._aim_spot()  # the same rules: level, clear, in reach
	_ok = _game.turrets.spot_ok
	_spot = _game.turrets.spot


func place() -> bool:
	_aim()
	if carrying and standing().size() >= _all.size():
		_game.hud.announce("No room for another lamp")
		_ok = false
	if not carrying or not _ok:
		Sfx.play("denied", -6.0)
		return false
	carrying = false
	_game.player.hands_full = false
	_ghost.visible = false
	if Coop.is_guest():
		Coop.things.ask_lamp(_spot)
		return true
	Coop.things.tell_lamp(set_down(_spot))
	Sfx.play_at("turret_down", _spot.origin, 2.0, 0.05, 1.3)
	return true


func set_down(where: Transform3D) -> Lamp:
	for l in _all:
		if not l.up:
			stand(l, where)
			return l
	return null


func stand(l: Lamp, where: Transform3D) -> void:
	l.up = true
	l.node.global_transform = where
	l.node.visible = true


func _unhandled_input(event: InputEvent) -> void:
	if not _game or not _game.playing or _game.player.floored:
		return
	if carrying and event.is_action_pressed("fire"):
		place()
	elif event.is_action_pressed("buy_lamp"):
		buy()


func _process(delta: float) -> void:
	if not _game:
		return
	_hint_t -= delta
	_tag_t -= delta
	_tag.visible = _game.playing and _rack.global_position.distance_to(_game.player.global_position) < 6.0
	if _tag.visible:
		_tag.text = _tag_note if _tag_t > 0.0 else "Gas lamp  $%d   %s" % [price(), Controls.key("interact")]
	_ghost.visible = carrying and _game.playing and not _game.player.floored
	_hint.visible = false
	if _ghost.visible:
		_aim()
		_ghost.global_transform = _spot
		_ghost_mat.albedo_color = Color(0.35, 1.0, 0.45, 0.4) if _ok else Color(1.0, 0.25, 0.2, 0.4)
		if _hint_t > 0.0:
			_hint.visible = true
			_hint.text = "Click to set down"
			_hint.global_position = _spot.origin + Vector3.UP * 1.5
	elif _game.playing and not _game.tank.manned and not _game.turrets.carrying:
		var l := _nearest()
		if l:
			_hint.visible = true
			_hint.text = "Move lamp   " + Controls.key("interact")
			_hint.global_position = l.node.global_position + Vector3.UP * 1.5
	var burn := _game.day.height < _v("light", "lit_below")
	for l in _all:
		if not l.up:
			continue
		var want := 1.0 if burn else 0.0
		if want > 0.0 and l.glow == 0.0:
			Sfx.play_at("lamp_light", l.node.global_position + Vector3.UP * HEAD, -2.0)
		l.glow = move_toward(l.glow, want, delta / 1.4)
		var on := l.glow > 0.0
		l.light.visible = on
		l.halo.visible = on
		if on != l.hiss.playing:
			l.hiss.playing = on
		if on:
			l.beat += delta
			var f := 1.0 + _v("light", "flicker") * (sin(l.beat * 11.0) * 0.5 + sin(l.beat * 23.7) * 0.3 + sin(l.beat * 4.1) * 0.6)
			l.light.light_energy = _v("light", "strength") * l.glow * f
			l.mantle.emission_energy_multiplier = 9.0 * l.glow * f
			var m := (l.halo.mesh as QuadMesh).material as StandardMaterial3D
			m.albedo_color = Color(0.55, 0.30, 0.11) * (l.glow * f)
