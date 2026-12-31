class_name Tank
extends Node3D
## The Sherman the player can climb into. Drives over the real shape of the ground, crushes cars and zombies,
## turns its turret at its own pace and fires shells that take time to load. It starts with 20; only max ammo brings more.

const HALF := Vector2(1.36, 2.98)  ## footprint: half width, half length
const CRUSHABLE := {"sedan": 0.34, "hatch": 0.34, "suv": 0.30, "pickup": 0.30, "van": 0.26, "covered_car": 0.34, "barrel": 0.14, "barrier": 0.30, "log": 0.45}
const MARKS := 420
const EMPTY := "Out of shells. Only Max Ammo refills the tank"


## One thing on the map that can be flattened.
class Junk:
	var mesh: MultiMesh
	var index: int
	var whole: Transform3D
	var at: Vector3  ## where it stands on the map
	var shape: CollisionShape3D
	var left: float  ## share of its height once flat
	var flat := 0.0
	var radius: float
	var number: int  ## the same on every Mac


var drive := TankDrive.new(Data.tank)
var rig := TankRig.new()
var blast := Blast.new()
var body := AnimatableBody3D.new()
var manned := false  ## this Mac's player sits inside
var taken := 0:  ## the friend who does, 0 for nobody. Their Mac moves it then, this one follows
	set(id):
		if id and id != taken:
			hear(pack())  # until their first news it stays where it stands
		taken = id
var falling_in := false  ## a zombie is dropping through the hatch
var sighting := false
var home := Transform3D()
var gun_yaw := 0.0  ## relative to the hull, radians
var gun_pitch := 0.0
var aim_point := Vector3.ZERO
var off_target := 0.0  ## radians between where the player looks and where the gun points
var pedals := Vector2.ZERO  ## set by automated tests: throttle, steer
var crushed := 0  ## cars, for the tests
var flight := Ballistics.new(Data.tank)
var _game: Game
var _yaw := 0.0
var _at := Vector2.ZERO
var _height := 0.0
var _height_v := 0.0
var _tilt := Vector2.ZERO  ## pitch, roll
var _tilt_v := Vector2.ZERO
var _turret_v := Vector2.ZERO
var _recoil := 0.0
var _hatch := 1.0
var prised := 0.0  ## how far a zombie has pulled the lids open
var boarders: Array[Zombie] = []  ## on top of the tank, on their way in
var _blend := 0.0  ## camera: 0 the player's own eyes, 1 the tank's view
var _shake := 0.0
var _road := 0.0
var _query := PhysicsShapeQueryParameters3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _junk := {}  ## CollisionShape3D -> Junk
var _folding: Array[Junk] = []
var _flat: Array[Junk] = []
var _marks := MultiMesh.new()
var _mark_at := 0
var _mark_run := [0.0, 0.0]
var _dust: GPUParticles3D
var _smoke: GPUParticles3D
var _dust_due := 0.0
var _smoke_due := 0.0
var _label := Label3D.new()
var _engine: AudioStreamPlayer
var _roar: AudioStreamPlayer
var _clatter: AudioStreamPlayer
var _whine: AudioStreamPlayer
var _revs := 0.0
var _shown_keys := false
var _cue := 99.0
var _far_engine: AudioStreamPlayer3D  ## heard from outside, when a friend drives
var _far_tracks: AudioStreamPlayer3D
var _news := {"at": Vector2.ZERO, "yaw": 0.0, "speed": 0.0, "turn": 0.0, "gun": Vector2.ZERO, "t": 0.0}


func _v(section: String, key: String) -> float:
	return Data.tank.get_value(section, key)


func setup(game: Game) -> void:
	_game = game
	add_child(rig)
	body.name = "MetalBody"
	body.sync_to_physics = false
	body.collision_layer = 1
	body.collision_mask = 0
	for part: Array in [[Vector3(2.62, 1.5, 5.6), Vector3(0, 1.22, 0.1)], [Vector3(1.8, 0.66, 2.1), Vector3(0, 2.32, 0.15)]]:
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		(cs.shape as BoxShape3D).size = part[0]
		cs.position = part[1]
		body.add_child(cs)
	add_child(body)
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 1.1, 5.7)
	_query.shape = box
	_query.collision_mask = 1
	_query.exclude = [body.get_rid(), game.get_node("Desert/GroundBody").get_rid(), game.player.get_rid()]
	_ray.collision_mask = 1
	_ray.exclude = [body.get_rid()]
	var shade := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	quad.size = Vector2(4.3, 7.4)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/contact.gdshader")
	mat.render_priority = -60
	quad.material = mat
	shade.mesh = quad
	shade.position.y = 0.17
	shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shade)
	_label.text = "Sherman tank   " + Controls.key("interact")
	_label.position = Vector3(0, 3.55, 0)
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.pixel_size = 0.0022
	_label.font_size = 72
	_label.outline_size = 28
	_label.outline_modulate = Color(0, 0, 0, 0.75)
	_label.modulate = Color(1.0, 0.98, 0.92)
	add_child(_label)
	game.add_child(blast)
	blast.setup(game)
	_make_marks()
	_dust = Gore.emitter(300, 3.4, Vector2(1.2, 2.8), -0.05, 0.6, Vector2(0.35, 1.9), 0.08, Color(0.93, 0.80, 0.63), 0.55)
	_smoke = Gore.emitter(90, 1.9, Vector2(0.45, 0.9), -0.7, 0.8, Vector2(0.4, 2.0), 0.08, Color(0.16, 0.15, 0.14), 0.35)
	game.add_child(_dust)
	game.add_child(_smoke)
	_engine = Sfx.make_loop("tank_idle")
	_roar = Sfx.make_loop("tank_run")
	_clatter = Sfx.make_loop("tank_track")
	_whine = Sfx.make_loop("tank_turret")
	_far_engine = Sfx.make_loop_3d("tank_run")
	_far_tracks = Sfx.make_loop_3d("tank_track")
	for loop: AudioStreamPlayer3D in [_far_engine, _far_tracks]:
		loop.unit_size = 9.0
		loop.max_distance = 260.0
		add_child(loop)
	_find_junk()


