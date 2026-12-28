class_name Game
extends Node3D
## Runs one play session: wires the parts together, warms everything up, handles pause and restart.

signal resumed
signal player_died

const SUN_AZIMUTH := 130.0
const SUN_ELEVATION := 49.8

var wind := Wind.new(Data.wind)
var playing := false
var spawn := Vector3.ZERO
var _road: PackedVector3Array
var _creak := 6.0
var hud: Hud  ## set before the level enters the tree; lives outside the 3D view

@onready var player: Player = $Player
@onready var weapons: Weapons = $Player/Camera/Weapons
@onready var rifle: Rifle = $Player/Camera/Weapons/Rifle
@onready var bullets: Bullets = $Bullets
@onready var effects: Effects = $Effects
@onready var gore: Gore = $Gore
@onready var horde: Horde = $Horde
@onready var sun: DirectionalLight3D = $Sun
@onready var environment: Environment = $Environment.environment
@onready var shimmer: MeshInstance3D = $Shimmer
@onready var waves: WaveLoop = $Waves
@onready var crates: Crates = $Crates
var box := GunBox.new()


## Test runs are started with --window.
static func is_test() -> bool:
	return "--window" in OS.get_cmdline_user_args()


## Keys that hand out guns, money and ammo work only in test runs or when started with --cheats:
## in a normal game they are too easy to press by accident.
static func cheats() -> bool:
	return is_test() or "--cheats" in OS.get_cmdline_user_args()


func _ready() -> void:
	var az := deg_to_rad(SUN_AZIMUTH)
	var el := deg_to_rad(SUN_ELEVATION)
	sun.look_at_from_position(Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)), Vector3.ZERO)
	Ground.setup($Desert/GroundBody.get_child(0).shape)
	spawn = Vector3(0, Ground.height(0, -11) + 0.05, -11)
	player.place(spawn, 0.0)
	weapons.setup(player, bullets)
	bullets.setup(Ballistics.new(Data.rifle), wind)
	bullets.hit.connect(_on_hit)
	rifle.fired.connect(func() -> void: effects.muzzle_blast(rifle.muzzle.global_transform if not rifle.scoped
			else player.camera.global_transform.translated_local(Vector3(0, -0.12, -1.6)), rifle.flash))
	rifle.scope_changed.connect(_on_scope_changed)
	effects.setup(wind)
	horde.setup(self)
	bullets.horde = horde
	player.horde = horde
	horde.struck_player.connect(_on_struck)
	_road = $Desert/Road.get_meta("line")
	player.on_road = func(at: Vector3) -> bool: return _road_distance(at) < 3.1
	add_child(box)
	box.setup(self)
	crates.setup(self)
	waves.setup(self)
	hud.setup(self)
	Settings.changed.connect(_apply_quality)
	_apply_quality()
	Sfx.attach(player.camera, self)
	Sfx.loop("wind_loop", -20.0)


func _apply_quality() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = Settings.graphics("render_scale")
	RenderingServer.directional_shadow_atlas_set_size(Settings.graphics("shadow_size"), true)
	environment.ssao_enabled = Settings.graphics("ambient_occlusion")
	environment.glow_enabled = Settings.graphics("glow")
	shimmer.visible = Settings.graphics("heat_shimmer")
	vp.mesh_lod_threshold = Settings.graphics("detail_threshold")
	_on_scope_changed(rifle.scoped)


## Looking through the scope needs detail far away in a narrow cone; otherwise only nearby.
func _on_scope_changed(scoped: bool) -> void:
	if scoped:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		focus_shadows(hud.scope.focus)
	else:
		sun.directional_shadow_max_distance = Settings.graphics("shadow_distance")
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Settings.graphics("shadow_splits") == 4 \
				else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_split_1 = 0.1
		sun.directional_shadow_split_2 = 0.2
		sun.directional_shadow_split_3 = 0.5
	var reach: float = Settings.graphics("scrub_distance")
	for mmi: MultiMeshInstance3D in $Desert/Scatter.get_children():
		var share: float = mmi.get_meta("range")
		if share > 0.0:
			mmi.visibility_range_end = 0.0 if scoped and share > 0.4 else (reach * share if not scoped else 260.0)
	hud.scope.set_active(scoped)


func _road_distance(at: Vector3) -> float:
	var best := 1e9
	for p in _road:
		best = minf(best, Vector2(p.x - at.x, p.z - at.z).length_squared())
	return sqrt(best)


## The wrecks groan in the wind now and then, from somewhere along the road.
func _creak_wrecks(delta: float) -> void:
	_creak -= delta * (0.5 + wind.speed / 8.0)
	if _creak > 0.0 or not playing:
		return
	_creak = randf_range(5.0, 14.0)
	var from := _road[randi() % _road.size()]
	if from.distance_to(player.global_position) < 170.0:
		Sfx.play_at("metal_creak", from + Vector3.UP, 0.0, 0.15)


## Through the scope a thin slice of the world fills the view, so one shadow map is spent on just that slice.
func focus_shadows(distance: float) -> void:
	var reach := minf(distance + 220.0, 520.0)
	sun.directional_shadow_max_distance = reach
	sun.directional_shadow_split_1 = maxf(distance - 35.0, 12.0) / reach
	sun.directional_shadow_split_2 = (distance + 35.0) / reach
	sun.directional_shadow_split_3 = (distance + 110.0) / reach


func _process(delta: float) -> void:
	wind.advance(delta)
	_creak_wrecks(delta)
	Sfx.set_loop_volume(lerpf(-26.0, -11.0, wind.speed / 9.0))
	var mat: ShaderMaterial = (shimmer.mesh as QuadMesh).material
	var across := player.camera.global_basis.x.dot(wind.velocity)
	mat.set_shader_parameter("drift", mat.get_shader_parameter("drift") - Vector2(across * delta * 0.25, 0.0) if mat.get_shader_parameter("drift") else Vector2(0.001, 0))


