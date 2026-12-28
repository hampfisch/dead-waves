class_name BoxGuns
extends RefCounted
## The guns that come out of the box: their numbers, and their models fitted to the parts our rifle code moves.
## Their models point along +X with the origin at the trigger; ours point along -Z with parts named Bolt, Magazine, Muzzle.

const HANDS := false  ## the gloved hands are off until they get more work (user, 27 Dec 2026)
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


## How many rounds of this gun an ammo crate gives for each round of the starting gun.
static func crate_share(id: String) -> float:
	var start: String = Data.economy.get_value("start", "gun")
	return float(_all().get_value(id, "ammo/starting_rounds")) / float(_all().get_value(start, "ammo/starting_rounds"))


static func build(id: String, detail := 0, with_hands := HANDS) -> Node3D:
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
	if id == "bar":
		_open_sight(root, _all().get_value(id, "model/sight_height"))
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


## A wide thin ring to look through and a post with a white tip, both exactly on the line of sight.
## The BAR's own sights are cut off by tools/clear_bar_sight.py.
static func _open_sight(root: Node3D, line: float) -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 0.0105
	ring.outer_radius = 0.0128
	ring.rings = 40
	ring.ring_segments = 8
	_sight_part(root, ring, Vector3(0, line, 0.05), Color(0.05, 0.052, 0.055)).rotation.x = PI / 2.0
	var foot := line - 0.012
	_sight_part(root, _block(0.007, foot - 0.030, 0.007), Vector3(0, (foot + 0.030) / 2.0, 0.05), Color(0.05, 0.052, 0.055))
	var tip := 0.0045
	_sight_part(root, _block(0.0036, line - tip - 0.016, 0.006), Vector3(0, (line - tip + 0.016) / 2.0, -0.692), Color(0.04, 0.04, 0.043))
	_sight_part(root, _block(0.0036, tip, 0.006), Vector3(0, line - tip / 2.0, -0.692), Color(0.9, 0.88, 0.8))


static func _block(x: float, y: float, z: float) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = Vector3(x, y, z)
	return b


static func _sight_part(root: Node3D, mesh: PrimitiveMesh, at: Vector3, colour: Color) -> MeshInstance3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = colour
	mat.roughness = 0.7
	mesh.material = mat
	var m := MeshInstance3D.new()
	m.name = "Sight"
	m.mesh = mesh
	m.position = at
	root.add_child(m)
	return m
