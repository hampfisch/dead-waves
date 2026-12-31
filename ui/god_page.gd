class_name GodPage
extends VBoxContainer
## The god mode menu: everything needed to test the game without starting over. Opens with a key in play, or from the pause menu.

signal closed  ## back to where it was opened
signal start  ## and straight into play

var cheats: Cheats
var _game: Game
var _wave := LineEdit.new()
var _money := LineEdit.new()
var _count := LineEdit.new()
var _type := OptionButton.new()
var _boxes := {}
var _said := Label.new()
var _back: Button
var _speed: OptionButton
var _time: OptionButton
var _alive: Button


func setup(game: Game) -> void:
	_game = game
	cheats = game.cheats_menu
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -520.0
	offset_right = 520.0
	offset_top = 14.0
	offset_bottom = -14.0
	add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "God mode"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(0.80, 0.07, 0.05))
	add_child(title)
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_said)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var sides := HBoxContainer.new()
	sides.size_flags_horizontal = SIZE_EXPAND_FILL
	sides.add_theme_constant_override("separation", 36)
	scroll.add_child(sides)
	var left := _column(sides)
	var right := _column(sides)

	_head(left, "Always on")
	for s: String in Cheats.SWITCHES:
		var c := CheckButton.new()
		c.name = s
		c.text = Cheats.SWITCHES[s]
		c.toggled.connect(func(yes: bool) -> void:
			cheats.turn(s, yes)
			_refresh())
		left.add_child(c)
		_boxes[s] = c
	_head(left, "Speed and light")
	_speed = _choice(left, "Game speed", Cheats.SPEEDS, func(v: float) -> void: Engine.time_scale = v)
	_time = _choice(left, "Time of day", Cheats.TIMES, func(v: float) -> void:
		_game.day.fixed = v)
	_head(left, "Take me to")
	_row(left, cheats.places(), func(p: String) -> void:
		cheats.take_to(p)
		_go())

	_head(right, "Wave")
	var row := HBoxContainer.new()
	right.add_child(row)
	_button(row, "-", func() -> void: _step(-1))
	_field(row, _wave, "1", 3, _go_wave)
	_button(row, "+", func() -> void: _step(1))
	_button(row, "Go to this wave", _go_wave).size_flags_horizontal = SIZE_EXPAND_FILL
	_head(right, "Zombies")
	row = HBoxContainer.new()
	right.add_child(row)
	_button(row, "Kill all", func() -> void:
		var n := _game.horde.alive_count()
		cheats.kill_all()
		_say("%d zombies killed" % n)).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "Finish this wave", func() -> void:
		cheats.kill_all(true)
		_say("The wave is over")).size_flags_horizontal = SIZE_EXPAND_FILL
	row = HBoxContainer.new()
	right.add_child(row)
	_field(row, _count, "10", 3, _spawn)
	for t in _game.horde.types:
		_type.add_item(t.capitalize())
	_type.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(_type)
	_button(row, "Bring them", _spawn)
	_head(right, "Money, ammo and perks")
	row = HBoxContainer.new()
	right.add_child(row)
	_field(row, _money, "10000", 7, _set_money)
	_button(row, "Set money", _set_money).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "Fill all ammo", func() -> void:
		cheats.fill_all()
		_say("All ammo is full")).size_flags_horizontal = SIZE_EXPAND_FILL
	row = HBoxContainer.new()
	right.add_child(row)
	_button(row, "All perks", func() -> void:
		cheats.perks(true)
		_say("You have every perk")).size_flags_horizontal = SIZE_EXPAND_FILL
	_button(row, "No perks", func() -> void:
		cheats.perks(false)
		_say("Your perks are gone")).size_flags_horizontal = SIZE_EXPAND_FILL
	_head(right, "Give me a gun")
	var guns := HFlowContainer.new()
	right.add_child(guns)
	for id in BoxGuns.ids():
		_button(guns, BoxGuns.title(id), func() -> void:
			_game.waves.tested = true
			_game.weapons.give(id)
			_say("You have the %s" % BoxGuns.title(id)))
	_head(right, "Give me a turret to put down")
	row = HBoxContainer.new()
	right.add_child(row)
	for t: Array in [["Small", ""], ["20 mm", "heavy"], ["Minigun", "mini"]]:
		_button(row, t[0], func() -> void:
			cheats.turret(t[1])
			_go())
	_button(row, "Mend all", func() -> void:
		cheats.mend_turrets()
		_say("Every turret is like new"))

	var feet := HBoxContainer.new()
	feet.alignment = BoxContainer.ALIGNMENT_CENTER
	feet.add_theme_constant_override("separation", 14)
	add_child(feet)
	_alive = _button(feet, "Come back to life", func() -> void:
		cheats.come_back()
		_go())
	_button(feet, "All off", func() -> void:
		cheats.all_off()
		_refresh()
		_say("Everything is back to normal"))
	_back = _button(feet, "Back", func() -> void: closed.emit())


