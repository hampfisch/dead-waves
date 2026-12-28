class_name Gore
extends Node3D
## Blood, stains and flying body parts. Fixed-size pools: the oldest is reused when full.

var _drops: GPUParticles3D
var _mist: GPUParticles3D
var _marks := MultiMesh.new()
var _mark_at := 0
var _growing: Array[Dictionary] = []
var _parts: Array[Dictionary] = []
var _part_at := 0
var _bleeding: Array[Dictionary] = []
const FLAGS := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY
const EVERYWHERE := AABB(Vector3(-600, -100, -600), Vector3(1200, 400, 1200))


func setup(rig: ZombieRig) -> void:
	_drops = emitter(420, 0.9, Vector2(0.018, 0.055), 11.0, 0.0, Vector2(1.0, 0.7), 0.05, Color(0.30, 0.02, 0.015))
	_mist = emitter(110, 0.55, Vector2(0.14, 0.42), 1.5, 4.0, Vector2(0.5, 1.7), 0.05, Color(0.38, 0.035, 0.025), 0.6)
	add_child(_drops)
	add_child(_mist)
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.use_custom_data = true
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/blood_mark.gdshader")
	mat.set_shader_parameter("puff", Effects.puff())
	mat.render_priority = -50
	q.material = mat
	_marks.mesh = q
	_marks.instance_count = Data.zombies.get_value("gore", "blood_marks")
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _marks
	mm.custom_aabb = EVERYWHERE
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm)
	for i in int(Data.zombies.get_value("gore", "flying_parts")):
		var m := MeshInstance3D.new()
		m.mesh = rig.chunks[0]
		m.material_override = rig.material
		m.visible = false
		add_child(m)
		_parts.append({"node": m, "v": Vector3.ZERO, "spin": Vector3.ZERO, "t": 0.0, "resting": true, "r": 0.06})
	clear_all()


## An emitter fed by hand with emit_particle, so any number of sources share one draw call.
static func emitter(amount: int, life: float, size: Vector2, weight: float, damping: float, growth: Vector2, peak: float, tint: Color, opacity := 1.0) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.custom_aabb = EVERYWHERE
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.gravity = Vector3(0, -weight, 0)
	m.damping_min = damping
	m.damping_max = damping
	m.scale_min = size.x
	m.scale_max = size.y
	m.angle_max = 360.0
	m.lifetime_randomness = 0.3
	m.scale_curve = Effects.curve([Vector2(0, growth.x), Vector2(1, growth.y)])
	m.color_ramp = Effects.fade(Color.WHITE, peak)
	p.process_material = m
	p.draw_pass_1 = Effects.dust_mesh(0.0, opacity)
	((p.draw_pass_1 as QuadMesh).material as ShaderMaterial).set_shader_parameter("tint", tint)
	return p


func spray(at: Vector3, direction: Vector3, amount: float) -> void:
	for i in int(22 * amount):
		var v := (direction * randf_range(0.4, 1.0) + _scatter() * 0.45) * randf_range(1.5, 6.5)
		_drops.emit_particle(Transform3D(Basis(), at + _scatter() * 0.04), v, Color.WHITE, Color.WHITE, FLAGS)
	for i in int(6 * amount):
		_mist.emit_particle(Transform3D(Basis(), at + _scatter() * 0.05), (direction + _scatter() * 0.5) * randf_range(0.5, 3.5), Color.WHITE, Color.WHITE, FLAGS)


## Stain on the sand under or behind a hit. `grow` seconds makes a slowly spreading pool.
func stain(at: Vector3, size: float, grow := 0.0) -> void:
	var up := Ground.normal(at.x, at.z)
	var b := Basis(up.cross(Vector3.FORWARD).normalized(), up, Vector3.ZERO)
	b.z = b.x.cross(b.y)
	b = b.rotated(up, randf() * TAU)
	var p := Vector3(at.x, Ground.height(at.x, at.z) + 0.015, at.z)
	var i := _mark_at
	_mark_at = (_mark_at + 1) % _marks.instance_count
	for g in _growing.duplicate():
		if g.i == i:
			_growing.erase(g)
	_marks.set_instance_custom_data(i, Color(1, 0, 0, 0))
	_marks.set_instance_transform(i, Transform3D(b.scaled_local(Vector3.ONE * (size if grow <= 0.0 else 0.05)), p))
	if grow > 0.0:
		_growing.append({"i": i, "b": b, "p": p, "size": size, "t": 0.0, "time": grow})


func throw(mesh: Mesh, at: Transform3D, velocity: Vector3, tint: Vector3, radius := 0.06) -> void:
	var g := _parts[_part_at]
	_part_at = (_part_at + 1) % _parts.size()
	var n: MeshInstance3D = g.node
	n.mesh = mesh
	n.global_transform = at
	n.set_instance_shader_parameter("tint", tint)
	n.visible = true
	g.v = velocity
	g.spin = _scatter() * randf_range(3.0, 11.0)
	g.t = 0.0
	g.r = radius
	g.resting = false


## A fresh stump keeps spurting for a moment.
func bleed(skeleton: Skeleton3D, bone: int, seconds: float) -> void:
	_bleeding.append({"sk": skeleton, "bone": bone, "t": seconds, "next": 0.0})


func clear_all() -> void:
	_growing.clear()
	_bleeding.clear()
	for i in _marks.instance_count:
		_marks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -300, 0)))
	for g in _parts:
		g.node.visible = false
		g.resting = true


func _process(delta: float) -> void:
	for i in range(_growing.size() - 1, -1, -1):
		var g := _growing[i]
		g.t += delta
		var k := clampf(g.t / g.time, 0.0, 1.0)
		_marks.set_instance_transform(g.i, Transform3D((g.b as Basis).scaled_local(Vector3.ONE * g.size * sqrt(maxf(k, 0.002))), g.p))
		if k >= 1.0:
			_growing.remove_at(i)
	for i in range(_bleeding.size() - 1, -1, -1):
		var b := _bleeding[i]
		b.t -= delta
		b.next -= delta
		if b.t <= 0.0:
			_bleeding.remove_at(i)
		elif b.next <= 0.0:
			b.next = 0.05
			var bone: Transform3D = b.sk.global_transform * b.sk.get_bone_global_pose(b.bone)
			_drops.emit_particle(Transform3D(Basis(), bone.origin), bone.basis.y.normalized() * randf_range(0.8, 2.4) + _scatter() * 0.4,
				Color.WHITE, Color.WHITE, FLAGS)
	for g in _parts:
		if g.resting:
			continue
		var n: MeshInstance3D = g.node
		g.t += delta
		g.v.y -= 9.8 * delta
		n.global_position += g.v * delta
		var turn: Vector3 = g.spin * delta
		if turn.length_squared() > 1e-8:
			n.global_basis = Basis(turn.normalized(), turn.length()) * n.global_basis
		var floor_y: float = Ground.height(n.global_position.x, n.global_position.z) + g.r
		if n.global_position.y < floor_y:
			n.global_position.y = floor_y
			if g.v.y < -1.6:
				stain(n.global_position, randf_range(0.25, 0.5))
				g.v = Vector3(g.v.x * 0.45, -g.v.y * 0.22, g.v.z * 0.45)
				g.spin *= 0.4
			else:
				g.v *= exp(-delta * 9.0)
				g.v.y = 0.0
				g.spin *= exp(-delta * 9.0)
				g.resting = g.t > 1.0 and g.v.length_squared() < 0.001


static func _scatter() -> Vector3:
	return Vector3(randfn(0, 0.6), randfn(0, 0.6), randfn(0, 0.6))
