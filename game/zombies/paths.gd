class_name Paths
extends RefCounted
## Finds ways around boulders and steep dunes on a grid baked by tools/bake_walk_grid.gd.
## Most of the desert is open, so a straight line is tried first.

const CELLS := 512
const SIZE := 2.0
const HALF := 512.0

var _blocked: PackedByteArray
var _grid := AStarGrid2D.new()


func _init(image: Image) -> void:
	_blocked = image.get_data()
	_grid.region = Rect2i(0, 0, CELLS, CELLS)
	_grid.cell_size = Vector2(SIZE, SIZE)
	_grid.offset = centre(Vector2i.ZERO)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_grid.update()
	for i in _blocked.size():
		if _blocked[i]:
			_grid.set_point_solid(Vector2i(i % CELLS, i / CELLS))


static func cell(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x + HALF) / SIZE), 0, CELLS - 1), clampi(int((z + HALF) / SIZE), 0, CELLS - 1))


static func centre(c: Vector2i) -> Vector2:
	return Vector2((c.x + 0.5) * SIZE - HALF, (c.y + 0.5) * SIZE - HALF)


## Shuts the squares whose middle lies in the building: inside it another plan takes over.
func close(within: Callable) -> void:
	for i in _blocked.size():
		if not _blocked[i] and within.call(centre(Vector2i(i % CELLS, i / CELLS))):
			_blocked[i] = 1
			_grid.set_point_solid(Vector2i(i % CELLS, i / CELLS))


func blocked(x: float, z: float) -> bool:
	return _blocked[clampi(int((z + HALF) / SIZE), 0, CELLS - 1) * CELLS + clampi(int((x + HALF) / SIZE), 0, CELLS - 1)] != 0


func clear_line(from: Vector2, to: Vector2) -> bool:
	var steps := ceili(from.distance_to(to))
	var d := (to - from) / maxf(steps, 1)
	for i in range(1, steps):
		var p := from + d * i
		if blocked(p.x, p.y):
			return false
	return true


## Corners to walk through, ending at `to`. Just [to] when nothing is in the way.
func find(from: Vector2, to: Vector2) -> PackedVector2Array:
	if clear_line(from, to):
		return [to]
	var a := _open_near(cell(from.x, from.y))
	var b := _open_near(cell(to.x, to.y))
	var way := _grid.get_point_path(a, b, true)
	if way.size() < 2:
		return [to]
	# keep only the corners that are needed
	var out := PackedVector2Array()
	var at := from
	var i := 0
	while i < way.size() - 1:
		var j := mini(i + 1, way.size() - 1)
		while j + 1 < way.size() and clear_line(at, way[j + 1]):
			j += 1
		at = way[j]
		out.append(at)
		i = j
	if clear_line(at, to):
		out[out.size() - 1] = to
	return out


func _open_near(c: Vector2i) -> Vector2i:
	for r in 6:
		for y in range(-r, r + 1):
			for x in range(-r, r + 1):
				var p := c + Vector2i(x, y)
				if maxi(absi(x), absi(y)) == r and _grid.is_in_boundsv(p) and not _grid.is_point_solid(p):
					return p
	return c
