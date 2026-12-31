class_name Hud
extends CanvasLayer
## Text on screen during play. Holds no game rules.

var game: Game
var _debug_on := false
var _worst := 0.0
var _clock := 0.0

var _hurt := 0.0
var _news := Label.new()
var _news_t := 0.0
var tank_view := TankView.new()
var crosshair := Crosshair.new()
var casino := Casino.new()
var _offer := HBoxContainer.new()
var _offer_text := Label.new()
var _offer_key := key_cap("L")
var wave_show := WaveShow.new()
var last_ones := LastOnes.new()
var fallen_view := FallenView.new()
var _turn := Label.new()
var _turn_seen := 0.0

@onready var _edge: ShaderMaterial = $RedEdge.material
@onready var scope: ScopeView = $Scope


func setup(g: Game) -> void:
	game = g
	scope.setup(g)
	tank_view.theme = $Money.theme
	add_child(tank_view)
	move_child(tank_view, 1)
	tank_view.setup(g)
	add_child(crosshair)
	move_child(crosshair, 1)
	crosshair.setup(g)
	casino.theme = $Money.theme
	add_child(casino)
	casino.setup(g)
	add_child(last_ones)
	last_ones.setup(g)
	fallen_view.theme = $Money.theme
	add_child(fallen_view)
	fallen_view.setup(g)
	wave_show.theme = $Money.theme
	add_child(wave_show)
	wave_show.setup()
	$Money.visible = false  # the casino draws it
	_offer.alignment = BoxContainer.ALIGNMENT_CENTER
	_offer.add_theme_constant_override("separation", 14)
	_offer_text.modulate = Casino.GOLD
	_offer.add_child(_offer_text)
	_offer.add_child(_offer_key)  # in plain letters: a blackletter L reads as a bracket
	$Break.add_child(_offer)
	_news.theme = $Money.theme
	_news.add_theme_font_size_override("font_size", 46)
	_news.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_news.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_news.anchor_left = 0.0
	_news.anchor_right = 1.0
	_news.offset_left = 0.0
	_news.offset_right = 0.0
	_news.offset_top = 210.0
	_news.modulate = Color(0.75, 1.0, 0.78, 0.0)
	add_child(_news)
	_turn.theme = $Money.theme
	_turn.text = "Turn around"
	_turn.add_theme_font_size_override("font_size", 74)
	_turn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_turn.offset_top = 300.0
	_turn.modulate = Color(1.0, 0.42, 0.28, 0.0)
	_turn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_turn)


## A key cap in plain letters.
static func key_cap(letter: String) -> Label:
	var cap := Label.new()
	cap.text = letter
	cap.add_theme_font_override("font", ThemeDB.fallback_font)
	cap.add_theme_font_size_override("font_size", 17)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.10, 0.03, 0.03, 0.85)
	back.border_color = Casino.GOLD
	back.set_border_width_all(1)
	back.set_corner_radius_all(4)
	back.content_margin_left = 9.0
	back.content_margin_right = 9.0
	cap.add_theme_stylebox_override("normal", back)
	cap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return cap


func hit_marker(head: bool) -> void:
	$HitMarker.flash(head)
	Sfx.play("hit_marker_head" if head else "hit_marker", -4.0)


## A few words in the middle of the screen that fade by themselves.
func announce(what: String, colour := Color(1.0, 0.80, 0.42)) -> void:
	_news.text = what
	_news.modulate = Color(colour, 0.0)
	_news_t = 2.5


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
		game.cheats_menu.turn("health", not game.player.health.god)
	elif event.is_action_pressed("debug_spawn_horde"):
		game.waves.tested = true
		for i in int(Data.zombies.get_value("crowd", "most_alive")):
			game.horde.spawn_around(20.0, 130.0, 0.0, PI, game.horde.types[i % game.horde.types.size()])
	elif event.is_action_type() and game.horde.types:
		for t in game.horde.types:
			if InputMap.has_action("debug_spawn_" + t) and event.is_action_pressed("debug_spawn_" + t):
				game.waves.tested = true
				game.horde.spawn_around(12.0, 25.0, game.player.yaw, 0.3, t)


## At the end of the map, for as long as somebody looks or walks outwards there.
func _mind_the_edge(delta: float) -> void:
	var at := game.player.global_position
	var lost := game.playing and Ground.out(at.x, at.z) > Ground.TURN
	_turn_seen = move_toward(_turn_seen, 1.0 if lost else 0.0, delta * 3.0)
	_turn.modulate.a = _turn_seen * (0.82 + 0.18 * sin(Time.get_ticks_msec() * 0.006))


func _process(delta: float) -> void:
	_mind_the_edge(delta)
	var s := game.weapons.current()
	$Ammo.text = "%d / %s" % [s.magazine, "∞" if s.unlimited else str(s.reserve)]
	if game.rifle.gun:
		$Ammo.text = "%s   %s" % [BoxGuns.title(game.rifle.gun), $Ammo.text]
	if game.tank.manned:
		$Ammo.text = "75 mm   %d / %d   %s" % [game.tank.drive.shells, int(game.tank.drive.v("gun", "shells")), "Empty. Find Max Ammo" if game.tank.drive.shells == 0 else ("Ready" if game.tank.drive.ready_to_fire() else "Loading")]
	$Ammo.modulate = Color(1.0, 0.25, 0.18) if game.tank.manned and game.tank.drive.shells == 0 else Color.WHITE
	$Money.text = "$%s" % Score.grouped(game.waves.wallet.money)
	var w := game.waves
	$Wave.text = "Wave %d" % w.shown()
	$Wave.visible = wave_show.landed
	$Break.visible = w.state == WaveLoop.BREAK
	if $Break.visible:
		$Break/Countdown.text = "Next wave in %d" % ceili(w.clock)
		$Break/Score.text = "%s     Score  %s" % [DayClock.words(DayClock.hour_of(w.shown(), Data.daylight)), Score.grouped(w.score.points)]
		_offer.visible = game.lamps.on_sale()
		_offer_text.text = "Buy a gas lamp   $%d" % game.lamps.price()
		_offer_key.text = Controls.key("buy_lamp")
		$Break/Score.visible = w.wave > 0
	_news_t = maxf(0.0, _news_t - delta)
	_news.modulate.a = minf(1.0, _news_t)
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
