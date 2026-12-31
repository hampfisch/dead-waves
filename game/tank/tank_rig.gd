class_name TankRig
extends Node3D
## The Sherman's moving parts: 79 separate shoes in each track, toothed sprockets that mesh with them, sprung wheels, turret and gun.
## Everything is made once at startup. f = forward, h = up, in metres from the middle of the tank at ground level.

const LINKS := 79
const PITCH := 0.1524
const SPROCKET := Vector3(2.50, 0.806, 13 * PITCH / TAU)  ## f, h, radius at which the track runs round it
const IDLER := Vector3(-2.47, 0.74, 0.311)
const BOGIES := [1.63, 0.17, -1.29]
const PIVOT_F := 0.065
const PIVOT_H := 0.435
const ARM := 0.355
const WHEEL_H := 0.319
const WHEEL_R := 0.284  ## to the middle of the track under it
const TREAD_X := 1.054
const TRAVEL := 0.10  ## how far a wheel moves up or down

var hull: Node3D
var turret: Node3D
var shield: Node3D
var barrel: Node3D
var aerial: Node3D
var hatches: Array[Node3D] = []
var travel := PackedFloat32Array()  ## 12 wheels: left side front to back, then right side
var rolled := [0.0, 0.0]  ## metres each track has run, left and right
var _barrel_home: Vector3
var _parts := {}  ## name -> MultiMesh
var _shown := [INF, INF]
var _shown_travel := PackedFloat32Array()
var _whip := Vector2.ZERO
var _whip_v := Vector2.ZERO


func _ready() -> void:
	var glb: Node3D = preload("res://assets/models/tank/sherman.glb").instantiate()
	add_child(glb)
	hull = glb.find_child("Hull", true, false)
	turret = glb.find_child("Turret", true, false)
	shield = glb.find_child("Shield", true, false)
	barrel = glb.find_child("Barrel", true, false)
	aerial = glb.find_child("Aerial", true, false)
	hatches = [glb.find_child("HatchLeft", true, false), glb.find_child("HatchRight", true, false)]
	_barrel_home = barrel.position
	var top := _material(0.25, 0.0, 0.8, 2.2)
	for n: MeshInstance3D in glb.find_children("*", "MeshInstance3D", true, false):
		n.material_override = _material(0.85, 0.12, 0.35, 1.7) if n == hull else top
	var gear := _material(0.75, 0.75, 0.0, 1.0)
	gear.set_shader_parameter("settles", 0.0)
	for part: Array in [["Wheel", 12], ["Arm", 12], ["Roller", 6], ["Sprocket", 2], ["Idler", 2], ["Link", LINKS * 2]]:
		var src: MeshInstance3D = glb.find_child(part[0], true, false)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = src.mesh
		mm.instance_count = part[1]
		var mmi := MultiMeshInstance3D.new()
		mmi.name = part[0] + "s"
		mmi.multimesh = mm
		mmi.material_override = gear
		mmi.custom_aabb = AABB(Vector3(-1.4, -0.3, -3.1), Vector3(2.8, 1.7, 6.2))
		add_child(mmi)
		_parts[part[0]] = mm
		src.get_parent().remove_child(src)
		src.free()
	travel.resize(12)
	_shown_travel.resize(12)
	pose()