## Beside the building, looking at the highway.
func park() -> void:
	var p: Array = _game.building.plan.tank
	var at := _game.building.to_global(Vector3(p[0], 0, p[1]))
	home = Transform3D(Basis(Vector3.UP, _game.building.rotation.y + float(p[2])), Vector3(at.x, 0, at.z))
	reset()


func reset() -> void:
	if manned:
		_game.player.board(null)
	manned = false
	taken = 0
	prised = 0.0
	falling_in = false
	sighting = false
	drive = TankDrive.new(Data.tank)
	pedals = Vector2.ZERO
	_at = Vector2(home.origin.x, home.origin.z)
	_yaw = home.basis.get_euler().y
	gun_yaw = 0.0
	gun_pitch = 0.0
	_turret_v = Vector2.ZERO
	_recoil = 0.0
	_hatch = 1.0
	_blend = 0.0
	_shake = 0.0
	_cue = 99.0
	_height_v = 0.0
	_tilt_v = Vector2.ZERO
	rig.rolled = [0.0, 0.0]
	_mark_run = [0.0, 0.0]
	for j in _folding + _flat:
		j.flat = 0.0
		j.mesh.set_instance_transform(j.index, j.whole)
		j.shape.disabled = false
	_folding.clear()
	_flat.clear()
	for i in MARKS:
		_marks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), Vector3(0, -300, 0)))
	blast.clear_all()
	_game._far_view(false)
	var fit := _fit()
	_height = fit[0]
	_tilt = Vector2(fit[1], fit[2])
	_place(1.0)
	for loop: AudioStreamPlayer in [_engine, _roar, _clatter, _whine]:
		loop.stop()
	_far_engine.stop()
	_far_tracks.stop()


func flat() -> Vector2:
	return _at


# ---------------------------------------------------------------- getting in and out

## The E key. Returns false when there is nothing to do here.
func use() -> bool:
	if manned:
		_leave()
		return true
	if _game.player.health.is_dead() or not in_reach():
		return false
	if taken:
		_game.hud.announce("%s is in the tank" % (Coop.friends[taken] as Friend).title if taken in Coop.friends else "The tank is taken")
	elif Coop.is_guest():
		Coop.things.ask_tank()
	else:
		_enter()
		Coop.things.tell_crew()
	return true


func occupied() -> bool:
	return manned or taken != 0


## Whether this one sits inside.
func rides(h: Human) -> bool:
	return manned and h.peer == 0 or taken != 0 and h.peer == taken


func in_reach() -> bool:
	var p := _game.player.global_position
	return nearest(p).distance_to(Vector3(p.x, 0, p.z)) < _v("place", "reach") and absf(p.y - global_position.y) < 3.0


func _enter() -> void:
	manned = true
	var p := _game.player
	var ahead := -(global_basis * Basis(Vector3.UP, gun_yaw)).z
	p.board(self)
	p.yaw = atan2(-ahead.x, -ahead.z)
	p.pitch = -0.12
	Sfx.play("tank_hatch", -3.0)
	Sfx.play("tank_start", -4.0)
	if not _shown_keys:
		_shown_keys = true
		_game.hud.announce("WASD drive    Right mouse: gun sight    E: climb out")
	_revs = 0.0
	for loop: AudioStreamPlayer in [_engine, _roar, _clatter, _whine]:
		loop.volume_db = -60.0
		loop.play()


func _leave() -> void:
	manned = false
	_look_through(false)
	var p := _game.player
	var best := Vector3.INF
	var best_room := -1.0
	for spot: Vector2 in [Vector2(-2.1, 0.3), Vector2(2.1, 0.3), Vector2(-2.1, -1.8), Vector2(2.1, -1.8), Vector2(-2.1, 2.2), Vector2(2.1, 2.2), Vector2(0, 3.9), Vector2(0, -3.9)]:
		var q := _at + _flat_turn(spot)
		var at := Vector3(q.x, Ground.height(q.x, q.y) + 0.1, q.y)
		_ray.from = global_position + Vector3.UP * 1.6
		_ray.to = at + Vector3.UP * 0.9
		var free := get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()
		var room := 6.0
		for z in _game.horde.living():
			room = minf(room, z.flat().distance_to(q))
		room += 0.0 if free else -20.0
		if room > best_room or best == Vector3.INF:
			best_room = room
			best = at
	var facing := p.yaw
	var gaze := p.pitch
	p.board(null)
	p.place(best, facing)
	p.pitch = gaze
	Sfx.play("tank_hatch", -3.0)
	Coop.things.tell_out()


# ---------------------------------------------------------------- driving

func _unhandled_input(event: InputEvent) -> void:
	if not manned or not _game.playing:
		return
	if event.is_action_pressed("fire"):
		fire()


