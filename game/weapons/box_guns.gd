class_name BoxGuns
extends RefCounted
## The guns that come out of the box: their numbers, and their models fitted to the parts our rifle code moves.
## Their models point along +X with the origin at the trigger; ours point along -Z with parts named Bolt, Magazine, Muzzle.

const HANDS := false  ## the gloved hands are off until they get more work (user, 27 Dec 2026)
const DIR := "res://assets/models/guns/"

static var _file: ConfigFile


static var LENS := _special("lens")
static var RAINBOW := _special("rainbow")
static var REFLEX := _special("reflex")


static func _special(shader: String) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/%s.gdshader" % shader)
	if shader == "rainbow":
		mat.set_shader_parameter("grime", load("res://assets/textures/gun_grime.png"))
	return mat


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


## How many rounds of this gun an ammo crate gives in waves.cfg, whose rounds are counted in fiftieths of a full gun.
static func crate_share(id: String) -> float:
	return float(_all().get_value(id, "ammo/starting_rounds")) / 50.0


const WOOD := ["gun_wood"]
const PLASTIC := ["gun_poly", "grip", "rubber", "black", "cream"]
const PAINT := ["red", "gold", "paint_green", "cabinet"]
const GLOWS := ["fire", "level", "fibre", "sign", "icon", "bulb", "bottle"]


## The gun's own material with years of use on it (user, 28 Dec 2026: grime on all the guns).
static func _used(id: String, mat: BaseMaterial3D, format: int) -> ShaderMaterial:
	var out := ShaderMaterial.new()
	out.resource_name = mat.resource_name
	out.shader = load("res://world/shaders/gun.gdshader")
	var n := mat.resource_name
	var kind := 1 if n in WOOD else 2 if n in PLASTIC else 3 if n == "gun_leather" else 4 if n in PAINT else 5 if n in GLOWS else 0
	out.set_shader_parameter("kind", kind)
	out.set_shader_parameter("tint", mat.albedo_color)
	out.set_shader_parameter("rough", 0.62 if id == "m82" and n == "gun_metal" else mat.roughness)
	out.set_shader_parameter("metal", mat.metallic)
	out.set_shader_parameter("painted", format & Mesh.ARRAY_FORMAT_COLOR != 0)
	out.set_shader_parameter("measured", format & Mesh.ARRAY_FORMAT_TEX_UV2 != 0)
	if mat.albedo_texture:
		out.set_shader_parameter("colour_map", mat.albedo_texture)
	if mat.normal_enabled and mat.normal_texture:
		out.set_shader_parameter("bump_map", mat.normal_texture)
		out.set_shader_parameter("bump_depth", mat.normal_scale * (0.45 if kind in [2, 3] else 0.8))
	if mat.roughness_texture:
		out.set_shader_parameter("orm_map", mat.roughness_texture)
	if mat.emission_enabled:
		out.set_shader_parameter("glow", Vector3(mat.emission.r, mat.emission.g, mat.emission.b) * mat.emission_energy_multiplier)
	for key: String in ["dirt", "wear", "scratches", "dust", "rusting"]:
		out.set_shader_parameter(key, _all().get_value(id, "look/" + key, {"dirt": 0.5, "wear": 0.5, "scratches": 0.5, "dust": 0.3, "rusting": 1.0}[key]))
	out.set_shader_parameter("grime", load("res://assets/textures/gun_grime.png"))
	out.set_shader_parameter("rust", load("res://assets/textures/steel_albedo_height.png"))
	return out


static func build(id: String, detail := 0, with_hands := HANDS) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	var body: Node3D = load(DIR + "%s_LOD%d.glb" % [id, detail]).instantiate()
	var turn := Basis(Vector3.UP, PI / 2.0).scaled(Vector3.ONE * float(_all().get_value(id, "model/scale", 1.0)))  # their +X is our -Z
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
		root.add_child(_leaf(_all().get_value(id, "model/sight_height")))
	if ResourceLoader.exists(DIR + "%s_extra_LOD0.glb" % id):  # scopes, turrets, screws: make_m82_extra.py, make_gun_details.py
		var extra: Node3D = load(DIR + "%s_extra_LOD%d.glb" % [id, detail]).instantiate()
		extra.basis = turn * extra.basis
		root.add_child(extra)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = turn * (_all().get_value(id, "model/muzzle") as Vector3)
	root.add_child(muzzle)
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name == "Leaf":
			continue
		for i in m.mesh.get_surface_count():  # the import leaves some materials ignoring the colours painted on the model
			var mat := m.mesh.surface_get_material(i) as BaseMaterial3D
			if not mat:
				continue  # done when this gun was built before
			var special: ShaderMaterial = {"gun_glass": LENS, "rainbow": RAINBOW, "reflex": REFLEX}.get(mat.resource_name)
			if special:
				m.mesh.surface_set_material(i, special)
				continue
			if mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				m.mesh.surface_set_material(i, _used(id, mat, m.mesh.surface_get_format(i)))
	return root


## The BAR's rear leaf with its peep hole: a small upright plate, 18 by 16 mm like the solid one it replaces
## (tools/clear_sights.py), with the hole exactly on the line of sight.
static func _leaf(line: float) -> MeshInstance3D:
	const HOLE := 0.0052
	const HALF := Vector2(0.009, 0.008)
	const THICK := 0.0025
	const N := 32
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in N:
		var hole := []
		var edge := []
		for a: float in [TAU * i / N, TAU * (i + 1) / N]:
			var d := Vector2(cos(a), sin(a))
			hole.append(d * HOLE)
			edge.append(d * minf(HALF.x / maxf(absf(d.x), 1e-6), HALF.y / maxf(absf(d.y), 1e-6)))
		for q: Array in [[hole[0], hole[1], edge[1], edge[0], THICK, THICK], [edge[0], edge[1], hole[1], hole[0], -THICK, -THICK],
				[hole[1], hole[0], hole[0], hole[1], THICK, -THICK], [edge[0], edge[1], edge[1], edge[0], THICK, -THICK]]:
			var c: Array[Vector3] = [Vector3(q[0].x, q[0].y, q[4]), Vector3(q[1].x, q[1].y, q[4]), Vector3(q[2].x, q[2].y, q[5]), Vector3(q[3].x, q[3].y, q[5])]
			for k: int in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(c[k])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.085, 0.09, 0.095)
	mat.metallic = 0.4
	mat.roughness = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var m := MeshInstance3D.new()
	m.name = "Leaf"
	m.mesh = st.commit()
	m.mesh.surface_set_material(0, mat)
	m.position = Vector3(0, line, 0.046)
	return m
