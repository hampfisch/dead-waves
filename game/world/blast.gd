class_name Blast
extends Node3D
## The tank's muzzle blast, exploding shells and the small 20 mm ones, and what they do to everybody near. Pools made at startup.
## Built after films of real shells landing in a desert: a white flash gone within a tenth of a second and a jet straight up,
## black smoke thrown out low to the sides with fire in its folds, pale dust racing off along the ground, clods in high arcs,
## then a brown cloud that climbs and drifts for many seconds.

const SETS := 3
const SCORCHES := 60
const SMALL := 5
const SOOT := Color(0.022, 0.018, 0.015)

var kills := 0  ## of the last shell
var _game: Game
var _sets: Array[Dictionary] = []
var _next := 0
var _gun: Dictionary
var _lights: Array[OmniLight3D] = []
var _small: Array[Dictionary] = []
var _next_small := 0
var _smoke20: Array[GPUParticles3D] = []
var _next_smoke := 0
var _shock := MeshInstance3D.new()
var _wave := 1.0
var _scorch := MultiMesh.new()
var _scorch_at := 0
var _due: Array[Dictionary] = []
static var _mark: ShaderMaterial


static func mark_material() -> ShaderMaterial:
	if not _mark:
		_mark = ShaderMaterial.new()
		_mark.shader = load("res://world/shaders/ground_mark.gdshader")
		_mark.set_shader_parameter("puff", Effects.puff())
		_mark.render_priority = -55
	return _mark


func _exit_tree() -> void:
	_mark = null


