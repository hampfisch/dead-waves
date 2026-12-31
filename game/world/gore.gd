class_name Gore
extends Node3D
## Blood and flesh. Splashes, drops and bits fly on the graphics chip: they are told once where they start, how fast and
## when they land, and cost nothing more. Stains are laid where the drops really come down, and wait unseen until they do.
## Limbs are moved here. Fixed-size pools: the oldest is reused when full.

const FLAGS := GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_VELOCITY
const EVERYWHERE := AABB(Vector3(-600, -100, -600), Vector3(1200, 400, 1200))
const G := 9.8
enum {SPLAT, SLANT, POOL, WALL}  ## rows of the stain sheet


## Many copies of one mesh, each told its whole flight at once.
class Pool:
	var mm := MultiMesh.new()
	var next := 0
	var node := MultiMeshInstance3D.new()
	var busy_until := 0.0  ## after this nothing in it can be seen, so it is not drawn

	func _init(owner: Node3D, mesh: Mesh, mat: Material, count: int, custom: bool, shadow := false) -> void:
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = custom
		mm.mesh = mesh
		mm.instance_count = count
		var n := node
		n.multimesh = mm
		n.material_override = mat
		n.custom_aabb = EVERYWHERE
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		owner.add_child(n)
		clear()

	func put(t: Transform3D) -> int:
		var i := next
		next = (next + 1) % mm.instance_count
		mm.set_instance_transform(i, t)
		return i

	func clear() -> void:
		for i in mm.instance_count:
			mm.set_instance_transform(i, Transform3D(Vector3.ZERO, Vector3(-1e6, 0, 0), Vector3.ZERO, Vector3(0, -300, 0)))
			if mm.use_custom_data:
				mm.set_instance_custom_data(i, Color(0, 1e9, 0, 0))


var now := 1.0  ## seconds of play, for the shaders; stands still while paused
var _sheets: Pool
var _drops: Pool
var _marks: Pool
var _bits: Array[Pool] = []
var _mist: GPUParticles3D
var _timed: Array[ShaderMaterial] = []
var _parts: Array[Dictionary] = []
var _part_at := 0
var _bleeding: Array[Dictionary] = []
var _leaking: Array[Dictionary] = []
var _soaking: Array[Dictionary] = []
var _budget := 0.0  ## splashes that may still start now; miniguns into a crowd would drown the screen
var _ray := PhysicsRayQueryParameters3D.new()
var _nums := {}
var _eye := Vector3.ZERO


func _v(key: String) -> float:
	return _nums[key]


func setup(rig: ZombieRig) -> void:
	for key in Data.zombies.get_section_keys("gore"):
		_nums[key] = Data.zombies.get_value("gore", key)
	_mist = emitter(110, 0.6, Vector2(0.12, 0.40), 1.5, 4.0, Vector2(0.5, 1.9), 0.05, Color(0.30, 0.018, 0.012) * _v("blood_shade"), 0.4)
	add_child(_mist)
	var flat := QuadMesh.new()
	flat.orientation = PlaneMesh.FACE_Y
	var m := _timer("blood_mark")
	m.set_shader_parameter("sheet", load("res://assets/textures/blood_marks.png"))
	m.set_shader_parameter("dries", _v("dries_seconds"))
	m.render_priority = -50
	_marks = Pool.new(self, flat, m, int(_v("blood_marks")), true)
	m = _timer("blood_sheet")
	m.set_shader_parameter("jet_a", load("res://assets/textures/blood_spray_a.png"))
	m.set_shader_parameter("jet_b", load("res://assets/textures/blood_spray_b.png"))
	m.set_shader_parameter("burst", load("res://assets/textures/blood_burst.png"))
	_sheets = Pool.new(self, QuadMesh.new(), m, int(_v("splashes")), true)
	_drops = Pool.new(self, QuadMesh.new(), _timer("blood_drop"), int(_v("drops")), false)
	m = _timer("flesh_fly")
	m.set_shader_parameter("grain", rig.people[0].material.get_shader_parameter("grain"))
	for mesh in rig.bits:
		_bits.append(Pool.new(self, mesh, m, int(_v("flying_bits")) / rig.bits.size(), false))
	for i in int(_v("flying_parts")):
		var n := MeshInstance3D.new()
		n.mesh = rig.chunks[0]
		n.material_override = rig.people[0].material
		n.visible = false
		add_child(n)
		_parts.append({"node": n, "v": Vector3.ZERO, "spin": Vector3.ZERO, "t": 0.0, "resting": true, "r": 0.06, "drip": 0.0, "wet": 0.0, "long": Vector3.UP})
	clear_all()


