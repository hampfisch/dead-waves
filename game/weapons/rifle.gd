class_name Rifle
extends Node3D
## The rifle in the player's hands: aiming, sway, recoil, zoom, and moving the model's parts.
## The model scene only needs nodes named Bolt, Magazine and Muzzle, so it can be swapped freely.

signal fired
signal scope_changed(scoped: bool)

const HIP := Vector3(0.155, -0.205, -0.40)
const AIMED := Vector3(0.0, -0.103, -0.16)

var cfg: ConfigFile = Data.rifle
var state := GunState.new(cfg)
var flight := Ballistics.new(cfg)
var gun := ""  ## id of the gun from the box now in hand, empty for the first rifle, which is out of the game for now
var action := "bolt"  ## or "semi" or "auto"
var has_scope := true
var flash := 1.0
var flash_colour := Effects.WARM
var _hip := HIP
var _aimed := AIMED
var _hip_turn := Vector3(0.0, 0.02, 0.0)
var _travel := 0.105
var _mag_out := Vector3(0.0, -0.34, 0.05)
var _rounds := 0  ## loaded one by one: how many are shown going in; 0 for a magazine
var _since_shot := 9.0
var _built := {}
var _stash := {}  ## what each gun not in hand still has in it
var bullets: Bullets
var player: Player
var wind: Wind  ## moves the sleeves
var active := true
var stow := 0.0  ## 0 in hand, 1 put away
var scoped := false
var zoom_index: int
var breath := 1.0  ## 1 full, 0 empty
var holding_breath := false
var trigger_override := false  ## set by automated tests
var aim_override := false
var _winded := 0.0
var _aim := 0.0
var _sway_t := 0.0
var _sway_scale := 1.0
var _recoil := Vector2.ZERO
var _recoil_goal := Vector2.ZERO
var _push := 0.0
var _busy_sway := 1.0  ## how strongly the gun drifts now
var _lag := Vector2.ZERO
var _last_look := Vector2.ZERO
var _fov := 62.0
var _sounded := 0
var hands := Hands.new()
var _shot := 0  ## counts shells, so the pellets of one know each other

@onready var model: Node3D = $Model
@onready var _bolt: Node3D = model.find_child("Bolt")
@onready var _magazine: Node3D = model.find_child("Magazine")
@onready var muzzle: Node3D = model.find_child("Muzzle")
@onready var _bolt_rest := _bolt.transform
@onready var _mag_rest := _magazine.transform


func _ready() -> void:
	zoom_index = _v("scope", "starting_zoom")
	_fov = Data.player.get_value("view", "field_of_view")
	hands.setup()
	add_child(hands)
	hands.visible = false
	_build("", model, Data.rifle)
	for id in BoxGuns.ids():
		var m := BoxGuns.build(id)
		m.visible = false
		add_child(m)
		_build(id, m, BoxGuns.numbers(id))


func reset(id := gun) -> void:
	if gun != id:
		hold(id)
	_stash.clear()
	state = _fresh(cfg)
	breath = 1.0
	_winded = 0.0
	_recoil = Vector2.ZERO
	_recoil_goal = Vector2.ZERO
	_aim = 0.0
	aim_override = false


