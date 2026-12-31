class_name Turrets
extends Node3D
## Auto turrets: the crate that sells them, carrying and setting one down, and the guns that guard a quarter circle.
## There are three kinds (user, 28 Dec 2026): the auto turret, the heavy 20 mm and the minigun, sold on the deck. Their numbers stand in
## the [heavy.*] and [mini.*] sections of turrets.cfg. All of them are made at startup and wait under the map.

const PIVOT := {"": 0.86, "heavy": 1.42, "mini": 1.10}  ## the 20 mm looks over the wall round the roof
const MUZZLE := {"": 1.0, "heavy": 1.54, "mini": 0.88}
const MODEL := {"heavy": "turret_20mm", "mini": "turret_minigun"}
const FIRE := {"": "turret_fire", "mini": "minigun_fire"}  ## loops; the 20 mm fires single shots
const TRACERS := 64
const TITLE := {"": "Auto turret", "heavy": "20 mm turret", "mini": "Minigun turret"}
const LABEL := Color(1.0, 0.98, 0.92)


class Turret:
	var local: Vector2  ## where it stands on the building's plan, and on which floor or stairs: see `Building._footing`
	var foot := Vector3(0, -1, 0)
	var house: Building  ## the one it stands in or beside, or null
	var kind := ""  ## or "heavy" or "mini"
	var spin := 0.0  ## of the minigun: 0 standing, 1 fast enough to fire
	var linger := 0.0  ## it keeps turning this long after the last target
	var spinner: Node3D
	var yoke: Node3D  ## turns with the head but does not tilt
	var whine: AudioStreamPlayer3D
	var shots := 0
	var swing := Vector2.ZERO  ## how fast the head turns and tilts: it has weight and never jerks
	var on_line := 0.0  ## seconds since it last pointed at its target
	var sent := 0.0  ## damage on its way to the target
	var served := {}  ## zombie -> until when the minigun leaves it to the rounds already flying
	var node: Node3D
	var barrel: Node3D  ## the 20 mm's kicks back
	var kick := 0.0
	var was := Vector3.INF  ## where its target stood a moment ago
	var going := Vector3.ZERO  ## and how fast it moves
	var head: Node3D
	var flash: Node3D
	var goal_was := Vector2.INF
	var drift := Vector2.ZERO
	var idle := 0.0  ## seconds without a target
	var burn := 0.0  ## seconds the flash of the 20 mm still stands
	var light: OmniLight3D  ## the flash on everything around it
	var flare := 0.0
	var body: CollisionShape3D
	var sound: AudioStreamPlayer3D
	var up := false  ## standing on the map
	var facing := 0.0
	var yaw := 0.0  ## of the head, from its facing
	var pitch := 0.0
	var target: Zombie
	var life := -1
	var think := 0.0
	var due := 0.0
	var kills := 0
	var book: Book
	var health := 0.0
	var wreck := 0.0  ## seconds its remains still lie there
	var lean := Basis()
	var told := -1  ## the target the others have heard of


## One line in the list at the side of the screen: what a turret has earned, even while carried or once it is dead.
signal paid_out(book: Book, amount: int)


class Book:
	var number := 0
	var earned := 0  ## held here until the wave is over
	var share := 1.0  ## of its health
	var carried := false
	var dead := false
	var fresh := 0  ## money the screen has not shown yet
	var owner := 0  ## 0 this Mac's player, otherwise the friend it earns for
	var was := 0  ## the friend who has lost the connection and may want it back


var books: Array[Book] = []  ## this player's own
var theirs: Array[Book] = []  ## on a host: the friends'
var up_now: Array[Turret] = []  ## the ones standing
var notice := 1.35
var _carried_book: Book
var _count := 0
var carrying := false
var bought := {"": 0, "heavy": 0, "mini": 0}
var _kind := ""  ## of the one carried
var _carried_health := 0.0  ## picking one up does not mend it
var spot_ok := false
var spot := Transform3D()
var flights := {"": Ballistics.new(Data.turrets), "heavy": Ballistics.new(_flight("heavy")), "mini": Ballistics.new(_flight("mini"))}
const CASES := 80
var _tracers := MultiMesh.new()
var _cases := MultiMesh.new()
var _case: Array[Dictionary] = []
var _next_case := 0
var _game: Game
var _all: Array[Turret] = []
var _ghost: Node3D
var _ghosts := {}
var _shops := {}
var _labels := {}
var _ghost_mat := StandardMaterial3D.new()
var _hint := Label3D.new()
var _note := ""
var _note_t := 0.0
var _hint_t := 0.0
var _ray := PhysicsRayQueryParameters3D.new()
var _room := PhysicsShapeQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()


func _v(section: String, key: String, kind := "") -> float:
	if kind and Data.turrets.has_section_key(kind + "." + section, key):
		section = kind + "." + section
	return Data.turrets.get_value(section, key)


