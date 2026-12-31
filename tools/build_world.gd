extends SceneTree
## Turns the baked data in world/terrain into ready-to-load meshes, collision and scatter.
## godot --headless --path . -s tools/build_world.gd

const N := 1025
const HALF := 512.0
const CHUNK := 64
const OUT := "res://world/terrain/"
const CELL := 64.0
## kind: [visible distance multiplier, casts shadow, has collision]
const KINDS := {"cliff": [0.0, true, "mesh"], "boulder_a": [0.0, true, "hull"], "boulder_b": [0.0, true, "hull"], "boulder_c": [0.0, true, "hull"],
	"rock": [0.45, false, ""], "stone": [0.2, false, ""], "bush": [1.0, true, ""], "branch": [0.5, true, ""], "log": [0.0, true, "hull"],
	"covered_car": [0.0, true, "hull"], "tyre": [0.8, true, ""], "barrel": [0.0, true, "hull"], "barrier": [0.0, true, "hull"],
	"sedan": [0.0, true, "mesh"], "hatch": [0.0, true, "mesh"], "suv": [0.0, true, "mesh"], "pickup": [0.0, true, "mesh"], "van": [0.0, true, "mesh"], "bus": [0.0, true, "mesh"]}
const WRECKS := ["sedan", "hatch", "suv", "pickup", "van", "bus"]
## Objects that ring when shot. They get their own body, named MetalBody.
const METAL := ["sedan", "hatch", "suv", "pickup", "van", "bus", "covered_car", "barrel"]

var heights: PackedFloat32Array
var world_root := Node3D.new()
var _base := INF  ## how high the ground under the building came out


func h(x: int, z: int) -> float:
	return heights[clampi(z, 0, N - 1) * N + clampi(x, 0, N - 1)]


func _init() -> void:
	heights = FileAccess.get_file_as_bytes(OUT + "height.bin").to_float32_array()
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + "layout.json"))
	for place: String in ["layout", "church"]:
		var plan: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://world/building/%s.json" % place))
		_base = INF
		for pad: Array in plan.get("pads", [[]]):
			_level_pad(layout.scatter, layout.road, plan, pad)
		_park(layout.scatter, plan)
	world_root.name = "Desert"
	_materials()
	_terrain()
	_far(layout.far)
	_road(layout.road_drawn, layout.road)
	_scatter(layout.scatter)
	var scene := PackedScene.new()
	scene.pack(world_root)
	print("saved ", ResourceSaver.save(scene, "res://world/desert.scn", ResourceSaver.FLAG_COMPRESS))
	world_root.free()
	quit()