func _on_hit(info: Dictionary) -> void:
	if info.collider is Zombie:
		hud.hit_marker(info.part == Wounds.HEAD)
		horde.hit(info)
		return
	if crates.is_ancestor_of(info.collider):
		effects.impact(info.position, info.normal, "steel", info.velocity)
		effects.mark(info.position, info.normal, info.collider)
		Sfx.play_at("steel_hit", info.position, 6.0)
	else:
		var what: String = {"RockBody": "rock", "MetalBody": "steel"}.get(info.collider.name, "sand")
		effects.impact(info.position, info.normal, what, info.velocity)
		if what == "steel":
			effects.mark(info.position, info.normal, info.collider)
		Sfx.play_at(what + "_hit", info.position, 4.0)


func _on_struck(damage: float, from: Vector3) -> void:
	if player.health.is_dead():
		return
	hud.hurt_flash()
	if player.hurt(damage, from):
		player.controls_on = false
		playing = false
		Sfx.play("player_death")
		waves.over()
		player_died.emit()


func restart() -> void:
	bullets.clear_all()
	horde.clear_all()
	gore.clear_all()
	crates.clear_all()
	box.clear()
	waves.reset()
	player.revive()
	player.place(spawn, 0.0)
	weapons.reset()


func set_playing(on: bool) -> void:
	playing = on
	player.controls_on = on
	if not is_test():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on:
		waves.begin()
		resumed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if playing and event.is_action_pressed("buy_ammo"):
		box.buy_ammo()
	elif playing and event.is_action_pressed("interact") and not box.use() and weapons.ready_():
		var rounds := crates.take(player.global_position)
		if rounds:
			rifle.state.add_ammo(rounds)
			Sfx.play("ammo_pickup", -2.0)


## First launch: time each preset in the most demanding view and keep the best safe one.
func _pick_preset() -> void:
	var limit: float = Data.graphics.get_value("general", "auto_frame_ms")
	var best := "low"
	player.yaw = 0.0
	player.pitch = -0.1
	horde.clear_all()
	for i in int(Data.zombies.get_value("crowd", "most_alive")):
		horde.spawn_around(8.0 + i, 10.0 + i, 0.0, 0.5)
	var vsync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for p: String in Settings.PRESETS:
		Settings.preset = p
		Settings.apply()
		for f in 25:
			await get_tree().process_frame
		var from := Time.get_ticks_usec()
		for f in 70:
			await get_tree().process_frame
		var ms := (Time.get_ticks_usec() - from) / 70000.0
		print("preset %s: %.1f ms per frame" % [p, ms])
		if ms > limit:
			break
		best = p
	DisplayServer.window_set_vsync_mode(vsync)
	Settings.preset = best
	Settings.needs_test = false
	Settings.apply()
	print("picked preset ", best)


## Draws every material and effect behind the loading screen, so nothing compiles during play.
func warm_up(report: Callable) -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	crates.restock(waves.plan, 1, 0)
	var steps := 24
	var db := AudioServer.get_bus_volume_db(0)
	AudioServer.set_bus_volume_db(0, -80.0)
	player.health.god = true
	for i in steps:
		player.yaw = TAU * i / 8.0
		player.pitch = -0.25 if i % 2 else 0.0
		rifle.aim_override = i >= 12
		rifle._aim = 1.0 if i >= 12 else 0.0
		rifle.zoom_index = i % 5
		if i % 4 == 0:
			var at := player.camera.global_transform.translated_local(Vector3(0, 0, -6)).origin
			effects.impact(at, Vector3.UP, "steel", Vector3.DOWN)
			effects.impact(at, Vector3.UP, "sand", Vector3.DOWN)
			effects.mark(at, Vector3.UP, self)
			effects.muzzle_blast(player.camera.global_transform)
			hud.hit_marker(i % 8 == 0)
		_warm_zombies(i)
		for f in 3:
			await get_tree().process_frame
		report.call(float(i + 1) / steps)
	rifle.aim_override = false
	rifle._aim = 0.0
	if Settings.needs_test:
		await _pick_preset()
	rifle.zoom_index = Data.rifle.get_value("scope", "starting_zoom")
	player.health.god = false
	restart()
	for f in 20:
		await get_tree().process_frame
	AudioServer.set_bus_volume_db(0, db)


## Shows every zombie, wound, gib and gun state once.
func _warm_zombies(i: int) -> void:
	var ahead := -player.camera.global_basis.z
	var at := player.global_position + Vector3(ahead.x, 0, ahead.z).normalized() * 7.0
	if i < 12:
		for n in 5:
			horde.spawn(at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), horde.types[n % horde.types.size()])
	crates._place(crates._crates[0], Vector2(at.x, at.z), 10)
	if i >= 12 and i < 12 + BoxGuns.ids().size():  # each gun from the box, in hand and lying on it
		rifle.hold(BoxGuns.ids()[i - 12])
		rifle._aim = 0.0
		rifle.aim_override = false
		box._show(BoxGuns.ids()[i - 12])
		box.global_position = at
	elif i == 12 + BoxGuns.ids().size():
		rifle.hold(weapons.held)
		box.position = box.home
	for part in Wounds.PARTS:
		var z: Zombie = horde._live.pick_random() if horde._live else null
		if z and z.alive():
			horde.hit({"collider": z, "part": part, "damage": 100.0, "position": z.part_position(part), "velocity": ahead})