static func _flight(kind: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.parse(Data.turrets.encode_to_text())
	for key in cfg.get_section_keys(kind + ".ballistics"):
		cfg.set_value("ballistics", key, cfg.get_value(kind + ".ballistics", key))
	return cfg


func setup(game: Game, shop: Vector3, yaw: float) -> void:
	_game = game
	_ray.collision_mask = 1
	notice = _v("break", "notice")
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 0.9, 0.6)
	_room.shape = box
	_room.collision_mask = 1 | Building.FENCE
	for i in int(_v("shop", "most")):
		_all.append(_make(""))
	for kind: String in MODEL:
		for i in int(_v("shop", "most", kind)):
			_all.append(_make(kind))
	_make_tracers()
	_make_cases()
	_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var fan := StandardMaterial3D.new()
	fan.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fan.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fan.cull_mode = BaseMaterial3D.CULL_DISABLED
	fan.vertex_color_use_as_albedo = true
	fan.render_priority = 1
	for kind: String in PIVOT:
		var ghost := _model(_ghost_mat, kind)
		var area := MeshInstance3D.new()
		area.name = "Fan"
		area.mesh = _wedge(5.0 if not kind else 9.0, kind)
		area.material_override = fan
		area.position.y = 0.06
		area.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ghost.add_child(area)
		ghost.visible = false
		add_child(ghost)
		_ghosts[kind] = ghost
	_ghost = _ghosts[""]
	_open_shop("", shop, yaw)
	_dress(_hint)
	add_child(_hint)
	_hint.no_depth_test = true
	reset()


func add_shop(kind: String, at: Vector3, yaw: float) -> void:
	_open_shop(kind, at, yaw)


func _dress(l: Label3D) -> void:
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0016
	l.font_size = 72
	l.outline_size = 28
	l.outline_modulate = Color(0, 0, 0, 0.75)
	l.modulate = LABEL


## The crate, with a turret standing on it.
func _open_shop(kind: String, at: Vector3, yaw: float) -> void:
	var stand := Node3D.new()
	stand.position = at
	stand.rotation.y = yaw
	var crate: Node3D = preload("res://assets/models/baked/ammo_crate.glb").instantiate()
	crate.scale = Vector3.ONE * 1.35
	stand.add_child(crate)
	var show := _model(null, kind)
	show.position.y = 0.62
	show.scale = Vector3.ONE * (0.72 if not kind else 0.80)
	show.rotation.y = 0.5
	stand.add_child(show)
	var body := StaticBody3D.new()
	body.name = "MetalBody"
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = BoxShape3D.new()
	(cs.shape as BoxShape3D).size = Vector3(1.67, 0.62, 0.7)
	cs.position.y = 0.31
	body.add_child(cs)
	stand.add_child(body)
	add_child(stand)
	var label := Label3D.new()
	_dress(label)
	label.position = at + Vector3.UP * (1.75 if not kind else 1.45)
	add_child(label)
	_shops[kind] = stand
	_labels[kind] = label


func _model(mat: Material, kind := "") -> Node3D:
	if kind:
		return _big_model(mat, kind)
	var glb: Node3D = load("res://assets/models/building/turret.glb").instantiate()
	if not mat:
		var m := ShaderMaterial.new()
		m.shader = load("res://world/shaders/tank.gdshader")
		for t in ["steel", "sand"]:
			m.set_shader_parameter(t + "_ah", load("res://assets/textures/%s_albedo_height.png" % t))
		m.set_shader_parameter("steel_nra", load("res://assets/textures/steel_normal_rough_ao.png"))
		m.set_shader_parameter("dust_range", Vector4(0.5, 0.0, 0.0, 0.5))
		mat = m
	for n: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		n.material_override = mat
		if mat == _ghost_mat:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return glb


## The 20 mm and the minigun: a foot that stands still, a head that turns, a barrel that kicks back or six that spin. The model points along +X, we along -Z.
func _big_model(mat: Material, kind: String) -> Node3D:
	var root := Node3D.new()
	var glb: Node3D = load("res://assets/models/building/%s_LOD0.glb" % MODEL[kind]).instantiate()
	var head := Node3D.new()
	head.name = "Head"
	head.position.y = PIVOT[kind]
	root.add_child(head)
	var yoke := Node3D.new()
	yoke.name = "Yoke"
	yoke.position.y = PIVOT[kind]
	root.add_child(yoke)
	var spinner := Node3D.new()
	spinner.name = "Spinner"
	spinner.position.y = 0.030  # the six barrels turn round a line this far above the pivot
	head.add_child(spinner)
	for m: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		m.get_parent().remove_child(m)
		m.owner = null
		m.transform = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3.ZERO)
		if m.name == "base":
			m.position.y = PIVOT[kind]
			root.add_child(m)
		elif m.name == "yoke":
			yoke.add_child(m)
		elif m.name == "barrel" and kind == "mini":
			m.position.y = -spinner.position.y
			spinner.add_child(m)
		else:
			head.add_child(m)
			if m.name == "barrel":
				m.name = "Barrel"
		if mat:
			m.material_override = mat
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			continue
		for i in m.mesh.get_surface_count():
			var from := m.mesh.surface_get_material(i) as BaseMaterial3D
			if not from:
				continue  # done for an earlier one: they share the mesh
			if from.resource_name == "gun_glass":
				m.mesh.surface_set_material(i, BoxGuns.LENS)
				continue
			var used := BoxGuns._used("", from, m.mesh.surface_get_format(i))
			used.set_shader_parameter("zoom", 0.5)
			used.set_shader_parameter("wear", 0.5 if kind == "heavy" else 0.45)
			used.set_shader_parameter("dirt", 0.45 if kind == "heavy" else 0.4)
			m.mesh.surface_set_material(i, used)
	glb.free()
	return root


