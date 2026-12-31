class_name Human
extends RefCounted
## Somebody the zombies can go for: the player at this Mac, or on the host a friend somewhere else.

var peer := 0  ## 0 is the player at this Mac, otherwise the friend's connection number
var at := Vector3.ZERO  ## of the feet
var eye := Vector3.ZERO
var look := Vector3.FORWARD
var alive := true


func flat() -> Vector2:
	return Vector2(at.x, at.z)


## Whether this friend may have that place on screen. Wider than any screen, so nothing pops up at its edge.
func faces(p: Vector3) -> bool:
	return look.dot(eye.direction_to(p)) > 0.45