func _process(delta: float) -> void:
	if not _game or home == Transform3D():
		return
	delta = minf(delta, 0.05)
	var working := manned and _game.playing
	var throttle := 0.0
	var steer := 0.0
	var brake := not occupied()
	if working:
		throttle = clampf(Input.get_axis("move_back", "move_forward") + pedals.x, -1.0, 1.0)
		steer = clampf(Input.get_axis("move_right", "move_left") + pedals.y, -1.0, 1.0)
		brake = Input.is_action_pressed("jump")
	var ahead := -Basis(Vector3.UP, _yaw).z
	_mind_boarders()
	var climb := (Ground.height(_at.x + ahead.x * 2.5, _at.y + ahead.z * 2.5) - Ground.height(_at.x - ahead.x * 2.5, _at.y - ahead.z * 2.5)) / 5.0
	_road = lerpf(_road, 1.0 if _game._road_distance(Vector3(_at.x, 0, _at.y)) < 4.0 else 0.0, 1.0 - exp(-delta * 6.0)) if occupied() or drive.speed != 0.0 else _road
	if taken:
		_follow(delta)
	else:
		drive.advance(delta, throttle, steer, brake, climb, _road > 0.5)
		if drive.speed != 0.0 or drive.turn != 0.0:
			_move(delta)
	rig.rolled[0] += drive.left_track() * delta
	rig.rolled[1] += drive.right_track() * delta
	_fold(delta)
	_ride(delta)
	_work_gun(delta, working)
	_leave_marks()
	_blow_dust(delta, throttle)
	_sound(delta, throttle, steer)
	_sound_outside(delta)
	_hatch = prised if prised > 0.0 else move_toward(_hatch, 0.0 if occupied() else 1.0, delta / 0.7)
	rig.open_hatch(prised if prised > 0.0 else smoothstep(0.0, 1.0, _hatch))
	_label.visible = not occupied() and _game.playing and global_position.distance_to(_game.player.global_position) < 14.0
	if manned:
		_game.player.ride_to(Vector3(_at.x, global_position.y, _at.y))
	_look(delta)


# ---------------------------------------------------------------- a friend at the wheel

## Where it is and what it does, for the others.
func pack() -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_float(_at.x)
	b.put_float(_at.y)
	for v in [_yaw, drive.speed, drive.turn, gun_yaw, gun_pitch, drive.reload]:
		b.put_half(v)
	b.put_u8(drive.shells)
	return b.data_array


func hear(data: PackedByteArray, at_once := false) -> void:
	if data.size() != 21:
		return
	var b := StreamPeerBuffer.new()
	b.data_array = data
	var at := Vector2(b.get_float(), b.get_float())
	var v := PackedFloat32Array()
	for i in 6:
		v.append(b.get_half())
	for x in [at.x, at.y] + Array(v):
		if not is_finite(x) or absf(x) > 2000.0:
			return
	drive.shells = mini(b.get_u8(), int(_v("gun", "shells")))
	drive.reload = clampf(v[5], 0.0, _v("gun", "reload_time"))
	_news = {"at": at, "yaw": v[0], "speed": clampf(v[1], -20.0, 20.0), "turn": clampf(v[2], -4.0, 4.0), "gun": Vector2(v[3], v[4]), "t": 0.0}
	if at_once:
		_at = at
		_yaw = v[0]
		gun_yaw = v[3]
		gun_pitch = v[4]
		_height = _fit()[0]


## Glides to where the driver's Mac must have it by now.
func _follow(delta: float) -> void:
	_news.t += delta
	var before := drive.speed
	drive.reload = maxf(0.0, drive.reload - delta)
	var k := 1.0 - exp(-delta * 10.0)
	var late := minf(_news.t, 0.3)
	var going := _news.speed as float if _news.t < 1.5 else 0.0
	drive.speed = lerpf(drive.speed, going, k)
	drive.turn = lerpf(drive.turn, _news.turn if _news.t < 1.5 else 0.0, k)
	drive.pull = lerpf(drive.pull, (drive.speed - before) / maxf(delta, 0.001), 1.0 - exp(-delta * 9.0))
	var yaw: float = _news.yaw + _news.turn * late
	var ahead := -Basis(Vector3.UP, yaw).z
	var goal: Vector2 = _news.at + Vector2(ahead.x, ahead.z) * going * late
	if _at.distance_to(goal) < 8.0:
		_at = _at.lerp(goal, k) + Vector2(ahead.x, ahead.z) * drive.speed * delta * (1.0 - k)
	else:  # too far to glide: set down there, or the springs would throw it into the air
		_at = goal
		_height = _fit()[0]
		_height_v = 0.0
	_yaw = lerp_angle(_yaw, yaw, k)
	gun_yaw = lerp_angle(gun_yaw, _news.gun.x, k)
	gun_pitch = lerpf(gun_pitch, _news.gun.y, k)


## A friend has fired it.
func seen_firing(at: Vector3, dir: Vector3) -> void:
	_recoil = _v("gun", "recoil_metres")
	_tilt_v += Vector2(cos(gun_yaw), sin(gun_yaw)) * _v("gun", "kick") * 9.0
	Sfx.play_at("tank_shot", at, 14.0, 0.02)
	blast.muzzle(at, dir)


