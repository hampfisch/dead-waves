class_name RangeTarget
extends Node3D
## Steel silhouette the size of a zombie, with separate head and body hit zones.

var distance := 0
var _swing := 0.0
var _swing_v := 0.0

@onready var _plate: Node3D = $Plate


## Returns the zone that was hit.
func take_hit(info: Dictionary) -> String:
	var zone := "head" if info.collider.name == "Head" else "body"
	_swing_v += 5.5 if zone == "head" else 3.2
	set_process(true)
	return zone


func _process(delta: float) -> void:
	_swing_v += (-_swing * 60.0 - _swing_v * 2.6) * delta
	_swing += _swing_v * delta
	_plate.rotation.x = clampf(_swing, -0.9, 0.9)
	if absf(_swing) < 0.001 and absf(_swing_v) < 0.01:
		set_process(false)