func _timer(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://world/shaders/%s.gdshader" % shader)
	m.set_shader_parameter("shade", _v("blood_shade"))
	_timed.append(m)
	return m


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


## Where something thrown comes down: [seconds, place].
func _landing(from: Vector3, v: Vector3) -> Array:
	var p := from
	var t := 0.0
	for i in 2:
		var h := from.y - Ground.below(p.x, p.z, from.y + 0.3)
		t = (v.y + sqrt(maxf(0.0, v.y * v.y + 2.0 * G * h))) / G
		p = from + v * t
	p.y = Ground.below(p.x, p.z, from.y + 0.3)
	return [t, p]


func _drop(from: Vector3, v: Vector3, radius: float, leaves_mark := false) -> void:
	var l := _landing(from, v)
	_drops.busy_until = maxf(_drops.busy_until, now + l[0])
	_drops.put(Transform3D(v, Vector3(now, l[0], radius), Vector3.ZERO, from))
	if leaves_mark:
		var slant := Vector2(v.x, v.z).length() / maxf(absf(v.y - G * l[0]), 0.5)
		mark(l[1], Ground.up(l[1].x, l[1].z, l[1].y + 0.1), v, randf_range(12.0, 24.0) * radius * (1.0 + minf(slant, 1.0)), SLANT if slant > 0.45 else SPLAT, 0.0, l[0])


## A splash of liquid. `amount`: 0.7 a pistol, 1.5 a rifle, 3 and more a cannon.
func spray(at: Vector3, direction: Vector3, amount: float) -> void:
	amount *= _v("splash_" + Settings.preset)
	if at.distance_squared_to(_eye) > 2500.0:
		amount *= 0.6  # small in the picture from 50 m on
	var share := clampf(_budget / 6.0, 0.10, 1.0)
	_budget = maxf(0.0, _budget - amount)
	amount *= share
	var dir := direction.normalized()
	var eye := (_eye - at).normalized()
	for i in clampi(roundi(amount * 1.7), 1, 7):
		var d := (dir + _scatter() * 0.32).normalized()
		_sheet(at + _scatter() * 0.02, d, (0.34 + 0.34 * amount) * randf_range(0.65, 1.3), 0.42 + 0.10 * minf(amount, 4.0), eye)
	for i in int(20 * amount):
		var v := (dir * randf_range(0.35, 1.0) + _scatter() * 0.42) * randf_range(1.5, 5.5 + minf(amount, 4.0))
		_drop(at + _scatter() * 0.03, v, 0.0035 + minf(0.012, -log(maxf(randf(), 0.001)) * 0.0038), i % 4 == 0)
	for i in int(4 * amount):
		_mist.emit_particle(Transform3D(Basis(), at + _scatter() * 0.05), (dir + _scatter() * 0.5) * randf_range(0.5, 3.5), Color.WHITE, Color.WHITE, FLAGS)


func _sheet(at: Vector3, d: Vector3, size: float, life: float, eye: Vector3) -> void:
	var end_on := absf(d.dot(eye)) > 0.72
	_sheets.busy_until = now + 1.5
	var i := _sheets.put(Transform3D(d * size * (1.25 if end_on else 1.0), d * randf_range(0.6, 1.8), Vector3(now, life * randf_range(0.8, 1.25), 1.0 if randf() < 0.5 else -1.0), at))
	_sheets.mm.set_instance_custom_data(i, Color(2.0 if end_on else float(randi() % 2), randf() * TAU, 0, 0))


## Blood thrown on through a body lands on whatever stands behind it.
func splash_behind(at: Vector3, direction: Vector3, size: float, reach := 4.5) -> void:
	_ray.from = at
	_ray.to = at + direction.normalized() * reach
	_ray.collision_mask = 1
	var r := get_world_3d().direct_space_state.intersect_ray(_ray)
	if r.is_empty() or r.collider.name == "GroundBody":
		return
	for i in 1 + int(size):
		var n: Vector3 = r.normal
		var side := n.cross(Vector3.UP).normalized() if absf(n.y) < 0.8 else Vector3.RIGHT
		var p: Vector3 = r.position + side * randfn(0, 0.22 * i) + n.cross(side) * randfn(0, 0.18 * i)
		if absf(n.y) < 0.6:
			mark(p, n, side, size * randf_range(0.7, 1.25), WALL, randf_range(2.0, 4.5), 0.05 + at.distance_to(p) * 0.09)
		else:
			mark(p, n, direction, size * randf_range(0.6, 1.0), SPLAT, 0.0, 0.05)


## `along` is the way it was moving; `late` seconds from now it appears; `grow` seconds it spreads, or runs down a wall.
func mark(at: Vector3, normal: Vector3, along: Vector3, size: float, row: int, grow := 0.0, late := 0.0, strength := 1.0) -> void:
	size *= _v("stain_size")
	var x := (along - normal * along.dot(normal))
	x = x.normalized() if x.length_squared() > 0.0001 else normal.cross(Vector3.FORWARD).normalized()
	var z := x.cross(normal)
	if row == WALL and z.y > 0.0:  # runs go down
		x = -x
		z = -z
	var middle := at + normal * 0.015 + (x * size * 0.3 if row == SLANT else (z * size * 0.26 if row == WALL else Vector3.ZERO))
	var i := _marks.put(Transform3D(x * size, normal, z * size, middle))
	_marks.mm.set_instance_custom_data(i, Color(row * 4 + randi() % 4, now + late, grow, strength))


## Stain on the ground under or behind a hit. `grow` seconds makes a slowly spreading pool.
func stain(at: Vector3, size: float, grow := 0.0, late := 0.0) -> void:
	var p := Vector3(at.x, Ground.below(at.x, at.z, at.y + 0.2), at.z)
	mark(p, Ground.up(at.x, at.z, p.y + 0.1), _scatter(), size * (1.3 if grow > 0.0 else 1.5), POOL if grow > 0.0 else SPLAT, grow, late)


## Small bits of flesh and bone.
func bits(at: Vector3, direction: Vector3, count: int, speed: float, spread := 0.5) -> void:
	for i in count:
		var v := (direction * randf_range(0.3, 1.0) + _scatter() * spread + Vector3.UP * randf_range(0.0, 0.5)) * speed * randf_range(0.5, 1.1)
		var from := at + _scatter() * 0.08
		var l := _landing(from, v)
		_bits[randi() % _bits.size()].put(Transform3D(v, Vector3(now, l[0], randf_range(0.7, 1.7)), _scatter().normalized() * randf_range(4.0, 17.0), from + Vector3.UP * 0.012))
		if i % 2 == 0:
			mark(l[1], Ground.up(l[1].x, l[1].z, l[1].y + 0.1), v, randf_range(0.14, 0.42), SLANT if speed > 4.0 else SPLAT, 0.0, l[0])


func throw(mesh: Mesh, skin: Material, at: Transform3D, velocity: Vector3, tint: Vector3, radius := 0.06, wet := 1.0) -> void:
	var g := _parts[_part_at]
	_part_at = (_part_at + 1) % _parts.size()
	var n: MeshInstance3D = g.node
	n.mesh = mesh
	n.material_override = skin
	n.global_transform = at
	n.set_instance_shader_parameter("tint", tint)
	n.visible = true
	g.v = velocity
	g.spin = _scatter() * randf_range(3.0, 11.0)
	g.t = 0.0
	var box := mesh.get_aabb().size
	g.long = Vector3.RIGHT if box.x >= maxf(box.y, box.z) else (Vector3.UP if box.y >= box.z else Vector3.BACK)
	g.r = radius
	g.wet = wet
	g.drip = 0.0
	g.resting = false


## A fresh stump spurts with the heartbeat, weaker and weaker.
func bleed(skeleton: Skeleton3D, bone: int, seconds: float) -> void:
	if _bleeding.size() < int(_v("spurting_stumps")):
		_bleeding.append({"sk": skeleton, "bone": bone, "t": seconds, "all": seconds, "next": 0.0, "beat": randf()})


## A wounded zombie leaves a trail. `rate`: drops a second.
func leak(z: Zombie, part: int, rate: float) -> void:
	for l in _leaking:
		if l.z == z and l.life == z.life:
			l.rate = minf(l.rate + rate, _v("most_drips"))
			return
	if _leaking.size() >= int(_v("leaking_zombies")):
		_leaking.pop_front()
	_leaking.append({"z": z, "life": z.life, "part": part, "rate": rate, "next": 0.0, "was": z.global_position})


func clear_all() -> void:
	_bleeding.clear()
	_leaking.clear()
	_soaking.clear()
	for p: Pool in [_marks, _sheets, _drops] + _bits:
		p.clear()
	for g in _parts:
		g.node.visible = false
		g.resting = true


func _process(delta: float) -> void:
	now += delta
	var cam := get_viewport().get_camera_3d()
	if cam:
		_eye = cam.global_position
	_budget = minf(_v("splash_store"), _budget + delta * _v("splashes_per_second"))
	for m in _timed:
		m.set_shader_parameter("now", now)
	_sheets.node.visible = now < _sheets.busy_until
	_drops.node.visible = now < _drops.busy_until
	_spurt(delta)
	_drip(delta)
	_soak(delta)
	for g in _parts:
		if not g.resting:
			_move(g, delta)


func _spurt(delta: float) -> void:
	for i in range(_bleeding.size() - 1, -1, -1):
		var b := _bleeding[i]
		b.t -= delta
		b.next -= delta
		b.beat += delta * 1.9
		if b.t <= 0.0:
			_bleeding.remove_at(i)
		elif b.next <= 0.0:
			var bone: Transform3D = b.sk.global_transform * b.sk.get_bone_global_pose(b.bone)
			var out := bone.basis.y.normalized()
			var force: float = pow(0.5 + 0.5 * sin(b.beat * TAU), 2.0) * sqrt(b.t / b.all)
			b.next = lerpf(0.10, 0.022, force)
			for n in 2:
				_drop(bone.origin + out * 0.03 + _scatter() * 0.012, out * lerpf(0.4, 3.6, force) + _scatter() * lerpf(0.25, 0.4, force), randf_range(0.004, 0.012), randf() < 0.22)
			if force > 0.9 and randf() < 0.35:
				_sheet(bone.origin, (out + _scatter() * 0.15).normalized(), randf_range(0.35, 0.6), 0.45, (_eye - bone.origin).normalized())


func _drip(delta: float) -> void:
	for i in range(_leaking.size() - 1, -1, -1):
		var l := _leaking[i]
		var z: Zombie = l.z
		if z.life != l.life or not z.alive():
			_leaking.remove_at(i)
			continue
		l.next -= delta * l.rate
		if l.next > 0.0:
			continue
		l.next = randf_range(0.5, 1.5)
		var at := z.part_position(l.part if z.wounds.has(l.part) else Wounds.TORSO)
		_drop(at + _scatter() * 0.05, _scatter() * 0.35, randf_range(0.004, 0.010), true)
		var gone: Vector3 = z.global_position - l.was
		if z.wounds.crawling and gone.length_squared() > 0.16:  # drags itself through its own blood
			mark(Vector3(z.global_position.x, Ground.below(z.global_position.x, z.global_position.z, z.global_position.y + 0.3), z.global_position.z), Ground.up(at.x, at.z), gone, randf_range(0.7, 1.0), SLANT, 0.0, 0.0, 0.9)
			l.was = z.global_position


## Blood runs down a wounded body for a while.
func soak(z: Zombie) -> void:
	_soaking.append({"z": z, "life": z.life, "t": 0.0, "most": randf_range(0.45, 1.0)})


func _soak(delta: float) -> void:
	for i in range(_soaking.size() - 1, -1, -1):
		var s := _soaking[i]
		s.t += delta
		if s.z.life == s.life:
			s.z.soak(s.most * (1.0 - exp(-s.t * 0.55)))
		if s.z.life != s.life or s.t > 8.0:
			_soaking.remove_at(i)


func _move(g: Dictionary, delta: float) -> void:
	var n: MeshInstance3D = g.node
	g.t += delta
	g.v.y -= G * delta
	n.global_position += g.v * delta
	var turn: Vector3 = g.spin * delta
	if turn.length_squared() > 1e-8:
		n.global_basis = Basis(turn.normalized(), turn.length()) * n.global_basis
	g.drip -= delta
	if g.drip <= 0.0 and g.v.length_squared() > 4.0:  # streams blood as it flies
		g.drip = 0.045
		_drop(n.global_position, g.v * 0.55 + _scatter() * 0.7, randf_range(0.004, 0.012) * g.wet, randf() < 0.3)
	var floor_y: float = Ground.below(n.global_position.x, n.global_position.z, n.global_position.y + 0.1) + g.r
	if n.global_position.y < floor_y:
		n.global_position.y = floor_y
		if g.v.y < -1.6:
			var up := Ground.up(n.global_position.x, n.global_position.z)
			mark(n.global_position - Vector3.UP * g.r, up, g.v, randf_range(0.5, 0.95) * g.wet, SLANT if Vector2(g.v.x, g.v.z).length() > 2.5 else SPLAT)
			for i in 3:
				_drop(n.global_position, Vector3(randfn(g.v.x * 0.3, 1.0), randf_range(0.8, 2.2), randfn(g.v.z * 0.3, 1.0)), randf_range(0.004, 0.010), i == 0)
			g.v = Vector3(g.v.x * 0.45, -g.v.y * 0.22, g.v.z * 0.45)
			g.spin *= 0.4
		else:
			g.v *= exp(-delta * 9.0)
			g.v.y = 0.0
			g.spin *= exp(-delta * 9.0)
			var way: Vector3 = (n.global_basis * g.long).normalized()  # nothing comes to rest standing up
			if absf(way.y) > 0.06:
				var level := Vector3(way.x, 0, way.z) if absf(way.y) < 0.98 else Vector3(1, 0, 0.3)
				n.global_basis = Basis(way.cross(level).normalized(), minf(asin(absf(way.y)), delta * (2.0 + 7.0 * (1.0 - absf(way.y))))) * n.global_basis
			if g.t > 1.0 and g.v.length_squared() < 0.001:
				g.resting = true
				if g.wet > 0.7:
					stain(n.global_position, randf_range(0.35, 0.7) * g.wet, 7.0)


static func _scatter() -> Vector3:
	return Vector3(randfn(0, 0.6), randfn(0, 0.6), randfn(0, 0.6))
