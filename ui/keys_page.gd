class_name KeysPage
extends VBoxContainer
## The menu's Controls page: every action with its key. Click one, then press the new key or mouse button.

signal closed

var _asking := ""  ## the action waiting for a key
var _caps := {}  ## action -> its button
var _notes := {}  ## action -> the warning beside it
var _hint := Label.new()
var _scroll := ScrollContainer.new()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_VCENTER_WIDE)
	anchor_left = 0.5
	anchor_right = 0.5
	anchor_top = 0.0
	anchor_bottom = 1.0
	offset_left = -330.0
	offset_right = 330.0
	offset_top = 20.0
	offset_bottom = -20.0
	add_theme_constant_override("separation", 10)
	var title := Label.new()
	title.text = "Controls"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 60)
	title.add_theme_color_override("font_color", Color(0.80, 0.07, 0.05))
	add_child(title)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)
	_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(rows)
	for action: String in Controls.NAMES:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var label := Label.new()
		label.text = Controls.NAMES[action]
		label.custom_minimum_size.x = 210
		row.add_child(label)
		var cap := Button.new()
		cap.name = action
		cap.custom_minimum_size = Vector2(150, 34)
		cap.add_theme_font_override("font", ThemeDB.fallback_font)
		cap.add_theme_font_size_override("font_size", 16)
		cap.pressed.connect(_ask.bind(action))
		row.add_child(cap)
		var note := Label.new()
		note.modulate = Color(1.0, 0.35, 0.25)
		note.add_theme_font_size_override("font_size", 19)
		note.size_flags_horizontal = SIZE_EXPAND_FILL
		note.clip_text = true
		row.add_child(note)
		rows.add_child(row)
		_caps[action] = cap
		_notes[action] = note
	_add_button("Put all keys back", func() -> void:
		_asking = ""
		Controls.reset_all()
		_refresh())
	_add_button("Back", func() -> void: closed.emit())


func _add_button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.name = text
	b.text = text
	b.pressed.connect(action)
	add_child(b)


func open() -> void:
	_asking = ""
	visible = true
	_scroll.scroll_vertical = 0
	_refresh()


func _ask(action: String) -> void:
	_asking = action
	_refresh()


func _refresh() -> void:
	_hint.text = "Press the new key or mouse button. Esc leaves it as it was." if _asking else "Click a key to change it."
	for action: String in _caps:
		var names := PackedStringArray()
		for b: String in Controls.bound(action):
			names.append(Bindings.words(b))
		(_caps[action] as Button).text = "..." if action == _asking else " or ".join(names)
		var clash := Controls.clashes(action)
		(_notes[action] as Label).text = "Also: " + ", ".join(clash) if clash else ""


## Every key and click passes here first while the page is open. True = used up.
func take(event: InputEvent) -> bool:
	if _asking.is_empty():
		if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
			closed.emit()
			return true
		return false
	if event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE:
		_asking = ""
		_refresh()
		return true
	var binding := Bindings.from_event(event)
	if binding:
		var action := _asking
		_asking = ""
		Controls.rebind(action, binding)
		_refresh()
		return true
	return event is InputEventKey or event is InputEventMouseButton
