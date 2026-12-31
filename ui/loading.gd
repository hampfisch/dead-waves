class_name LoadingScreen
extends Control
## The loading screen: pictures of the game, the mission, a page about each thing, and the name of whatever is being
## loaded this very moment. Words and pictures: data/loading.cfg.

const PICTURES := "res://assets/loading/%s.jpg"
const GOLD := Color(0.96, 0.74, 0.30)
const BONE := Color(0.95, 0.91, 0.82)
## What the folders hold, for the line that says what is being loaded.
const KINDS := {"guns": "Gun", "zombies": "The dead", "building": "The ruin", "tank": "Sherman", "wrecks": "Highway", "lamp": "Lantern", "hands": "Your hands", "sounds": "Sound", "baked": "Desert", "world": "Desert",
	"textures": "Desert", "shaders": "Light", "hdri": "Sky", "game": "Rules", "ui": "Screen", "fonts": "Lettering"}

signal go  ## the player has read enough

var smooth: Object  ## the same screen, animated by macOS itself (native/smooth_loading.m): it glides on while the game is stuck
var share := 0.0  ## how much is done, 0 to 1
var _cfg := ConfigFile.new()
var _pages: Array[Dictionary] = []
var _page := -1
var _shown := 0.0
const SEEN := "user://graphics_ready.txt"  ## the last version whose graphics this Mac has prepared

var _front := TextureRect.new()
var _behind := TextureRect.new()
var _title := Label.new()
var _words := Label.new()
var _count := Label.new()
var _now := Label.new()
var _done := Label.new()
var _bar := ProgressBar.new()
var _start := Button.new()
var _what := ""
var _names: PackedStringArray = []
var _waiting := {}  ## pictures on their way


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	theme = preload("res://ui/theme.tres")
	_cfg.load("res://data/loading.cfg")
	var back := ColorRect.new()
	back.color = Color(0.035, 0.028, 0.022)
	_whole(back)
	for t: TextureRect in [_behind, _front]:
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_whole(t)
	_whole(_shade())
	_build()
	var known := _facts()
	for s: String in _cfg.get_sections():
		if s.begins_with("page_"):
			_pages.append({"title": _cfg.get_value(s, "title"), "words": str(_cfg.get_value(s, "words")).format(known), "picture": PICTURES % _cfg.get_value(s, "picture")})
	var first: Dictionary = _pages.pop_at(1)  # where to go comes first, the rest in another order each time
	_pages.shuffle()
	_pages.push_front(first)
	_turn(0, true)
	_go_smooth()


## Hands the pages to macOS. Without the plugin (another system, no window) this screen does it all itself.
func _go_smooth() -> void:
	if DisplayServer.get_name() != "macOS" or not ClassDB.class_exists("SmoothLoading"):
		return
	smooth = ClassDB.instantiate("SmoothLoading")
	var pages := []
	for p in _pages:
		pages.append({"title": p.title, "words": p.words, "picture": Marshalls.raw_to_base64(FileAccess.get_file_as_bytes("res://assets/loading/raw/%s.bin" % str(p.picture).get_file().get_basename()))})
	_tell({"cmd": "show", "view": str(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_VIEW)), "font": Marshalls.raw_to_base64((load("res://assets/fonts/PirataOne-Regular.ttf") as FontFile).data),
		"name": ProjectSettings.get_setting("application/config/name"), "mission_title": _cfg.get_value("mission", "title"), "mission": _cfg.get_value("mission", "words"), "pages": pages,
		"seconds": _cfg.get_value("screen", "seconds_a_page"), "fade": _cfg.get_value("screen", "fade_seconds"), "zoom": _cfg.get_value("screen", "drift")})


func _tell(what: Dictionary) -> void:
	if smooth:
		smooth.call("tell", JSON.stringify(what))


## The game takes the screen back, with the same page in front.
func _come_back() -> void:
	if smooth:
		_tell({"cmd": "hide", "seconds": 0.5})
		smooth.free()
		smooth = null


func _whole(c: Control) -> void:
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)


## Dark at the left and along the bottom, where the words are.
func _shade() -> Control:
	var box := Control.new()
	for v: Array in [[Vector2(0, 0.5), Vector2(0.62, 0.5), 0.86], [Vector2(0.5, 1.0), Vector2(0.5, 0.45), 0.92]]:
		var g := GradientTexture2D.new()
		g.gradient = Gradient.new()
		g.gradient.colors = PackedColorArray([Color(0.03, 0.02, 0.015, v[2]), Color(0.03, 0.02, 0.015, 0.0)])
		g.fill_from = v[0]
		g.fill_to = v[1]
		g.width = 128
		g.height = 128
		var r := TextureRect.new()
		r.texture = g
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(r)
		r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	return box


