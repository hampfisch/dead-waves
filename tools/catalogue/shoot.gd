extends Node
const BAKED := "res://assets/models/baked/"
var _dir := ""
var _vp := SubViewport.new()
var _cam := Camera3D.new()


func _ready() -> void:
	_dir = OS.get_cmdline_user_args()[-1]
	DirAccess.make_dir_recursive_absolute(_dir)
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_8X
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)
	var env := Environment.new()
	var sky := Sky.new()
	var look := ProceduralSkyMaterial.new()
	look.sky_top_color = Color(0.42, 0.52, 0.66)
	look.sky_horizon_color = Color(0.92, 0.88, 0.80)
	look.ground_bottom_color = Color(0.50, 0.40, 0.29)
	look.ground_horizon_color = Color(0.85, 0.75, 0.60)
	sky.sky_material = look
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	_cam.environment = env
	_vp.add_child(_cam)
	for l: Array in [[Vector3(-42, 38, 0), 2.2, Color(1, 0.94, 0.84)], [Vector3(-18, -150, 0), 1.0, Color(0.80, 0.88, 1)]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		sun.light_color = l[2]
		sun.shadow_enabled = l[1] > 2.0
		sun.directional_shadow_max_distance = 40.0
		_vp.add_child(sun)
	await _all()
	print("CATALOGUE done")
	get_tree().quit()


func _all() -> void:
	# the guns all share one scale, so their sizes compare honestly: 1200 px = 1.6 m
	for id in BoxGuns.ids():
		await _shoot("gun_" + id, BoxGuns.build(id, 0, false), 90.0, 0.0, Vector2i(1200, 420), 1.6)
		await _shoot("angle_" + id, BoxGuns.build(id, 0, false), 128.0, 14.0, Vector2i(900, 600))
	for kind in ["sedan", "hatch", "suv", "pickup", "van", "bus", "covered_car", "barrel", "tyre", "barrier", "boulder_a", "boulder_b", "boulder_c", "rock", "stone", "cliff", "bush", "branch", "log"]:
		var m := MeshInstance3D.new()
		m.mesh = load(BAKED + kind + "_mesh.res")
		await _shoot(kind, m, 35.0, 16.0, Vector2i(700, 500))
	var crate: Node3D = load(BAKED + "ammo_crate.glb").instantiate()
	await _shoot("ammo_crate", crate, 32.0, 20.0, Vector2i(700, 500))
	var box := Node3D.new()
	var lid: Node3D = load(BAKED + "ammo_crate.glb").instantiate()
	lid.scale = Vector3.ONE * GunBox.SCALE
	box.add_child(lid)
	var gun := BoxGuns.build("mg42", 0, false)
	gun.rotation.y = PI / 2.0
	gun.position = Vector3(-0.2, GunBox.TOP + 0.34, 0)
	box.add_child(gun)
	await _shoot("gun_box", box, 28.0, 16.0, Vector2i(700, 500))
	# the guide itself shows a picture of the building taken in the game: --buildingshots, 02_front
	var house: Node3D = load("res://assets/models/building/building.glb").instantiate()
	for n: MeshInstance3D in house.find_children("*", "MeshInstance3D", true, false):
		if n.name in ["Walls", "Rails"]:
			n.free()
		else:
			n.material_override = Building.material()
	await _shoot("building_alone", house, 32.0, 10.0, Vector2i(700, 500))
	var gate: Node3D = load("res://assets/models/building/barrier.glb").instantiate()
	for n: MeshInstance3D in gate.find_children("*", "MeshInstance3D", true, false):
		n.material_override = Building.material()
	await _shoot("floor_barrier", gate, 65.0, 8.0, Vector2i(700, 500))
	var seller := Turrets.new()
	await _shoot("turret", seller._model(null), 145.0, 12.0, Vector2i(700, 500))
	await _shoot("turret_20mm", seller._model(null, "heavy"), 145.0, 12.0, Vector2i(700, 500))
	await _shoot("turret_minigun", seller._model(null, "mini"), 145.0, 12.0, Vector2i(700, 500))
	seller.free()
	for id in Perks.ids():  # the real machines, without their floating words
		var perks := Perks.new()
		var machine: Node3D = perks._make(id).node
		for l: Node in ([perks_tag(machine)] as Array[Node]) + machine.find_children("*", "Light3D", true, false) + machine.find_children("*", "AudioStreamPlayer3D", true, false):
			l.free()
		perks.remove_child(machine)
		machine.transform = Transform3D.IDENTITY
		await _shoot("perk_" + id, machine, 24.0, 6.0, Vector2i(420, 720))
		perks.free()
	var tank := TankRig.new()
	add_child(tank)  # it builds itself inside the tree
	await get_tree().process_frame
	remove_child(tank)
	await _shoot("tank", tank, 145.0, 10.0, Vector2i(700, 500))
	var lamp: Node3D = load("res://assets/models/lamp/gas_lamp.glb").instantiate()
	await _shoot("gas_lamp", lamp, 30.0, 8.0, Vector2i(700, 500))
	var drop := Node3D.new()
	var small: Node3D = load(BAKED + "ammo_crate.glb").instantiate()
	small.scale = Vector3.ONE * 0.55
	drop.add_child(small)
	var glow := OmniLight3D.new()
	glow.light_color = Drops.GREEN
	glow.light_energy = 2.5
	glow.position = Vector3(0.1, 0.65, 0.35)
	drop.add_child(glow)
	await _shoot("max_ammo", drop, 32.0, 20.0, Vector2i(700, 500))
	var rig := ZombieRig.new("people")
	var grain := NoiseTexture2D.new()
	grain.noise = FastNoiseLite.new()
	grain.seamless = true
	await grain.changed
	for p in rig.people:
		p.material.set_shader_parameter("grain", grain)
	var walks := ["walk_a", "walk_c", "walk_b", "walk_f", "walk_e", "walk_d"]
	for i in rig.people.size():
		await _shoot(rig.people[i].name, _body(rig, rig.people[i], walks[i % 6] + "-loop", 0.15 + 0.13 * (i % 5)), 20.0, 2.0, Vector2i(520, 820), 2.02, 0.94)
	await _shoot("type_shambler", _body(rig, rig.anyone(["Male_Adult_08"]), "walk_c-loop", 0.2), 34.0, 4.0, Vector2i(620, 820), 2.05, 0.94)
	await _shoot("type_crawler", _body(rig, rig.anyone(["Female_Adult_08"]), "crawl-loop", 0.3, true), 40.0, 14.0, Vector2i(820, 620), 1.15, 0.28)
	await _shoot("type_runner", _body(rig, rig.anyone(["Male_Adult_12"]), "run_d-loop", 0.12), 48.0, 4.0, Vector2i(620, 820), 2.05, 0.94)
	for i in rig.people.size():
		var p := rig.people[i]
		await _shoot("face_" + p.name, _body(rig, p, "walk_a-loop", 0.3), 8.0, -4.0, Vector2i(520, 520), 0.46, -1.0)


## The floating price, not the name plate.
func perks_tag(machine: Node3D) -> Node:
	return machine.find_children("*", "Label3D", true, false)[1]


func _body(rig: ZombieRig, person: ZombieRig.Person, clip: String, share: float, crawl := false) -> Node3D:
	var n: Node3D = rig.template.duplicate()
	add_child(n)  # animations only run inside the tree
	var sk: Skeleton3D = n.find_child("Skeleton3D", true, false)
	var body: MeshInstance3D = sk.get_child(0)
	body.mesh = person.mesh
	body.skin = person.skin
	body.material_override = person.material
	for b in person.rest.size():
		sk.set_bone_rest(b, person.rest[b])
		sk.set_bone_pose_position(b, person.rest[b].origin)
	if crawl:  # as Wounds folds the legs away: both shins gone
		body.set_instance_shader_parameter("gone", (1 << 7) | (1 << 9))
	var ap: AnimationPlayer = n.find_child("AnimationPlayer", true, false)
	if not ap.has_animation(clip):
		clip = clip.trim_suffix("-loop")
	ap.play(clip)
	ap.seek(ap.get_animation(clip).length * share, true)
	ap.pause()
	n.set_meta("head", sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head")).origin)
	remove_child(n)
	return n


## wide > 0 fixes how many metres the picture covers (across for guns, upwards for people). middle < 0 looks at the head.
func _shoot(title: String, thing: Node3D, turn: float, down: float, size: Vector2i, wide := 0.0, middle := 0.0) -> void:
	var holder := Node3D.new()
	holder.add_child(thing)
	_vp.add_child(holder)
	_vp.size = size
	var box := AABB()
	var first := true
	for m: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var b := holder.global_transform.affine_inverse() * m.global_transform * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var centre := box.get_center()
	var ratio := float(size.x) / size.y
	_cam.fov = 24.0
	var tall := box.size.length() * 0.96
	if wide > 0.0:
		tall = wide / ratio if middle == 0.0 else wide
		if middle != 0.0:
			centre = Vector3(0, middle, 0) if middle > 0.0 else (thing.get_meta("head") as Vector3) + Vector3(0, 0.07, 0.04)
	elif ratio > 1.0:
		tall = maxf(box.size.y * 1.25 + box.size.z * 0.35, Vector2(box.size.x, box.size.z).length() * 1.04 / ratio)
	var away := tall * 0.5 / tan(deg_to_rad(12.0)) + (0.0 if wide > 0.0 else box.size.length() * 0.22)
	var dir := Vector3(0, 0, 1).rotated(Vector3.RIGHT, -deg_to_rad(down)).rotated(Vector3.UP, deg_to_rad(turn))
	_cam.position = centre + dir * away
	_cam.look_at(centre)
	_cam.near = 0.02
	for i in 5:
		await RenderingServer.frame_post_draw
	_vp.get_texture().get_image().save_webp(_dir.path_join(title + ".webp"), true, 0.86)
	holder.free()
