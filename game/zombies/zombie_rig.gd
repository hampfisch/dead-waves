class_name ZombieRig
extends RefCounted
## One zombie model, read once and shared by every zombie that uses it.

const DIR := "res://assets/models/zombies/"
const PART_NAMES := ["torso", "head", "arm_l", "forearm_l", "arm_r", "forearm_r", "leg_l", "shin_l", "leg_r", "shin_r"]

var template: Node3D
var gibs := {}  ## part number -> Mesh
var chunks: Array[Mesh] = []
var zones: Array[Array] = []  ## [part, bone, length, radius]
var material := ShaderMaterial.new()
var cfg := ConfigFile.new()


func _init(model: String) -> void:
	cfg.load(DIR + model + ".cfg")
	template = load(DIR + model + ".glb").instantiate()
	template.scene_file_path = ""  # copy the trimmed template, not the file
	material.shader = load("res://world/shaders/zombie.gdshader")
	var bones: Skeleton3D = template.find_child("Skeleton3D")
	for i in PART_NAMES.size():
		var gib := template.find_child("Gib_" + PART_NAMES[i]) as MeshInstance3D
		if gib:
			gibs[i] = gib.mesh
			gib.free()
		for z: Array in cfg.get_value("zones", PART_NAMES[i]):
			var b := bones.find_bone(z[0])
			assert(b >= 0, "%s has no bone called %s" % [model, z[0]])
			zones.append([i, b, z[1], z[2]])
	for n in template.find_children("Gib_chunk_*"):
		chunks.append((n as MeshInstance3D).mesh)
		n.free()
	var body: MeshInstance3D = bones.get_child(0)
	body.material_override = material
	body.extra_cull_margin = 0.6
	var ap: AnimationPlayer = template.find_child("AnimationPlayer")
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.deterministic = true


func clip(key: String) -> Variant:
	return cfg.get_value("clips", key)
