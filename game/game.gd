class_name Game
extends Node3D
## Runs one play session: wires the parts together, warms everything up, handles pause and restart.

signal resumed

const SUN_AZIMUTH := 130.0
const SUN_ELEVATION := 49.8

var wind := Wind.new(Data.wind)
var playing := false
var spawn := Vector3.ZERO
var hud: Hud  ## set before the level enters the tree; lives outside the 3D view

@onready var player: Player = $Player
@onready var rifle: Rifle = $Player/Camera/Rifle
@onready var bullets: Bullets = $Bullets
@onready var effects: Effects = $Effects
@onready var sun: DirectionalLight3D = $Sun
@onready var environment: Environment = $Environment.environment
@onready var shimmer: MeshInstance3D = $Shimmer
@onready var shooting_range: ShootingRange = $Range


func _ready() -> void:
	var az := deg_to_rad(SUN_AZIMUTH)
	var el := deg_to_rad(SUN_ELEVATION)
	sun.look_at_from_position(Vector3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)), Vector3.ZERO)
	Ground.setup($Desert/GroundBody.get_child(0).shape)
	spawn = Vector3(0, Ground.height(0, -11) + 0.05, -11)
	player.place(spawn, 0.0)
	rifle.player = player
	rifle.bullets = bullets
	bullets.setup(Ballistics.new(Data.rifle), wind)
	bullets.hit.connect(_on_hit)
	rifle.fired.connect(func() -> void: effects.muzzle_blast(rifle.muzzle.global_transform if not rifle.scoped
			else player.camera.global_transform.translated_local(Vector3(0, -0.12, -1.6))))
	rifle.scope_changed.connect(_on_scope_changed)
	effects.setup(wind)
	hud.setup(self)
	Settings.changed.connect(_apply_quality)
	_apply_quality()
	Sfx.attach(player.camera, self)
	Sfx.loop("wind_loop", -20.0)


func _apply_quality() -> void:
	var vp := get_viewport()
	vp.scaling_3d_scale = Settings.graphics("render_scale")
	RenderingServer.directional_shadow_atlas_set_size(Settings.graphics("shadow_size"), true)
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Settings.graphics("shadow_splits") == 4 \
			else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	environment.ssao_enabled = Settings.graphics("ambient_occlusion")
	environment.glow_enabled = Settings.graphics("glow")
	shimmer.visible = Settings.graphics("heat_shimmer")
	vp.mesh_lod_threshold = Settings.graphics("detail_threshold")
	_on_scope_changed(rifle.scoped)


## Looking through the scope needs detail far away in a narrow cone; otherwise only nearby.
func _on_scope_changed(scoped: bool) -> void:
	sun.directional_shadow_max_distance = 520.0 if scoped else float(Settings.graphics("shadow_distance"))
	var reach: float = Settings.graphics("scrub_distance")
	for mmi: MultiMeshInstance3D in $Desert/Scatter.get_children():
		var share: float = mmi.get_meta("range")
		if share > 0.0:
			mmi.visibility_range_end = 0.0 if scoped and share > 0.4 else (reach * share if not scoped else 260.0)
	hud.scope.set_active(scoped)


func _process(delta: float) -> void:
	wind.advance(delta)
	Sfx.set_loop_volume(lerpf(-26.0, -11.0, wind.speed / 9.0))
	var mat: ShaderMaterial = (shimmer.mesh as QuadMesh).material
	var across := player.camera.global_basis.x.dot(wind.velocity)
	mat.set_shader_parameter("drift", mat.get_shader_parameter("drift") - Vector2(across * delta * 0.25, 0.0) if mat.get_shader_parameter("drift") else Vector2(0.001, 0))


func _on_hit(info: Dictionary) -> void:
	var target: Node = info.collider
	while target and not target is RangeTarget:
		target = target.get_parent()
	if target:
		var zone: String = target.take_hit(info)
		effects.impact(info.position, info.normal, "steel", info.velocity)
		effects.mark(info.position, info.normal, info.collider)
		Sfx.play_at("steel_hit", info.position, 12.0)
		hud.hit_marker(zone == "head")
	else:
		var rock: bool = info.collider.name == "RockBody"
		effects.impact(info.position, info.normal, "rock" if rock else "sand", info.velocity)
		Sfx.play_at("rock_hit" if rock else "sand_hit", info.position, 4.0)


func restart() -> void:
	bullets.clear_all()
	player.stance = Player.Stance.STAND
	player.place(spawn, 0.0)
	rifle.reset()


func set_playing(on: bool) -> void:
	playing = on
	player.controls_on = on
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on:
		resumed.emit()


## First launch: time each preset in the most demanding view and keep the best safe one.
func _pick_preset() -> void:
	var limit: float = Data.graphics.get_value("general", "auto_frame_ms")
	var best := "low"
	player.yaw = 0.0
	player.pitch = -0.1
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
	shooting_range.build(spawn + Vector3.UP * 1.68)
	for t in shooting_range.moving:
		effects.add_trail(t)
	var steps := 24
	var db := AudioServer.get_bus_volume_db(0)
	AudioServer.set_bus_volume_db(0, -80.0)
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
		for f in 3:
			await get_tree().process_frame
		report.call(float(i + 1) / steps)
	rifle.aim_override = false
	rifle._aim = 0.0
	if Settings.needs_test:
		await _pick_preset()
	rifle.zoom_index = Data.rifle.get_value("scope", "starting_zoom")
	restart()
	for f in 20:
		await get_tree().process_frame
	AudioServer.set_bus_volume_db(0, db)
