class_name Effects
extends Node3D
## Pooled impacts, muzzle blast, bullet marks and blowing dust. Everything is created once at startup.

const MARKS := 48
const WARM := Color(1.0, 0.70, 0.36)

var wind: Wind
var _sand: Array[GPUParticles3D] = []
var _sparks: Array[GPUParticles3D] = []
var _muzzle: GPUParticles3D
var _flash: OmniLight3D  ## one, for the player's own gun
var _flare := 0.0
var _next_sand := 0
var _next_spark := 0
var _marks: Array[MeshInstance3D] = []
var _next_mark := 0
var _air: GPUParticles3D
var _drift: GPUParticles3D
static var _puff: Texture2D


static func puff() -> Texture2D:
	if not _puff:
		_puff = _make_puff()
	return _puff


func _exit_tree() -> void:
	_puff = null


func setup(w: Wind) -> void:
	wind = w
	for i in 6:
		_sand.append(_burst(36, 1.7, 0.7, Color(1.12, 1.1, 1.06, 0.95), Vector2(1.5, 7.0), 24.0, 5.0))
	for i in 4:
		_sparks.append(_burst(14, 0.55, 0.05, Color(3.0, 2.0, 1.0, 1), Vector2(3, 9), 60.0, 9.0))
	_muzzle = _burst(18, 0.9, 0.32, Color(0.95, 0.95, 0.95, 0.24), Vector2(1.5, 7), 16.0, -0.4)
	var hole := QuadMesh.new()
	hole.size = Vector2(0.07, 0.07)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = puff()
	mat.albedo_color = Color(0.05, 0.05, 0.055)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.35
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hole.material = mat
	for i in MARKS:
		var m := MeshInstance3D.new()
		m.mesh = hole
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = Vector3(0, -200, 0)
		add_child(m)
		_marks.append(m)
	_flash = flash_light(Data.player.get_value("muzzle_flash", "reach"))
	add_child(_flash)
	_air = _cloud(70, 5.0, Vector3(26, 3.0, 26), Vector2(0.012, 0.03), 0.6, 0.0)
	_drift = _cloud(34, 6.0, Vector3(70, 0.5, 70), Vector2(6, 15), 0.055, 16.0)


func impact(position: Vector3, normal: Vector3, kind: String, velocity: Vector3) -> void:
	if kind == "steel":
		var s := _sparks[_next_spark]
		_next_spark = (_next_spark + 1) % _sparks.size()
		_fire_burst(s, position, (normal + velocity.normalized().bounce(normal)).normalized())
	var p := _sand[_next_sand]
	_next_sand = (_next_sand + 1) % _sand.size()
	p.scale = Vector3.ONE * (0.4 if kind == "steel" else 1.0)
	_fire_burst(p, position, normal)


func mark(position: Vector3, normal: Vector3, parent: Node3D) -> void:
	var m := _marks[_next_mark]
	_next_mark = (_next_mark + 1) % MARKS
	m.reparent(parent, false)
	var up := Vector3.UP if absf(normal.y) < 0.9 else Vector3.RIGHT
	m.global_transform = Transform3D(Basis.looking_at(-normal, up), position + normal * 0.006)


func muzzle_blast(at: Transform3D, size := 1.0, colour := WARM) -> void:
	_flash.light_color = colour
	_muzzle.scale = Vector3.ONE * size
	_fire_burst(_muzzle, at.origin, -at.basis.z)
	_flash.global_position = at.origin - at.basis.z * 0.35 + Vector3.UP * 0.1
	_flare = maxf(_flare, randf_range(0.8, 1.0) * clampf(size, 0.55, 1.7))


func _fire_burst(p: GPUParticles3D, at: Vector3, dir: Vector3) -> void:
	var up := Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP
	var sc := p.scale
	p.global_transform = Transform3D(Basis(up.cross(dir).normalized(), dir, up.cross(dir).cross(dir).normalized()).orthonormalized(), at)
	p.scale = sc
	p.restart()
	p.emitting = true


