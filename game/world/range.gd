class_name ShootingRange
extends Node3D
## Milestone 1 only: puts steel targets where the player can see them from the hill.

const TARGET := preload("res://world/target.tscn")

var moving: Array[RangeTarget] = []


func build(eye: Vector3) -> void:
	var fixed: Array = Data.shooting_range.get_value("targets", "distances")
	for i in fixed.size():
		_place(eye, fixed[i], lerpf(-24.0, 20.0, fposmod(i * 0.62, 1.0)), false)
	var walkers: Array = Data.shooting_range.get_value("targets", "moving_distances")
	for i in walkers.size():
		_place(eye, walkers[i], [-9.0, 12.0, -3.0][i % 3], true)


func _place(eye: Vector3, distance: float, degrees: float, walks: bool) -> void:
	var space := get_world_3d().direct_space_state
	var travel: float = Data.shooting_range.get_value("targets", "moving_travel") if walks else 0.0
	for attempt in 60:
		var a := deg_to_rad(degrees + (attempt + 1) / 2 * 1.3 * (1.0 if attempt % 2 else -1.0))
		var dir := Vector3(sin(a), 0, -cos(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var clear := true
		for s: float in ([-0.5, -0.25, 0.0, 0.25, 0.5] if walks else [0.0]):
			var p := eye + dir * distance + side * s * travel
			p.y = Ground.height(p.x, p.z)
			for up: float in [0.35, 1.6]:
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, p + Vector3.UP * up, 1)):
					clear = false
		if not clear:
			continue
		var t: RangeTarget = TARGET.instantiate()
		var at := eye + dir * distance
		at.y = Ground.height(at.x, at.z)
		t.position = at
		add_child(t)
		t.look_at(Vector3(eye.x, at.y, eye.z))
		t.distance = roundi(distance)
		(t.get_node("Sign") as Label3D).text = str(roundi(distance))
		if walks:
			t.walk_axis = side
			t.set_physics_process(true)
			moving.append(t)
		return
	push_warning("No clear spot for the %d m target" % distance)
