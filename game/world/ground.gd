class_name Ground
extends RefCounted
## Fast ground height lookup, shared by everything that stands on the desert.

const N := 1025
const HALF := 512.0
static var _heights: PackedFloat32Array


static func setup(shape: HeightMapShape3D) -> void:
	_heights = shape.map_data


static func height(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, N - 1.001)
	var fz := clampf(z + HALF, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	var a := fx - i
	var b := fz - j
	var o := j * N + i
	return lerpf(lerpf(_heights[o], _heights[o + 1], a), lerpf(_heights[o + N], _heights[o + N + 1], a), b)


static func normal(x: float, z: float) -> Vector3:
	return Vector3(height(x - 0.6, z) - height(x + 0.6, z), 1.2, height(x, z - 0.6) - height(x, z + 0.6)).normalized()
