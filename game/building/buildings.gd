class_name Buildings
extends RefCounted
## Every building on the map. The desert, the zombies and the turrets ask here; each building answers for its own floors.
## They stand far apart, so one place is never near two of them.

var all: Array[Building] = []


## The building whose plan covers this place, or null out in the desert.
func at(x: float, z: float) -> Building:
	for b in all:
		if absf(x - b._at.x) < b.wide and absf(z - b._at.z) < b.wide and b.near(x, z):
			return b
	return null


func inside(p: Vector3) -> bool:
	var b := at(p.x, p.z)
	return b != null and b.inside(p)


func indoors(p: Vector3) -> bool:
	var b := at(p.x, p.z)
	return b != null and b.indoors(p)


## Tells the path finder about barriers. Only while no search is running on the other core.
func settle() -> void:
	for b in all:
		b.settle()


## How far somebody at `from` (in the building `home`, or null) walks to a place in the building `house`, stairs and all.
func walk_length(from: Vector3, home: Building, house: Building, local: Vector2, foot: Vector3) -> float:
	return house.walk_length(house._local(from), house.footing(from) if home == house else Vector3(0, -1, 0), local, foot)


## Corners to walk through from one place to another. Runs on another core.
func route(paths: Paths, from: Vector3, to: Vector3, who := -1) -> PackedVector2Array:
	var a := at(from.x, from.z)
	var b := at(to.x, to.z)
	if a == null and b == null:
		return paths.find(Vector2(from.x, from.z), Vector2(to.x, to.z))
	if a == null or b == null or a == b:
		return (b if b else a).route(paths, from, to, who)
	var door := b.way_in(from, to)  # out of one building, then into the other
	var step := Vector3(door.x, b._at.y, door.y)
	var out := a.route(paths, from, step, who)
	if out.is_empty() or out[-1].distance_to(door) < 3.0:
		out.append_array(b.route(paths, step, to, who))
	return out