func _make(kind: String) -> Turret:
	var t := Turret.new()
	t.kind = kind
	t.node = _model(null, kind)
	t.head = t.node.find_child("Head", true, false)
	t.barrel = t.node.find_child("Barrel", true, false)
	t.yoke = t.node.find_child("Yoke", true, false)
	t.spinner = t.node.find_child("Spinner", true, false) if kind == "mini" else null
	t.flash = Node3D.new()
	t.flash.position = Vector3(0, 0.02, -MUZZLE[kind] - 0.12)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_texture = Effects.puff()
	mat.albedo_color = Color(6.0, 3.2, 1.1)
	for a in 3:
		var q := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.30, 0.30) if a == 0 else Vector2(0.20, 0.55)
		quad.material = mat
		q.mesh = quad
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if a:
			q.basis = Basis(Vector3.BACK, PI * 0.5 * a) * Basis(Vector3.RIGHT, PI * 0.5)
			q.position.z = -0.18
		t.flash.add_child(q)
	if kind == "heavy":  # a ball of fire with four long tongues to the sides and a spear ahead (user: big flash)
		for a in 5:
			var q := MeshInstance3D.new()
			var quad := QuadMesh.new()
			quad.size = Vector2(0.16, 0.85) if a < 4 else Vector2(0.62, 0.62)
			quad.material = mat
			q.mesh = quad
			q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if a < 4:
				q.basis = Basis(Vector3.BACK, PI * 0.5 * a + PI * 0.25)
				q.position = q.basis * Vector3(0, 0.34, 0) - Vector3(0, 0, 0.05)
			else:
				q.position.z = -0.30
			t.flash.add_child(q)
	t.flash.visible = false
	t.head.add_child(t.flash)
	t.light = Effects.flash_light(_v("gun", "flash_reach", kind))
	t.light.position = Vector3(0, 0.12, -MUZZLE[kind] - 0.35)
	t.head.add_child(t.light)
	var body := StaticBody3D.new()
	body.name = "Turret"
	body.collision_layer = Building.FENCE
	body.collision_mask = 0
	t.body = CollisionShape3D.new()
	t.body.shape = CylinderShape3D.new()
	(t.body.shape as CylinderShape3D).radius = 0.3 if not kind else 0.5
	(t.body.shape as CylinderShape3D).height = 1.1
	t.body.position.y = 0.55
	body.add_child(t.body)
	t.node.add_child(body)
	t.sound = Sfx.make_loop_3d(FIRE.get(kind, "turret_fire"))
	t.head.add_child(t.sound)
	if kind == "mini":
		t.sound.volume_db = 5.0
		t.whine = Sfx.make_loop_3d("minigun_spin")
		t.head.add_child(t.whine)
	add_child(t.node)
	return t


## A flat quarter circle that shows what a turret will cover.
func _wedge(radius: float, kind: String) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var half := deg_to_rad(_v("guard", "arc_degrees", kind) * 0.5)
	for i in 24:
		for p: Array in [[0.0, 0.0], [-half + half * 2.0 * i / 24.0, 1.0], [-half + half * 2.0 * (i + 1) / 24.0, 1.0]]:
			st.set_color(Color(0.4, 1.0, 0.5, 0.35 * (1.0 - float(p[1]))+ 0.02))
			st.add_vertex(Vector3(sin(p[0]), 0, -cos(p[0])) * radius * float(p[1]))
	return st.commit()


func reset() -> void:
	carrying = false
	bought = {"": 0, "heavy": 0, "mini": 0}
	_clear_cases()
	_hint_t = 0.0
	books.clear()
	theirs.clear()
	_carried_book = null
	_count = 0
	for t in _all:
		_put_away(t)
	_game.player.hands_full = false
	for g: Node3D in _ghosts.values():
		g.visible = false


func _put_away(t: Turret) -> void:
	t.up = false
	up_now.erase(t)
	t.book = null
	t.target = null
	t.kills = 0
	t.wreck = 0.0
	t.node.visible = false
	t.node.position = Vector3(0, -300, 0)
	t.body.disabled = true
	t.flash.visible = false
	t.flare = 0.0
	t.light.visible = false
	t.sound.stop()
	t.spin = 0.0
	t.linger = 0.0
	t.swing = Vector2.ZERO
	t.served.clear()
	if t.whine:
		t.whine.stop()


func standing() -> Array[Turret]:
	return _all.filter(func(t: Turret) -> bool: return t.up)


func price(kind := "") -> int:
	return int(_v("shop", "price", kind)) + int(bought[kind]) * int(_v("shop", "price_rise", kind))


func at_shop(kind := "") -> bool:
	return kind in _shops and _shops[kind].global_position.distance_to(_game.player.global_position) < _v("shop", "reach")


func _nearest() -> Turret:
	for t in standing():
		if t.book.owner == 0 and t.node.global_position.distance_to(_game.player.global_position) < _v("place", "pick_up_reach"):
			return t
	return null


## The E key: set down the one carried, buy one at the crate, or pick one up.
func use() -> bool:
	if carrying:
		place()
		return true
	for kind: String in _shops:
		if not at_shop(kind):
			continue
		var most := int(_v("shop", "most"))
		var of_kind := int(_v("shop", "most", kind))
		if standing().size() >= most:
			_say("No more than %d" % most)
		elif kind and standing().filter(func(q: Turret) -> bool: return q.kind == kind).size() >= of_kind:
			_say("No more than %d of these" % of_kind)
		elif _game.waves.wallet.pay(price(kind)):
			bought[kind] += 1
			hand_over(kind)
		else:
			_say("$%d needed" % price(kind))
		return true
	var t := _nearest()
	if t and Coop.is_guest():  # the host hands it over
		Coop.things.ask_lift(t)
		return true
	if t:
		_kind = t.kind
		_carried_health = t.health
		_carried_book = t.book
		_carried_book.carried = true
		Coop.things.tell_lifted(t)
		_put_away(t)
		_take()
		Sfx.play("mag_out", -2.0)
		return true
	return false


