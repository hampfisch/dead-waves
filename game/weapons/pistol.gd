class_name Pistol
extends Node3D
## Sidearm. The model scene only needs nodes named Slide, Magazine and Muzzle.

signal fired

const HIP := Vector3(0.12, -0.155, -0.40)
const AIMED := Vector3(0.0, -0.0625, -0.36)

var state := GunState.new(Data.pistol)
var ballistics := Ballistics.new(Data.pistol)
var bullets: Bullets
var player: Player
var active := false
var stow := 1.0  ## 0 in hand, 1 put away
var aim_override := false
var _aim := 0.0
var _recoil := Vector2.ZERO
var _recoil_goal := Vector2.ZERO
var _push := 0.0
var _since_shot := 9.0
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO
var _fov: float

@onready var model: Node3D = $Model
@onready var _slide: Node3D = model.find_child("Slide")
@onready var _magazine: Node3D = model.find_child("Magazine")
@onready var muzzle: Node3D = model.find_child("Muzzle")
@onready var _slide_rest := _slide.transform
@onready var _mag_rest := _magazine.transform


func _ready() -> void:
	_fov = Data.player.get_value("view", "field_of_view")


func reset() -> void:
	state = GunState.new(Data.pistol)
	_recoil = Vector2.ZERO
	_recoil_goal = Vector2.ZERO
	_aim = 0.0


func _v(section: String, key: String) -> Variant:
	return Data.pistol.get_value(section, key)


func _unhandled_input(event: InputEvent) -> void:
	if not player.controls_on or not active:
		return
	if event.is_action_pressed("reload"):
		state.start_reload()
	elif event.is_action_pressed("fire"):
		pull_trigger()


func pull_trigger() -> void:
	if not active or stow > 0.15:
		return
	if state.fire():
		var a := randf() * TAU
		var spread := deg_to_rad(lerpf(_v("handling", "hipfire_spread_degrees"), _v("handling", "aimed_spread_degrees"), _aim)) * sqrt(randf())
		var cam := player.camera
		bullets.fire(cam.global_position, cam.global_basis * Basis.from_euler(Vector3(sin(a) * spread, cos(a) * spread, 0)), _v("damage", "base"), ballistics)
		var side := deg_to_rad(_v("recoil", "kick_side_degrees"))
		_recoil_goal += Vector2(randf_range(-side, side), deg_to_rad(_v("recoil", "kick_degrees")))
		_push = 1.0
		_since_shot = 0.0
		Sfx.play("pistol_shot", -3.0, 0.03)
		fired.emit()
	elif state.phase == GunState.READY:
		Sfx.play("dry_fire")
		state.start_reload()


func _process(delta: float) -> void:
	stow = move_toward(stow, 0.0 if active else 1.0, delta / (float(_v("handling", "draw_time")) if active else 0.18))
	visible = stow < 1.0
	if not visible:
		return
	if active:
		var want: bool = ((player.controls_on and Input.is_action_pressed("aim")) or aim_override) and state.phase != GunState.RELOADING and not player.is_sprinting()
		_aim = move_toward(_aim, 1.0 if want else 0.0, delta / float(_v("handling", "aim_time")))
		player.aiming = want
		player.camera.fov = lerpf(_fov, _fov * 0.82, smoothstep(0.0, 1.0, _aim))
		player.look_scale = lerpf(1.0, 0.82, _aim)
		_recoil_goal = _recoil_goal.lerp(Vector2.ZERO, 1.0 - exp(-delta * float(_v("recoil", "recovery"))))
		_recoil = _recoil.lerp(_recoil_goal, 1.0 - exp(-delta * 48.0))
		player.view_offset = _recoil
		var before := state.phase_time
		var phase := state.phase
		state.advance(delta)
		if phase == GunState.RELOADING:
			for c: Array in [[0.12, "mag_out"], [0.55, "mag_in"], [0.82, "slide"]]:
				var at: float = c[0] * state.reload_time
				if before < at and before + delta >= at:
					Sfx.play(c[1], -5.0, 0.03)
	else:
		_aim = 0.0
	_since_shot += delta
	_pose(delta)


func _pose(delta: float) -> void:
	var look := Vector2(player.yaw, player.pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp((turn * 0.010).clampf(-0.05, 0.05), 1.0 - exp(-delta * 12.0))
	_push = lerpf(_push, 0.0, 1.0 - exp(-delta * 13.0))
	var a := smoothstep(0.0, 1.0, _aim)
	var pos := HIP.lerp(AIMED, a)
	var rot := Vector3(0.0, 0.04, 0.0) * (1.0 - a)
	var breathe := Time.get_ticks_msec() * 0.001
	pos += Vector3(sin(breathe * 0.9) * 0.001, sin(breathe * 1.7) * 0.002, 0) * (1.0 - a * 0.8)
	pos += Vector3(sin(player._bob) * 0.008, -absf(cos(player._bob)) * 0.010, 0) * player.speed_share * (1.0 - a * 0.7)
	if player.is_sprinting():
		pos += Vector3(-0.02, -0.09, 0.05)
		rot += Vector3(-0.5, 0.25, 0.0)
	pos.z += _push * float(_v("recoil", "push_back"))
	rot.x += _push * 0.13
	rot += Vector3(-_lag.y, -_lag.x, _lag.x * 0.5)
	pos.y -= stow * 0.22
	rot.x -= stow * 0.9
	var slide := _slide_rest
	var mag := _mag_rest
	# snaps back after each shot, stays back while empty
	var back := clampf(1.0 - _since_shot / 0.09, 0.0, 1.0)
	if state.phase == GunState.RELOADING:
		var p := state.progress()
		var tilt := smoothstep(0.0, 0.12, p) * (1.0 - smoothstep(0.84, 1.0, p))
		rot += Vector3(0.35, 0.25, -0.35) * tilt
		pos += Vector3(-0.02, 0.03, 0.03) * tilt
		mag.origin.y -= 0.30 * smoothstep(0.1, 0.24, p) * (1.0 - smoothstep(0.36, 0.55, p))
		back = maxf(back, (1.0 if state.magazine == 0 else 0.0) * (1.0 - smoothstep(0.80, 0.84, p)))
	elif state.magazine == 0:
		back = 1.0
	slide.origin.z += back * 0.032
	_slide.transform = slide
	_magazine.transform = mag
	model.transform = model.transform.interpolate_with(Transform3D(Basis.from_euler(rot), pos), 1.0 - exp(-delta * 30.0))
