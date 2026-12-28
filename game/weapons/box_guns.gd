class_name BoxGuns
extends RefCounted
## The guns that come out of the box: their numbers, and their models fitted to the parts our rifle code moves.
## Their models point along +X with the origin at the trigger; ours point along -Z with parts named Bolt, Magazine, Muzzle.

const DIR := "res://assets/models/guns/"

static var _file: ConfigFile


static func ids() -> PackedStringArray:
	return _all().get_sections()


static func _all() -> ConfigFile:
	if not _file:
		_file = ConfigFile.new()
		var err := _file.load("res://data/box_guns.cfg")
		assert(err == OK, "Cannot read data/box_guns.cfg")
	return _file


## rifle.cfg with this gun's numbers on top.
static func numbers(id: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.parse(Data.rifle.encode_to_text())
	for key in _all().get_section_keys(id):
		if "/" in key:
			cfg.set_value(key.get_slice("/", 0), key.get_slice("/", 1), _all().get_value(id, key))
	cfg.set_value("sound", "shot", "gun_" + id)
	return cfg


static func weights() -> Dictionary:
	var out := {}
	for id in ids():
		out[id] = float(_all().get_value(id, "box/chance"))
	return out


static func refill_price(id: String) -> int:
	return _all().get_value(id, "box/refill")


static func title(id: String) -> String:
	return _all().get_value(id, "name")


static func build(id: String, detail := 0, with_hands := true) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var body: Node3D = load(DIR + "%s_LOD%d.glb" % [id, detail]).instantiate()
	var turn := Basis(Vector3.UP, PI / 2.0)  # their +X is our -Z
	var raw := body.find_child("bolt", true, false) as Node3D
	var mag := body.find_child("mag", true, false) as Node3D
	for pair: Array in [["Bolt", raw, Vector3.ZERO], ["Magazine", mag, mag.position]]:
		var pivot := Node3D.new()
		pivot.name = pair[0]
		pivot.position = turn * (pair[2] as Vector3)
		root.add_child(pivot)
		var part: Node3D = pair[1]
		part.owner = null
		part.get_parent().remove_child(part)
		part.transform = Transform3D(turn, Vector3.ZERO)
		part.name = pair[0] + "Mesh"
		pivot.add_child(part)
	for leg: String in ["legL", "legR"]:  # bipod folded as that session folds it
		var node := body.find_child(leg, true, false) as Node3D
		if node:
			var fold: float = {"m82": 88.0, "mg42": -88.0}.get(id, 0.0)
			node.rotation_degrees = Vector3(2.0 if leg == "legL" else -2.0, 0, fold)
			node.visible = fold != 0.0
	body.basis = turn * body.basis
	root.add_child(body)
	if with_hands:
		var hands: Node3D = load(DIR + id + "_hands.glb").instantiate()
		hands.basis = turn
		root.add_child(hands)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = turn * (_all().get_value(id, "model/muzzle") as Vector3)
	root.add_child(muzzle)
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in m.mesh.get_surface_count():  # the import leaves some materials ignoring the colours painted on the model
			var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
			mat.vertex_color_use_as_albedo = true
			mat.vertex_color_is_srgb = false
	return root