## A new one in the player's hands.
func hand_over(kind: String) -> void:
	_kind = kind
	_carried_book = _open_book()
	_carried_book.carried = true
	_carried_health = _v("break", "health", kind)
	_take()
	Sfx.play("buy")


func _open_book() -> Book:
	_count += 1
	var b := Book.new()
	b.number = _count
	books.append(b)
	return b


## On a guest: the host has handed one over, or had no room for it.
func hold_again(kind: String, health: float, number: int) -> void:
	_kind = kind
	_carried_health = health
	_carried_book = book_of(number)
	if not _carried_book:
		_carried_book = _open_book()
	_carried_book.carried = true
	_take()
	Sfx.play("mag_out", -2.0)


func book_of(number: int) -> Book:
	for b in books:
		if b.number == number:
			return b
	return null


## A friend is gone: what they set down stands on, for the player here.
func inherit(id: int, ticket: int) -> void:
	for t in up_now:
		if t.book.owner == id:
			theirs.erase(t.book)
			t.book.owner = 0
			t.book.was = ticket
			_count += 1
			t.book.number = _count
			books.append(t.book)
	theirs = theirs.filter(func(b: Book) -> bool: return b.owner != id)


## And they are back: theirs again.
func give_back(id: int, ticket: int) -> void:
	for t in up_now:
		if t.book.owner == 0 and t.book.was == ticket:
			books.erase(t.book)
			t.book.owner = id
			theirs.append(t.book)


## The wave is over: broken turrets leave the list.
func clear_dead() -> void:
	theirs = theirs.filter(func(b: Book) -> bool: return not b.dead)
	for i in range(books.size() - 1, -1, -1):
		if books[i].dead:
			books.remove_at(i)


func _say(what: String) -> void:
	_note = what
	_note_t = 1.3
	Sfx.play("denied")


func _take() -> void:
	carrying = true
	_ghost.visible = false
	_ghost = _ghosts[_kind]
	_game.player.hands_full = not _game.player.floored
	_hint_t = 6.0


func place() -> bool:
	_aim_spot()
	if carrying and (up_now.size() >= int(_v("shop", "most")) or not _spare(_kind)):  # a friend has set down the last one meanwhile
		_game.hud.announce("No room for another turret")
		spot_ok = false
	if not carrying or not spot_ok:
		Sfx.play("denied", -6.0)
		return false
	carrying = false
	_game.player.hands_full = false
	_ghost.visible = false
	if Coop.is_guest():
		_carried_book.carried = false
		Coop.things.ask_turret(_kind, spot, _carried_health, _carried_book.number)
		_carried_book = null
		return true
	var t := set_down(spot, _kind)
	t.health = _carried_health
	Coop.things.tell_turret(t)
	Sfx.play_at("turret_down", spot.origin, 6.0)
	return true


func set_down(where: Transform3D, kind := "") -> Turret:
	var t := _spare(kind)
	if t:
		_stand(t, where, _carried_book if _carried_book else _open_book())
		_carried_book = null
	return t


## On a host: a friend sets one of theirs down.
func set_down_for(id: int, number: int, where: Transform3D, kind: String, health: float) -> Turret:
	var t := _spare(kind) if up_now.size() < int(_v("shop", "most")) else null
	if not t:
		return null
	var book: Book = null
	for b in theirs:
		if b.owner == id and b.number == number:
			book = b
	if not book:
		book = Book.new()
		book.owner = id
		book.number = number
		theirs.append(book)
	_stand(t, where, book)
	t.health = clampf(health, 1.0, _v("break", "health", kind))
	Sfx.play_at("turret_down", where.origin, 6.0)
	return t


## On a guest: the host says it stands there. `id` is 0 for this player's own.
func show_up(slot: int, id: int, number: int, where: Transform3D, health: float, earned: int) -> void:
	var t := _all[slot]
	_put_away(t)
	var book := book_of(number) if id == 0 else null
	if not book:
		book = Book.new()
		book.owner = id
		book.number = number
		book.earned = earned
		if id == 0:
			books.append(book)
			_count = maxi(_count, number)
	_stand(t, where, book)
	t.health = health
	book.share = clampf(health / _v("break", "health", t.kind), 0.0, 1.0)


func _spare(kind: String) -> Turret:
	var free := _all.filter(func(t: Turret) -> bool: return not t.up and t.kind == kind)
	free.sort_custom(func(a: Turret, b: Turret) -> bool: return a.wreck < b.wreck)  # wrecks last
	return free[0] if free else null


func _stand(t: Turret, where: Transform3D, book: Book) -> void:
	_put_away(t)
	t.up = true
	up_now.append(t)
	t.book = book
	t.book.carried = false
	t.told = -1
	t.health = _v("break", "health", t.kind)
	t.was = Vector3.INF
	t.node.global_transform = where
	t.house = _game.buildings.at(where.origin.x, where.origin.z)
	if t.house:
		t.local = t.house._local(where.origin)
		t.foot = t.house.footing(where.origin)
	t.node.visible = true
	t.body.disabled = false
	t.yaw = 0.0
	t.pitch = 0.0
	t.due = 0.0
	t.think = _rng.randf() * 0.15