## Puts another gun in these hands: an id from box_guns.cfg.
## All of them are built while loading, so this only swaps references.
func hold(id: String) -> void:
	_set_scoped(false)
	_stash[gun] = state
	model.visible = false
	gun = id
	var g: Dictionary = _built[id]
	cfg = g.cfg
	model = g.model
	flight = g.flight
	_bolt = g.bolt
	_magazine = g.magazine
	muzzle = g.muzzle
	_bolt_rest = g.bolt_rest
	_mag_rest = g.mag_rest
	model.visible = true
	action = cfg.get_value("handling", "action", "bolt")
	has_scope = cfg.get_value("scope", "fitted", true)
	flash = cfg.get_value("model", "flash", 1.0)
	flash_colour = cfg.get_value("model", "flash_colour", Effects.WARM)
	_hip = cfg.get_value("model", "hold", HIP)
	_aimed = Vector3(0.0, -float(cfg.get_value("model", "sight_height")), _hip.z + float(cfg.get_value("model", "aim_closer", 0.08))) if id else AIMED
	_hip_turn = (cfg.get_value("model", "tilt", Vector3(0.0, rad_to_deg(0.02), 0.0)) as Vector3) * PI / 180.0
	_travel = cfg.get_value("model", "bolt_travel", 0.105)
	_rounds = cfg.get_value("handling", "reload_rounds", 0)
	_mag_out = cfg.get_value("model", "magazine_out", Vector3(0.0, -0.34, 0.05))
	hands.take(id, cfg.get_value("handling", "reload_style", "mag"), _bolt_rest, _mag_rest)
	_push = 0.0
	_since_shot = 9.0
	state = _stash[id] if _stash.has(id) else _fresh(cfg)


## Forgets ammo left in a gun, so the next one of its kind comes full.
func forget(id: String) -> void:
	_stash.erase(id)
	if gun == id:
		state = _fresh(cfg)


## Max ammo: fills only the spare rounds carried. The magazine and a reload under way are left alone (user, 29 Dec 2026).
func fill_spare(id: String) -> void:
	var s: GunState = state if gun == id else _stash.get(id)
	if s:  # a gun never drawn yet is full anyway
		s.reserve = maxi(s.reserve, _full(_built[id].cfg) - s.magazine_size)


## A full gun, with the perks that change how it handles.
func _fresh(numbers: ConfigFile) -> GunState:
	var s := GunState.new(numbers)
	s.reload_time *= Perks.factor("reload")
	s.bolt_time /= Perks.factor("rate")
	s.reserve = _full(numbers) - s.magazine
	return s


func _full(numbers: ConfigFile) -> int:
	return roundi(int(numbers.get_value("ammo", "starting_rounds", 0)) * Perks.factor("ammo"))


## A perk was just bought: the guns already carried get it too.
func apply_perks(id: String) -> void:
	_stash[gun] = state
	for g: String in _stash:
		var s: GunState = _stash[g]
		var fresh := _fresh(_built[g].cfg)
		s.reload_time = fresh.reload_time
		s.bolt_time = fresh.bolt_time
		if id == "ammo":
			s.reserve += fresh.reserve + fresh.magazine - int(_built[g].cfg.get_value("ammo", "starting_rounds", 0))


func is_full(id: String) -> bool:
	return rounds_in(id) >= _full(_built[id].cfg)


func rounds_in(id: String) -> int:
	var s: GunState = state if gun == id else _stash.get(id)
	return s.magazine + s.reserve if s else _full(_built[id].cfg)


func _build(id: String, m: Node3D, numbers: ConfigFile) -> void:
	var g := {"cfg": numbers, "model": m, "flight": Ballistics.new(numbers), "bolt": m.find_child("Bolt", true, false),
		"magazine": m.find_child("Magazine", true, false), "muzzle": m.find_child("Muzzle", true, false)}
	g.bolt_rest = g.bolt.transform
	g.mag_rest = g.magazine.transform
	_built[id] = g


func _v(section: String, key: String) -> Variant:
	return cfg.get_value(section, key)


func zoom() -> float:
	var levels: Array = _v("scope", "zoom_levels")
	return levels[mini(zoom_index, levels.size() - 1)]


func scoped_fov() -> float:
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(_fov) * 0.5) / (zoom() * float(_v("scope", "apparent_size")))))


func _unhandled_input(event: InputEvent) -> void:
	if not player.controls_on or not active:
		return
	var one: bool = _v("scope", "zoom_levels").size() == 1  # the M4's scope does not zoom
	if scoped and event.is_action_pressed("zoom_in"):
		zoom_index = zoom_index if one else mini(zoom_index + 1, _v("scope", "zoom_levels").size() - 1)
	elif scoped and event.is_action_pressed("zoom_out"):
		zoom_index = zoom_index if one else maxi(zoom_index - 1, 0)
	elif event.is_action_pressed("reload") and state.start_reload():
		_sounded = 0
	elif event.is_action_pressed("fire"):
		pull_trigger()