func _build() -> void:
	var edge := MarginContainer.new()
	for side: String in ["left", "right", "top", "bottom"]:
		edge.add_theme_constant_override("margin_" + side, 52 if side in ["left", "right"] else 34)
	_whole(edge)
	var column := VBoxContainer.new()
	column.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 8)
	edge.add_child(column)
	column.add_child(_label(ProjectSettings.get_setting("application/config/name"), 84, Color(0.80, 0.07, 0.05)))
	column.add_child(_label(_cfg.get_value("mission", "title"), 34, GOLD))
	var mission := _label(_cfg.get_value("mission", "words"), 21, BONE)
	mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission.custom_minimum_size.x = 500
	mission.size_flags_horizontal = SIZE_SHRINK_BEGIN
	column.add_child(mission)
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	gap.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(gap)
	_title.add_theme_font_size_override("font_size", 40)
	_title.add_theme_color_override("font_color", GOLD)
	column.add_child(_title)
	_words.add_theme_font_size_override("font_size", 25)
	_words.add_theme_color_override("font_color", BONE)
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_words.custom_minimum_size = Vector2(0, 88)
	column.add_child(_words)
	_bar.max_value = 1.0
	_bar.step = 0.0005
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 9
	for part: Array in [["background", Color(0.16, 0.10, 0.06, 0.8)], ["fill", Color(0.72, 0.07, 0.04)]]:
		var s := StyleBoxFlat.new()
		s.bg_color = part[1]
		_bar.add_theme_stylebox_override(part[0], s)
	column.add_child(_bar)
	var line := HBoxContainer.new()
	line.mouse_filter = MOUSE_FILTER_IGNORE
	column.add_child(line)
	_now.add_theme_font_size_override("font_size", 23)
	_now.size_flags_horizontal = SIZE_EXPAND_FILL
	_now.clip_text = true
	line.add_child(_now)
	_count.add_theme_font_size_override("font_size", 23)
	_count.add_theme_color_override("font_color", GOLD)
	line.add_child(_count)
	_start.text = "Enter the desert"
	_start.visible = false
	_start.pressed.connect(go.emit)
	line.add_child(_start)
	_done.add_theme_font_size_override("font_size", 17)
	_done.modulate.a = 0.5
	_done.clip_text = true
	column.add_child(_done)


func _label(text: String, size_: int, colour: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_)
	l.add_theme_color_override("font_color", colour)
	return l


## Says what is being loaded now. The ones before it stay readable underneath.
func now(what: String, done: float) -> void:
	share = maxf(share, done)
	_bar.value = share
	_count.text = "%d %%" % roundi(share * 100.0)
	if _names and _names[0] == what:
		return
	_what = what
	_tell({"cmd": "progress", "share": share, "seconds": 0.35, "text": "Loading   " + what})
	_done.text = "   ·   ".join(_names.slice(0, 5))
	_names.insert(0, what)
	if _names.size() > 6:
		_names.resize(6)


## The first start of a version: the Mac turns every shader into code for its own chip, 80 s on an M1 Pro, and nothing on
## screen moves meanwhile. Say so, or people think it has crashed.
func first_start() -> void:
	_what = _cfg.get_value("first_start", "now")
	_now.text = _what
	_tell({"cmd": "progress", "share": 0.9, "seconds": float(_cfg.get_value("first_start", "seconds")), "text": _what})
	if smooth:
		return
	_title.text = _cfg.get_value("first_start", "title")
	_words.text = _cfg.get_value("first_start", "words")
	_shown = -1e6
	_front.modulate.a = 1.0
	_front.scale = Vector2.ONE


func _was_here(version: String) -> bool:
	return FileAccess.file_exists(SEEN) and FileAccess.get_file_as_string(SEEN) == version


## Everything is there. The pages keep turning until the player goes on.
func ready_to_go() -> void:
	_shown = maxf(_shown, 0.0)
	share = 1.0
	_bar.value = 1.0
	_count.visible = false
	_now.text = "Ready.   Enter goes on, any other key or a click turns the page"
	_done.text = ""
	_start.visible = true
	_come_back()