## Finds the flat place under the middle of the picture, or just ahead of the player.
func _aim_spot() -> void:
	var cam := _game.player.camera
	var space := get_world_3d().direct_space_state
	var look := -cam.global_basis.z
	_ray.from = cam.global_position
	_ray.to = _ray.from + look * _v("place", "reach")
	var r := space.intersect_ray(_ray)
	if not r or r.normal.y < _v("place", "flattest"):
		var ahead := Vector3(look.x, 0, look.z).normalized()
		_ray.from = cam.global_position + ahead * (minf(2.0, cam.global_position.distance_to(r.position) - 0.4) if r else 2.0)
		_ray.to = _ray.from + Vector3.DOWN * 3.5
		r = space.intersect_ray(_ray)
	spot_ok = false
	if not r:
		return
	spot = Transform3D(Basis(Vector3.UP, _game.player.yaw), r.position)
	_room.transform = Transform3D(spot.basis, spot.origin + Vector3.UP * 0.62)
	var gap := Vector2(spot.origin.x - cam.global_position.x, spot.origin.z - cam.global_position.z).length()
	spot_ok = gap > 0.8 and r.normal.y >= _v("place", "flattest") and space.intersect_shape(_room, 1).is_empty()
	if spot_ok:  # never through a window or a wall
		_ray.from = _game.player.global_position + Vector3.UP * 0.5
		_ray.to = spot.origin + Vector3.UP * 0.5
		spot_ok = space.intersect_ray(_ray).is_empty()


func _unhandled_input(event: InputEvent) -> void:
	if carrying and _game.playing and not _game.player.floored and event.is_action_pressed("fire"):
		place()


func _process(delta: float) -> void:
	if not _game:
		return
	_note_t -= delta
	_hint_t -= delta
	var me := _game.player.global_position
	_ghost.visible = carrying and _game.playing and not _game.player.floored
	if _ghost.visible:
		_aim_spot()
		_ghost.global_transform = spot
		_ghost_mat.albedo_color = Color(0.35, 1.0, 0.45, 0.45) if spot_ok else Color(1.0, 0.25, 0.2, 0.45)
		_ghost.get_node("Fan").visible = spot_ok
	for kind: String in _shops:
		var label: Label3D = _labels[kind]
		label.visible = _shops[kind].global_position.distance_to(me) < 9.0
		if label.visible:
			label.text = _note if _note_t > 0.0 else "%s  $%d   %s" % [TITLE[kind], price(kind), Controls.key("interact")]
	_hint.visible = false
	if _ghost.visible and _hint_t > 0.0:
		_hint.visible = true
		_hint.text = "Click to set down"
		_hint.global_position = spot.origin + Vector3.UP * 1.45
	elif not carrying and _game.playing and not _game.player.floored and not _game.tank.manned:
		var t := _nearest()
		if t:
			_hint.visible = true
			_hint.text = "Pick up   " + Controls.key("interact")
			_hint.global_position = t.node.global_position + Vector3.UP * 1.45
	_draw_tracers()
	_fly_cases(delta)
	for t in _all:
		t.flare = maxf(0.0, t.flare - delta * 16.0)
		t.light.visible = t.flare > 0.0
		t.light.light_energy = _v("gun", "flash_light", t.kind) * t.flare
		if t.up:
			_guard(t, delta)
		elif t.wreck > 0.0:
			_lie(t, delta)


# ---------------------------------------------------------------- breaking

## A zombie's blow.
func hurt(t: Turret, damage: float, from: Vector3) -> void:
	var middle := t.node.global_transform * Vector3(0, PIVOT[t.kind], 0)
	if not t.up or Vector2(middle.x - from.x, middle.z - from.z).length() > _v("break", "reach"):
		return
	t.health -= damage if not _game.cheats_menu.on.turrets else 0.0
	var away := (middle - from) * Vector3(1, 0, 1)
	away = away.normalized() if away.length() > 0.05 else Vector3.BACK
	Coop.things.tell_blow(t, away)
	show_blow(t, away)


## Sparks, noise, and its end when nothing is left of its health.
func show_blow(t: Turret, away: Vector3) -> void:
	var middle := t.node.global_transform * Vector3(0, PIVOT[t.kind], 0)
	t.book.share = clampf(t.health / _v("break", "health", t.kind), 0.0, 1.0)
	_game.effects.impact(middle - away * 0.15, (Vector3.UP - away).normalized(), "steel", away)
	if t.health > 0.0:
		Sfx.play_at("turret_hit", middle, 4.0, 0.08)
		return
	t.up = false
	up_now.erase(t)
	t.book.dead = true
	t.target = null
	t.wreck = _v("break", "wreck_seconds")
	t.body.disabled = true
	t.flash.visible = false
	t.sound.stop()
	t.spin = 0.0
	if t.whine:
		t.whine.stop()
	t.lean = Basis(Vector3.UP.cross(away).normalized(), 1.35) * t.node.global_basis
	Sfx.play_at("turret_break", middle, 10.0, 0.04)
	for i in 3:
		_game.effects.impact(middle + Vector3(0, -0.25 * i, 0), Vector3.UP, "steel", Vector3.DOWN)


## Knocked over, its head hanging; at the end it sinks away.
func _lie(t: Turret, delta: float) -> void:
	t.wreck -= delta
	t.node.global_basis = t.node.global_basis.orthonormalized().slerp(t.lean.orthonormalized(), minf(delta * 7.0, 1.0))
	t.head.rotation = t.head.rotation.lerp(Vector3(-0.7, 0.9, 0.5), minf(delta * 5.0, 1.0))
	if t.wreck < 1.5:
		t.node.position.y -= delta * 0.6
	if t.wreck <= 0.0:
		_put_away(t)


# ---------------------------------------------------------------- guarding

