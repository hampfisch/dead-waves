class_name ZombieRig
extends RefCounted
## One skeleton with its movements, and everybody who can wear it. Read once and shared by every zombie.

const DIR := "res://assets/models/zombies/"
const PART_NAMES := ["torso", "head", "arm_l", "forearm_l", "arm_r", "forearm_r", "leg_l", "shin_l", "leg_r", "shin_r"]


## One body: its shape, its skin and its own proportions.
class Person:
	var name: String
	var mesh: Mesh
	var skin: Skin
	var rest: Array[Transform3D] = []
	var low := 0.0  ## how much lower the hips sit than those the movements were made for
	var gibs := {}  ## part number -> Mesh
	var torn: Array[Mesh] = []  ## left chest, right chest, belly
	var torn_at: Array[Vector3] = []  ## where they sit in the whole body
	var material := ShaderMaterial.new()


var template: Node3D
var people: Array[Person] = []
var chunks: Array[Mesh] = []
var bits: Array[Mesh] = []  ## small flesh and bone, see tools/make_gore.py
var innards := {}  ## name -> Mesh: Guts_0, Guts_1, Ribs, Spine, Liver, Lung, Meat_wall
var zones: Array[Array] = []  ## [part, bone, length, radius]
var cfg := ConfigFile.new()
var _by_name := {}


func _init(model: String) -> void:
	cfg.load(DIR + model + ".cfg")
	template = load(DIR + str(cfg.get_value("model", "moves")) + ".glb").instantiate()
	template.scene_file_path = ""  # copy the trimmed template, not the file
	var bones: Skeleton3D = template.find_child("Skeleton3D")
	for i in PART_NAMES.size():
		for z: Array in cfg.get_value("zones", PART_NAMES[i]):
			var b := bones.find_bone(z[0])
			assert(b >= 0, "%s has no bone called %s" % [model, z[0]])
			zones.append([i, b, z[1], z[2]])
	var shader: Shader = load("res://world/shaders/zombie.gdshader")
	for who: String in cfg.get_value("model", "people"):
		people.append(_read(who, bones, shader))
		_by_name[who] = people[-1]
	_read_gore()
	var body: MeshInstance3D = bones.get_child(0)
	body.mesh = people[0].mesh
	body.skin = people[0].skin
	body.material_override = people[0].material
	body.extra_cull_margin = 0.6
	var ap: AnimationPlayer = template.find_child("AnimationPlayer")
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.deterministic = true


func _read(who: String, bones: Skeleton3D, shader: Shader) -> Person:
	var p := Person.new()
	p.name = who
	var path := DIR + "people/" + who
	var scene: Node3D = load(path + ".glb").instantiate()
	var sk: Skeleton3D = scene.find_child("Skeleton3D")
	for b in bones.get_bone_count():
		p.rest.append(sk.get_bone_rest(sk.find_bone(bones.get_bone_name(b))))
	p.low = bones.get_bone_rest(0).origin.y - p.rest[0].origin.y
	for c in sk.get_children():
		if c is MeshInstance3D and c.name == "Body":
			p.mesh = _with_home(c.mesh)
			p.skin = c.skin
	for i in PART_NAMES.size():
		var gib := scene.find_child("Gib_" + PART_NAMES[i]) as MeshInstance3D
		if gib:
			p.gibs[i] = gib.mesh
	if chunks.is_empty():
		for n in scene.find_children("Gib_chunk_*"):
			chunks.append((n as MeshInstance3D).mesh)
	scene.free()
	p.material.shader = shader
	p.material.set_shader_parameter("paint", load(path + "_color.png"))
	p.material.set_shader_parameter("relief", load(path + "_nor.png"))
	return p


## The same mesh, each point also knowing where it was modelled: that is how a wound stays put on a moving body.
func _with_home(old: ArrayMesh) -> ArrayMesh:
	var m := ArrayMesh.new()
	for s in old.get_surface_count():
		var data := RenderingServer.mesh_get_surface(old.get_rid(), s)
		var a := old.surface_get_arrays(s)
		a[Mesh.ARRAY_CUSTOM0] = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array().to_float32_array()
		var lods := {}
		for l: Dictionary in data.get("lods", []):
			var raw: PackedByteArray = l.index_data
			var points := PackedInt32Array()
			if a[Mesh.ARRAY_VERTEX].size() <= 65536:
				points.resize(raw.size() / 2)
				for i in points.size():
					points[i] = raw.decode_u16(i * 2)
			else:
				points = raw.to_int32_array()
			lods[l.edge_length] = points
		var keep: int = int(data.format) & (Mesh.ARRAY_FLAG_COMPRESS_ATTRIBUTES | Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods, keep | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT))
	m.custom_aabb = old.get_aabb()
	return m


func _read_gore() -> void:
	var scene: Node3D = load(DIR + "gore/bits.glb").instantiate()
	for n: MeshInstance3D in scene.find_children("*", "MeshInstance3D"):
		if n.name.begins_with("Bit_"):
			bits.append(n.mesh)
		else:
			innards[str(n.name)] = n.mesh
	scene.free()
	scene = load(DIR + "gore/torsos.glb").instantiate()
	for p in people:
		for piece: String in ["chest_l", "chest_r", "belly"]:
			var n: MeshInstance3D = scene.find_child("%s__%s" % [p.name, piece])
			p.torn.append(n.mesh)
			p.torn_at.append(n.position)
	scene.free()


## Somebody of this type. An empty list means anybody.
func anyone(names: Array) -> Person:
	return people.pick_random() if names.is_empty() else _by_name[names.pick_random()]


func clip(key: String) -> Variant:
	return cfg.get_value("clips", key)


## Every movement there is, for numbering them.
func clip_names() -> PackedStringArray:
	return (template.find_child("AnimationPlayer") as AnimationPlayer).get_animation_list()


## Some movements come in several versions.
func one_of(key: String) -> String:
	return (clip(key) as Array).pick_random()
