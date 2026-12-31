class_name Perks
extends Node3D
## The five vending machines and what the player has bought from them (user, 28 Dec 2026). Numbers in data/perks.cfg.

signal bought(id: String)

static var owned := PackedStringArray()

var _game: Game
var _machines := {}
var _note := ""
var _note_t := 0.0
var _clock := 0.0


static func ids() -> PackedStringArray:
	var out := Data.perks.get_sections()
	out.remove_at(out.find("shop"))
	return out


static func has(id: String) -> bool:
	return id in owned


## What to multiply by: 1 until the perk is bought.
static func factor(id: String) -> float:
	return Data.perks.get_value(id, "factor") if id in owned else 1.0


static func colour(id: String) -> Color:
	var c: Array = Data.perks.get_value(id, "colour")
	return Color(c[0], c[1], c[2])


func setup(game: Game) -> void:
	_game = game
	for id in ids():
		_machines[id] = _make(id)
	reset()


func _make(id: String) -> Dictionary:
	var at: Array = Data.perks.get_value(id, "at")
	var root := Node3D.new()
	root.position = Vector3(at[0], (float(at[3]) * _game.building._storey if _game else 0.0), at[1])
	root.rotation.y = deg_to_rad(at[2])
	add_child(root)
	var paint := colour(id)
	var glb: Node3D = load("res://assets/models/building/perk_machine_LOD0.glb").instantiate()
	glb.rotation.y = -PI / 2.0  # its front is +X, ours +Z
	root.add_child(glb)
	var lit: Array[ShaderMaterial] = []
	for m: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		var emblem := String(m.name).begins_with("icon_")
		if emblem and m.name != "icon_" + id:
			m.get_parent().remove_child(m)
			m.free()
			continue
		for i in m.mesh.get_surface_count():
			var from := m.mesh.surface_get_material(i) as BaseMaterial3D
			if from.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var mat := BoxGuns._used("", from, m.mesh.surface_get_format(i))
			mat.set_shader_parameter("zoom", 0.33)
			mat.set_shader_parameter("wear", 0.62)
			mat.set_shader_parameter("dirt", 0.8)
			mat.set_shader_parameter("dust", 0.25)
			var bright := paint.lightened(0.25)
			match from.resource_name:
				"cabinet":
					mat.set_shader_parameter("tint", paint * 0.8)
				"sign":
					mat.set_shader_parameter("tint", paint)
					mat.set_shader_parameter("glow", Vector3(paint.r, paint.g, paint.b) * 1.5)
					lit.append(mat)
				"bottle":
					mat.set_shader_parameter("tint", bright)
					mat.set_shader_parameter("glow", Vector3(bright.r, bright.g, bright.b) * 0.9)
			if from.resource_name in ["bulb", "icon"]:
				lit.append(mat)
			m.set_surface_override_material(i, mat)
	var body := StaticBody3D.new()
	body.name = "MetalBody"
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(1.02, 2.08, 0.70)
	cs.position = Vector3(0, 1.04, -0.02)
	body.add_child(cs)
	root.add_child(body)
	if _game:  # none when the machine only poses for the field guide
		_game.building.block(int(at[3]), Rect2(at[0] - 0.4, at[1] - 0.52, 0.8, 1.04))  # they all face east or west
	var plate := Label3D.new()  # the name in lights
	plate.text = Data.perks.get_value(id, "name")
	plate.font_size = 96
	plate.pixel_size = 0.00098
	plate.outline_size = 0
	plate.modulate = Color(1.7, 1.25, 0.65)
	plate.position = Vector3(0, 1.553, 0.327)
	plate.no_depth_test = false
	root.add_child(plate)
	var tag := Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.pixel_size = 0.0014
	tag.font_size = 60
	tag.outline_size = 24
	tag.outline_modulate = Color(0, 0, 0, 0.75)
	tag.modulate = Color(1.0, 0.98, 0.92)
	tag.position = Vector3(0, 1.12, 0.45)
	root.add_child(tag)
	var light := OmniLight3D.new()
	light.light_color = paint.lightened(0.45)
	light.omni_range = 5.5
	light.position = Vector3(0, 1.6, 0.9)
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.distance_fade_length = 10.0
	root.add_child(light)
	var hum := Sfx.make_loop_3d("perk_hum")
	hum.unit_size = 1.6
	hum.volume_db = -14.0
	hum.max_distance = 14.0
	hum.position.y = 1.0
	root.add_child(hum)
	var glows: Array[Vector3] = []
	for m in lit:
		glows.append(m.get_shader_parameter("glow"))
	return {"node": root, "tag": tag, "plate": plate, "light": light, "hum": hum, "lit": lit, "glows": glows, "dip": 0.0}


func reset() -> void:
	owned.clear()


func _at() -> String:
	var me := _game.player.global_position
	for id: String in _machines:
		var d: Vector3 = _machines[id].node.global_position - me
		if _machines[id].node.to_local(me).z < 0.0:
			continue  # behind the wall it stands against
		if absf(d.y) < 1.5 and Vector2(d.x, d.z).length() < float(Data.perks.get_value("shop", "reach")):
			return id
	return ""


## The E key. Returns false if the player is not at a machine.
func use() -> bool:
	var id := _at()
	if not id:
		return false
	var price: int = Data.perks.get_value(id, "price")
	if has(id):
		_say("You have it")
	elif not _game.waves.wallet.pay(price):
		_say("$%d needed" % price)
	else:
		give(id)
		var at: Vector3 = _machines[id].node.global_position + Vector3.UP
		Sfx.play_at("perk_buy", at, 4.0)
		Sfx.play("perk_jingle", -6.0)
	return true


func give(id: String) -> void:
	if has(id):
		return
	owned.append(id)
	if id == "health":
		_game.player.health.grow(factor(id))
	_game.rifle.apply_perks(id)
	bought.emit(id)


func _say(what: String) -> void:
	_note = what
	_note_t = 1.3
	Sfx.play("denied")


## The lights buzz and dip like a sign nobody has mended.
func _process(delta: float) -> void:
	_note_t -= delta
	_clock += delta
	var me := _game.player.global_position
	for id: String in _machines:
		var m: Dictionary = _machines[id]
		var away: float = m.node.global_position.distance_to(me)
		var close := away < 40.0
		m.plate.visible = close
		m.tag.visible = _game.playing and away < 4.5
		if close != m.hum.playing:
			if close:
				m.hum.play()
			else:
				m.hum.stop()
		if not close:
			continue
		m.dip = move_toward(m.dip, 0.0, delta * 7.0)
		if randf() < delta * 0.7:
			m.dip = randf_range(0.3, 0.9)
		var power: float = (1.0 - m.dip) * (0.94 + 0.06 * sin(_clock * 37.0))
		m.light.light_energy = 1.1 * power
		m.plate.modulate = Color(1.7, 1.25, 0.65) * (0.3 + 0.7 * power)
		m.plate.modulate.a = 1.0
		for i in m.lit.size():
			m.lit[i].set_shader_parameter("glow", m.glows[i] * power)
		if m.tag.visible:
			var what: String = Data.perks.get_value(id, "does")
			if has(id):
				m.tag.text = "%s\nYours" % what
			else:
				m.tag.text = _note if _note_t > 0.0 else "%s\n$%d   %s" % [what, Data.perks.get_value(id, "price"), Controls.key("interact")]