func _guard(t: Turret, delta: float) -> void:
	t.think -= delta
	if t.think <= 0.0:
		t.think = 0.15
		if not Coop.is_guest():  # the host says whom: see `aim_at`
			_choose(t)
	var pivot := t.node.global_transform * Vector3(0, PIVOT[t.kind], 0)
	var firing := false
	if t.target and (t.target.life != t.life or not t.target.alive()):
		t.target = null
		t.think = minf(t.think, 0.0 if t.kind == "mini" else 0.05)
	if t.barrel:
		t.kick = move_toward(t.kick, 0.0, delta * 1.6)
		t.barrel.position.z = 0.16 * t.kick * t.kick
	if t.target:
		t.idle = 0.0
		if t.was != Vector3.INF and delta > 0.0:
			var step := (t.target.global_position - t.was) / delta
			t.going = step if t.going == Vector3.ZERO else t.going.lerp(step, minf(delta * 5.0, 1.0))
		t.was = t.target.global_position
		var to := t.node.global_basis.inverse() * (_ahead_of(t, pivot) - pivot)
		var want := Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
		var half := deg_to_rad(_v("guard", "arc_degrees", t.kind) * 0.5)
		var goal := Vector2(clampf(want.x, -half, half), clampf(want.y, deg_to_rad(_v("guard", "lowest", t.kind)), deg_to_rad(_v("guard", "highest", t.kind))))
		if t.goal_was != Vector2.INF and delta > 0.0:  # how fast the target itself wanders, so the head keeps up instead of trailing
			t.drift = t.drift.lerp(((goal - t.goal_was) / delta).limit_length(0.5), minf(delta * 10.0, 1.0))
		t.goal_was = goal
		var gliding := _glide(t, goal, delta)
		firing = gliding if t.kind == "mini" else (Vector2(t.yaw, t.pitch) - want).length() < 0.05
	elif t.idle < 0.5:  # between two targets it coasts on
		t.idle += delta
		_glide(t, Vector2(t.yaw, t.pitch) + t.swing * 0.12, delta)
	else:  # looks slowly from side to side
		_glide(t, Vector2(sin(Time.get_ticks_msec() * 0.0006 + t.node.position.x) * 0.55, -0.05), delta, 0.25)
	t.head.rotation = Vector3(t.pitch, t.yaw, 0)
	if t.yoke:
		t.yoke.rotation.y = t.yaw
	if t.spinner:
		firing = _wind_up(t, delta) and firing
	t.due = maxf(t.due - delta, -delta)
	t.burn -= delta
	t.flash.visible = t.burn > 0.0
	if firing:
		while t.due <= 0.0 and t.target:
			t.due += 1.0 / _v("gun", "shots_per_second", t.kind)
			_shoot(t)
		if t.kind != "heavy" and not t.sound.playing:
			t.sound.play()
	elif t.sound.playing:
		t.sound.stop()


## No turret jerks (user, 28 Dec 2026): the head has weight, gathers speed, glides and eases in.
## True while the minigun should be firing: on its target, or on its way from one to the next.
func _glide(t: Turret, want: Vector2, delta: float, haste := 1.0) -> bool:
	var w := _v("guard", "quickness", t.kind) * haste
	var most := deg_to_rad(_v("guard", "turn_degrees", t.kind)) * haste
	var heave := _v("guard", "heave", t.kind)
	var left := delta
	while left > 0.0:
		var dt := minf(left, 0.008)
		left -= dt
		var pull := heave * dt  # steering and braking together never exceed it
		var next := t.swing + ((want - Vector2(t.yaw, t.pitch)) * w * w - (t.swing - (t.drift if t.target else Vector2.ZERO)) * 2.0 * w) * dt
		next = t.swing + (next - t.swing).limit_length(pull)
		next = next.limit_length(maxf(most, t.swing.length() - pull))
		t.swing += (next - t.swing).limit_length(pull)
		t.yaw += t.swing.x * dt
		t.pitch += t.swing.y * dt
	var off := (want - Vector2(t.yaw, t.pitch)).length()
	t.on_line = 0.0 if off < maxf(0.004, 0.45 / (t.head.global_position.distance_to(t.target.global_position) if t.target else 10.0)) else t.on_line + delta
	return t.on_line < 0.7


## The minigun's motor: eight seconds from standing to full speed while it has a target, and it keeps turning a while after the last one.
## True once it is fast enough to fire.
func _wind_up(t: Turret, delta: float) -> bool:
	if t.target:
		if t.spin == 0.0:
			Sfx.play_at("minigun_start", t.head.global_position, 6.0)
		t.linger = _v("gun", "keeps_turning", t.kind)
	t.linger -= delta
	t.spin = move_toward(t.spin, 1.0 if t.linger > 0.0 else 0.0, delta / _v("gun", "spin_up_seconds", t.kind) * (1.0 if t.linger > 0.0 else 2.0))
	t.spinner.rotate_z(-delta * TAU * 8.3 * t.spin * t.spin)  # 3000 shots a minute from six barrels
	if t.spin > 0.0:
		if not t.whine.playing:
			t.whine.play()
		t.whine.pitch_scale = 0.22 + 0.78 * t.spin
		t.whine.volume_db = lerpf(-22.0, -3.0, sqrt(t.spin))
	elif t.whine.playing:
		t.whine.stop()
	return t.spin >= 1.0


