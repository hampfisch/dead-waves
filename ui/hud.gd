class_name Hud
extends CanvasLayer
## Text on screen during play. Holds no game rules.

var game: Game
var _debug_on := false
var _worst := 0.0
var _clock := 0.0

var _hurt := 0.0

@onready var _edge: ShaderMaterial = $RedEdge.material
@onready var scope: ScopeView = $Scope


func setup(g: Game) -> void:
	game = g
	scope.setup(g)


func hit_marker(head: bool) -> void:
	$HitMarker.flash(head)
	Sfx.play("hit_marker_head" if head else "hit_marker", -4.0)


func hurt_flash() -> void:
	_hurt = 1.0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_fps"):
		_debug_on = not _debug_on
		$Debug.visible = _debug_on
		RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(), _debug_on)
	elif event.is_action_pressed("debug_next_wave"):
		game.waves.skip_to(game.waves.shown() + 1)
	elif event.is_action_pressed("debug_previous_wave"):
		game.waves.skip_to(game.waves.shown() - 1)
	elif event.is_action_pressed("debug_bullet_paths"):
		game.bullets.toggle_paths()
	elif event.is_action_pressed("debug_freeze_wind"):
		game.wind.frozen = not game.wind.frozen
	elif event.is_action_pressed("debug_box_gun") and Game.cheats():
		game.waves.tested = true
		var all := BoxGuns.ids()
		game.weapons.give(all[(all.find(game.weapons.held) + 1) % all.size()])
	elif event.is_action_pressed("debug_money") and Game.cheats():
		game.waves.tested = true
		game.waves.wallet.money += 1000
	elif event.is_action_pressed("debug_refill_ammo") and Game.cheats():
		game.waves.tested = true
		game.weapons.refill()
	elif event.is_action_pressed("debug_god_mode"):
		game.waves.tested = true
		game.player.health.god = not game.player.health.god
	elif event.is_action_pressed("debug_spawn_horde"):
		game.waves.tested = true
		for i in int(Data.zombies.get_value("crowd", "most_alive")):
			game.horde.spawn_around(20.0, 130.0, 0.0, PI, game.horde.types[i % game.horde.types.size()])
	elif event.is_action_type() and game.horde.types:
		for t in game.horde.types:
			if InputMap.has_action("debug_spawn_" + t) and event.is_action_pressed("debug_spawn_" + t):
				game.waves.tested = true
				game.horde.spawn_around(12.0, 25.0, game.player.yaw, 0.3, t)


func _process(delta: float) -> void:
	var s := game.weapons.current()
	$Ammo.text = "%d / %s" % [s.magazine, "∞" if s.unlimited else str(s.reserve)]
	if game.rifle.gun:
		$Ammo.text = "%s   %s" % [BoxGuns.title(game.rifle.gun), $Ammo.text]
	$Money.text = "$%s" % Score.grouped(game.waves.wallet.money)
	var w := game.waves
	$Wave.text = "WAVE %d" % w.shown()
	$Break.visible = w.state == WaveLoop.BREAK
	if $Break.visible:
		$Break/Countdown.text = "Next wave in %d" % ceili(w.clock)
		$Break/Score.text = "Score  %s" % Score.grouped(w.score.points)
		$Break/Score.visible = w.wave > 0
	_hurt = move_toward(_hurt, 0.0, delta * 2.5)
	var starts: float = Data.player.get_value("health", "red_edge_below")
	var low := clampf(1.0 - game.player.health.share() / starts, 0.0, 1.0)
	_edge.set_shader_parameter("amount", clampf(low + _hurt * 0.35, 0.0, 1.0))
	$RedEdge.visible = low > 0.0 or _hurt > 0.0
	$God.visible = game.player.health.god
	_worst = maxf(_worst, delta)
	_clock += delta
	if _debug_on and _clock > 0.5:
		var vp := game.get_viewport().get_viewport_rid()
		$Debug.text = "%d fps   worst %.1f ms   CPU %.1f ms\n%d draw calls   %.1f M triangles   %d MB video memory\nwind %s   %d zombies, %d left in wave" % [
			Engine.get_frames_per_second(), _worst * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "frozen" if game.wind.frozen else "changing", game.horde.alive_count(), game.waves.left()]
		_worst = 0.0
		_clock = 0.0