## The short warm light of a gun going off.
static func flash_light(reach: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = WARM
	l.omni_range = reach
	l.omni_attenuation = 1.2
	l.light_specular = 0.4
	l.visible = false
	return l


func _process(delta: float) -> void:
	if not wind:
		return
	_flash.visible = _flare > 0.0
	_flash.light_energy = float(Data.player.get_value("muzzle_flash", "light")) * _flare
	_flare = maxf(0.0, _flare - delta * 15.0)
	var cam := get_viewport().get_camera_3d()
	if cam:
		var c := cam.global_position
		_air.global_position = c - wind.velocity * 1.5
		_drift.global_position = Vector3(c.x, Ground.height(c.x, c.z) + 0.6, c.z) - wind.velocity * 3.0
	for p: GPUParticles3D in [_air, _drift]:
		var m: ParticleProcessMaterial = p.process_material
		var share := 1.0 if p == _air else 1.25
		m.gravity = Vector3.ZERO
		m.direction = wind.velocity.normalized()
		m.initial_velocity_min = wind.speed * share * 0.8
		m.initial_velocity_max = wind.speed * share * 1.2


static func _make_puff() -> Texture2D:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.035
	noise.fractal_octaves = 4
	var img := Image.create(128, 128, true, Image.FORMAT_RGBA8)
	for y in 128:
		for x in 128:
			var r := Vector2(x - 63.5, y - 63.5).length() / 63.5
			var a := clampf(smoothstep(1.0, 0.1, r + noise.get_noise_2d(x, y) * 0.45), 0.0, 1.0) * smoothstep(1.0, 0.75, r)
			img.set_pixel(x, y, Color(a, a, a, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func dust_mesh(near: float, opacity := 1.0) -> QuadMesh:
	var q := QuadMesh.new()
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/dust.gdshader")
	mat.set_shader_parameter("puff", puff())
	mat.set_shader_parameter("fade_near", near)
	mat.set_shader_parameter("opacity", opacity)
	q.material = mat
	return q


static func curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.texture_mode = CurveTexture.TEXTURE_MODE_RED
	t.curve = c
	return t


static func fade(color: Color, peak: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.0))
	g.set_color(1, Color(color, 0.0))
	g.add_point(peak, color)
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _burst(amount: int, life: float, size: float, color: Color, speed: Vector2, spread: float, weight: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.94
	p.visibility_aabb = AABB(Vector3.ONE * -6, Vector3.ONE * 12)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = spread
	m.initial_velocity_min = speed.x
	m.initial_velocity_max = speed.y
	m.damping_min = 2.0
	m.damping_max = 4.0
	m.gravity = Vector3(0, -weight, 0)
	m.scale_min = size * 0.6
	m.scale_max = size * 1.6
	m.angle_max = 360.0
	m.scale_curve = curve([Vector2(0, 0.25), Vector2(0.3, 0.8), Vector2(1, 1.6)] if size > 0.1 else [Vector2(0, 1), Vector2(1, 0)])
	m.color_ramp = fade(color, 0.06)
	p.process_material = m
	p.draw_pass_1 = dust_mesh(0.0)
	add_child(p)
	return p


func _cloud(amount: int, life: float, box: Vector3, size: Vector2, alpha: float, near: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.preprocess = life
	p.visibility_aabb = AABB(-box - Vector3.ONE * 45, box * 2 + Vector3.ONE * 90)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = box
	m.spread = 12.0
	m.scale_min = size.x
	m.scale_max = size.y
	m.angle_max = 360.0
	m.scale_curve = curve([Vector2(0, 0.35), Vector2(1, 1.5)])
	m.color_ramp = fade(Color(1, 1, 1, 1), 0.25)
	p.process_material = m
	p.draw_pass_1 = dust_mesh(near, alpha)
	add_child(p)
	return p