func setup(game: Game) -> void:
	_game = game
	var dust := float(Data.tank.get_value("blast", "dust"))
	var haze := float(Data.tank.get_value("blast", "muzzle_smoke"))
	for i in SETS:
		_sets.append({
			"core": _puffs(12, 0.13, Vector2(1.5, 3.4), Vector2(4, 26), 85.0, {"heat": 11.0, "cooling": 2.6, "young": SOOT, "grow": Vector2(0.55, 1.3)}),
			"jet": _puffs(9, 0.20, Vector2(0.6, 1.3), Vector2(16, 62), 5.0, {"heat": 9.0, "cooling": 4.0, "young": SOOT, "grow": Vector2(0.6, 1.5), "drag": Vector2(60, 90)}),
			"lobes": _thin(dust, 60, 3.6, Vector2(1.7, 4.4), Vector2(9, 27), 180.0, {"heat": 3.4, "cooling": 26.0, "young": SOOT, "old": Color(0.13, 0.105, 0.085), "grow": Vector2(0.45, 1.9), "drag": Vector2(38, 62), "flat": 0.52, "side": true, "rise": 0.9}),
			"skirt": _thin(dust, 90, 6.0, Vector2(2.0, 3.8), Vector2(7, 37), 180.0, {"young": Color(0.56, 0.45, 0.32), "old": Color(0.55, 0.44, 0.31), "grow": Vector2(0.35, 2.3), "drag": Vector2(30, 46), "flat": 0.955, "side": true, "rise": 0.12, "opacity": 0.42}),
			"cloud": _thin(dust, 80, 8.5, Vector2(2.2, 5.6), Vector2(1.0, 11.0), 30.0, {"young": Color(0.16, 0.12, 0.085), "old": Color(0.38, 0.30, 0.21), "grow": Vector2(0.30, 2.1), "drag": Vector2(5, 9), "rise": 0.42, "opacity": 0.9}),
			"dirt": _puffs(40, 1.7, Vector2(1.0, 2.6), Vector2(7, 19), 17.0, {"young": Color(0.10, 0.07, 0.045), "old": Color(0.30, 0.23, 0.155), "grow": Vector2(0.4, 1.7), "drag": Vector2(3, 6), "rise": -11.0}),
			"clods": _clods(110, 2.8, Vector2(0.035, 0.17), Vector2(9, 31), 50.0),
			"specks": _clods(60, 1.6, Vector2(0.03, 0.10), Vector2(24, 60), 78.0)})
	_gun = {
		"fire": _puffs(13, 0.12, Vector2(0.55, 1.25), Vector2(4, 30), 24.0, {"heat": 9.0, "cooling": 2.4, "young": SOOT, "grow": Vector2(0.5, 1.5), "drag": Vector2(60, 110)}),
		"smoke": _thin(haze, 56, 3.6, Vector2(1.2, 3.3), Vector2(4, 24), 17.0, {"heat": 0.8, "cooling": 40.0, "young": Color(0.12, 0.115, 0.11), "old": Color(0.42, 0.39, 0.35), "grow": Vector2(0.4, 2.2), "drag": Vector2(12, 22), "rise": 0.4, "opacity": 0.75}),
		"wreath": _thin(haze, 18, 2.2, Vector2(0.9, 1.7), Vector2(3, 9), 180.0, {"young": Color(0.10, 0.095, 0.09), "old": Color(0.36, 0.34, 0.31), "grow": Vector2(0.4, 2.0), "drag": Vector2(12, 18), "rise": 0.4, "opacity": 0.7}),
		"ring": _thin(haze, 76, 4.2, Vector2(1.6, 3.2), Vector2(3, 20), 180.0, {"young": Color(0.56, 0.45, 0.32), "old": Color(0.55, 0.44, 0.31), "grow": Vector2(0.35, 2.3), "drag": Vector2(13, 22), "flat": 0.95, "side": true, "rise": 0.15, "opacity": 0.38})}
	for i in SMALL:
		_small.append({
			"core": _puffs(6, 0.085, Vector2(0.28, 0.62), Vector2(1, 9), 90.0, {"heat": 13.0, "cooling": 2.0, "young": SOOT, "grow": Vector2(0.6, 1.3)}),
			"puff": _puffs(20, 1.5, Vector2(0.4, 1.3), Vector2(1.5, 7), 90.0, {"heat": 1.2, "cooling": 40.0, "young": Color(0.20, 0.19, 0.18), "old": Color(0.30, 0.28, 0.26), "grow": Vector2(0.4, 2.0), "drag": Vector2(9, 15), "rise": 0.5, "opacity": 0.8}),
			"dust": _puffs(18, 2.2, Vector2(0.55, 1.2), Vector2(2, 9.5), 27.0, {"young": Color(0.62, 0.51, 0.37), "old": Color(0.68, 0.56, 0.41), "grow": Vector2(0.35, 2.0), "drag": Vector2(8, 13), "rise": -0.4, "opacity": 0.8}),
			"specks": _clods(26, 0.9, Vector2(0.015, 0.05), Vector2(5, 17), 60.0),
			"sparks": _game.effects._burst(18, 0.22, 0.045, Color(5.0, 3.4, 1.6), Vector2(14, 38), 85.0, 6.0)})
	for i in 3:
		_smoke20.append(_puffs(14, 1.3, Vector2(0.32, 0.70), Vector2(2, 15), 22.0, {"heat": 1.4, "cooling": 50.0, "young": Color(0.22, 0.21, 0.20), "old": Color(0.36, 0.34, 0.31), "grow": Vector2(0.4, 2.4), "drag": Vector2(11, 18), "rise": 0.5, "opacity": 0.55}))
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	var skin := ShaderMaterial.new()
	skin.shader = load("res://world/shaders/shock.gdshader")
	ball.material = skin
	_shock.mesh = ball
	_shock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shock.visible = false
	add_child(_shock)
	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.72, 0.42)
		l.omni_range = [40.0, 75.0, 16.0][i]
		l.light_energy = 0.0
		l.visible = false
		add_child(l)
		_lights.append(l)
	_scorch.transform_format = MultiMesh.TRANSFORM_3D
	_scorch.use_custom_data = true
	var q := PlaneMesh.new()
	q.size = Vector2.ONE
	q.subdivide_width = 9
	q.subdivide_depth = 9
	q.material = mark_material()
	_scorch.mesh = q
	_scorch.instance_count = SCORCHES
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _scorch
	mm.custom_aabb = Gore.EVERYWHERE
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mm)
	clear_all()


func clear_all() -> void:
	_due.clear()
	for p: GPUParticles3D in find_children("*", "GPUParticles3D", true, false):
		p.restart()
		p.emitting = false
	for i in SCORCHES:
		_scorch.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -300, 0)))


