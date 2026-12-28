class_name Bullets
extends Node3D
## Flies every live bullet and sweeps its path each step, so nothing is skipped between frames.

signal hit(info: Dictionary)

const MAX := 64
const MASK := 0b11

var ballistics: Ballistics
var wind: Wind
var horde: Horde
var show_paths := false
var _live: Array[Dictionary] = []
var _query := PhysicsRayQueryParameters3D.new()
var _lines := ImmediateMesh.new()
var _paths: Array[PackedVector3Array] = []


func setup(b: Ballistics, w: Wind) -> void:
	ballistics = b
	wind = w
	_query.collision_mask = MASK
	var mi := MeshInstance3D.new()
	mi.mesh = _lines
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1, 0.15, 0.1)
	mat.no_depth_test = true
	mat.disable_fog = true
	mi.material_override = mat
	mi.extra_cull_margin = 2000.0
	add_child(mi)


func fire(origin: Vector3, look: Basis, damage: float, flight: Ballistics = ballistics, pierce := 1) -> void:
	if _live.size() >= MAX:
		_live.pop_front()
	_live.append({"pos": origin, "vel": flight.launch_velocity(look), "flight": flight, "t": 0.0, "from": origin, "damage": damage, "pierce": pierce, "through": [],
		"path": PackedVector3Array([origin])})


func _physics_process(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(_live.size() - 1, -1, -1):
		if _fly(_live[i], delta, space):
			_keep_path(_live[i].path)
			_live.remove_at(i)


func _fly(b: Dictionary, delta: float, space: PhysicsDirectSpaceState3D) -> bool:
	var flight: Ballistics = b.flight
	var steps := ceili(delta / flight.step)
	var dt := delta / steps
	for s in steps:
		var next := flight.advance(b.pos, b.vel, wind.velocity, dt)
		_query.from = b.pos
		_query.to = next[0]
		var r := space.intersect_ray(_query)
		if horde:
			var z := horde.sweep(b.pos, r.position if r else next[0], b.through)
			if z:
				r = z
		if r:
			b.path.append(r.position)
			r.velocity = b.vel
			r.distance = b.from.distance_to(r.position)
			r.damage = b.damage
			r.time = b.t
			hit.emit(r)
			b.pierce -= 1
			if r.collider is Zombie and b.pierce > 0:
				b.through.append(r.collider)  # goes on from where it came out
				b.pos = r.position
				continue
			return true
		b.pos = next[0]
		b.vel = next[1]
		b.t += dt
		b.path.append(b.pos)
	return b.t > flight.max_time


func clear_all() -> void:
	_live.clear()
	_paths.clear()
	_draw_paths()


func toggle_paths() -> void:
	show_paths = not show_paths
	_draw_paths()


func _keep_path(path: PackedVector3Array) -> void:
	_paths.append(path)
	if _paths.size() > 10:
		_paths.pop_front()
	if show_paths:
		_draw_paths()


func _draw_paths() -> void:
	_lines.clear_surfaces()
	if not show_paths:
		return
	for p in _paths:
		if p.size() < 2:
			continue
		_lines.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
		for v in p:
			_lines.surface_add_vertex(v)
		_lines.surface_end()
