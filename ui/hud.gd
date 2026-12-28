class_name Hud
extends CanvasLayer
## Text on screen during play. Holds no game rules.

var game: Game
var _debug_on := false
var _worst := 0.0
var _clock := 0.0

@onready var scope: ScopeView = $Scope


func setup(g: Game) -> void:
	game = g
	scope.setup(g)


func hit_marker(head: bool) -> void:
	$HitMarker.flash(head)
	Sfx.play("hit_marker_head" if head else "hit_marker", -4.0)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("debug_fps"):
		_debug_on = not _debug_on
		$Debug.visible = _debug_on
		RenderingServer.viewport_set_measure_render_time(game.get_viewport().get_viewport_rid(), _debug_on)
	elif event.is_action_pressed("debug_bullet_paths"):
		game.bullets.toggle_paths()
	elif event.is_action_pressed("debug_freeze_wind"):
		game.wind.frozen = not game.wind.frozen
	elif event.is_action_pressed("debug_refill_ammo"):
		game.rifle.reset()


func _process(delta: float) -> void:
	var s := game.rifle.state
	$Ammo.text = "%d / %d" % [s.magazine, s.reserve]
	_worst = maxf(_worst, delta)
	_clock += delta
	if _debug_on and _clock > 0.5:
		var vp := game.get_viewport().get_viewport_rid()
		$Debug.text = "%d fps   worst %.1f ms   CPU %.1f ms\n%d draw calls   %.1f M triangles   %d MB video memory\nwind %s" % [
			Engine.get_frames_per_second(), _worst * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu(),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, "frozen" if game.wind.frozen else "changing"]
		_worst = 0.0
		_clock = 0.0