func _material(dust_low: float, dust_high: float, low: float, high: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = preload("res://world/shaders/tank.gdshader")
	for t in ["steel", "sand"]:
		m.set_shader_parameter(t + "_ah", load("res://assets/textures/%s_albedo_height.png" % t))
	m.set_shader_parameter("steel_nra", load("res://assets/textures/steel_normal_rough_ao.png"))
	m.set_shader_parameter("dust_range", Vector4(dust_low, dust_high, low, high))
	return m


## Where the wheels touch the ground, as f positions of one side, front to back.
static func wheel_f(i: int) -> float:
	return BOGIES[i / 2] + (0.40 if i % 2 == 0 else -0.40)


func muzzle() -> Transform3D:
	return barrel.global_transform.translated_local(Vector3(0, 0, -2.2))


## Turret and gun angles in radians, barrel slid back `recoil` metres.
func aim(yaw: float, pitch: float, recoil: float) -> void:
	turret.rotation.y = yaw
	shield.rotation.x = pitch
	barrel.position = _barrel_home + Vector3(0, 0, recoil)


## The gun would fill the sight, so there only its shadow is drawn.
func hide_barrel(on: bool) -> void:
	for n in [barrel, shield]:
		if n is GeometryInstance3D:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if on else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 0 shut, 1 open.
func open_hatch(k: float) -> void:
	hatches[0].rotation.z = k * 2.1
	hatches[1].rotation.z = -k * 2.1


## The aerial whips when the tank jolts.
func whip(push: Vector2, delta: float) -> void:
	_whip_v += (push - _whip * 260.0 - _whip_v * 2.2) * delta
	_whip = (_whip + _whip_v * delta).limit_length(0.35)
	aerial.rotation = Vector3(_whip.y, 0, _whip.x)


## Puts wheels, arms and track shoes where they belong. Does nothing for a side that has not moved.
func pose() -> void:
	for side in 2:
		var same: bool = is_equal_approx(_shown[side], rolled[side])
		for i in 6:
			same = same and absf(travel[side * 6 + i] - _shown_travel[side * 6 + i]) < 0.0004
		if not same:
			_pose_side(side)


func _pose_side(side: int) -> void:
	_shown[side] = rolled[side]
	var x := TREAD_X * (1.0 if side else -1.0)
	var run: float = rolled[side]
	var turned := Basis(Vector3.RIGHT, -run / 0.254)
	var bottoms := PackedVector2Array()
	for i in 6:
		var k := side * 6 + i
		_shown_travel[k] = travel[k]
		var ahead := i % 2 == 0
		var lift := asin(clampf((WHEEL_H + travel[k] - PIVOT_H) / ARM, -0.95, 0.95))
		var f: float = BOGIES[i / 2] + (1.0 if ahead else -1.0) * (PIVOT_F + ARM * cos(lift))
		var h := PIVOT_H + ARM * sin(lift)
		_parts.Wheel.set_instance_transform(k, Transform3D(turned, Vector3(x, h, -f)))
		var arm := Basis(Vector3.RIGHT, lift)
		_parts.Arm.set_instance_transform(k, Transform3D(arm if ahead else Basis(Vector3.UP, PI) * arm, Vector3(x, PIVOT_H, -BOGIES[i / 2] - (PIVOT_F if ahead else -PIVOT_F))))
		bottoms.append(Vector2(f, h))
	var roll := Basis(Vector3.RIGHT, -run / 0.125)
	for b in 3:
		_parts.Roller.set_instance_transform(side * 3 + b, Transform3D(roll, Vector3(x, 0.925, -(BOGIES[b] - 0.285))))
	# the shoes' joints sit in the gaps between the teeth
	_parts.Sprocket.set_instance_transform(side, Transform3D(Basis(Vector3.RIGHT, PI * 0.5 - fposmod(run, PITCH * 13.0) / SPROCKET.z), Vector3(x, SPROCKET.y, -SPROCKET.x)))
	_parts.Idler.set_instance_transform(side, Transform3D(Basis(Vector3.RIGHT, -run / 0.281), Vector3(x, IDLER.y, -IDLER.x)))
	_lay_track(side, x, run, _track_path(bottoms, run))


## The line the track follows: over the sprocket, down to the front wheel, along the ground, up to the idler and back over the rollers.
func _track_path(wheels: PackedVector2Array, run: float) -> PackedVector2Array:
	var path := PackedVector2Array()
	var stops: Array[Vector3] = [SPROCKET, Vector3(wheels[0].x, wheels[0].y, WHEEL_R), Vector3(wheels[5].x, wheels[5].y, WHEEL_R), IDLER]
	var a := PI * 0.5
	for i in 4:
		var c := stops[i]
		var to := -PI * 1.5
		if i == 1:
			to = -PI * 0.5  # to the lowest point, then flat
		elif i < 3:
			var d := stops[i + 1] - c
			to = atan2(d.y, d.x) + acos(clampf((c.z - stops[i + 1].z) / Vector2(d.x, d.y).length(), -1.0, 1.0))
			while to > a:
				to -= TAU
		var steps := maxi(1, ceili((a - to) / 0.3))
		for s in steps + 1:
			var q := lerpf(a, to, float(s) / steps)
			path.append(Vector2(c.x + c.z * cos(q), c.y + c.z * sin(q)))
		a = to
		if i == 1:
			for w in range(1, 5):
				path.append(wheels[w] + Vector2(0, -WHEEL_R))
	# slack between the rollers, rippling as it runs
	var sag := 0.018 + 0.006 * sin(run * 7.0)
	var before := path[path.size() - 1]
	for f: float in [-1.575, -0.115, 1.345]:
		var top := Vector2(f, 1.079)
		path.append((before + top) * 0.5 - Vector2(0, sag))
		path.append(top)
		before = top
	path.append((before + path[0]) * 0.5 - Vector2(0, sag * 0.7))
	path.append(path[0])
	return path


func _lay_track(side: int, x: float, run: float, path: PackedVector2Array) -> void:
	var total := 0.0
	var ends := PackedFloat32Array()
	for i in path.size() - 1:
		total += path[i].distance_to(path[i + 1])
		ends.append(total)
	var gap := total / LINKS
	var at := fposmod(run, PITCH) / PITCH * gap
	var seg := 0
	var start := 0.0
	var links: MultiMesh = _parts.Link
	var points := PackedVector2Array()
	for i in LINKS + 1:
		while seg < ends.size() - 1 and at > ends[seg]:
			start = ends[seg]
			seg += 1
		if i == LINKS:
			at -= total
			seg = 0
			start = 0.0
			while seg < ends.size() - 1 and at > ends[seg]:
				start = ends[seg]
				seg += 1
		points.append(path[seg].lerp(path[seg + 1], (at - start) / maxf(ends[seg] - start, 1e-5)))
		at += gap
	var last := points[LINKS - 1]
	for i in LINKS:
		var p := points[i]
		var d := (points[i + 1] - last).normalized()
		last = p
		var up := Vector3(0, -d.x, -d.y)  # toward the wheels
		var back := Vector3(0, -d.y, d.x)
		links.set_instance_transform(side * LINKS + i, Transform3D(Basis(Vector3.LEFT, up, back), Vector3(x, p.y, -p.x)))