func _sound_outside(delta: float) -> void:
	if not taken:
		if _far_engine.playing:
			_far_engine.volume_db -= delta * 40.0
			_far_tracks.volume_db -= delta * 40.0
			if _far_engine.volume_db < -45.0:
				_far_engine.stop()
				_far_tracks.stop()
		return
	if not _far_engine.playing:
		_far_engine.volume_db = -40.0
		_far_tracks.volume_db = -40.0
		_far_engine.play()
		_far_tracks.play()
	var pace := maxf(absf(drive.left_track()), absf(drive.right_track()))
	_far_engine.pitch_scale = 0.62 + clampf(pace / 9.0, 0.0, 1.0) * 0.7
	_far_engine.volume_db = lerpf(_far_engine.volume_db, -4.0 + minf(pace, 6.0) * 0.8, 1.0 - exp(-delta * 5.0))
	_far_tracks.pitch_scale = clampf(0.55 + pace * 0.075, 0.4, 1.6)
	_far_tracks.volume_db = lerpf(_far_tracks.volume_db, lerpf(-46.0, 0.0, clampf(sqrt(pace / 7.0), 0.0, 1.0)), 1.0 - exp(-delta * 6.0))


## Offset (right, back) from the middle, turned with the hull.
func _flat_turn(p: Vector2) -> Vector2:
	var q := Basis(Vector3.UP, _yaw) * Vector3(p.x, 0, p.y)
	return Vector2(q.x, q.z)


func _hits(p: Vector2, yaw: float) -> Array[Dictionary]:
	_query.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(p.x, Ground.height(p.x, p.y) + 1.2, p.y))
	return get_world_3d().direct_space_state.intersect_shape(_query, 12)


## True when the tank fits here. Flattens or gathers up what does not matter.
func _free(p: Vector2, yaw: float) -> bool:
	var fits := Ground.out(p.x, p.y) < Ground.STOP - 4.0
	for h in _hits(p, yaw):
		var what: CollisionObject3D = h.collider
		if _game.crates.is_ancestor_of(what):
			continue
		var cs: CollisionShape3D = what.shape_owner_get_owner(what.shape_find_owner(h.shape))
		if _junk.has(cs):
			if absf(drive.speed) > 0.5:
				if _junk[cs] not in _flat:
					Coop.things.tell_junk(_junk[cs].number)
				_flatten(_junk[cs])
			else:
				fits = false
		else:
			fits = false
	return fits


func _move(delta: float) -> void:
	var ahead := -Basis(Vector3.UP, _yaw).z
	var to := _at + Vector2(ahead.x, ahead.z) * drive.speed * delta
	var yaw := wrapf(_yaw + drive.turn * delta, -PI, PI)
	if _free(to, yaw):
		_at = to
		_yaw = yaw
		return
	if absf(drive.speed) > 1.5:
		Sfx.play("tank_crash", clampf(absf(drive.speed) * 1.2 - 10.0, -8.0, 2.0), 0.06)
		_shake = minf(1.0, absf(drive.speed) * 0.09)
		_tilt_v.x -= drive.speed * 0.05
	drive.speed *= -0.12 if Ground.out(to.x, to.y) < Ground.STOP - 4.0 else 0.0
	if _free(_at, yaw):
		_yaw = yaw
	else:
		drive.turn = 0.0


## Height, pitch and roll of a tank standing here, from the ground under its twelve wheels.
func _fit() -> Array[float]:
	var hs := PackedFloat32Array()
	var mean := 0.0
	var slope := 0.0
	var spread := 0.0
	var lean := 0.0
	for k in 12:
		var f := TankRig.wheel_f(k % 6)
		var side := 1.0 if k >= 6 else -1.0
		var q := _at + _flat_turn(Vector2(TankRig.TREAD_X * side, -f))
		var h := Ground.height(q.x, q.y) + _road * 0.065
		for j in _flat:
			var gap := q.distance_to(Vector2(j.at.x, j.at.z))
			if gap < j.radius:
				h = maxf(h, Ground.height(q.x, q.y) + 0.36 * j.left / 0.34 * j.flat * smoothstep(j.radius, j.radius * 0.6, gap))
		hs.append(h)
		mean += h / 12.0
		slope += h * (f - 0.17)
		spread += (f - 0.17) * (f - 0.17)
		lean += h * side / 12.0
	slope /= spread
	lean /= TankRig.TREAD_X
	var up := 0.0  # sharp bumps lift the hull once the springs are used up
	for k in 12:
		var f := TankRig.wheel_f(k % 6)
		up = maxf(up, hs[k] - (mean + slope * (f - 0.17) + lean * TankRig.TREAD_X * (1.0 if k >= 6 else -1.0)) - TankRig.TRAVEL)
	return [mean - slope * 0.17 + up, atan(slope), atan(lean)]


## The hull floats on its springs: it dives when braking, squats when pulling away and rocks after a shot.
func _ride(delta: float) -> void:
	var fit := _fit()
	var steps := ceili(delta / 0.008)
	var dt := delta / steps
	for s in steps:
		_height_v += maxf((fit[0] - _height) * 420.0 - _height_v * 30.0, -14.0) * dt
		_height += _height_v * dt
		var want := Vector2(fit[1] + drive.pull * 0.010, fit[2] + drive.turn * drive.speed * 0.006)
		_tilt_v += ((want - _tilt) * 105.0 - _tilt_v * 8.0) * dt
		_tilt += _tilt_v * dt
	_height = maxf(_height, fit[0] - 0.07)
	_place(delta)


