class_name Player
extends CharacterBody3D
## Movement, stance and looking around. The camera is smoothed between physics steps.

signal fell  ## from high enough to hurt

enum Stance {STAND, CROUCH, PRONE}

var stance := Stance.STAND
var yaw := 0.0
var pitch := 0.0
var view_offset := Vector2.ZERO  ## extra look angle from recoil and sway, set by the rifle
var look_scale := 1.0  ## mouse slows down while zoomed, set by the rifle
var aiming := false
var controls_on := false
var hands_full := false  ## carrying a turret, so no gun
var vehicle: Tank  ## set while inside; the tank then moves the player and the camera
var floored := false  ## down in a game with a friend: crawls and holds a pistol until somebody helps
var watching: Friend  ## out of the game for now, looking on over a friend's shoulder
var sight_override := false  ## set by automated tests
var health := Health.new(Data.player)
var down := 0.0  ## 1 = fallen over dead
var horde: Horde
var on_road := func(_at: Vector3) -> bool: return false  ## set by the game
var ground := func(_at: Vector3) -> String: return "step_sand"  ## which footsteps to play, set by the game
var speed_share := 0.0  ## 0 still, 1 walking pace or faster
var _height := 1.8
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _bob := 0.0
var _step := 0.0
var _landing := 0.0
var _way: RoofWay  ## the ladders of the building it is climbing at, or null
var _house: Building
var _on := 0  ## which of them
var _over := 0.0  ## 0 on the rungs, 1 on the roof
var _getting_off := 0  ## 1 onto the roof, -1 back onto the ladder
var _sense := 0.0  ## what W means until it is let go: up when looking at the wall, down when looking out
var _grip_t := 0.0  ## seconds before it takes hold again after letting go
var _fall := 0.0
var _peak := -1e9  ## highest point since the feet left the ground
var _flinch := Vector2.ZERO

@onready var camera: Camera3D = $Camera
@onready var _shape: CollisionShape3D = $Shape
@onready var _capsule: CapsuleShape3D = _shape.shape


func _ready() -> void:
	floor_max_angle = deg_to_rad(_v("body", "steepest_slope_degrees"))
	floor_snap_length = 0.45
	_height = _v("body", "stand_height")
	camera.fov = _v("view", "field_of_view")
	collision_mask |= Building.FENCE
	place(global_position, yaw)


func _v(section: String, key: String) -> float:
	return Data.player.get_value(section, key)


func place(at: Vector3, facing: float) -> void:
	global_position = at
	velocity = Vector3.ZERO
	_from = at + Vector3.UP * (_height - _v("body", "eye_below_top"))
	_to = _from
	_peak = at.y
	_way = null
	yaw = facing
	pitch = 0.0
	camera.global_transform = Transform3D(Basis.from_euler(Vector3(0, yaw, 0)), _from)  # the eye arrives with the body, not a frame later


func revive() -> void:
	var god := health.god
	health = Health.new(Data.player)
	health.god = god
	down = 0.0
	floored = false
	watching = null
	board(null)
	stance = Stance.STAND
	_flinch = Vector2.ZERO


## Down, but not gone yet.
func fall_down() -> void:
	board(null)
	floored = true
	stance = Stance.PRONE


## Helped up: what they had stays theirs, the health a perk added too.
func get_up(share: float) -> void:
	health.get_up(share)
	down = 0.0
	floored = false
	board(null)
	stance = Stance.STAND


## Climbs into a tank, or out of it with null.
func board(tank: Tank) -> void:
	vehicle = tank
	_way = null
	_shape.disabled = tank != null
	stance = Stance.STAND
	aiming = false
	speed_share = 0.0
	view_offset = Vector2.ZERO
	_flinch = Vector2.ZERO


func ride_to(at: Vector3) -> void:
	global_position = at
	velocity = Vector3.ZERO
	_from = at + Vector3.UP * (_height - _v("body", "eye_below_top"))
	_to = _from


## Where the player's own eyes are, without bob or recoil.
func eye_view() -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), _from.lerp(_to, Engine.get_physics_interpolation_fraction()))


## Returns true if this hit killed the player.
func hurt(damage: float, from: Vector3) -> bool:
	var fatal := health.hurt(damage)
	var side := (from - global_position).normalized().dot(camera.global_basis.x)
	_flinch += Vector2(side * 0.05, -0.045)
	Sfx.play("player_hurt", -2.0, 0.08)
	return fatal


func _unhandled_input(event: InputEvent) -> void:
	if not controls_on:
		return
	if event is InputEventMouseMotion:
		var k := 0.0021 * look_scale * (Settings.scoped_sensitivity if aiming else Settings.sensitivity)
		yaw = wrapf(yaw - event.relative.x * k, -PI, PI)
		pitch = clampf(pitch - event.relative.y * k, -1.5, 1.5)
	elif vehicle or floored:
		return
	elif event.is_action_pressed("crouch"):
		_set_stance(Stance.STAND if stance == Stance.CROUCH else Stance.CROUCH)
	elif event.is_action_pressed("prone"):
		_set_stance(Stance.STAND if stance == Stance.PRONE else Stance.PRONE)


