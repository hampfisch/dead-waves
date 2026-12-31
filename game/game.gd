class_name Game
extends Node3D
## Runs one play session: wires the parts together, warms everything up, handles pause and restart.

signal resumed
signal player_died

var wind := Wind.new(Data.wind)
var playing := false
var _wants := false  ## no menu is open, even while the player lies on the ground
var spawn := Vector3.ZERO  ## where a run begins
var spawn_facing := 0.0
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
var _shimmers := true
@onready var waves: WaveLoop = $Waves
@onready var crates: Crates = $Crates
var box := GunBox.new()
var building := Building.new()
var church := Building.new()  ## building 2, across the highway
var buildings := Buildings.new()
var turrets := Turrets.new()
var drops := Drops.new()
var tank := Tank.new()
var lamps := Lamps.new()
var rays := Rays.new()
var trails := AirTrails.new()
var wall_gun := WallGun.new()
var wall_guns: Array[WallGun] = [wall_gun, WallGun.new(), WallGun.new()]
var perks := Perks.new()
var day := DayTime.new()
var cheats_menu := Cheats.new()  ## behind the god mode menu


## Test runs are started with --window.
static func is_test() -> bool:
	return "--window" in OS.get_cmdline_user_args()


## Keys that hand out guns, money and ammo work only in test runs or when started with --cheats:
## in a normal game they are too easy to press by accident.
static func cheats() -> bool:
	return is_test() or "--cheats" in OS.get_cmdline_user_args()


## Runs begin here: metres to the side and in front of the building's middle, looking at its doors. No place given: out in the open, as most tests want it.
func start_at(beside := Vector2.INF) -> void:
	spawn = Vector3(0, 0, -11)
	spawn_facing = 0.0
	if beside != Vector2.INF:
		spawn = building.to_global(Vector3(beside.x, 0, beside.y))
		spawn_facing = building.rotation.y
	spawn.y = Ground.height(spawn.x, spawn.z) + 0.05
	player.place(spawn, spawn_facing)


func _ready() -> void:
	cheats_menu.setup(self)
	add_child(cheats_menu)
	Ground.setup($Desert/GroundBody.get_child(0).shape)
	weapons.setup(player, bullets)
	weapons.rifle.wind = wind
	bullets.setup(Ballistics.new(Data.rifle), wind)
	add_child(trails)
	trails.setup(bullets)
	bullets.hit.connect(_on_hit)
	rifle.fired.connect(func() -> void: effects.muzzle_blast(rifle.muzzle.global_transform if not rifle.scoped
			else player.camera.global_transform.translated_local(Vector3(0, -0.12, -1.6)), rifle.flash, rifle.flash_colour))
	rifle.scope_changed.connect(_on_scope_changed)
	effects.setup(wind)
	horde.setup(self)
	add_child(building)
	building.setup(self)
	add_child(church)
	church.setup(self, "church")
	buildings.all = [building, church]
	horde.buildings = buildings
	Ground.buildings = buildings
	start_at(Data.player.get_value("start", "beside_building"))
	bullets.horde = horde
	player.horde = horde
	horde.struck_player.connect(_on_struck)
	player.fell.connect(_on_fell)
	horde.caught_inside.connect(caught_inside)
	_road = $Desert/Road.get_meta("line")
	player.ground = func(at: Vector3) -> String: return "step_floor" if buildings.inside(at) else ("step_road" if _road_distance(at) < 3.1 else "step_sand")
	player.on_road = func(at: Vector3) -> bool: return buildings.inside(at) or _road_distance(at) < 3.1
	for i in wall_guns.size():
		if i:
			wall_guns[i].section = "wall_gun_%d" % (i + 1)
		building.add_child(wall_guns[i])
		wall_guns[i].setup(self)
	building.add_child(perks)
	Coop.game = self
	perks.setup(self)
	add_child(box)
	box.setup(self, building.spot(building.plan.gun_box), building.rotation.y + float(building.plan.gun_box[2]))
	crates.setup(self)
	add_child(drops)
	drops.setup(self)
	add_child(tank)
	tank.setup(self)
	horde.tank = tank
	horde._ray.exclude = [tank.body.get_rid()]
	add_child(rays)
	rays.setup(self)
	add_child(turrets)
	turrets.setup(self, building.spot(building.plan.turret_box), building.rotation.y + float(building.plan.turret_box[2]))
	var stands: Array = []
	for kind: String in Turrets.MODEL:
		var at: Array = Data.turrets.get_value(kind + ".shop", "at")
		stands.append(at)
		turrets.add_shop(kind, building.spot(at), building.rotation.y + deg_to_rad(at[2]))
	for s: Array in stands + [building.plan.gun_box, building.plan.turret_box]:
		building.block(int(s[3]), Rect2(s[0] - 0.9, s[1] - 0.6, 1.8, 1.2))
	horde.turrets = turrets
	add_child(lamps)
	lamps.setup(self)
	waves.setup(self)
	add_child(day)
	day.setup(self)
	waves.cleared.connect(turrets.clear_dead)
	waves.coming.connect(func(n: int) -> void:
		hud.wave_show.play(n)
		turrets.pay_out())
	hud.setup(self)
	Settings.changed.connect(_apply_quality)
	_apply_quality()
	Sfx.attach(player.camera, self)
	Sfx.loop("wind_loop", -20.0)