## Billowing smoke that may begin as fire. `how`: heat, cooling, young and old colour, grow (size at first and at last), drag,
## rise (metres per second squared), side (thrown out all round, not along its aim), flat (0 a ball, 1 a disc), opacity.
func _puffs(amount: int, life: float, size: Vector2, speed: Vector2, spread: float, how: Dictionary) -> GPUParticles3D:
	var p := _game.effects._burst(amount, life, 1.0, Color.WHITE, speed, spread, -float(how.get("rise", 0.0)))
	p.reparent(self, false)
	p.visibility_aabb = AABB(Vector3.ONE * -45, Vector3.ONE * 90)
	p.explosiveness = 0.985
	var m: ParticleProcessMaterial = p.process_material
	var drag: Vector2 = how.get("drag", Vector2(2, 4))
	var grow: Vector2 = how.get("grow", Vector2(0.4, 1.6))
	m.damping_min = drag.x
	m.damping_max = drag.y
	m.scale_min = size.x * 1.35
	m.scale_max = size.y * 1.35
	m.lifetime_randomness = 0.3
	m.anim_offset_max = 1.0
	m.scale_curve = Effects.curve([Vector2(0, grow.x), Vector2(0.12, lerpf(grow.x, grow.y, 0.45)), Vector2(1, grow.y)])
	if how.get("side", false):
		m.direction = Vector3.RIGHT
		m.flatness = how.flat
		m.spread = 180.0
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.55, Color(1, 1, 1, 0.85))
	(m.color_ramp as GradientTexture1D).gradient = g
	var q := QuadMesh.new()
	var s := ShaderMaterial.new()
	s.shader = load("res://world/shaders/smoke.gdshader")
	s.set_shader_parameter("lumps", load("res://assets/textures/smoke_lumps.png"))
	for key: String in ["heat", "cooling", "opacity"]:
		if how.has(key):
			s.set_shader_parameter(key, how[key])
	var young: Color = how.young
	var old: Color = how.get("old", young)
	s.set_shader_parameter("young", Vector3(young.r, young.g, young.b))
	s.set_shader_parameter("old", Vector3(old.r, old.g, old.b))
	q.material = s
	p.draw_pass_1 = q
	p.set_meta("rise", float(how.get("rise", 0.0)))
	return p


## The same, but only a `share` of it: fewer puffs, thinner, and sooner gone, so that you can see through.
func _thin(share: float, amount: int, life: float, size: Vector2, speed: Vector2, spread: float, how: Dictionary) -> GPUParticles3D:
	how.opacity = float(how.get("opacity", 1.0)) * lerpf(0.35, 1.0, share)
	var shorter := lerpf(0.4, 1.0, share)
	how.cooling = float(how.get("cooling", 10.0)) * shorter  # the fire in it still burns as long
	return _puffs(maxi(1, roundi(amount * share)), life * shorter, size, speed, spread, how)


## Dark lumps of earth and splinters in high arcs.
func _clods(amount: int, life: float, size: Vector2, speed: Vector2, spread: float) -> GPUParticles3D:
	var p := _burst(amount, life, 0.1, Color(0.075, 0.052, 0.034), 1.0, speed, spread, 9.8, 1.0)
	var m: ParticleProcessMaterial = p.process_material
	m.scale_min = size.x
	m.scale_max = size.y
	m.damping_min = 0.4
	m.damping_max = 2.2
	m.scale_curve = Effects.curve([Vector2(0, 1), Vector2(1, 1)])
	return p