func _place(delta: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _tilt.x) * Basis(Vector3.BACK, _tilt.y), Vector3(_at.x, _height, _at.y))
	for k in 12:
		var at := to_global(Vector3(TankRig.TREAD_X * (1.0 if k >= 6 else -1.0), 0, -TankRig.wheel_f(k % 6)))
		var ground := Ground.height(at.x, at.z) + _road * 0.065
		for j in _flat:
			var gap := Vector2(at.x - j.at.x, at.z - j.at.z).length()
			if gap < j.radius:
				ground = maxf(ground, ground + 0.36 * j.left / 0.34 * j.flat * smoothstep(j.radius, j.radius * 0.6, gap))
		rig.travel[k] = move_toward(rig.travel[k], clampf(ground - at.y, -TankRig.TRAVEL, TankRig.TRAVEL), delta * 2.5)
	rig.pose()
	rig.whip(Vector2(_tilt_v.y, -_tilt_v.x) * 30.0 + Vector2(sin(drive.speed * 3.0 + _at.x * 9.0), cos(_at.y * 9.0)) * absf(drive.speed) * 1.4, minf(delta, 0.03))


# ---------------------------------------------------------------- crushing

func _find_junk() -> void:
	var near := {}
	for owner_: String in ["Desert/MetalBody", "Desert/RockBody"]:
		for cs: CollisionShape3D in _game.get_node(owner_).get_children():
			near[Vector3i((cs.transform.origin * 50.0).round())] = cs
	for mmi: MultiMeshInstance3D in _game.get_node("Desert/Scatter").get_children():
		var kind := ""
		for k: String in CRUSHABLE:
			if mmi.name.begins_with(k + "_"):
				kind = k
		if not kind:
			continue
		for i in mmi.multimesh.instance_count:
			var t := mmi.multimesh.get_instance_transform(i)
			var key := Vector3i(((t.origin + mmi.position) * 50.0).round())
			var cs: CollisionShape3D = null
			for d: Vector3i in [Vector3i.ZERO, Vector3i.LEFT, Vector3i.RIGHT, Vector3i.UP, Vector3i.DOWN, Vector3i.FORWARD, Vector3i.BACK]:
				cs = near.get(key + d) if not cs else cs
			if not cs:
				continue
			var j := Junk.new()
			j.mesh = mmi.multimesh
			j.index = i
			j.whole = t
			j.shape = cs
			j.left = CRUSHABLE[kind]
			j.radius = maxf(0.4, mmi.multimesh.mesh.get_aabb().size.z * 0.5)
			j.at = t.origin + mmi.position
			j.number = _junk.size()
			_junk[cs] = j


func _flatten(j: Junk) -> void:
	if j in _folding or j in _flat:
		return
	_folding.append(j)
	_flat.append(j)
	j.shape.disabled = true
	crushed += 1
	var at := j.at
	var big := j.radius > 1.0
	Sfx.play_at("tank_crush", at, 8.0 if big else -2.0, 0.08)
	_game.effects.impact(at + Vector3.UP * 0.6, Vector3.UP, "sand", Vector3.DOWN)
	if big:
		_shake = maxf(_shake, 0.35)
		drive.speed *= 0.72


## Numbers of everything flat, for somebody who comes later.
func flattened() -> PackedInt32Array:
	return PackedInt32Array(_flat.map(func(j: Junk) -> int: return j.number))


func flatten_number(i: int, quiet := false) -> void:
	for j: Junk in _junk.values():
		if j.number == i and j not in _flat:
			if quiet:
				_folding.append(j)
				_flat.append(j)
				j.shape.disabled = true
			else:
				_flatten(j)


func _fold(delta: float) -> void:
	for i in range(_folding.size() - 1, -1, -1):
		var j := _folding[i]
		j.flat = minf(1.0, j.flat + delta / 0.45)
		var k := 1.0 - (1.0 - j.flat) * (1.0 - j.flat)
		j.mesh.set_instance_transform(j.index, j.whole.scaled_local(Vector3(1.0 + 0.10 * k, lerpf(1.0, j.left, k), 1.0 + 0.04 * k)))
		if j.flat >= 1.0:
			_folding.remove_at(i)


## Rolling fast enough that whoever is in the way goes under.
func board_v(key: String) -> float:
	return _v("boarding", key)


## Lets one more zombie jump on, if there is room and the tank is slow enough.
func let_aboard(z: Zombie) -> bool:
	if not occupied() or absf(drive.speed) > board_v("climbs_below") or boarders.size() >= int(board_v("most")) or not (_game.playing or Coop.on()):
		return false
	if boarders.is_empty():
		if manned:
			warn()
		else:
			Coop.things.warn_driver()
	boarders.append(z)
	return true


func warn() -> void:
	_game.hud.announce("They are climbing on the tank!", Color(1.0, 0.35, 0.25))


func may_climb() -> bool:
	return absf(drive.speed) <= board_v("climbs_below") and boarders.size() < int(board_v("most"))


## The open middle of the hatch, relative to the tank.
func hatch() -> Vector3:
	return global_transform.affine_inverse() * ((rig.hatches[0].global_position + rig.hatches[1].global_position) * 0.5)


## Where a zombie at `p` can climb: anywhere along the sides and the back. The sloping front has nothing to hold.
func foothold(p: Vector3) -> Vector3:
	var q := _inside(p)
	if q.y > -HALF.y + 1.2:
		return nearest(p)
	var w := _at + _flat_turn(Vector2(HALF.x * (1.0 if q.x >= 0.0 else -1.0), -HALF.y + 1.4))
	return Vector3(w.x, 0, w.y)


