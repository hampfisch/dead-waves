class_name Rays
extends Node3D
## The ray gun's green bolts and what happens where they land. The bolts themselves are ordinary bullets that fly and are
## swept like all the others; this only draws them, lights the way they go and sets off the blast. Pools made at startup.

const GREEN := Color(0.22, 1.0, 0.34)
const BOLTS := 14
const SETS := 5

var _game: Game
var _mesh := MultiMesh.new()
var _halo := MultiMesh.new()
var _lights: Array[OmniLight3D] = []  ## two fly along with the newest bolts
var _flashes: Array[OmniLight3D] = []
var _rings: Array[MeshInstance3D] = []
var _age := PackedFloat32Array()
var _sets: Array[Dictionary] = []
var _next := 0
var _due: Array[Dictionary] = []
var _kill := 0.0
var _hurt := 0.0
var _damage := 0.0
var _throw := 0.0


func setup(game: Game) -> void:
	_game = game
	var numbers := BoxGuns.numbers("ray")
	_kill = numbers.get_value("blast", "kill_radius")
	_hurt = numbers.get_value("blast", "hurt_radius")
	_damage = numbers.get_value("blast", "damage")
	_throw = numbers.get_value("blast", "throw_speed")
	for pair: Array in [[_mesh, 0.030, Color(2.6, 6.0, 3.0), false], [_halo, 0.13, Color(0.10, 0.85, 0.20), true]]:
		var mm: MultiMesh = pair[0]
		var c := CapsuleMesh.new()
		c.radius = pair[1]
		c.height = 1.5 if not pair[3] else 2.1
		c.radial_segments = 10
		c.rings = 3
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = pair[2]
		mat.disable_fog = true
		if pair[3]:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_color.a = 0.30
		c.material = mat
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = c
		mm.instance_count = BOLTS
		mm.visible_instance_count = 0
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.custom_aabb = Gore.EVERYWHERE
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	for i in 2:
		_lights.append(_light(11.0))
	var shell := StandardMaterial3D.new()
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	shell.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.disable_fog = true
	shell.rim_enabled = false
	for i in SETS:
		_flashes.append(_light(17.0))
		_age.append(9.0)
		var ball := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.0
		s.height = 2.0
		s.radial_segments = 24
		s.rings = 12
		s.material = shell.duplicate()
		ball.mesh = s
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.visible = false
		add_child(ball)
		_rings.append(ball)
		_sets.append({
			"fire": game.tank.blast._burst(26, 0.42, 0.95, GREEN, 3.4, Vector2(1.5, 8.0), 95.0, -1.0, 1.0),
			"sparks": game.tank.blast._burst(40, 0.9, 0.075, GREEN, 7.0, Vector2(4.0, 13.0), 80.0, 11.0, 1.0),
			"smoke": game.tank.blast._burst(20, 2.0, 1.2, Color(0.07, 0.11, 0.07), 1.0, Vector2(0.6, 3.5), 60.0, -0.9, 0.6)})


func _light(reach: float) -> OmniLight3D:
	var l := Effects.flash_light(reach)
	l.light_color = GREEN
	add_child(l)
	return l


func clear_all() -> void:
	_due.clear()


## A bolt has landed. Whoever it hit directly has already taken that; this is for everybody near.
func explode(at: Vector3, normal: Vector3, from: Vector3, harmless := false) -> void:
	var i := _next
	_next = (_next + 1) % SETS
	_age[i] = 0.0
	_rings[i].global_position = at
	_flashes[i].global_position = at + normal * 0.6
	for part: String in _sets[i]:
		_game.effects._fire_burst(_sets[i][part], at + normal * 0.15, normal)
	Sfx.play_at("ray_blast", at, 11.0, 0.07)
	if harmless:  # a friend's: their own Mac works out whom it hit
		return
	for z in _game.horde.living():
		var d := z.global_position.distance_to(at - Vector3.UP * clampf(at.y - z.global_position.y, 0.0, 1.7))
		if d < _hurt and _game.horde.open_between(z.global_position, at + normal * 0.3 - Vector3.UP * 0.9):
			var damage := 9999.0 if d < _kill else _damage * Perks.factor("strength") * (1.0 - (d - _kill) / (_hurt - _kill))
			_due.append({"z": z, "life": z.life, "t": d / 60.0, "damage": damage, "d": d, "at": at, "range": from.distance_to(z.global_position)})


func _process(delta: float) -> void:
	if not _game:
		return
	var n := 0
	var ahead := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	for b in _game.bullets._live:
		if not b.ray or n >= BOLTS:
			continue
		var v: Vector3 = b.vel
		var at: Vector3 = b.pos + v * ahead
		var dir := v.normalized()
		var t: float = b.t + ahead
		at += (b.muzzle as Vector3) * maxf(0.0, 1.0 - t / 0.22)  # leaves the gun, not the eye
		var side := dir.cross(Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT).normalized()
		var pose := Transform3D(Basis(side, dir, side.cross(dir)).scaled_local(Vector3(1, clampf(t * 20.0, 0.15, 1.0), 1)), at)
		_mesh.set_instance_transform(n, pose)
		_halo.set_instance_transform(n, pose)
		if n < _lights.size():
			_lights[n].global_position = at
			_lights[n].light_energy = 3.5
		n += 1
	_mesh.visible_instance_count = n
	_halo.visible_instance_count = n
	for i in _lights.size():
		_lights[i].visible = i < n
	for i in SETS:
		_age[i] += delta
		var k := _age[i] / 0.30
		_rings[i].visible = k < 1.0
		_flashes[i].visible = _age[i] < 0.4
		_flashes[i].light_energy = 12.0 * exp(-_age[i] * 11.0)
		if k < 1.0:
			_rings[i].scale = Vector3.ONE * lerpf(0.3, _hurt * 0.62, 1.0 - pow(1.0 - k, 3.0))
			var mat := (_rings[i].mesh as SphereMesh).material as StandardMaterial3D
			mat.albedo_color = Color(GREEN, 0.55 * (1.0 - k) * (1.0 - k))
	for i in range(_due.size() - 1, -1, -1):
		var h := _due[i]
		h.t -= delta
		if h.t > 0.0:
			continue
		_due.remove_at(i)
		var z: Zombie = h.z
		if z.life == h.life and z.alive() and _game.horde.maul(z, h.damage, h.at, h.d, h.range, _hurt, _throw):
			_game.hud.hit_marker(false)