func _set_stance(s: Stance) -> void:
	if _stance_height(s) > _height and test_move(global_transform, Vector3.UP * (_stance_height(s) - _height)):
		return
	stance = s


func _stance_height(s: Stance) -> float:
	return _v("body", ["stand_height", "crouch_height", "prone_height"][s])


func is_sprinting() -> bool:
	return controls_on and stance == Stance.STAND and not aiming and Input.is_action_pressed("sprint") \
			and Input.is_action_pressed("move_forward")


func _physics_process(delta: float) -> void:
	if vehicle:
		return
	var target := _stance_height(stance)
	_height = move_toward(_height, target, delta * _v("body", "stance_speed") * maxf(absf(target - _height), 0.12) * 1.6)
	_capsule.radius = minf(0.32, _height * 0.5)
	_capsule.height = _height
	_shape.position.y = _height * 0.5

	var wish := Vector2.ZERO
	if controls_on:
		wish = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	_grip_t -= delta
	if not _way and not floored and wish.y < -0.3 and _grip_t <= 0.0:
		_take_ladder()
	if _way:
		_climb(wish.y, delta)
		return
	var pace := _v("speed", ["walk", "crouch", "prone"][stance])
	if is_sprinting():
		pace = _v("speed", "sprint")
	if floored:
		pace = _v("together", "crawl")
	if aiming:
		pace *= _v("speed", "aiming_multiplier")
	var dir := Basis(Vector3.UP, yaw) * Vector3(wish.x, 0, wish.y) * pace
	var grounded := is_on_floor()
	var grip := _v("speed", "acceleration") if grounded else _v("speed", "air_control")
	var flat := Vector3(velocity.x, 0, velocity.z).lerp(dir, 1.0 - exp(-grip * delta))
	velocity.x = flat.x
	velocity.z = flat.z
	var g := _v("jump", "gravity")
	_peak = maxf(_peak, global_position.y)
	if grounded:
		if _peak - global_position.y > _v("fall", "hurts_from"):
			fell.emit()
		_peak = global_position.y
		if _fall < -4.0:
			_landing = clampf(-_fall * 0.02, 0.0, 0.25)
			Sfx.play(ground.call(global_position), 0.0, 0.1, 0.85)
		_fall = 0.0
		if controls_on and Input.is_action_just_pressed("jump") and not floored:
			if stance == Stance.STAND:
				velocity.y = sqrt(2.0 * g * _v("jump", "height"))
			else:
				_set_stance(Stance.STAND)
	else:
		velocity.y -= g * delta
		_fall = velocity.y
	move_and_slide()
	var soil := Ground.height(global_position.x, global_position.z)
	if global_position.y < soil - 0.8:  # squeezed through the ground by something heavy: straight back up
		global_position.y = soil + 0.1
		velocity = Vector3.ZERO
	var far := Ground.out(global_position.x, global_position.z)
	if far > Ground.STOP:  # the end of the map: nothing to see, the feet just get no further
		global_position.x *= Ground.STOP / far
		global_position.z *= Ground.STOP / far
	if horde and not health.is_dead():
		var out := horde.shove(global_position)
		if out != Vector3.ZERO:
			move_and_collide(out)

	var ground_speed := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	speed_share = clampf(ground_speed / _v("speed", "walk"), 0.0, 1.0)
	if grounded and ground_speed > 0.4:
		_step += ground_speed * delta
		var stride := 1.45 if is_sprinting() else (0.8 if stance == Stance.STAND else 0.62)
		_bob += delta * ground_speed / stride * PI
		if _step > stride:
			_step = 0.0
			Sfx.play(ground.call(global_position), _v("footsteps", ["stand", "crouch", "prone"][stance]) + (_v("footsteps", "sprint_extra") if is_sprinting() else 0.0), 0.12)
	_from = _to
	_to = global_position + Vector3.UP * (_height - _v("body", "eye_below_top"))


# ---------------------------------------------------------------- ladders: walk into one and keep going

func climbing() -> bool:
	return _way != null


func ladder() -> RoofWay.Ladder:
	return _way.ladders[_on]


func ladder_house() -> Building:
	return _house


func ladder_over() -> float:
	return _over


func eye_height() -> float:
	return _height - _v("body", "eye_below_top")


## No shooting while running or on a ladder (user, 31 Dec 2026).
func may_shoot() -> bool:
	return not climbing() and not is_sprinting()