## A place beside the hatch to kneel at: side 1 behind it, -1 in front. Relative to the tank, height included.
func beside_hatch(side: float, away: float) -> Vector3:
	var turret: Node3D = rig.hatches[0].get_parent()
	var back := global_basis.inverse() * turret.global_basis.orthonormalized().z
	return hatch() + back * side * away + Vector3.DOWN * 0.088


## Only one can pull at the lids.
func may_prise(z: Zombie) -> bool:
	return boarders.all(func(o: Zombie) -> bool: return o == z or o.aboard < Zombie.PRYING)


func _mind_boarders() -> void:
	if Coop.is_guest():  # the host tells how far the hatch is open
		return
	if boarders.is_empty():
		prised = 0.0
	for i in range(boarders.size() - 1, -1, -1):
		var z := boarders[i]
		if z.state != Zombie.BOARD:
			boarders.remove_at(i)
		elif not occupied() or (absf(drive.speed) > board_v("shaken_off_above") and z.aboard < Zombie.PRYING):
			z.fall_off()
			boarders.remove_at(i)
	falling_in = boarders.any(func(z: Zombie) -> bool: return z.aboard == Zombie.FALLING_IN)


func crushing() -> bool:
	return absf(drive.speed) >= _v("crush", "speed")


## True for somebody standing where the moving tank is.
func runs_over(p: Vector3) -> bool:
	if not crushing():
		return false
	var q := _inside(p)
	return absf(q.x) < HALF.x and absf(q.y) < HALF.y


func run_over_dir() -> Vector3:
	return -global_basis.z * signf(drive.speed)


## Position relative to the hull: x to the right, y to the back.
func _inside(p: Vector3) -> Vector2:
	var q := Basis(Vector3.UP, -_yaw) * Vector3(p.x - _at.x, 0, p.z - _at.y)
	return Vector2(q.x, q.z)


## Closest point of the hull's outline, at height 0.
func nearest(p: Vector3) -> Vector3:
	var q := _inside(p)
	var c := q.clamp(-HALF, HALF)
	if c == q:  # inside: straight out through the closest side
		if HALF.x - absf(q.x) < HALF.y - absf(q.y):
			c.x = HALF.x * (1.0 if q.x >= 0.0 else -1.0)
		else:
			c.y = HALF.y * (1.0 if q.y >= 0.0 else -1.0)
	var w := _at + _flat_turn(c)
	return Vector3(w.x, 0, w.y)


## Keeps a walker out of the hull, unless the tank is moving fast enough to go over it.
func keep_out(at: Vector2) -> Vector2:
	if absf(at.x - _at.x) > 3.6 or absf(at.y - _at.y) > 3.6 or crushing():
		return at
	var q := _inside(Vector3(at.x, 0, at.y))
	var edge := HALF + Vector2(0.35, 0.35)
	if absf(q.x) >= edge.x or absf(q.y) >= edge.y:
		return at
	if edge.x - absf(q.x) < edge.y - absf(q.y):
		q.x = edge.x * (1.0 if q.x >= 0.0 else -1.0)
	else:
		q.y = edge.y * (1.0 if q.y >= 0.0 else -1.0)
	return _at + _flat_turn(q)


## Where to head next to get from `at` to `goal` with the tank in between: the best corner of the hull, or the goal itself.
func detour(at: Vector2, goal: Vector2) -> Vector2:
	if absf(at.x - _at.x) > 10.0 or absf(at.y - _at.y) > 10.0:
		return goal
	var a := _inside(Vector3(at.x, 0, at.y))
	var b := _inside(Vector3(goal.x, 0, goal.y))
	if not _crosses(a, b):
		return goal
	var best := b
	var least := INF
	for i in 4:
		var c := (HALF + Vector2(0.75, 0.75)) * Vector2(1.0 if i & 1 else -1.0, 1.0 if i & 2 else -1.0)
		var way := a.distance_to(c)
		if way < 0.6 or _crosses(a, c):
			continue
		way += c.distance_to(b) + (3.0 if _crosses(c, b) else 0.0)
		if way < least:
			least = way
			best = c
	return _at + _flat_turn(best)


## Does the straight line from a to b (relative to the hull) go through the tank?
func _crosses(a: Vector2, b: Vector2) -> bool:
	var from := 0.0
	var to := 1.0
	for axis in 2:
		var d := b[axis] - a[axis]
		var edge := HALF[axis] + 0.2
		if absf(d) < 0.0001:
			if absf(a[axis]) >= edge:
				return false
			continue
		var t0 := (-edge - a[axis]) / d
		var t1 := (edge - a[axis]) / d
		from = maxf(from, minf(t0, t1))
		to = minf(to, maxf(t0, t1))
	return from < to


# ---------------------------------------------------------------- the gun

