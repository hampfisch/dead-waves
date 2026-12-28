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
	"rock": [0.45, false, ""], "stone": [0.2, false, ""], "bush": [1.0, true, ""], "branch": [0.5, true, ""], "log": [0.0, true, "hull"]}

var heights: PackedFloat32Array
var world_root := Node3D.new()


func h(x: int, z: int) -> float:
	return heights[clampi(z, 0, N - 1) * N + clampi(x, 0, N - 1)]


func _init() -> void:
	heights = FileAccess.get_file_as_bytes(OUT + "height.bin").to_float32_array()
	var layout: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OUT + "layout.json"))
	world_root.name = "Desert"
	_materials()
	_terrain()
	_far(layout.far)
	_road(layout.road)
	_scatter(layout.scatter)
	var scene := PackedScene.new()
	scene.pack(world_root)
	print("saved ", ResourceSaver.save(scene, "res://world/desert.scn", ResourceSaver.FLAG_COMPRESS))
	world_root.free()
	quit()


func _add(node: Node, parent: Node = world_root) -> void:
	parent.add_child(node)
	node.owner = world_root


func _tex(n: String) -> Texture2D:
	return load("res://assets/textures/%s.png" % n)


func _materials() -> void:
	for m: Array in [["terrain", ["sand", "gravel", "rock"]], ["road", ["asphalt", "sand"]], ["far_land", ["rock", "sand"]]]:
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
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in rings * seg:
		st.add_vertex(Vector3(data[i * 3], data[i * 3 + 1], data[i * 3 + 2]))
	for r in rings - 1:
		for s in seg:
			var a := r * seg + s
			var b := r * seg + (s + 1) % seg
			for k in [a, a + seg, b, b, a + seg, b + seg]:
				st.add_index(k)
	st.generate_normals()
	st.set_material(load(OUT + "far_land_material.tres"))
	var mi := MeshInstance3D.new()
	mi.name = "FarLand"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add(mi)


func _road(points: Array) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var across := [-3.9, -2.0, 0.0, 2.0, 3.9]
	for i in points.size():
		var p := Vector3(points[i][0], points[i][2] + 0.05, points[i][1])
		var q0: Array = points[maxi(i - 1, 0)]
		var q1: Array = points[mini(i + 1, points.size() - 1)]
		var dir := Vector3(q1[0] - q0[0], 0, q1[1] - q0[1]).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		for c: float in across:
			st.set_uv(Vector2(c, i * 2.0))
			st.add_vertex(p + side * c - Vector3(0, 0.02 * absf(c) if absf(c) < 3.0 else 0.2, 0))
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
	for p: Array in points:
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
	for kind: String in KINDS:
		var glb: Node = load("res://assets/models/baked/%s.glb" % kind).instantiate()
		var src: MeshInstance3D = glb.find_children("*", "MeshInstance3D", true, false)[0]
		var mesh: Mesh = src.mesh.duplicate()
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, _prop_material(kind, mesh.surface_get_material(s).duplicate()))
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
		for p: Array in kinds[kind]:
			var up := Vector3(p[5] * 0.8 + p[7], 1, p[6] * 0.8 + p[8]).normalized()
			var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, p[3])
			if kind == "log":
				b = b * Basis(Vector3.RIGHT, 0.0)
			var t := Transform3D(b.scaled_local(Vector3.ONE * float(p[4])), Vector3(p[0], p[1], p[2]))
			var key := Vector2i(floori(p[0] / CELL), floori(p[2] / CELL))
			cells.get_or_add(key, []).append(t)
			if shape:
				var cs := CollisionShape3D.new()
				cs.shape = shape
				cs.transform = t
				_add(cs, body)
		for key: Vector2i in cells:
			var centre := Vector3((key.x + 0.5) * CELL, 0, (key.y + 0.5) * CELL)
			centre.y = cells[key][0].origin.y
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mesh
			mm.instance_count = cells[key].size()
			for i in mm.instance_count:
				var t: Transform3D = cells[key][i]
				t.origin -= centre
				mm.set_instance_transform(i, t)
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.position = centre
			mmi.name = "%s_%d_%d" % [kind, key.x + 8, key.y + 8]
			mmi.set_meta("range", info[0])
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if info[1] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add(mmi, holder)
		glb.free()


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
	elif kind == "rock":
		m.albedo_color = Color(0.72, 0.74, 0.72)
	else:
		m.albedo_color = Color(0.82, 0.85, 0.86)
	return m
