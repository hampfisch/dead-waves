class_name TogetherPage
extends VBoxContainer
## The menu page for playing with a friend: one hosts, the other joins, and the host starts.

signal closed

var _said := Label.new()
var _host: Button
var _join: Button
var _start: Button
var _leave: Button
var _code := Label.new()
var _copy: Button
var _type := LineEdit.new()
var _typing := false


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_CENTER)
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -260.0
	offset_right = 260.0
	offset_top = 0.0
	offset_bottom = 0.0
	alignment = BoxContainer.ALIGNMENT_CENTER
	add_theme_constant_override("separation", 14)
	var title := Label.new()
	title.text = "Play together"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.80, 0.07, 0.05))
	add_child(title)
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_said.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_said)
	# a plain letter here: in the game's own some capitals are easily mistaken for others
	var plain := SystemFont.new()
	plain.font_names = ["Helvetica Neue", "Arial"]
	plain.font_weight = 700
	_code.add_theme_font_override("font", plain)
	_code.add_theme_font_size_override("font_size", 76)
	_code.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_code)
	_type.add_theme_font_override("font", plain)
	_type.add_theme_font_size_override("font_size", 56)
	_type.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_type.placeholder_text = "CODE"
	_type.max_length = 12
	_type.text_changed.connect(func(t: String) -> void:
		var at := _type.caret_column
		_type.text = t.to_upper()
		_type.caret_column = at)
	_type.text_submitted.connect(func(_t: String) -> void: _join_now())
	add_child(_type)
	_copy = _button("Copy the code", func() -> void:
		DisplayServer.clipboard_set(Coop.code)
		_copy.text = "Copied")
	_start = _button("Start the game", Coop.begin)
	_host = _button("Host a game", func() -> void: Coop.host())
	_join = _button("Join a game", _join_now)
	_leave = _button("Stop", Coop.stop)
	_button("Back", func() -> void:
		if _typing and Coop.role == Coop.ALONE:
			_typing = false
			Coop.words = ""
			_refresh()
			return
		if not Coop.on():
			Coop.stop()
		closed.emit())
	Coop.changed.connect(_refresh)
	_refresh()


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text
	b.pressed.connect(action)
	add_child(b)
	return b


func _join_now() -> void:
	if Coop.relay() and not _typing:
		_typing = true
		Coop.words = ""
		_refresh()
		_type.grab_focus()
		return
	Coop.join(_type.text)


func _refresh() -> void:
	var online := Coop.relay() != ""
	var alone: bool = Coop.role == Coop.ALONE and not Coop.trying
	_said.text = Coop.words if Coop.words else ("Type your friend's code" if _typing else "One of you hosts and gets a code.\nThe other joins with it.") if online else "For now both games run on this Mac.\nOpen the game twice. One hosts, the other joins."
	_host.visible = alone and not _typing
	_type.visible = alone and _typing
	_code.text = Coop.code
	_code.visible = Coop.code != "" and Coop.friends.is_empty()
	_copy.visible = _code.visible
	_copy.text = "Copy the code"
	_join.visible = alone
	_leave.visible = not alone
	_start.visible = Coop.role == Coop.HOST and not Coop.friends.is_empty()