## Every third round of the minigun glows on its way.
func _make_tracers() -> void:
	_tracers.transform_format = MultiMesh.TRANSFORM_3D
	var q := BoxMesh.new()
	q.size = Vector3(0.030, 0.030, 1.0)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(5.0, 1.5, 0.35)
	q.material = m
	_tracers.mesh = q
	_tracers.instance_count = TRACERS
	_tracers.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _tracers
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2000.0
	add_child(mi)


func _draw_tracers() -> void:
	var n := 0
	if not up_now.is_empty() and up_now.any(func(t: Turret) -> bool: return t.spin >= 1.0) or _tracers.visible_instance_count > 0:
		var eye := _game.player.camera.global_position
		for b in _game.bullets._live:
			if n == TRACERS:
				break
			if not b.get("tracer", false):
				continue
			var v: Vector3 = b.vel
			var long := minf(v.length() * 0.012, (b.pos as Vector3).distance_to(b.from))
			if long < 0.5:
				continue
			var wide := clampf((b.pos as Vector3).distance_to(eye) * 0.05, 1.0, 5.0)
			_tracers.set_instance_transform(n, Transform3D(Basis.looking_at(v) * Basis.from_scale(Vector3(wide, wide, long)), b.pos - v.normalized() * long * 0.5))
			n += 1
	_tracers.visible_instance_count = n


## The empty brass of the 20 mm: thrown out to the right, it falls on a real parabola, bounces, rings and rolls to rest.
func _make_cases() -> void:
	_cases.transform_format = MultiMesh.TRANSFORM_3D
	var m := CylinderMesh.new()
	m.top_radius = 0.0125
	m.bottom_radius = 0.0145
	m.height = 0.140
	m.radial_segments = 12
	m.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78, 0.56, 0.20)
	mat.metallic = 0.9
	mat.roughness = 0.32
	m.material = mat
	_cases.mesh = m
	_cases.instance_count = CASES
	for i in CASES:
		_case.append({"on": 0, "at": Vector3.ZERO, "going": Vector3.ZERO, "turned": Basis(), "axis": Vector3.RIGHT, "spin": 0.0, "floor": 0.0, "rang": 0})
		_cases.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _cases
	mi.custom_aabb = AABB(Vector3(-400, -100, -400), Vector3(800, 300, 800))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _throw_case(t: Turret) -> void:
	var c: Dictionary = _case[_next_case]
	_next_case = (_next_case + 1) % CASES
	var h := t.head.global_transform.orthonormalized()
	c.on = 2
	c.at = h * Vector3(0.13, 0.02, 0.10)
	c.going = h.basis * Vector3(_rng.randf_range(1.5, 2.1), _rng.randf_range(1.0, 1.6), _rng.randf_range(0.1, 0.7))
	c.turned = h.basis * Basis(Vector3.RIGHT, PI * 0.5)
	c.axis = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.4, 0.4), _rng.randf_range(-1, 1)).normalized()
	c.spin = _rng.randf_range(9.0, 16.0)
	c.rang = 0


func _fly_cases(delta: float) -> void:
	for i in CASES:
		var c: Dictionary = _case[i]
		if c.on != 2:
			continue
		c.going += Vector3.DOWN * 9.81 * delta
		c.at += c.going * delta
		c.turned = Basis(c.axis, c.spin * delta) * c.turned
		var floor_y := Ground.below(c.at.x, c.at.z, c.at.y + 0.3) + 0.016
		if c.at.y < floor_y and c.going.y < 0.0:
			var hard: float = -c.going.y
			c.at.y = floor_y
			c.going = Vector3(c.going.x * 0.55, hard * 0.38, c.going.z * 0.55)
			c.axis = Vector3(c.axis.z, 0.3, -c.axis.x).normalized()
			c.spin *= 0.6
			if hard > 0.7 and c.rang < 4:
				Sfx.play_at("case_drop", c.at, _v("gun", "case_sound", "heavy") + linear_to_db(clampf(hard / 4.5, 0.05, 1.0)), 0.07)
				c.rang += 1
			if hard < 0.7:  # lies on its side and stays until the pool needs it again
				var along: Vector3 = c.turned.y * Vector3(1, 0, 1)
				along = along.normalized() if along.length() > 0.05 else Vector3.RIGHT
				c.turned = Basis(along.cross(Vector3.UP), along, Vector3.UP).orthonormalized()
				c.on = 1
		_cases.set_instance_transform(i, Transform3D(c.turned, c.at))


func _clear_cases() -> void:
	for i in CASES:
		_case[i].on = 0
		_cases.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), Vector3.ZERO))


## Where the target's chest will be when the shell gets there. Only the big ones shoot far enough for that to matter.
func _ahead_of(t: Turret, from: Vector3) -> Vector3:
	var at := _chest(t.target)
	return at + t.going * from.distance_to(at) / _v("ballistics", "muzzle_velocity", t.kind) if t.kind else at


func _chest(z: Zombie) -> Vector3:
	return z.part_position(Wounds.TORSO)