func _take_ladder() -> void:
	if hands_full:  # no hand free for the rungs
		return
	var b := Ground.buildings.at(global_position.x, global_position.z) if Ground.buildings else null
	if not b or not b.up_top:
		return
	var p := b.to_local(global_position)
	var l := b.up_top.ladder_near(p)
	if l < 0:
		return
	var d := b.up_top.ladders[l]
	var ahead := (b.basis.inverse() * (Basis(Vector3.UP, yaw) * Vector3.FORWARD)).x * d.inward  # 1 = looking at the wall
	var above := p.y >= d.height - 0.3
	if ahead > -0.5 if above else ahead < 0.5:
		return
	_way = b.up_top
	_house = b
	_on = l
	_over = 1.0 if above else 0.0
	_getting_off = -1 if above else 0
	_sense = -1.0 if above else 1.0
	stance = Stance.STAND


func _climb(wish: float, delta: float) -> void:
	var d := _way.ladders[_on]
	var p := _house.to_local(global_position)
	velocity = Vector3.ZERO
	speed_share = 0.0
	_fall = 0.0
	_landing = 0.0
	if _getting_off:
		_over = clampf(_over + _getting_off * delta / _v("ladder", "over_seconds"), 0.0, 1.0)
		p = Vector3(lerpf(d.foot.x, d.top.x, _over), lerpf(d.height, _way.height(d.top) + 0.03, smoothstep(0.2, 1.0, _over)), d.foot.y)
		if _over >= 1.0 and _getting_off > 0:
			_way = null
			_grip_t = 0.4
		elif _over <= 0.0:
			_getting_off = 0
	else:
		if absf(wish) < 0.3:
			_sense = 0.0
		elif _sense == 0.0:
			var ahead := (_house.basis.inverse() * (Basis(Vector3.UP, yaw) * Vector3.FORWARD)).x * d.inward
			_sense = 1.0 if ahead > -0.2 else -1.0
		var go := -wish * _sense * _v("ladder", "speed") * (_v("ladder", "sprint") if is_sprinting() else 1.0) * delta
		var y := p.y + go
		for z in d.line:  # nobody climbs through anybody
			if z.state == Zombie.LADDER and absf(z.rung - p.y) < 1.5 and (z.rung > p.y) == (go > 0.0):
				y = p.y
		_step += absf(y - p.y)
		if _step > 0.6:
			_step = 0.0
			Sfx.play("step_floor", _v("footsteps", "stand"), 0.12, 1.35)
		p = Vector3(lerpf(p.x, d.foot.x, 1.0 - exp(-delta * 14.0)), y, lerpf(p.z, d.foot.y, 1.0 - exp(-delta * 14.0)))
		if y >= d.height and go > 0.0:
			_getting_off = 1
		elif y <= 0.02 and go < 0.0:
			p.y = 0.05
			_way = null
			_grip_t = 0.4
		if controls_on and Input.is_action_just_pressed("jump"):
			velocity = _house.basis * Vector3(-d.inward * 2.0, 0, 0)
			_way = null
			_grip_t = 0.7
	global_position = _house.to_global(p)
	_peak = global_position.y
	_from = _to
	_to = global_position + Vector3.UP * (_height - _v("body", "eye_below_top"))


func _process(delta: float) -> void:
	health.advance(delta)
	if health.is_dead() and not floored:
		down = move_toward(down, 1.0, delta / 0.9)
	if vehicle:
		return
	if watching and is_instance_valid(watching):
		_look_on(delta)
		return
	_flinch *= exp(-delta * 7.0)
	_landing = move_toward(_landing, 0.0, delta * 0.7)
	var bob := _v("view", "head_bob") * speed_share * (0.25 if aiming else 1.0)
	var fallen := down * down
	var look := Basis.from_euler(Vector3(clampf(pitch + view_offset.y + _flinch.y, -1.55, 1.55), yaw + view_offset.x, sin(_bob) * bob * 0.12 + _flinch.x + fallen * 1.2))
	var eye := _from.lerp(_to, Engine.get_physics_interpolation_fraction())
	eye += look.x * sin(_bob) * bob * 0.6 + Vector3.UP * (-absf(cos(_bob)) * bob - _landing)
	eye.y = lerpf(eye.y, minf(eye.y, global_position.y + 0.22), fallen)
	camera.global_transform = Transform3D(look, eye)


## Behind the friend who fights on, never inside a wall.
func _look_on(delta: float) -> void:
	var look := Basis.from_euler(Vector3(-0.22, watching._yaw, 0))
	var head := watching.global_position + Vector3.UP * 1.9
	var want := head + look * Vector3(0.5, 0.4, 3.4)
	var q := PhysicsRayQueryParameters3D.create(head, want, 1)
	var r := get_world_3d().direct_space_state.intersect_ray(q)
	if r:
		want = (r.position as Vector3).lerp(head, 0.15)
	want.y = maxf(want.y, Ground.height(want.x, want.z) + 0.4)
	var k := 1.0 - exp(-delta * 7.0) if camera.global_position.distance_to(want) < 15.0 else 1.0
	camera.global_transform = Transform3D(Basis(camera.global_basis.get_rotation_quaternion().slerp(look.get_rotation_quaternion(), k)), camera.global_position.lerp(want, k))
	camera.fov = _v("view", "field_of_view")