func _apply_quality() -> void:
	var vp := get_viewport()
	var simple: bool = Settings.graphics("edge_smoothing") == "simple"
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if simple else Viewport.SCALING_3D_MODE_METALFX_TEMPORAL
	vp.use_taa = simple
	vp.scaling_3d_scale = Settings.graphics("render_scale")
	RenderingServer.directional_shadow_atlas_set_size(Settings.graphics("shadow_size"), true)
	environment.ssao_enabled = Settings.graphics("ambient_occlusion")
	environment.glow_enabled = Settings.graphics("glow")
	_shimmers = Settings.graphics("heat_shimmer")
	vp.mesh_lod_threshold = Settings.graphics("detail_threshold")
	_on_scope_changed(rifle.scoped)


func _on_scope_changed(scoped: bool) -> void:
	_far_view(scoped)
	hud.scope.set_active(scoped)


## Looking through a scope or gun sight needs detail far away in a narrow cone; otherwise only nearby.
func _far_view(scoped: bool) -> void:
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
	Sfx.set_loop_volume(lerpf(-26.0, -11.0, wind.speed / 9.0) - 7.0 * day.inside)
	var mat: ShaderMaterial = (shimmer.mesh as QuadMesh).material
	# without a scope it bends the picture by a fifth of a pixel and costs 2 ms; at night there is none
	shimmer.visible = _shimmers and player.camera.fov < 40.0 and float(mat.get_shader_parameter("strength")) > 0.0
	var across := player.camera.global_basis.x.dot(wind.velocity)
	mat.set_shader_parameter("drift", mat.get_shader_parameter("drift") - Vector2(across * delta * 0.25, 0.0) if mat.get_shader_parameter("drift") else Vector2(0.001, 0))


func _on_hit(info: Dictionary) -> void:
	if info.ghost and (info.ray or info.collider is Zombie):
		if info.ray:
			rays.explode(info.position, info.normal, info.from, true)
		elif info.by and info.by.kind == "heavy":
			tank.blast.small(info.position, info.normal, false)
		return
	if info.shell:
		tank.blast.explode(info.position, info.normal, info.from)
		Coop.things.tell_blast(info.position, info.normal)
		return
	if info.ray:
		rays.explode(info.position, info.normal, info.from)  # then the one it hit takes the bolt itself
	if info.by and info.by.kind == "heavy":
		tank.blast.small(info.position, info.normal, not info.collider is Zombie)
	if info.collider is Zombie:
		if not info.by:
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
	if tank.manned:  # they beat on the armour and claw at the hatches
		damage *= Data.tank.get_value("armour", "gets_through")
		Sfx.play_at("steel_hit", from + Vector3.UP, 0.0, 0.1, 0.6)
		tank.rock(0.12)
	_harm(damage, from)


## From the third floor or higher: down to half health, or dead with no more than that.
func _on_fell() -> void:
	if player.health.is_dead():
		return
	hud.hurt_flash()
	var left := player.health.maximum * float(Data.player.get_value("fall", "leaves"))
	_harm(player.health.value - left if player.health.value > left else 1e6, player.global_position)


## A zombie has climbed into the tank: nobody survives that.
func caught_inside() -> void:
	if tank.taken:  # a friend sits in there
		Coop.things.caught(tank.taken)
		return
	if player.health.is_dead():
		return
	hud.hurt_flash()
	Sfx.play("zombie_attack", 4.0)
	_harm(1e6, tank.global_position)


func _harm(damage: float, from: Vector3) -> void:
	if player.hurt(damage, from):
		Sfx.play("player_death")
		if Coop.on():  # the others fight on, and can help
			Coop.fallen.fall()
			return
		player.controls_on = false
		playing = false
		waves.over()
		player_died.emit()


## In a game with a friend: whether this player can do anything has changed.
func back_in() -> void:
	playing = _wants and (not player.health.is_dead() or player.floored)
	player.controls_on = playing


func restart() -> void:
	bullets.clear_all()
	rays.clear_all()
	horde.clear_all()
	gore.clear_all()
	crates.clear_all()
	drops.clear_all()
	box.clear()
	building.reset()
	church.reset()
	perks.reset()
	turrets.reset()
	lamps.reset()
	tank.reset()
	waves.reset()
	day.jump(1)
	hud.casino.reset()
	hud.wave_show.stop()
	player.revive()
	player.place(spawn, spawn_facing)
	weapons.reset()
	Coop.new_run()