func pull_trigger() -> void:
	if not active or stow > 0.1 or not player.may_shoot():
		return
	if state.fire():
		_shoot()
	elif state.phase == GunState.READY:
		Sfx.play("dry_fire")
		if state.start_reload():
			_sounded = 0


func _shoot() -> void:
	_sounded = 0
	var cam := player.camera
	var look := cam.global_basis
	if not scoped:
		look = _scatter(look, deg_to_rad(_v("handling", "hipfire_spread_degrees")) * (1.0 - _aim * 0.8))
	Coop.shot(cam.global_position, look, gun)
	var damage := float(_v("damage", "base")) * Perks.factor("strength")
	var pellets: int = cfg.get_value("box", "pellets", 0)
	_shot += 1
	for i in maxi(pellets, 1):
		var pellet := {}
		if pellets:
			pellet = {"shot": _shot, "quiet": i > 0, "fade": cfg.get_value("box", "fade"), "faded": cfg.get_value("box", "faded")}
		bullets.fire(cam.global_position, _scatter(look, deg_to_rad(cfg.get_value("box", "pellet_spread_degrees"))) if i else look, damage, flight, cfg.get_value("damage", "pierce", 1),
			false, null, cfg.get_value("box", "ray", false), muzzle.global_position - cam.global_position, pellet)
	var kick: float = deg_to_rad(_v("recoil", "scoped_kick_degrees" if scoped else "kick_degrees"))
	if scoped:
		kick *= clampf(8.0 / zoom(), 0.45, 1.3)
	var side: float = deg_to_rad(_v("recoil", "kick_side_degrees")) * kick / deg_to_rad(_v("recoil", "kick_degrees"))
	_recoil_goal += Vector2(randf_range(-side, side * 0.4), kick)
	_push = 1.0
	_since_shot = 0.0
	Sfx.play(cfg.get_value("sound", "shot", "rifle_shot"), cfg.get_value("sound", "gain", 0.0), 0.02)
	fired.emit()


## Somewhere inside a cone this wide, evenly.
func _scatter(look: Basis, wide: float) -> Basis:
	var a := randf() * TAU
	var off := wide * sqrt(randf())
	return look * Basis.from_euler(Vector3(sin(a) * off, cos(a) * off, 0))


func _process(delta: float) -> void:
	stow = move_toward(stow, 0.0 if active else 1.0, delta / (float(_v("handling", "draw_time")) if active else 0.2))
	visible = stow < 1.0
	if not active:
		_aim = 0.0
		_set_scoped(false)
		if visible:
			_pose_model(delta, 0.0)
		return
	var want_aim: bool = (player.controls_on and Input.is_action_pressed("aim")) or aim_override
	if state.phase == GunState.RELOADING or player.is_sprinting() or stow > 0.3:
		want_aim = false
	_aim = move_toward(_aim, 1.0 if want_aim else 0.0, delta / _v("handling", "aim_time"))
	player.aiming = want_aim
	_set_scoped(_aim >= 1.0 and has_scope)
	var ease_aim := smoothstep(0.0, 1.0, _aim)
	var cam := player.camera
	if scoped:
		cam.fov = scoped_fov() if cam.fov > 20.0 else lerpf(cam.fov, scoped_fov(), 1.0 - exp(-delta * 16.0))
	else:
		cam.fov = lerpf(_fov, _fov * 0.72, ease_aim)
	player.look_scale = tan(deg_to_rad(cam.fov) * 0.5) / tan(deg_to_rad(_fov) * 0.5)

	_update_breath(delta)
	_update_sway_and_recoil(delta)
	_update_action(delta)
	_pose_model(delta, ease_aim)