func _burst(amount: int, life: float, size: float, color: Color, glow: float, speed: Vector2, spread: float, weight: float, opacity: float, along_ground := false) -> GPUParticles3D:
	var p := _game.effects._burst(amount, life, size, Color.WHITE, speed, spread, weight)
	p.reparent(self, false)
	p.visibility_aabb = AABB(Vector3.ONE * -45, Vector3.ONE * 90)
	var q := Effects.dust_mesh(0.0, opacity)
	# brighter than white, so the glow catches it
	(q.material as ShaderMaterial).set_shader_parameter("tint", Vector3(color.r, color.g, color.b) * glow)
	p.draw_pass_1 = q
	var m: ParticleProcessMaterial = p.process_material
	m.lifetime_randomness = 0.35
	# thick at first, then slowly thinning out
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.set_color(1, Color(1, 1, 1, 0.0))
	g.add_point(0.03, Color.WHITE)
	g.add_point(0.45, Color(1, 1, 1, 0.8))
	(m.color_ramp as GradientTexture1D).gradient = g
	if along_ground:
		m.direction = Vector3.RIGHT
		m.spread = 180.0
		m.flatness = 0.93
		m.damping_min = 5.0
		m.damping_max = 9.0
	return p


func _go(p: GPUParticles3D, at: Vector3, dir: Vector3) -> void:
	if p.has_meta("rise"):  # the wind takes it along
		var smoke: ShaderMaterial = (p.draw_pass_1 as QuadMesh).material
		smoke.set_shader_parameter("ground", Vector3(at.x, Ground.below(at.x, at.z, at.y + 0.5), at.z))
		smoke.set_shader_parameter("ground_up", Ground.up(at.x, at.z))
		var w := _game.wind.velocity * 0.16
		(p.process_material as ParticleProcessMaterial).gravity = Vector3(w.x, p.get_meta("rise"), w.z)
	_game.effects._fire_burst(p, at, dir)


func _flash(i: int, at: Vector3, energy: float) -> void:
	_lights[i].global_position = at
	_lights[i].light_energy = energy
	_lights[i].visible = true


func muzzle(at: Vector3, dir: Vector3) -> void:
	_go(_gun.fire, at + dir * 1.5, dir)  # the powder burns a little way in front of the gun
	_go(_gun.smoke, at + dir * 0.4, dir)
	_go(_gun.wreath, at + dir * 0.2, dir)
	var under := at + dir * 1.5
	under.y = Ground.below(under.x, under.z, at.y) + 0.3
	_go(_gun.ring, under, Ground.normal(under.x, under.z))
	_flash(0, at + dir * 1.8, 16.0)


## A shell went off. `from` is where it was fired.
func explode(at: Vector3, normal: Vector3, from: Vector3, harmless := false) -> void:
	var s := _sets[_next]
	_next = (_next + 1) % SETS
	var ground := Vector3(at.x, Ground.below(at.x, at.z, at.y), at.z)
	var low := at.y - ground.y < 2.5
	_go(s.core, at + normal * 0.5, normal)
	_go(s.jet, at + normal * 0.4, Vector3.UP if low else normal)
	_go(s.lobes, at + normal * 0.7, Vector3.UP)
	_go(s.cloud, at + normal * 0.5, Vector3.UP)
	_shock.global_position = at
	_wave = 0.0
	if low:
		var up := Ground.up(at.x, at.z)
		_go(s.dirt, ground, up)
		_go(s.clods, ground, up)
		_go(s.specks, ground, up)
		_go(s.skirt, ground + up * 0.45, up)
		for i in 14:  # splinters strike the ground all round
			var a := randf() * TAU
			var p := at + Vector3(cos(a), 0, sin(a)) * randf_range(3.5, 13.0)
			p.y = Ground.below(p.x, p.z, at.y + 0.5)
			_game.horde._dust.emit_particle(Transform3D(Basis(), p + Vector3.UP * 0.1), Vector3(cos(a) * 1.5, randf_range(1.5, 4.0), sin(a) * 1.5), Color.WHITE, Color.WHITE, Gore.FLAGS)
		_burn(ground, up, randf_range(6.0, 7.5))
	_flash(1, at + Vector3.UP * 1.5, 40.0)
	Sfx.play_at("tank_blast", at, 16.0, 0.05)
	var gap := at.distance_to(_game.player.camera.global_position)
	_game.tank.rock(clampf(14.0 / maxf(gap, 1.0), 0.0, 0.8))
	if harmless:  # a friend's shell: their own Mac works out whom it hit
		return
	kills = 0
	# the shock wave travels, so the farther ones fall a moment later; that also spreads the work over frames
	var rules := _game.tank.drive
	for z in _game.horde.living():
		var d := z.flat().distance_to(Vector2(at.x, at.z))
		if absf(z.global_position.y - at.y) > (2.6 if _game.buildings.at(at.x, at.z) else 7.0):  # floors stop the blast
			continue
		var damage := rules.blast_damage(d)
		if damage > 0.0:
			_due.append({"z": z, "life": z.life, "t": d / 90.0, "damage": damage, "d": d, "at": at, "range": from.distance_to(z.global_position)})
	_due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.d > b.d)