func _work_gun(delta: float, working: bool) -> void:
	_recoil = move_toward(_recoil, 0.0, delta * _v("gun", "recoil_metres") / 0.75)
	var before := _cue
	_cue += delta
	var load_time := _v("gun", "reload_time")
	for c: Array in [[0.35, "tank_breech_open", -4.0], [load_time * 0.55, "tank_shell_in", -4.0], [load_time - 0.35, "tank_breech_close", -2.0]]:
		if manned and (drive.shells > 0 or c[1] == "tank_breech_open") and before < float(c[0]) and _cue >= float(c[0]):
			Sfx.play(c[1], c[2], 0.04)
	if working:
		_find_aim()
		var to := (rig.shield.global_position.direction_to(aim_point) if not sighting else -Basis.from_euler(Vector3(_game.player.pitch, _game.player.yaw, 0)).z)
		var local := global_basis.inverse() * to
		var want := Vector2(atan2(-local.x, -local.z), clampf(asin(clampf(local.y, -1.0, 1.0)), deg_to_rad(_v("turret", "lowest")), deg_to_rad(_v("turret", "highest"))))
		var fast := deg_to_rad(_v("turret", "turn_degrees"))
		var gap := angle_difference(gun_yaw, want.x)
		# hydraulic drive: gathers speed, then eases in without overshooting
		_turret_v.x = move_toward(_turret_v.x, clampf(gap * 7.0, -fast, fast), delta * 2.6)
		if absf(gap) < 0.0006:
			_turret_v.x = 0.0
		gun_yaw = wrapf(gun_yaw + _turret_v.x * delta, -PI, PI)
		var lift := deg_to_rad(_v("turret", "lift_degrees"))
		gun_pitch += clampf((want.y - gun_pitch) * (1.0 - exp(-delta * 9.0)), -lift * delta, lift * delta)
		off_target = Vector2(gap, want.y - gun_pitch).length()
	else:
		_turret_v.x = 0.0
	rig.aim(gun_yaw, gun_pitch, _recoil)


func bore() -> Vector3:
	return -rig.barrel.global_basis.z.normalized()


## What is under the middle of the picture.
func _find_aim() -> void:
	var cam := _game.player.camera
	var look := -Basis.from_euler(Vector3(_game.player.pitch, _game.player.yaw, 0)).z
	_ray.from = cam.global_position + look * (0.0 if sighting else _v("view", "distance"))
	_ray.to = cam.global_position + look * 1200.0
	var r := get_world_3d().direct_space_state.intersect_ray(_ray)
	var end: Vector3 = r.position if r else _ray.to
	var z := _game.horde.sweep(_ray.from, end)
	aim_point = z.position if z else end


func fire() -> bool:
	if not manned or _blend < 0.6:
		return false
	if drive.shells <= 0 and drive.reload <= 0.0:
		drive.reload = 0.6  # no more than a click now and then
		Sfx.play("dry_fire", 2.0, 0.0)
		_game.hud.announce(EMPTY, Color(1.0, 0.25, 0.18))
		return false
	if not drive.fire():
		return false
	if drive.shells == 0:
		_game.hud.announce(EMPTY, Color(1.0, 0.25, 0.18))
	var m := rig.muzzle()
	var look := Basis.looking_at(bore(), Vector3.UP)
	_game.bullets.fire(m.origin, look, 1000.0, flight, 1, true)
	_recoil = _v("gun", "recoil_metres")
	_cue = 0.0
	var kick := _v("gun", "kick") * 9.0
	_tilt_v += Vector2(cos(gun_yaw), sin(gun_yaw)) * kick
	_shake = 1.0
	Sfx.play("tank_shot", 1.0, 0.02)
	blast.muzzle(m.origin, bore())
	Coop.things.tell_tank_shot(m.origin, bore())
	return true


# ---------------------------------------------------------------- looking

func _look_through(on: bool) -> void:
	if on == sighting:
		return
	sighting = on
	rig.hide_barrel(on)
	_game._far_view(on)
	if on:
		_game.focus_shadows(clampf(_game.player.camera.global_position.distance_to(aim_point), 60.0, 430.0))
		var to := rig.shield.global_position.direction_to(aim_point)
		_game.player.yaw = atan2(-to.x, -to.z)
		_game.player.pitch = asin(clampf(to.y, -1.0, 1.0))
	else:
		_game.player.look_scale = 1.0


func _look(delta: float) -> void:
	_shake = move_toward(_shake, 0.0, delta * 1.8)
	_blend = move_toward(_blend, 1.0 if manned else 0.0, delta / 0.75)
	if _blend <= 0.0:
		return
	var p := _game.player
	var cam := p.camera
	var wide: float = Data.player.get_value("view", "field_of_view")
	if manned:
		_look_through(_blend >= 1.0 and not p.health.is_dead() and ((p.controls_on and Input.is_action_pressed("aim")) or p.sight_override))
		p.aiming = sighting
		p.pitch = clampf(p.pitch, -0.95, 0.5)
	var rattle := _shake * _shake * 0.035 + minf(absf(drive.speed), 8.0) * 0.00012
	var jolt := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 0.6)) * rattle * (0.25 if sighting else 1.0)
	if sighting:
		cam.fov = _v("view", "sight_degrees")
		p.look_scale = tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(wide) * 0.5)
		var eye := rig.shield.global_transform.translated_local(Vector3(0.27, 0.03, -0.48))
		cam.global_transform = Transform3D(Basis.looking_at(bore(), Vector3.UP) * Basis.from_euler(jolt), eye.origin)
		return
	cam.fov = wide
	p.look_scale = 1.0
	var look := Basis.from_euler(Vector3(p.pitch, p.yaw, 0))
	var pivot := global_position + Vector3.UP * _v("view", "height")
	var want := pivot + look.z * _v("view", "distance") + look.x * 0.0
	_ray.from = pivot
	_ray.to = want
	var r := get_world_3d().direct_space_state.intersect_ray(_ray)
	if r:
		want = r.position + (pivot - want).normalized() * 0.35
	want.y = maxf(want.y, Ground.height(want.x, want.z) + 0.5)
	var view := Transform3D(look * Basis.from_euler(jolt), want)
	var k := smoothstep(0.0, 1.0, _blend)
	var own := p.eye_view()
	cam.global_transform = own.interpolate_with(view, k) if k < 1.0 else view


