class_name ClimbHands
extends Node3D
## The player's bare hands on a ladder (user, 31 Dec 2026): each holds its rung while the body goes past, then reaches two rungs on.
## At the top they take the rails that stand above the roof. A child of the camera; the gun is away meanwhile.

const ROUND := 0.6  ## metres climbed until a hand is back where it began: two rungs
const GRIP := 0.66  ## share of a round spent holding on
const REACH := 1.8  ## height above the feet at which a hand takes a rung
const FROM_WALL := 0.4  ## between the climber's middle and the rungs
const RUNG := Vector3(0.094, -0.030, 0.0)  ## where a bar lies in a closed hand, from its wrist
const LAST := 9.62  ## above it there are only the rails
const FIST := [14, 22, 26, 58, 74, 40, 62, 76, 42, 64, 76, 42, 60, 70, 40]
const OPEN := [4, 6, 8, 12, 18, 12, 14, 20, 14, 16, 22, 14, 20, 24, 16]

var player: Player
var hands := Hands.new()
var _shown := 0.0  ## 0 below the view, 1 on the rungs


func _ready() -> void:
	hands.setup()
	add_child(hands)
	visible = false


func _process(delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if player.climbing() else 0.0, delta / 0.22)
	visible = _shown > 0.0 and not player.health.is_dead()
	if not visible or not player.climbing():
		if not player.climbing():
			_shown = 0.0
			visible = false
		return
	var l := player.ladder()
	var house := player.ladder_house()
	var y := house.to_local(player.eye_view().origin).y - player.eye_height()  # smooth between two physics steps
	var to_wall := house.basis * Vector3(l.inward, 0, 0)
	var right := to_wall.cross(Vector3.UP)
	var side := (house.basis.inverse() * right).z
	var over := player.ladder_over()
	var view := get_parent_node_3d().global_transform.affine_inverse()
	var poses := {}
	var closed := {}
	for name_: String in ["left", "right"]:
		var s := 1.0 if name_ == "right" else -1.0
		var turns := y / ROUND + (0.5 if s > 0.0 else 0.0)
		var n := floorf(turns)
		var u := turns - n
		var low := (n - (0.5 if s > 0.0 else 0.0)) * ROUND + REACH
		var k := clampf((u - GRIP) / (1.0 - GRIP), 0.0, 1.0)
		var way := smoothstep(0.0, 1.0, k)
		var off := sin(k * PI)
		var at := _hold(low, s).interpolate_with(_hold(low + ROUND, s), way)
		at.origin += Vector3(0, 0.02, 0.075) * off
		if over > 0.0:  # stepping through between the rails
			at = at.interpolate_with(_hold(10.4, s), smoothstep(0.0, 0.25, over))
			at.origin.y -= smoothstep(0.6, 1.0, over) * 0.7
		# from the ladder's own directions (right, up, away from the wall) into the world, then to the camera
		var frame := Transform3D(Basis(right, Vector3.UP, -to_wall), house.to_global(Vector3(l.foot.x + l.inward * FROM_WALL, 0, l.foot.y)))
		var pose := view * frame * at
		pose.origin.y -= (1.0 - smoothstep(0.0, 1.0, _shown)) * 0.4
		poses[name_] = pose
		closed[name_] = 1.0 - smoothstep(0.0, 0.3, k) * (1.0 - smoothstep(0.72, 1.0, k))
	var body := view * Transform3D(Basis(right, Vector3.UP, -to_wall), player.eye_view().origin)
	hands.climb(delta, poses, closed, FIST, OPEN, body)
	hands.blow(delta, Vector3.ZERO, Vector3.ZERO, Vector2(player.yaw, player.pitch), global_basis, 0.0)


## A hand closed round the ladder at this height: x to the right, y up, z away from the wall.
func _hold(h: float, s: float) -> Transform3D:
	if h > LAST:  # the rails are upright and a little wider apart
		var b := Basis(Vector3(0, 0.34, -0.94), Vector3(s, 0, 0), Vector3.ZERO)
		b.x = b.x.normalized()
		b.z = b.x.cross(b.y)
		return Transform3D(b, Vector3(s * 0.36, minf(h, 10.75), 0) - b * RUNG)
	var x := Vector3(0, 0.80, -0.60)
	var b := Basis(x, Vector3(0, 0.60, 0.80), Vector3.RIGHT)
	b = b * Basis(Vector3.UP, s * 0.10)  # elbows out a little
	return Transform3D(b, Vector3(s * 0.155, h, 0) - b * RUNG)