## How the ground bends under a mark: three numbers with which ground_mark.gdshader lays the patch over a dune.
func _lie(b: Basis, at: Vector3, size: float) -> Color:
	var r := size * 0.42
	var rise := func(d: Vector3) -> float:
		var p := at + d * r
		return (Ground.below(p.x, p.z, at.y + 0.5) - p.y) * b.y.y
	var xx: float = (rise.call(b.x) + rise.call(-b.x)) * 0.5
	var zz: float = (rise.call(b.z) + rise.call(-b.z)) * 0.5
	var xz: float = ((rise.call((b.x + b.z) * 0.707) + rise.call(-(b.x + b.z) * 0.707)) - (rise.call((b.x - b.z) * 0.707) + rise.call((b.z - b.x) * 0.707))) * 0.5
	var k := 1.0 / (0.42 * 0.42 * size)
	return Color(1.0 + xx * k, -1.0, zz * k, xz * k)


func _burn(ground: Vector3, up: Vector3, size: float) -> void:
	var b := Basis(up.cross(Vector3.FORWARD).normalized(), up, Vector3.ZERO)
	b.z = b.x.cross(b.y)
	b = b.rotated(up, randf() * TAU)
	_scorch.set_instance_custom_data(_scorch_at, _lie(b, ground, size))
	_scorch.set_instance_transform(_scorch_at, Transform3D(b.scaled_local(Vector3.ONE * size), ground + up * 0.025))
	_scorch_at = (_scorch_at + 1) % SCORCHES


## A 20 mm shell: a hard white crack of light, sparks, a fist of grey smoke, and a spurt of sand when it hits the ground.
func small(at: Vector3, normal: Vector3, on_ground: bool) -> void:
	var s := _small[_next_small]
	_next_small = (_next_small + 1) % SMALL
	_go(s.core, at + normal * 0.1, normal)
	_go(s.puff, at + normal * 0.15, normal)
	_go(s.sparks, at + normal * 0.1, normal)
	if on_ground:
		_go(s.dust, at, normal)
		_go(s.specks, at, normal)
		if normal.y > 0.6:
			_burn(at, normal, randf_range(0.8, 1.2))
	_flash(2, at + normal * 0.4, 12.0)


## Smoke at the muzzle of the 20 mm.
func muzzle_20mm(at: Vector3, dir: Vector3) -> void:
	_go(_smoke20[_next_smoke], at, dir)
	_next_smoke = (_next_smoke + 1) % _smoke20.size()


func _process(delta: float) -> void:
	_shock.visible = _wave < 0.12
	if _shock.visible:  # faster than sound at first
		_wave += delta
		_shock.scale = Vector3.ONE * (1.5 + 330.0 * minf(_wave, 0.12) * 0.55)
		((_shock.mesh as SphereMesh).material as ShaderMaterial).set_shader_parameter("strength", 0.55 * maxf(0.0, 1.0 - _wave / 0.12))
	for l in _lights:
		if l.visible:
			l.light_energy *= exp(-delta * 22.0)
			l.visible = l.light_energy > 0.05
	var done := 0
	for i in range(_due.size() - 1, -1, -1):
		var h := _due[i]
		h.t -= delta
		if h.t > 0.0 or done >= 4:
			continue
		_due.remove_at(i)
		var z: Zombie = h.z
		if z.life != h.life or not z.alive():
			continue
		done += 1
		if _game.horde.maul(z, h.damage, h.at, h.d, h.range):
			kills += 1
			if kills == 1:
				_game.hud.hit_marker(false)