## Levels the ground under a building and what stands beside it, and clears it of rocks and bushes. The highway stays as it is.
## pad: x0, z0, x1, z1 seen from the building, how wide its slope is, how much higher than the first pad. Empty: just round the building.
func _level_pad(scatter: Dictionary, road: Array, plan: Dictionary, pad: Array) -> void:
	var c := Vector2(plan.at[0], plan.at[1])
	var turn := Vector2(cos(plan.yaw), sin(plan.yaw))
	var flat := Rect2(-float(plan.half[0]) - 3.0, -float(plan.half[1]) - 3.0, float(plan.half[0]) * 2.0 + (13.0 if plan.has("tank") else 6.0), float(plan.half[1]) * 2.0 + 6.0)
	var blend := 13.0
	var span := 45
	if pad:
		flat = Rect2(pad[0], pad[1], pad[2] - pad[0], pad[3] - pad[1])
		blend = pad[4]
		span = 75
	var old := heights.duplicate()
	var local := func(x: float, z: float) -> Vector2:
		var d := Vector2(x, z) - c
		return Vector2(turn.x * d.x - turn.y * d.y, turn.y * d.x + turn.x * d.y)
	var past := func(p: Vector2, r: Rect2) -> Vector2:  # how far outside a rectangle, each way
		return Vector2(maxf(r.position.x - p.x, p.x - r.end.x), maxf(r.position.y - p.y, p.y - r.end.y))
	var mean := 0.0
	var n := 0
	var near_road := road.filter(func(q: Array) -> bool: return Vector2(q[0], q[1]).distance_to(c) < span + 25.0)
	for z in range(int(c.y) - span, int(c.y) + span + 1):
		for x in range(int(c.x) - span, int(c.x) + span + 1):
			if flat.has_point(local.call(x, z)):
				mean += h(x + 512, z + 512)
				n += 1
	mean /= n
	if _base == INF:
		_base = mean
	elif pad:
		mean = _base + float(pad[5])
	for z in range(int(c.y) - span, int(c.y) + span + 1):
		for x in range(int(c.x) - span, int(c.x) + span + 1):
			var o: Vector2 = past.call(local.call(x, z), flat)
			if maxf(o.x, o.y) > blend:
				continue
			var to_road := 1e9
			for q: Array in near_road:
				to_road = minf(to_road, Vector2(q[0] - x, q[1] - z).length())
			var i := (z + 512) * N + x + 512
			var keep := maxf(smoothstep(0.0, blend, o.max(Vector2.ZERO).length()), 1.0 - smoothstep(4.4, 6.0, to_road))
			heights[i] = lerpf(mean, heights[i], keep)
	var walls := flat if pad else Rect2(-float(plan.half[0]), -float(plan.half[1]), float(plan.half[0]) * 2.0, float(plan.half[1]) * 2.0)
	var yard := flat.grow_individual(1.5, 1.5, 1.0, 0.5)
	for kind: String in scatter:
		var keep := []
		for p: Array in scatter[kind]:
			var at: Vector2 = local.call(p[0], p[2])
			var o: Vector2 = past.call(at, walls.grow(1.0) if kind in ["rock", "stone"] else yard)
			if maxf(o.x, o.y) < 0.0:
				continue
			if maxf(o.x, o.y) < 25.0:
				var now := _ground(p[0], p[2])
				var new := heights
				heights = old
				p[1] += now - _ground(p[0], p[2])
				heights = new
			keep.append(p)
		scatter[kind] = keep


## The wrecks and scrap a plan wants beside its building: kind, x, z, turn, colour.
func _park(scatter: Dictionary, plan: Dictionary) -> void:
	for car: Array in plan.get("cars", []):
		var x: float = plan.at[0] + cos(plan.yaw) * car[1] + sin(plan.yaw) * car[2]
		var z: float = plan.at[1] - sin(plan.yaw) * car[1] + cos(plan.yaw) * car[2]
		scatter[car[0]].append([x, _ground(x, z) - 0.02, z, car[3] + plan.yaw, 1.0, 0.0, 0.0, 0.0, 0.0] + car[4])


func _add(node: Node, parent: Node = world_root) -> void:
	parent.add_child(node)
	node.owner = world_root


func _tex(n: String) -> Texture2D:
	return load("res://assets/textures/%s.png" % n)


func _materials() -> void:
	for m: Array in [["wreck", ["steel", "sand"]], ["terrain", ["sand", "gravel", "rock"]], ["road", ["asphalt", "sand"]], ["far_land", ["rock", "sand"]]]:
		var mat := ShaderMaterial.new()
		mat.shader = load("res://world/shaders/%s.gdshader" % m[0])
		for layer: String in m[1]:
			mat.set_shader_parameter(layer + "_ah", _tex(layer + "_albedo_height"))
			mat.set_shader_parameter(layer + "_nra", _tex(layer + "_normal_rough_ao"))
		if m[0] == "terrain":
			mat.set_shader_parameter("control", load(OUT + "control.png"))
		ResourceSaver.save(mat, "res://world/terrain/%s_material.tres" % m[0])


func _mesh(arrays: Array, mat: Material, lods := true) -> ArrayMesh:
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, mat)
	if lods:
		im.generate_lods(25.0, 0.0, [])
	return im.get_mesh()