## A file's name as people would say it: assets/models/guns/mg42_LOD0.glb -> Gun: MG 42
static func words(path: String) -> String:
	var kind := ""
	for part in path.trim_prefix("res://").split("/"):
		kind = KINDS.get(part, kind)
	var name_ := path.get_file().get_basename().trim_suffix("_mesh").replace("_diff_1k", " colours").replace("_diff_2k", " colours").replace("_nor_gl_1k", " relief").replace("_nor_gl_2k", " relief").replace("_arm_1k", " shine").replace("_arm_2k", " shine").replace("_LOD0", "").replace("_LOD1", ", far away").replace("_LOD2", ", farther away").replace("_extra", " fittings")
	name_ = {"desert": "Hills and dunes", "control": "Sand and gravel", "level": "Everything in its place"}.get(name_, name_)
	var id := name_.get_slice(" ", 0).get_slice(",", 0)
	if kind == "Gun" and id in BoxGuns.ids():
		name_ = name_.replace(id, BoxGuns.title(id))
	return "%s: %s" % [kind, name_.replace("_", " ").capitalize() if not kind == "Gun" else name_.replace("_", " ")] if kind else name_.capitalize()


func _exit_tree() -> void:
	_come_back()


func _process(delta: float) -> void:
	_shown += minf(delta, 0.1)
	if not _start.visible:
		_now.text = "Loading   %s %s" % [_what, ".".repeat(Time.get_ticks_msec() / 250 % 4)]
	var fade: float = _cfg.get_value("screen", "fade_seconds")
	_front.modulate.a = smoothstep(0.0, fade, _shown) if _shown > -1.0 else 1.0
	var grow: float = _cfg.get_value("screen", "drift")
	var long: float = _cfg.get_value("screen", "seconds_a_page")
	for t: TextureRect in [_front, _behind]:
		t.pivot_offset = size * Vector2(0.6, 0.45)
	_front.scale = Vector2.ONE * (1.0 + grow * maxf(_shown, 0.0) / long)
	if _shown > long:
		_turn(_page + 1, false)


func _input(event: InputEvent) -> void:
	if visible and _shown > 0.3 and ((event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed)):
		if _start.visible and (event.is_action("ui_accept") or (event is InputEventMouseButton and _start.get_global_rect().has_point(_start.get_global_mouse_position()))):
			if event is InputEventKey:
				go.emit()
			return
		_turn(_page + 1, false, true)


func _turn(to: int, at_once: bool, turned := false) -> void:
	to %= _pages.size()
	var p := _pages[to]
	if not at_once:  # the picture comes from a worker thread, so nothing stutters
		var state := ResourceLoader.load_threaded_get_status(p.picture)
		if not p.has("texture") and state != ResourceLoader.THREAD_LOAD_LOADED:
			return
	if not p.has("texture"):
		p.texture = load(p.picture) if at_once else ResourceLoader.load_threaded_get(p.picture)
	_behind.texture = _front.texture
	_behind.scale = _front.scale
	_front.texture = p.texture
	_front.modulate.a = 1.0 if at_once else 0.0
	_page = to
	_shown = 1.0 if at_once else 0.0
	if turned:
		_tell({"cmd": "page", "page": to})
	_title.text = p.title
	_words.text = p.words
	var after := _pages[(to + 1) % _pages.size()]
	if not after.has("texture"):
		ResourceLoader.load_threaded_request(after.picture)


## Prices, keys and names, so the pages never disagree with the game.
func _facts() -> Dictionary:
	var e := Data.economy
	var f := {"hit": e.get_value("earn", "hit"), "kill": e.get_value("earn", "kill"), "headshot": e.get_value("earn", "headshot"), "box": e.get_value("box", "price"),
		"turret": Data.turrets.get_value("shop", "price"), "heavy": Data.turrets.get_value("heavy.shop", "price"), "mini": Data.turrets.get_value("mini.shop", "price"), "heavy_range": roundi(Data.turrets.get_value("heavy.guard", "range")),
		"lamp": Data.lamps.get_value("shop", "price"), "shells": Data.tank.get_value("gun", "shells", 20), "barrier": Data.building.get_value("barrier", "price", 1000), "runner": Data.waves.get_value("types", "runner")[0]}
	for i in 3:
		var s := "wall_gun" if i == 0 else "wall_gun_%d" % (i + 1)
		f["gun_%d" % (i + 1)] = BoxGuns.title(e.get_value(s, "gun"))
		f["price_%d" % (i + 1)] = e.get_value(s, "price")
	for a: String in Controls.NAMES:
		f[a] = Controls.key(a)
	var perks: PackedStringArray = []
	for s in Data.perks.get_sections():
		if s != "shop":
			perks.append("%s: %s." % [Data.perks.get_value(s, "name"), str(Data.perks.get_value(s, "does")).to_lower()])
	f["perks"] = " ".join(perks)
	return f