func _set_scoped(on: bool) -> void:
	if on != scoped:
		scoped = on
		model.visible = not scoped
		hands.visible = not scoped and hands.has("fire")
		scope_changed.emit(scoped)


func _update_breath(delta: float) -> void:
	_winded = move_toward(_winded, 0.0, delta)
	var want: bool = scoped and player.controls_on and Input.is_action_pressed("hold_breath") and _winded <= 0.0 and breath > 0.0
	if want != holding_breath:
		Sfx.play("breath_in" if want else "breath_out", -4.0)
	holding_breath = want
	if holding_breath:
		breath -= delta / _v("sway", "breath_seconds")
		if breath <= 0.0:
			_winded = _v("sway", "breath_recovery_seconds")
	else:
		breath = minf(1.0, breath + delta / _v("sway", "breath_recovery_seconds"))


func _update_sway_and_recoil(delta: float) -> void:
	var goal: float = [1.0, _v("sway", "crouch_multiplier"), _v("sway", "prone_multiplier")][player.stance]
	goal *= lerpf(1.0, _v("sway", "moving_multiplier"), player.speed_share)
	if holding_breath:
		goal *= _v("sway", "breath_multiplier")
	elif _winded > 0.0:
		goal *= _v("sway", "out_of_breath_multiplier")
	_sway_scale = lerpf(_sway_scale, goal, 1.0 - exp(-delta * 5.0))
	_sway_t += delta * float(_v("sway", "speed"))
	var t := _sway_t * TAU
	var wander := Vector2(sin(t * 0.43) + 0.5 * sin(t * 0.97 + 1.3) + 0.12 * sin(t * 4.1),
			0.9 * sin(t * 0.61 + 0.7) + 0.55 * sin(t * 1.13) + 0.12 * sin(t * 3.7 + 2.0)) * 0.6
	var sway: Vector2 = wander * float(_v("sway", "standing_mils")) * 0.001 * _sway_scale * smoothstep(0.6, 1.0, _aim)
	_recoil_goal = _recoil_goal.lerp(Vector2.ZERO, 1.0 - exp(-delta * float(_v("recoil", "recovery"))))
	_recoil = _recoil.lerp(_recoil_goal, 1.0 - exp(-delta * 42.0))
	player.view_offset = sway + _recoil


func _update_action(delta: float) -> void:
	var before := state.phase_time
	var phase := state.phase
	state.advance(delta)
	_since_shot += delta
	if action == "auto" and player.may_shoot() and ((player.controls_on and Input.is_action_pressed("fire")) or trigger_override) and state.can_fire() and stow <= 0.1:
		state.fire()
		_shoot()
	# sounds at fixed moments: [phase, seconds, name]
	var cues := [[GunState.BOLTING, _v("handling", "bolt_delay"), "bolt"], [GunState.RELOADING, state.reload_time * 0.78, "bolt"]]
	if _rounds > 0:
		for i in _rounds:
			cues.append([GunState.RELOADING, state.reload_time * (0.20 + 0.52 / _rounds * (i + 0.6)), "mag_in"])
	else:
		cues.append([GunState.RELOADING, state.reload_time * 0.2, "mag_out"])
		cues.append([GunState.RELOADING, state.reload_time * 0.62, "mag_in"])
	for c: Array in cues:
		if c[0] == GunState.BOLTING and action != "bolt":
			continue
		if phase == c[0] and before < c[1] and before + delta >= c[1]:
			Sfx.play(c[2], -3.0, 0.03)