func _terrain() -> void:
	var holder := Node3D.new()
	holder.name = "Ground"
	_add(holder)
	var mat: Material = load(OUT + "terrain_material.tres")
	var index := PackedInt32Array()
	var w := CHUNK + 1
	for z in CHUNK:
		for x in CHUNK:
			var i := z * w + x
			if (x + z) % 2 == 0:
				index.append_array([i, i + 1, i + w, i + 1, i + w + 1, i + w])
			else:
				index.append_array([i, i + 1, i + w + 1, i, i + w + 1, i + w])
	for cz in (N - 1) / CHUNK:
		for cx in (N - 1) / CHUNK:
			var v := PackedVector3Array()
			var n := PackedVector3Array()
			var origin := Vector3((cx + 0.5) * CHUNK - HALF, 0, (cz + 0.5) * CHUNK - HALF)
			for z in w:
				for x in w:
					var gx := cx * CHUNK + x
					var gz := cz * CHUNK + z
					v.append(Vector3(gx - HALF, h(gx, gz), gz - HALF) - origin)
					n.append(Vector3(h(gx - 1, gz) - h(gx + 1, gz), 2.0, h(gx, gz - 1) - h(gx, gz + 1)).normalized())
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = v
			a[Mesh.ARRAY_NORMAL] = n
			a[Mesh.ARRAY_INDEX] = index
			var mi := MeshInstance3D.new()
			mi.name = "Chunk_%d_%d" % [cx, cz]
			mi.mesh = _mesh(a, mat)
			mi.position = origin
			# the sun stands higher than any slope is steep, so the ground never shades itself
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(mi, holder)
	var body := StaticBody3D.new()
	body.name = "GroundBody"
	_add(body)
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = heights
	var cs := CollisionShape3D.new()
	cs.shape = shape
	_add(cs, body)


func _far(size: Array) -> void:
	var data := FileAccess.get_file_as_bytes(OUT + "far.bin").to_float32_array()
	var rings := int(size[0])
	var seg := int(size[1])
	var v := PackedVector3Array()
	for i in rings * seg:
		v.append(Vector3(data[i * 3], data[i * 3 + 1], data[i * 3 + 2]))
	var n := PackedVector3Array()
	for r in rings:
		for s in seg:
			var out := v[mini(r + 1, rings - 1) * seg + s] - v[maxi(r - 1, 0) * seg + s]
			var round_ := v[r * seg + (s + 1) % seg] - v[r * seg + (s - 1 + seg) % seg]
			n.append(round_.cross(out).normalized())
	var holder := Node3D.new()
	holder.name = "FarLand"
	_add(holder)
	const SLICES := 16  # so that only what is in view gets drawn
	var wide := seg / SLICES
	for slice in SLICES:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var pv := PackedVector3Array()
		var pn := PackedVector3Array()
		var index := PackedInt32Array()
		for r in rings:
			for s in wide + 1:
				var i := r * seg + (slice * wide + s) % seg
				pv.append(v[i])
				pn.append(n[i])
				if r < rings - 1 and s < wide:
					var o := r * (wide + 1) + s
					index.append_array([o, o + wide + 1, o + 1, o + 1, o + wide + 1, o + wide + 2])
		a[Mesh.ARRAY_VERTEX] = pv
		a[Mesh.ARRAY_NORMAL] = pn
		a[Mesh.ARRAY_INDEX] = index
		var mi := MeshInstance3D.new()
		mi.name = "Slice%d" % slice
		mi.mesh = _mesh(a, load(OUT + "far_land_material.tres"), false)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(mi, holder)


func _ground(x: float, z: float) -> float:
	var ix := floori(x + HALF)
	var iz := floori(z + HALF)
	var fx := x + HALF - ix
	var fz := z + HALF - iz
	return lerpf(lerpf(h(ix, iz), h(ix + 1, iz), fx), lerpf(h(ix, iz + 1), h(ix + 1, iz + 1), fx), fz)


## `points` is all that is drawn; `line` the part on the map, where crates may lie.
func _road(points: Array, on_map: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := [-4.2, -2.1, 0.0, 2.1, 4.2]
	for i in points.size():
		var p := Vector3(points[i][0], points[i][2] + 0.05, points[i][1])
		var q0: Array = points[maxi(i - 1, 0)]
		var q1: Array = points[mini(i + 1, points.size() - 1)]
		var dir := Vector3(q1[0] - q0[0], 0, q1[1] - q0[1]).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		for c: float in across:
			st.set_uv(Vector2(c, i * 2.0))
			var v := p + side * c
			v.y = maxf(_ground(v.x, v.z), minf(v.y, _ground(v.x, v.z) + 0.06)) + 0.045  # lies on the ground, never cuts into it
			st.add_vertex(v)
	for i in points.size() - 1:
		for c in 4:
			var a := i * 5 + c
			for k in [a, a + 5, a + 1, a + 1, a + 5, a + 6]:
				st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(load(OUT + "road_material.tres"))
	var mi := MeshInstance3D.new()
	mi.name = "Road"
	var line := PackedVector3Array()
	for p: Array in on_map:
		line.append(Vector3(p[0], p[2], p[1]))
	mi.set_meta("line", line)  # crates are placed along it
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mi)


