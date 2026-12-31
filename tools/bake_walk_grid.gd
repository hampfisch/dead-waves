extends SceneTree
## Marks every 2 m square a zombie cannot cross (boulders, steep dunes). Run by tools/build_world.sh.

const OUT := "res://world/terrain/walk_grid.res"


func _init() -> void:
	_bake.call_deferred()


func _bake() -> void:
	var desert: Node3D = load("res://world/desert.scn").instantiate()
	root.add_child(desert)
	for i in 3:
		await physics_frame
	var ground: CollisionObject3D = desert.get_node("GroundBody")
	Ground.setup(ground.get_child(0).shape)
	var box := BoxShape3D.new()
	box.size = Vector3(2.5, 1.1, 2.5)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	q.exclude = [ground.get_rid()]
	var space := desert.get_world_3d().direct_space_state
	var n := Paths.CELLS
	var steep := tan(deg_to_rad(float(load("res://game/core/data.gd").new().player.get_value("body", "steepest_slope_degrees"))))
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	var rocks := 0
	var slopes := 0
	for y in n:
		for x in n:
			var c := Paths.centre(Vector2i(x, y))
			var h := Ground.height(c.x, c.y)
			var slope := Vector2(Ground.height(c.x + 1, c.y) - Ground.height(c.x - 1, c.y), Ground.height(c.x, c.y + 1) - Ground.height(c.x, c.y - 1)).length() * 0.5
			q.transform = Transform3D(Basis(), Vector3(c.x, h + 1.05, c.y))
			if Ground.out(c.x, c.y) > Ground.STOP + 10.0 or slope > steep:
				slopes += 1
			elif space.intersect_shape(q, 1):
				rocks += 1
			else:
				continue
			img.set_pixel(x, y, Color.WHITE)
	ResourceSaver.save(img, OUT, ResourceSaver.FLAG_COMPRESS)
	print("saved walk grid: %d squares blocked by rocks, %d too steep" % [rocks, slopes])
	quit()