func rock(amount: float) -> void:
	_shake = clampf(_shake + amount, 0.0, 1.0)


# ---------------------------------------------------------------- dust, tracks in the sand, sound

func _make_marks() -> void:
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	_marks.use_custom_data = true
	var q := QuadMesh.new()
	q.orientation = PlaneMesh.FACE_Y
	q.material = Blast.mark_material()
	_marks.mesh = q
	_marks.instance_count = MARKS
	var mm := MultiMeshInstance3D.new()
	mm.multimesh = _marks
	mm.custom_aabb = Gore.EVERYWHERE
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_game.add_child(mm)


func _leave_marks() -> void:
	const LONG := 0.762  # five shoes
	for side in 2:
		if absf(rig.rolled[side] - _mark_run[side]) < LONG:
			continue
		_mark_run[side] = rig.rolled[side]
		var q := _at + _flat_turn(Vector2(TankRig.TREAD_X * (1.0 if side else -1.0), 1.6 * (1.0 if drive.speed >= 0.0 else -1.0)))
		var up := Ground.normal(q.x, q.y)
		var back := Basis(Vector3.UP, _yaw).z
		var right := up.cross(back).normalized()
		_marks.set_instance_custom_data(_mark_at, Color(lerpf(1.0, 0.25, _road), 1, 0, 0))
		_marks.set_instance_transform(_mark_at, Transform3D(Basis(right * 0.44, up, right.cross(up) * LONG * 1.03), Vector3(q.x, Ground.height(q.x, q.y) + 0.02 + _road * 0.07, q.y)))
		_mark_at = (_mark_at + 1) % MARKS


func _blow_dust(delta: float, throttle: float) -> void:
	var pace := maxf(absf(drive.left_track()), absf(drive.right_track()))
	_dust_due += delta * pace * 5.5 * (1.0 - _road * 0.75)
	while _dust_due > 1.0:
		_dust_due -= 1.0
		var side := 1.0 if randf() < 0.5 else -1.0
		var at := to_global(Vector3(TankRig.TREAD_X * side + randfn(0, 0.15), 0.15, (2.3 if drive.speed >= 0.0 else -2.3) + randfn(0, 0.4)))
		_dust.emit_particle(Transform3D(Basis(), at), _game.wind.velocity * 0.4 + global_basis.z * drive.speed * 0.12 + Vector3(randfn(0, 0.5), randf_range(0.5, 1.5), randfn(0, 0.5)), Color.WHITE, Color.WHITE, Gore.FLAGS)
	if occupied():
		throttle = clampf(drive.speed, -1.0, 1.0) if taken else throttle
		_smoke_due += delta * (5.0 + 16.0 * absf(throttle) * clampf(1.4 - absf(drive.speed) / 9.0, 0.2, 1.0))
		while _smoke_due > 1.0:
			_smoke_due -= 1.0
			_smoke.emit_particle(Transform3D(Basis(), to_global(Vector3(0.36 if randf() < 0.5 else -0.36, 0.95, 2.95))), global_basis.z * randf_range(0.8, 2.0) + _game.wind.velocity * 0.25, Color.WHITE, Color.WHITE, Gore.FLAGS)


func _sound(delta: float, throttle: float, steer: float) -> void:
	if not manned and _revs <= 0.0:
		return
	var pace := maxf(absf(drive.left_track()), absf(drive.right_track()))
	var gear := fposmod(pace, 3.4) / 3.4 if pace < 10.0 else 0.9  # climbs through the gears
	var want := 0.0
	if manned:
		want = clampf(0.25 + 0.45 * gear * minf(1.0, pace) + 0.25 * maxf(absf(throttle), absf(steer) * 0.7), 0.0, 1.0)
	_revs = move_toward(_revs, want, delta * (0.7 if want > _revs else 1.1))
	var work := maxf(absf(throttle), absf(steer) * 0.7)
	var soft := -5.0 if sighting else 0.0
	_engine.pitch_scale = 0.75 + _revs * 0.9
	_engine.volume_db = linear_to_db(clampf(_revs * 4.0, 0.0001, 1.0)) - 9.0 + soft
	_roar.pitch_scale = 0.62 + _revs * 0.78
	_roar.volume_db = lerpf(_roar.volume_db, (-26.0 + 15.0 * work + 6.0 * _revs + soft) if manned else -50.0, 1.0 - exp(-delta * 6.0))
	_clatter.pitch_scale = clampf(0.55 + pace * 0.075, 0.4, 1.6)
	_clatter.volume_db = lerpf(-46.0, -11.0, clampf(sqrt(pace / 7.0), 0.0, 1.0)) + soft
	_whine.pitch_scale = 0.8 + absf(_turret_v.x) * 0.9
	_whine.volume_db = lerpf(-60.0, -17.0, clampf(absf(_turret_v.x) * 5.0, 0.0, 1.0))
	if not manned and _revs <= 0.0:
		for loop: AudioStreamPlayer in [_engine, _roar, _clatter, _whine]:
			loop.stop()