func _scatter(kinds: Dictionary) -> void:
	var holder := Node3D.new()
	holder.name = "Scatter"
	_add(holder)
	var body := StaticBody3D.new()
	body.name = "RockBody"
	_add(body)
	var metal := StaticBody3D.new()
	metal.name = "MetalBody"
	_add(metal)
	var under: Array[Transform3D] = []
	for kind: String in KINDS:
		var glb: Node = load("res://assets/models/%s/%s.glb" % ["wrecks" if kind in WRECKS else "baked", kind]).instantiate()
		var src: MeshInstance3D = glb.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh: Mesh = src.mesh.duplicate()
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, load(OUT + "wreck_material.tres") if kind in WRECKS else _prop_material(kind, mesh.surface_get_material(s).duplicate()))
		var path := "res://assets/models/baked/%s_mesh.res" % kind
		ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
		mesh = load(path)
		var info: Array = KINDS[kind]
		var shape: Shape3D
		if info[2] == "hull":
			shape = mesh.create_convex_shape(true, true)
		elif info[2] == "mesh":
			shape = mesh.create_trimesh_shape()
		var cells := {}
		var paints := {}
		for p: Array in kinds[kind]:
			var up := Vector3(p[5] * 0.8 + p[7], 1, p[6] * 0.8 + p[8]).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, p[3])
			if kind == "tyre":
				b = b * Basis(Vector3.RIGHT, PI / 2.0)
			if kind == "log":
				b = b * Basis(Vector3.RIGHT, 0.0)
			var t := Transform3D(b.scaled_local(Vector3.ONE * float(p[4])), Vector3(p[0], p[1], p[2]))
			var key := Vector2i(floori(p[0] / CELL), floori(p[2] / CELL))
			cells.get_or_add(key, []).append(t)
			if kind in WRECKS:
				paints.get_or_add(key, []).append(Color(p[9], p[10], p[11]))
			if kind in WRECKS or kind == "covered_car":
				var size := mesh.get_aabb().size
				under.append(Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, p[3]).scaled_local(Vector3(size.x * 1.75, 1.0, size.z * 1.3)), Vector3(p[0], p[1] + 0.17, p[2])))
			if shape:
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.transform = t
				_add(cs, metal if kind in METAL else body)
		for key: Vector2i in cells:
			var centre := Vector3((key.x + 0.5) * CELL, 0, (key.y + 0.5) * CELL)
			centre.y = cells[key][0].origin.y
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = kind in WRECKS
			mm.mesh = mesh
			mm.instance_count = cells[key].size()
			for i in mm.instance_count:
				var t: Transform3D = cells[key][i]
				t.origin -= centre
				mm.set_instance_transform(i, t)
				if mm.use_custom_data:
					mm.set_instance_custom_data(i, paints[key][i])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = centre
			mmi.name = "%s_%d_%d" % [kind, key.x + 8, key.y + 8]
			mmi.set_meta("range", info[0])
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if info[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(mmi, holder)
		glb.free()
	_contact(under)


## One draw call for the soft shade under all vehicles.
func _contact(under: Array[Transform3D]) -> void:
	var quad := QuadMesh.new()
	quad.orientation = PlaneMesh.FACE_Y
	var mat := ShaderMaterial.new()
	mat.shader = load("res://world/shaders/contact.gdshader")
	mat.render_priority = -60
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = under.size()
	for i in under.size():
		mm.set_instance_transform(i, under[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WreckShade"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mmi)


func _prop_material(kind: String, m: BaseMaterial3D) -> BaseMaterial3D:
	m.metallic = 0.0
	m.metallic_specular = 0.3
	if kind == "bush":
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.4
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.albedo_color = Color(2.3, 2.15, 1.75)
	elif kind in ["branch", "log"]:
		m.albedo_color = Color(1.0, 0.94, 0.86)
	elif kind in ["covered_car", "tyre", "barrel", "barrier"]:
		m.albedo_color = Color(0.9, 0.87, 0.82)
	elif kind == "rock":
		m.albedo_color = Color(0.72, 0.74, 0.72)
	else:
		m.albedo_color = Color(0.82, 0.85, 0.86)
	return m