func set_playing(on: bool) -> void:
	_wants = on
	if Coop.on():
		back_in()
	else:
		playing = on
		player.controls_on = on
	if not is_test():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	if on:
		waves.begin()
		resumed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if player.floored or Coop.fallen.near:  # on the ground, or the use key helps a friend up
		return
	if playing and event.is_action_pressed("buy_ammo") and not tank.manned:
		if not wall_guns.any(func(g: WallGun) -> bool: return g.buy_ammo()):
			box.buy_ammo()
	elif playing and event.is_action_pressed("interact") and not (not turrets.carrying and not lamps.carrying and tank.use()) and not (turrets.carrying and turrets.use()) and not (lamps.carrying and lamps.use()) and not box.use() \
			and not wall_guns.any(func(g: WallGun) -> bool: return g.use()) and not perks.use() and not building.use() and not turrets.use() and not lamps.use() and weapons.ready_():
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
	tank.park()
	crates.restock(waves.plan, 1, 0)
	var steps := 26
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
			rays.explode(at, Vector3.UP, at)
			bullets.fire(player.camera.global_position, player.camera.global_basis, 0.0, rifle._built["ray"].flight, 1, false, null, true)
			bullets.fire(player.camera.global_position, player.camera.global_basis, 0.0)
			hud.hit_marker(i % 8 == 0)
		_warm_zombies(i)
		_warm_tank(i)
		_warm_building(i)
		for f in 3:
			await get_tree().process_frame
		report.call(float(i + 1) / steps, _warming(i + 1))
	rifle.aim_override = false
	rifle._aim = 0.0
	turrets.reset()
	lamps.reset()
	player.place(spawn, spawn_facing)
	if Settings.needs_test:
		await _pick_preset()
	rifle.zoom_index = Data.rifle.get_value("scope", "starting_zoom")
	player.health.god = false
	restart()
	for f in 20:
		await get_tree().process_frame
	AudioServer.set_bus_volume_db(0, db)


## What the next picture of the warm-up shows, for the loading screen.
func _warming(i: int) -> String:
	if i < 12:
		return "Waking the dead: %s" % horde.types[i % horde.types.size()]
	if i < 12 + BoxGuns.ids().size():
		return "Loading and cocking the %s" % BoxGuns.title(BoxGuns.ids()[i - 12])
	return ["Winding up the turrets", "Lighting the lamps", "Rolling out the Sherman", "Opening the ruin", "Setting the sun"][i % 5]


## Draws the building's inside, a firing turret and the one being placed.
func _warm_building(i: int) -> void:
	var at := player.camera.global_transform.translated_local(Vector3(0, -0.5, -5)).origin
	if i % 8 == 1:
		for kind: String in Turrets.PIVOT:
			var t := turrets.set_down(Transform3D(Basis(), at - player.camera.global_basis.x * ({"": 0.0, "heavy": 2.0, "mini": -1.6}[kind])), kind)
			if t and t.kind == "mini":
				turrets._tracers.set_instance_transform(0, Transform3D(Basis(), at))
				turrets._tracers.visible_instance_count = 1
			if t:
				t.flash.visible = true
				t.flare = 1.0
		var l := lamps.set_down(Transform3D(Basis(), at + player.camera.global_basis.x))
		if l:  # burning, whatever the hour
			l.light.visible = true
			l.light.light_energy = 1.0
			l.halo.visible = true
	lamps._ghost.visible = i % 8 == 2
	lamps._ghost.global_position = at
	turrets.carrying = i % 8 == 2
	for g: Node3D in turrets._ghosts.values():
		g.visible = i % 8 == 2
		g.global_position = at
	if i >= 20:  # from the middle of the ground floor, then from the aisle of the church
		player.global_position = building.to_global(Vector3(7, 0.1, 0)) if i % 2 else church.to_global(Vector3(0, 0.1, 2))


## Draws the tank, its blasts and its marks once.
func _warm_tank(i: int) -> void:
	var ahead := -player.camera.global_basis.z
	var at := player.global_position + Vector3(ahead.x, 0, ahead.z).normalized() * 12.0
	tank._at = Vector2(at.x, at.z)
	tank.rig.rolled[0] += 1.0
	tank.rig.rolled[1] += 1.0
	if i % 6 == 1:
		tank.blast.muzzle(at + Vector3.UP * 2.0, ahead)
	if i % 6 == 3:
		tank.blast.explode(at + Vector3.UP * 0.1, Vector3.UP, at)
		tank.blast.small(at + Vector3.UP, Vector3.UP, true)
		tank.blast.muzzle_20mm(at + Vector3.UP * 2.0, ahead)
		gore.spray(at + Vector3.UP * 1.5, Vector3.RIGHT, 4.0)
		gore.spray(at + Vector3.UP * 1.5, ahead, 4.0)
		gore.bits(at + Vector3.UP, Vector3.UP, 20, 3.0)
		gore.stain(at, 1.0, 0.5)


## Shows every zombie, wound, gib and gun state once.
func _warm_zombies(i: int) -> void:
	var ahead := -player.camera.global_basis.z
	var at := player.global_position + Vector3(ahead.x, 0, ahead.z).normalized() * 7.0
	if i < 12:
		for n in 5:
			horde.spawn(at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), horde.types[n % horde.types.size()])
	crates._place(crates._crates[0], Vector2(at.x, at.z), 10)
	drops.clear_all()
	drops.drop(at)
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
