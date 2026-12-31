class_name ScopeView
extends Control
## The view through the scope: a metal ring with blur outside it, light on the glass, mil reticle, distance and wind.
## Marks are true mils at every zoom. No predicted impact point is ever drawn.

const RADIUS := 0.47  ## share of screen height

var game: Game
var _ring := MeshInstance3D.new()
var _edge := ColorRect.new()
var _reticle := Control.new()
var _query := PhysicsRayQueryParameters3D.new()
var _distance := -1.0
var focus := 200.0  ## smoothed distance looked at, in steps; the sun shadow is sharpest there
var _clock := 0.0
var _drawn_fov := 0.0


func _ready() -> void:
	_edge.set_anchors_preset(Control.PRESET_FULL_RECT)
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.material = ShaderMaterial.new()
	(_edge.material as ShaderMaterial).shader = load("res://ui/scope_blur.gdshader")
	add_child(_edge)
	_reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_reticle.draw.connect(_draw_reticle)
	add_child(_reticle)
	# a mask outside the ring, drawn in 3D first, so pixels that end up blurred cost nothing
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 65:
		var d := Vector3(cos(TAU * i / 64.0), sin(TAU * i / 64.0), 0)
		st.add_vertex(d * (RADIUS + 0.012) * 2.0)
		st.add_vertex(d * 8.0)
	for i in 64:
		for k in [0, 1, 2, 1, 3, 2]:
			st.add_index(i * 2 + k)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://ui/scope_ring.gdshader")
	mat.render_priority = -100
	st.set_material(mat)
	_ring.mesh = st.commit()
	_ring.extra_cull_margin = 16384.0
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_query.collision_mask = 0b11


func setup(g: Game) -> void:
	game = g
	game.add_child(_ring)


func set_active(on: bool) -> void:
	visible = on
	_ring.visible = on
	_clock = 1.0


func _process(delta: float) -> void:
	if not visible:
		return
	var cam := game.player.camera
	_clock += delta
	if _clock > 0.08:
		_clock = 0.0
		_query.from = cam.global_position
		_query.to = cam.global_position - cam.global_basis.z * 1500.0
		var r := cam.get_world_3d().direct_space_state.intersect_ray(_query)
		var z := game.horde.sweep(_query.from, r.position if r else _query.to)
		if z:
			r = z
		_distance = _query.from.distance_to(r.position) if r else -1.0
		var want := clampf(_distance, 60.0, 430.0) if r else focus
		if absf(want - focus) > 30.0:
			focus = snappedf(want, 40.0)
			game.focus_shadows(focus)
	var shift := game.player.view_offset * -6.0 + Vector2(0, game.rifle._push * game.rifle._push * 0.05)
	var glass := _edge.material as ShaderMaterial
	glass.set_shader_parameter("aspect", size.x / size.y)
	glass.set_shader_parameter("shift", shift)
	# sun or moon, as seen from the eye: which side of the glass it lights and how much it glares
	var to_light := game.sun.global_basis.z * cam.global_basis
	glass.set_shader_parameter("sun", Vector2(to_light.x, -to_light.y))
	glass.set_shader_parameter("glare", smoothstep(0.45, 0.98, -to_light.z))
	glass.set_shader_parameter("light", game.day.day)
	glass.set_shader_parameter("light_colour", Vector3(game.sun.light_color.r, game.sun.light_color.g, game.sun.light_color.b))
	_reticle.queue_redraw()


func _draw_reticle() -> void:
	var c := size * 0.5
	var r := size.y * RADIUS
	var fov := game.player.camera.fov
	var mil := size.y * 0.5 / tan(deg_to_rad(fov) * 0.5) * 0.001
	var ink := Color(0.02, 0.02, 0.02, 0.95).lerp(Color(0.95, 0.16, 0.08, 0.80), 1.0 - game.day.day)  # lit red in the dark
	var gap := maxf(mil * 0.25, 3.0)
	var step := 1.0
	if mil < 5.0:
		step = 5.0
	elif mil < 8.0:
		step = 2.0
	elif mil > 14.0:
		step = 0.5
	var reach := minf(r * 0.96, mil * 40.0)
	for d: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
		_reticle.draw_line(c + d * gap, c + d * reach, ink, 1.0, true)
		_reticle.draw_line(c + d * r * 0.72, c + d * r, ink, 4.0, true)
		var side := Vector2(-d.y, d.x)
		var i := 1
		while i * step * mil < r * 0.70:
			var m := i * step
			var big := is_equal_approx(fmod(m, 5.0 if step < 5.0 else 10.0), 0.0)
			var tick := 9.0 if big else (5.5 if is_equal_approx(fmod(m, 1.0), 0.0) else 3.0)
			_reticle.draw_line(c + d * m * mil - side * tick, c + d * m * mil + side * tick, ink, 1.0, true)
			var labelled := big if step >= 1.0 else is_equal_approx(fmod(m, 2.0), 0.0)
			if labelled and d != Vector2.UP:
				var at := c + d * m * mil + (Vector2(13, 4) if d == Vector2.DOWN else Vector2(-4, 24))
				_reticle.draw_string(get_theme_default_font(), at, str(int(m)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, ink)
			i += 1
	_reticle.draw_circle(c, 1.3, Color(0.8, 0.08, 0.04), true, -1.0, true)

	# readouts, low in the picture and clear of the marks
	var font := get_theme_default_font()
	var y := c.y + r * 0.80
	var text := "%d m" % roundi(_distance) if _distance > 0.0 else "--- m"
	_plate(Rect2(c.x - 118, y - 22, 100, 30))
	_reticle.draw_string(font, Vector2(c.x - 112, y), text, HORIZONTAL_ALIGNMENT_CENTER, 88, 24, Color(1, 0.97, 0.9))
	_plate(Rect2(c.x + 18, y - 22, 124, 30))
	_reticle.draw_string(font, Vector2(c.x + 50, y), "%.1f m/s" % game.wind.speed, HORIZONTAL_ALIGNMENT_LEFT, 90, 24, Color(1, 0.97, 0.9))
	var local := game.player.camera.global_basis.inverse() * game.wind.velocity
	var a := Vector2(local.x, local.z).normalized() * 9.0
	var o := Vector2(c.x + 34, y - 7)
	var s := Vector2(-a.y, a.x) * 0.5
	_reticle.draw_line(o - a, o + a * 0.6, Color(1, 0.97, 0.9), 2.0, true)
	_reticle.draw_colored_polygon(PackedVector2Array([o + a * 1.15, o + a * 0.1 + s, o + a * 0.1 - s]), Color(1, 0.97, 0.9))
	_reticle.draw_string(font, Vector2(c.x + r * 0.58, c.y + r * 0.62), "%dx" % roundi(game.rifle.zoom()), HORIZONTAL_ALIGNMENT_LEFT, -1, 20, ink)


func _plate(rect: Rect2) -> void:
	_reticle.draw_rect(rect, Color(0.03, 0.03, 0.03, 0.62))