func _pose_model(delta: float, ease_aim: float) -> void:
	var look := Vector2(player.yaw, player.pitch)
	var turn := Vector2(wrapf(look.x - _last_look.x, -PI, PI), look.y - _last_look.y) / maxf(delta, 0.001)
	_last_look = look
	_lag = _lag.lerp((turn * 0.012).clampf(-0.05, 0.05), 1.0 - exp(-delta * 10.0))
	_push = lerpf(_push, 0.0, 1.0 - exp(-delta * 9.0))
	var kick := _push * _push
	var pos := _hip.lerp(_aimed, ease_aim)
	var rot := _hip_turn * (1.0 - ease_aim)
	var breathe := Time.get_ticks_msec() * 0.001
	pos += Vector3(sin(breathe * 0.9) * 0.0016, sin(breathe * 1.7) * 0.0026, 0) * (1.0 - ease_aim * 0.7)
	pos += Vector3(sin(player._bob) * 0.008, -absf(cos(player._bob)) * 0.010, 0) * player.speed_share * (1.0 - ease_aim * 0.7)
	# a slow drift, never quite the same twice: slight while held, stronger while the hands are busy, none along the sights
	var busy := _busy_sway * (1.0 - ease_aim)
	_busy_sway = lerpf(_busy_sway, float(_v("drift", "reloading" if state.phase == GunState.RELOADING else "holding")), 1.0 - exp(-delta * 3.0))
	pos += Vector3(_wander(breathe, 0.0), _wander(breathe, 4.0) * 0.8, _wander(breathe, 9.0) * 0.6) * float(_v("drift", "metres")) * busy
	rot += Vector3(_wander(breathe, 13.0), _wander(breathe, 17.0), _wander(breathe, 23.0) * 1.6) * deg_to_rad(float(_v("drift", "degrees"))) * busy
	if player.is_sprinting():
		pos += Vector3(-0.05, -0.05, 0.03)
		rot += Vector3(-0.28, 0.55, 0.12)
	pos.y -= stow * 0.34
	rot.x -= stow * 0.7
	pos.z += kick * float(_v("recoil", "push_back"))
	rot.x += kick * 0.11
	rot += Vector3(-_lag.y, -_lag.x, _lag.x * 0.6)

	var bolt := _bolt_rest
	var mag := _mag_rest
	var p := state.progress()
	var fetch := Vector3.INF  ## where the hand is that brings rounds
	if action != "bolt" and _since_shot < 0.09:  # the bolt flies back and forth by itself
		bolt.origin.z += sin(_since_shot / 0.09 * PI) * _travel
	elif state.phase == GunState.BOLTING and action == "bolt":
		var delay: float = _v("handling", "bolt_delay") / state.bolt_time
		bolt = _bolt_at(clampf((p - delay) / (1.0 - delay), 0.0, 1.0))
		var arc := sin(clampf((p - delay) / (1.0 - delay), 0.0, 1.0) * PI)
		rot += Vector3(0.02, 0.05, -0.16) * arc * (1.0 - ease_aim)
	elif state.phase == GunState.RELOADING:
		var tilt := smoothstep(0.0, 0.14, p) * (1.0 - smoothstep(0.86, 1.0, p))
		pos += (Hands.SHOWN[hands.style][0] as Vector3) * tilt
		rot += (Hands.SHOWN[hands.style][1] as Vector3) * tilt
		# and it is never still: nose down while the magazine leaves, turned to look into the well, up to meet the new one, then swung back
		var leaves := smoothstep(0.10, 0.24, p) * (1.0 - smoothstep(0.26, 0.44, p))
		var looks := smoothstep(0.30, 0.46, p) * (1.0 - smoothstep(0.56, 0.72, p))
		var turns := smoothstep(0.64, 0.78, p) * (1.0 - smoothstep(0.84, 1.0, p))
		pos += Vector3(0.010 * leaves - 0.012 * looks, 0.010 * looks - 0.012 * leaves, 0.018 * looks) * tilt
		rot += Vector3(0.08 * looks - 0.07 * leaves - 0.03 * turns, 0.05 * looks - 0.04 * turns, 0.10 * leaves - 0.12 * looks + 0.09 * turns) * tilt
		# the gun gives when hands work on it: the magazine tugged out and slapped in, the bolt pulled and let go
		var tug := _knock(p, 0.185) * 0.6 if _rounds == 0 else 0.0
		var slap := _knock(p, 0.625) if _rounds == 0 else _knock(fposmod(p - 0.20, 0.52 / _rounds) * _rounds, 0.33) * 0.35 if p > 0.20 and p < 0.72 else 0.0
		var pull := _knock(p, 0.83) if hands.style != "mag" else 0.0
		var home := _knock(p, 0.92) if hands.style != "mag" else 0.0
		pos += Vector3(0.0, -0.010 * tug + 0.014 * slap, 0.012 * pull - 0.008 * home)
		rot += Vector3(-0.035 * tug + 0.055 * slap - 0.03 * pull + 0.02 * home, 0.02 * pull, 0.05 * tug - 0.05 * slap + 0.03 * pull)
		var out := smoothstep(0.17, 0.32, p) * (1.0 - smoothstep(0.46, 0.63, p))
		var k := clampf((p - 0.76) / 0.16, 0.0, 1.0)
		if _rounds > 0:  # one by one: the hand fetches each, presses it in and goes back empty
			var q := fposmod(p - 0.20, 0.52 / _rounds) / (0.52 / _rounds) if p > 0.20 and p < 0.72 else 0.9 if p >= 0.72 else 0.0
			var away := 1.0 - smoothstep(0.22, 0.62, q)
			fetch = _mag_out * maxf(away, smoothstep(0.76, 1.0, q) if p < 0.72 - 0.13 / _rounds else 0.0)
			mag.origin += _mag_out * (away if p > 0.235 and p < 0.72 else 0.0)
		else:
			mag.origin += _mag_out * out
		bolt = _bolt_at(k)
		if action == "bolt" and _rounds > 0:  # open first, shut when the rounds are in
			bolt = _bolt_at(clampf((p - 0.09) / 0.11, 0.0, 1.0) * 0.5 + clampf((p - 0.78) / 0.13, 0.0, 1.0) * 0.5)
		elif action != "bolt":
			bolt = _bolt_rest.translated(Vector3(0, 0, sin(k * PI) * _travel))
	_bolt.transform = bolt
	_magazine.transform = mag
	model.transform = model.transform.interpolate_with(Transform3D(Basis.from_euler(rot), pos), 1.0 - exp(-delta * 26.0))
	if hands.visible:
		var bolting := -1.0
		if state.phase == GunState.BOLTING and action == "bolt":
			var wait: float = _v("handling", "bolt_delay") / state.bolt_time
			bolting = clampf((p - wait * 0.6) / (1.0 - wait * 0.6), 0.0, 1.0)
		hands.follow(delta, model.transform, bolt, mag if fetch == Vector3.INF else _mag_rest.translated(fetch), p if state.phase == GunState.RELOADING else -1.0, bolting, _since_shot, ease_aim > 0.12)
		hands.blow(delta, wind.velocity if wind else Vector3.ZERO, player.get_real_velocity(), look, global_basis, kick)


## Slow and uneven, between about -1 and 1.
static func _wander(t: float, seed_: float) -> float:
	return 0.55 * sin(t * 0.71 + seed_) + 0.30 * sin(t * 1.37 + seed_ * 2.3) + 0.15 * sin(t * 2.59 + seed_ * 3.7)


## A short push at `at`, quick to come and slower to go.
static func _knock(p: float, at: float) -> float:
	var d := (p - at) / (0.012 if p < at else 0.035)
	return exp(-d * d)


## Bolt motion, k from 0 to 1: lift, pull back, push forward, lock down.
func _bolt_at(k: float) -> Transform3D:
	var lift := smoothstep(0.0, 0.18, k) * (1.0 - smoothstep(0.82, 1.0, k))
	var back := smoothstep(0.18, 0.46, k) * (1.0 - smoothstep(0.54, 0.82, k))
	var t := _bolt_rest
	t.basis = t.basis * Basis(Vector3.FORWARD, -lift * 1.15)
	t.origin.z += back * _travel
	return t
