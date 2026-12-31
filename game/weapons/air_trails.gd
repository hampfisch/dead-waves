class_name AirTrails
extends MeshInstance3D
## The bent air a bullet leaves behind it: a thin ripple along the way it really flew, gone in a second. No smoke, and
## nothing is ever shown ahead of a bullet.


class Trail:
	var at := PackedVector3Array()
	var born := PackedFloat32Array()  ## when the bullet passed each point, by the trail's own clock
	var tip := Vector3.ZERO
	var clock := 0.0
	var done := false


const MOST := 10
const GAP := 7.0  ## metres between the points kept

var _bullets: Bullets
var _live: Array[Trail] = []
var _strip := ImmediateMesh.new()
var _life := 1.0
var _wide := 0.05
var _pixels := 5.0


func setup(bullets: Bullets) -> void:
	_bullets = bullets
	bullets.trails = self
	_life = Data.player.get_value("air_trail", "seconds")
	_wide = Data.player.get_value("air_trail", "width")
	_pixels = Data.player.get_value("air_trail", "least_pixels")
	mesh = _strip
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	custom_aabb = Gore.EVERYWHERE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/air_trail.gdshader")
	mat.set_shader_parameter("strength", Data.player.get_value("air_trail", "strength"))
	mat.render_priority = -90
	material_override = mat


func begin(from: Vector3) -> Trail:
	if _live.size() >= MOST:
		_live.pop_front()
	var trail := Trail.new()
	trail.at.append(from)
	trail.born.append(0.0)
	trail.tip = from
	_live.append(trail)
	return trail


func follow(trail: Trail, at: Vector3, done: bool) -> void:
	trail.tip = at
	if done or trail.at[-1].distance_squared_to(at) > GAP * GAP:
		trail.at.append(at)
		trail.born.append(trail.clock)
	trail.done = trail.done or done


func clear_all() -> void:
	_live.clear()
	_strip.clear_surfaces()


func _process(delta: float) -> void:
	if _live.is_empty():
		return
	_strip.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var eye := cam.global_position
	var pixel := 2.0 * tan(deg_to_rad(cam.fov) * 0.5) / get_viewport().get_visible_rect().size.y
	var zoom := clampf(0.62 / tan(deg_to_rad(cam.fov) * 0.5), 1.0, 7.0)  # looking through a scope, the first stretch would fill it
	for i in range(_live.size() - 1, -1, -1):
		var t := _live[i]
		t.clock += delta
		var points := t.at
		var born := t.born
		if t.clock - born[born.size() - 1] > _life + 3.0 or (t.done and t.clock - born[born.size() - 1] > _life):
			_live.remove_at(i)
			continue
		var n := points.size() + (0 if t.done else 1)
		if n < 3:
			continue
		_strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in n:
			var tip := k >= points.size()
			var p: Vector3 = t.tip if tip else points[k]
			var age: float = 0.0 if tip else t.clock - born[k]
			var before := points[maxi(mini(k, points.size() - 1) - 1, 0)]
			var after: Vector3 = p if tip else (points[k + 1] if k + 1 < points.size() else (p if t.done else t.tip))
			var along := after - before
			var away := p - eye
			var far := away.length()
			var side := along.cross(away)
			side = side.normalized() if side.length_squared() > 1e-8 else cam.global_basis.x
			var wide := clampf(_wide * (1.0 + 2.2 * age), far * pixel * _pixels, far * pixel * _pixels * 1.8)
			var show := pow(clampf(1.0 - age / _life, 0.0, 1.0), 1.4) * smoothstep(6.0 * zoom, 24.0 * zoom, far)
			for s: float in [-1.0, 1.0]:
				_strip.surface_set_color(Color(1, 1, 1, show))
				_strip.surface_set_uv(Vector2(s, k * GAP))
				_strip.surface_add_vertex(p + side * wide * s)
		_strip.surface_end()