## The nearest zombie it can see inside its quarter circle.
func _choose(t: Turret) -> void:
	var old := t.target
	t.target = null
	var pivot := t.node.global_transform * Vector3(0, PIVOT[t.kind], 0)
	var ahead := -t.node.global_basis.z
	var edge := cos(deg_to_rad(_v("guard", "arc_degrees", t.kind) * 0.5))
	var reach := _v("guard", "range", t.kind)
	var near: Array = []
	var highest := _v("guard", "highest", t.kind)
	var lowest := _v("guard", "lowest", t.kind)
	for z in _game.horde._live:
		var to := z.global_position + Vector3.UP * 0.9 - pivot
		var d := to.length()
		if d > reach or not z.alive() or Vector2(to.x, to.z).normalized().dot(Vector2(ahead.x, ahead.z).normalized()) < edge:
			continue
		var steep := rad_to_deg(asin(clampf(to.y / maxf(d, 0.1), -1.0, 1.0)))
		if steep < highest and steep > lowest:
			near.append([d, z])
	if t.kind == "mini":
		var now := Time.get_ticks_msec()
		for z: Zombie in t.served.keys():
			if t.served[z] < now:
				t.served.erase(z)
		var others := near.filter(func(n: Array) -> bool: return not t.served.has(n[1]))
		near = others if others else near
		for n: Array in near:  # the next one along the way it is swinging; whoever is dangerously close comes first
			if n[0] > _v("guard", "too_close", t.kind):
				var to: Vector3 = t.node.global_basis.inverse() * ((n[1] as Zombie).global_position - pivot)
				var side := wrapf(atan2(-to.x, -to.z) - t.yaw, -PI, PI)
				n[0] = 1000.0 + absf(side) * (400.0 if side * t.swing.x >= 0.0 else 900.0) + n[0]
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_ray.from = pivot
	for i in mini(near.size(), 5):
		var z: Zombie = near[i][1]
		_ray.to = _chest(z)
		if get_world_3d().direct_space_state.intersect_ray(_ray).is_empty():
			t.target = z
			t.life = z.life
			if z != old:
				_begin_on(t)
			return


## A new target: what it knew about the last one no longer counts.
func _begin_on(t: Turret) -> void:
	t.sent = 0.0
	t.was = Vector3.INF
	t.going = Vector3.ZERO
	t.goal_was = Vector2.INF
	t.drift = Vector2.ZERO


## On a guest: the host's turret has picked this one.
func aim_at(t: Turret, z: Zombie) -> void:
	if not t.up or t.target == z and (not z or t.life == z.life):
		return
	t.target = z
	if z:
		t.life = z.life
		_begin_on(t)


func _shoot(t: Turret) -> void:
	var muzzle := t.head.global_transform * Vector3(0, 0.02, -MUZZLE[t.kind])
	var to := (_ahead_of(t, muzzle) - muzzle).normalized()
	var spread := deg_to_rad(_v("gun", "spread_degrees", t.kind))
	if t.kind == "mini":  # wherever the barrels point right now, also in the middle of a swing
		to = -t.head.global_basis.orthonormalized().z
	var look := Basis.looking_at(to, Vector3.UP) * Basis.from_euler(Vector3(_rng.randfn(0, spread * 0.5), _rng.randfn(0, spread * 0.5), 0))
	_game.bullets.fire(muzzle, look, _v("gun", "damage", t.kind), flights[t.kind], int(_v("gun", "pierce", t.kind)), false, t, false, Vector3.ZERO,
		{"ghost": true, "quiet": true} if Coop.is_guest() else {})  # a guest only sees them: the host's do the harm
	t.shots += 1
	if t.kind == "mini" and t.target and t.on_line == 0.0 and not Coop.is_guest():  # it sweeps: enough is on its way, on to the next one
		t.sent += _v("gun", "damage", t.kind)
		if t.sent > t.target.wounds.health * 1.6 + 30.0:
			t.served[t.target] = Time.get_ticks_msec() + int(300.0 + 1.3 * muzzle.distance_to(t.target.global_position))
			t.target = null
			t.think = 0.0
	if t.kind == "mini" and t.shots % 3 == 0:
		_game.bullets._live[-1]["tracer"] = true
	t.flash.visible = true
	t.flare = _rng.randf_range(0.75, 1.0)
	t.flash.rotation.z = _rng.randf() * TAU
	t.flash.scale = Vector3.ONE * _rng.randf_range(0.7, 1.25) * {"": 1.0, "heavy": _v("gun", "flash_size", "heavy"), "mini": 1.7}[t.kind]
	if t.kind == "heavy":
		t.kick = 1.0
		t.burn = 0.06
		_throw_case(t)
		_game.tank.blast.muzzle_20mm(muzzle, to)
		Sfx.play_at("gun_20mm", muzzle, 9.0, 0.04)


## Called by the horde when a turret's bullet kills.
func scored(t: Turret) -> void:
	t.kills += 1
	var pay := int(_v("gun", "kill_pay"))
	if t.book:
		t.book.earned += pay
		t.book.fresh += pay
		if t.book.owner:
			Coop.things.tell_earned(t.book)
	else:
		_game.waves.wallet.earn(pay, "turret")


## A new level begins: every turret still standing hands over what it made. A broken one has lost it.
func pay_out() -> void:
	if Coop.is_guest():  # the host says when and how much
		return
	for b in books:
		settle_up(b)
	for b in theirs:
		if not b.dead and b.earned > 0:
			Coop.things.tell_paid(b)
			b.earned = 0


func settle_up(b: Book) -> void:
	if not b.dead and b.earned > 0:
		_game.waves.wallet.earn(b.earned, "turret")
		paid_out.emit(b, b.earned)
		b.earned = 0


## Zombies step round a turret instead of through it.
func keep_out(at: Vector2, y: float) -> Vector2:
	for t in _all:
		if not t.up:
			continue
		var p := t.node.position
		var d := at - Vector2(p.x, p.z)
		if absf(d.x) < 0.5 and absf(d.y) < 0.5 and absf(p.y - y) < 1.2:
			var l := d.length()
			if l < 0.5 and l > 0.01:
				at += (d / l + Vector2(-d.y, d.x) / l * 0.4) * (0.5 - l)
	return at
