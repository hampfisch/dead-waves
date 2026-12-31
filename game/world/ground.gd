class_name Ground
extends RefCounted
## Fast ground height lookup, shared by everything that stands on the desert.

const N := 1025
const HALF := 512.0
const EDGE := 285.0  ## metres north, south, east and west within which zombies and crates appear
const TURN := 325.0  ## past this the player is told to turn round (rounded square, see `out`)
const STOP := 350.0  ## and nobody gets any further
static var _heights: PackedFloat32Array
static var buildings: Buildings  ## they know their own floors


static func setup(shape: HeightMapShape3D) -> void:
	_heights = shape.map_data


## How far out a place is, in metres; the map is a square with round corners.
static func out(x: float, z: float) -> float:
	return pow(pow(absf(x), 4.0) + pow(absf(z), 4.0), 0.25)


static func height(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, N - 1.001)
	var fz := clampf(z + HALF, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var a := fx - i
	var b := fz - j
	var o := j * N + i
	return lerpf(lerpf(_heights[o], _heights[o + 1], a), lerpf(_heights[o + N], _heights[o + N + 1], a), b)


## What somebody or something at height y would stand on: a floor or stairs of a building, else the desert.
static func below(x: float, z: float, y: float) -> float:
	var b := buildings.at(x, z) if buildings else null
	return b.floor_at(x, z, y) if b else height(x, z)


## Which way up is on it.
static func up(x: float, z: float, y := -1e9) -> Vector3:
	var b := buildings.at(x, z) if buildings else null
	return b.up_at(x, z, y) if b else normal(x, z)


static func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.6, z) - height(x + 0.6, z), 1.2, height(x, z - 0.6) - height(x, z + 0.6)).normalized()
