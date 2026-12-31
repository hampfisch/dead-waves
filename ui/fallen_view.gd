class_name FallenView
extends LastOnes
## Two players: what somebody who is down reads, what the one who can help reads, and a blue arrow to a fallen friend.

const HELP := Color(0.55, 0.82, 1.0)

var _row := HBoxContainer.new()
var _before := Label.new()
var _key := Hud.key_cap("E")
var _after := Label.new()
var _bar := ColorRect.new()
var _fill := ColorRect.new()
var _friend: Friend


func setup(game: Game) -> void:
	super(game)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.add_theme_constant_override("separation", 12)
	_row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_row.anchor_top = 0.66
	_row.anchor_bottom = 0.66
	_row.offset_bottom = 50.0
	for l: Label in [_before, _after]:
		l.add_theme_font_size_override("font_size", 36)
	for c: Control in [_before, _key, _after]:
		_row.add_child(c)
	add_child(_row)
	_bar.color = Color(0, 0, 0, 0.55)
	_bar.anchor_left = 0.5
	_bar.anchor_right = 0.5
	_bar.anchor_top = 0.66
	_bar.anchor_bottom = 0.66
	_bar.offset_left = -130.0
	_bar.offset_right = 130.0
	_bar.offset_top = 56.0
	_bar.offset_bottom = 64.0
	_fill.size = Vector2(260, 8)
	_bar.add_child(_fill)
	add_child(_bar)


func _process(delta: float) -> void:
	visible = Coop.on() and not Coop.over
	if not visible:
		return
	var me := Coop.fallen
	_friend = null
	for f: Friend in Coop.friends.values():
		if f.is_(Coop.DOWN):
			_friend = f
	_shown = move_toward(_shown, 1.0 if _friend and me.rules.state == Downed.UP and _game.playing else 0.0, delta * 2.0)
	var words := ""
	var rest := ""
	var share := 0.0
	if me.is_down():
		words = "Your friend is helping you up" if me.being_helped() else "You are down. Your friend can help you up   %d" % ceili(me.rules.left)
		share = me.rules.left / float(me._v("down_seconds"))
		_fill.color = HELP if me.being_helped() else Casino.BLOOD
	elif me.is_out():
		words = "You are out. You come back when this wave is over"
	elif me.near:
		words = "Hold"
		rest = "to help %s up" % me.near.title
		share = me.rules.help
		_fill.color = HELP
	_row.visible = words != ""
	_before.text = words
	_key.visible = rest != ""
	_key.text = Controls.key("interact")
	_after.text = rest
	_bar.visible = share > 0.0
	_fill.size.x = 260.0 * share
	queue_redraw()


func _draw() -> void:
	if _friend and is_instance_valid(_friend) and _shown > 0.0 and Coop.fallen.near == null:
		_show_way(_friend.global_position + Vector3.UP * 1.3, Color(HELP, (0.6 + 0.2 * sin(Time.get_ticks_msec() * 0.006)) * _shown))