func _column(to: Control) -> VBoxContainer:
	var c := VBoxContainer.new()
	c.size_flags_horizontal = SIZE_EXPAND_FILL
	c.add_theme_constant_override("separation", 6)
	to.add_child(c)
	return c


func _head(to: Control, words: String) -> void:
	var l := Label.new()
	l.text = words
	l.add_theme_color_override("font_color", Color(0.93, 0.71, 0.27))
	l.add_theme_font_size_override("font_size", 30)
	to.add_child(l)


func _button(to: Control, words: String, action: Callable) -> Button:
	var b := Button.new()
	b.name = words
	b.text = words
	b.pressed.connect(action)
	b.add_theme_font_size_override("font_size", 24)
	to.add_child(b)
	return b


func _row(to: Control, words: PackedStringArray, action: Callable) -> void:
	var row := HBoxContainer.new()
	to.add_child(row)
	for w in words:
		_button(row, w, action.bind(w)).size_flags_horizontal = SIZE_EXPAND_FILL


## A box for a number. Return does the same as the button beside it.
func _field(to: Control, box: LineEdit, first: String, most: int, action: Callable) -> void:
	box.text = first
	box.max_length = most
	box.alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.custom_minimum_size.x = 60.0 + most * 12.0
	box.select_all_on_focus = true
	box.text_changed.connect(func(t: String) -> void:
		var only := ""
		for c in t:
			only += c if c.is_valid_int() else ""
		if only != t:
			box.text = only
			box.caret_column = only.length())
	box.text_submitted.connect(func(_t: String) -> void: action.call())
	to.add_child(box)


func _choice(to: Control, words: String, from: Dictionary, action: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	to.add_child(row)
	var l := Label.new()
	l.text = words
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	for k: String in from:
		o.add_item(k)
	o.item_selected.connect(func(i: int) -> void:
		_game.waves.tested = true
		action.call(float(from.values()[i])))
	row.add_child(o)
	return o


func open() -> void:
	visible = true
	_wave.text = str(_game.waves.shown())
	_say("")
	_refresh()


func _refresh() -> void:
	for s: String in _boxes:
		var c: CheckButton = _boxes[s]
		c.set_pressed_no_signal(cheats.on[s])
		c.text = Cheats.SWITCHES[s] + ("   ON" if cheats.on[s] else "")
		c.modulate = Color(1.35, 1.15, 0.65) if cheats.on[s] else Color.WHITE
	_speed.select(maxi(Cheats.SPEEDS.values().find(Engine.time_scale), 0))
	_time.select(maxi(Cheats.TIMES.values().find(_game.day.fixed), 0))
	_alive.visible = _game.player.health.is_dead()


func _say(words: String) -> void:
	_said.text = words if words else "Runs that use this set no records."


## Into the game, unless you are dead.
func _go() -> void:
	if _game.player.health.is_dead():
		_say("You are dead. Come back to life first, or go to a wave.")
	else:
		start.emit()


func _step(by: int) -> void:
	_wave.text = str(clampi(int(_wave.text) + by, 1, 999))


func _go_wave() -> void:
	cheats.go_to_wave(clampi(int(_wave.text), 1, 999))
	_go()


func _spawn() -> void:
	var before := _game.horde.alive_count()
	cheats.spawn(_game.horde.types[_type.selected], int(_count.text))
	_say("%d zombies are coming" % (_game.horde.alive_count() - before))


func _set_money() -> void:
	cheats.set_money(int(_money.text))
	_say("You have $%s" % Score.grouped(_game.waves.wallet.money))
