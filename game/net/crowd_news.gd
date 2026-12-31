class_name CrowdNews
extends RefCounted
## What the host's zombies do, packed small for the others. Two streams:
## - `events`, which must all arrive and in order: who appears, which movement begins, hits, throws.
## - snapshots, many times a second: where everybody walks. One that gets lost is simply overtaken by the next.
## The reading side is at the bottom of this file, in the same order as the writing side.

enum {SPAWN, PLAY, HIT, FLING, FLAT, TEAR, OFF, MOVED, CLEAR}
const LIFE := 63  ## so much of a body's reuse count goes with each place: a late place never moves its next owner
const ENTRY := 10  ## bytes for one place
const MOST := 110  ## places in one packet, so it is never split up on the way

var events := StreamPeerBuffer.new()
var clips := {}  ## name -> number, the same on every Mac because the list is sorted
var _names: PackedStringArray


func _init(names: PackedStringArray) -> void:
	_names = names.duplicate()
	_names.sort()
	for i in _names.size():
		clips[_names[i]] = i


func _begin(kind: int, z: Zombie) -> void:
	events.put_u8(kind)
	events.put_u16(z.slot)


func _way(v: Vector3) -> void:
	events.put_half(v.x)
	events.put_half(v.y)
	events.put_half(v.z)


func _place(v: Vector3) -> void:
	events.put_float(v.x)
	events.put_float(v.y)
	events.put_float(v.z)


func spawn(z: Zombie, at: Vector3, yaw: float) -> void:
	_begin(SPAWN, z)
	events.put_u32(z.life)
	events.put_u8(z.horde.types.find(z.type))
	events.put_u8(z.rig.people.find(z.who))
	events.put_u8(z._walk)
	events.put_u16(z.wounds.gone)
	_way(z.tint)
	events.put_half(z.scale.x)
	events.put_half(z._pace)
	_place(at)
	events.put_half(yaw)


func play(z: Zombie, clip: String, speed: float, blend: float) -> void:
	_begin(PLAY, z)
	events.put_u8(clips[clip])
	events.put_half(speed)
	events.put_u8(clampi(roundi(blend * 200.0), 0, 255))


## `by` is the friend who shot, so that they do not see the same blood twice.
func hit(z: Zombie, part: int, at: Vector3, dir: Vector3, big: bool, force: int, killed: bool, by: int) -> void:
	_begin(HIT, z)
	events.put_u8(part)
	_way(at - z.part_position(part))  # the body stands a little elsewhere on the other screen
	_way(dir)
	events.put_u8(int(big) | int(killed) << 1 | int(z.by_turret) << 2 | force << 3)
	events.put_u16(z.wounds.gone)
	events.put_32(by)


func fling(z: Zombie, velocity: Vector3) -> void:
	_begin(FLING, z)
	_way(velocity)
	events.put_float(z._stand)


func flat(z: Zombie) -> void:
	_begin(FLAT, z)


func tear(z: Zombie, push: Vector3, wild: float) -> void:
	_begin(TEAR, z)
	_way(push)
	events.put_half(wild)


func off(z: Zombie) -> void:
	_begin(OFF, z)


func moved(z: Zombie) -> void:
	_begin(MOVED, z)
	events.put_u32(z.life)
	_place(z.global_position)


## Everybody is gone: a new run.
func clear() -> void:
	events.clear()
	events.put_u8(CLEAR)
	events.put_u16(0)


func take() -> PackedByteArray:
	var out := events.data_array
	events.clear()
	return out


## Everybody who walks right now, for somebody who joins late.
static func all_of(horde: Horde) -> PackedByteArray:
	var n := CrowdNews.new(horde.rig.clip_names())
	for z in horde.living():
		n.spawn(z, Vector3(z.global_position.x, z._stand, z.global_position.z), z._yaw)
		n.play(z, z._clip, z._ap.get_animation(z._clip).length / z._length, 0.0)
	return n.take()


# ---------------------------------------------------------------- where everybody is

## Packets of places for one friend: those near them every time, the far ones every third time.
static func places(live: Array[Zombie], round_: int, eye: Vector3) -> Array[PackedByteArray]:
	var out: Array[PackedByteArray] = []
	var b := StreamPeerBuffer.new()
	for z in live:
		if not z.alive() or ((z.slot + round_) % 3 != 0 and z.global_position.distance_squared_to(eye) > 3600.0):
			continue
		b.put_u16(z.slot | (z.life & LIFE) << 10)
		b.put_16(clampi(roundi(z.global_position.x * 90.0), -32768, 32767))
		b.put_16(clampi(roundi(z.global_position.z * 90.0), -32768, 32767))
		b.put_16(clampi(roundi(z._stand * 100.0), -32768, 32767))
		b.put_u8(roundi(fposmod(z._yaw, TAU) / TAU * 256.0) & 255)
		b.put_u8(clampi(roundi(z._ap.speed_scale * 60.0), 0, 255))
		if b.get_size() >= MOST * ENTRY:
			out.append(b.data_array)
			b = StreamPeerBuffer.new()
	if b.get_size() > 0:
		out.append(b.data_array)
	return out


static func read_places(data: PackedByteArray, all: Array[Zombie]) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	for i in data.size() / ENTRY:
		var who := b.get_u16()
		var x := b.get_16() / 90.0
		var zz := b.get_16() / 90.0
		var y := b.get_16() / 100.0
		var yaw := b.get_u8() / 256.0 * TAU
		var pace := b.get_u8() / 60.0
		var slot := who & 1023
		if slot < all.size() and all[slot].alive() and all[slot].life & LIFE == who >> 10:
			all[slot].hear(Vector3(x, y, zz), yaw, pace)


# ---------------------------------------------------------------- the other side

func _read_way(b: StreamPeerBuffer) -> Vector3:
	var x := b.get_half()
	var y := b.get_half()
	return Vector3(x, y, b.get_half())


func _read_place(b: StreamPeerBuffer) -> Vector3:
	var x := b.get_float()
	var y := b.get_float()
	return Vector3(x, y, b.get_float())


## Acts out on this Mac what happened on the host's. `me` is this Mac's own connection number.
func read(data: PackedByteArray, horde: Horde, me: int) -> void:
	var b := StreamPeerBuffer.new()
	b.data_array = data
	while b.get_available_bytes() >= 3:
		var kind := b.get_u8()
		var slot := b.get_u16()
		if kind == CLEAR:
			horde.clear_all()
			continue
		if kind > CLEAR or slot >= horde._all.size():
			push_error("Unknown news about a zombie: %d for %d" % [kind, slot])
			return
		var z := horde._all[slot]
		match kind:
			SPAWN:
				var life := b.get_u32()
				var type := horde.types[mini(b.get_u8(), horde.types.size() - 1)]
				var who := z.rig.people[mini(b.get_u8(), z.rig.people.size() - 1)]
				var walk := b.get_u8()
				var gone := b.get_u16()
				var tint := _read_way(b)
				var size := b.get_half()
				var pace := b.get_half()
				var at := _read_place(b)
				var yaw := b.get_half()
				horde.enter(z, at, yaw, type)
				z.look_like(life, who, walk, gone, tint, size, pace)
			PLAY:
				var clip := _names[mini(b.get_u8(), _names.size() - 1)]
				var speed := b.get_half()
				z.act(clip, speed, b.get_u8() / 200.0)
			HIT:
				var part := mini(b.get_u8(), Wounds.PARTS - 1)
				var at := _read_way(b)
				var dir := _read_way(b)
				var how := b.get_u8()
				var gone := b.get_u16()
				z.show_hit(part, at, dir, how & 1 != 0, how >> 3, how & 2 != 0, how & 4 != 0, gone, b.get_32() == me)
			FLING:
				var v := _read_way(b)
				z._stand = b.get_float()
				z.fling(v)
			FLAT:
				z.flatten()
			TEAR:
				var push := _read_way(b)
				z.tear_apart(push, b.get_half())
			OFF:
				z.retire()
				horde._live.erase(z)
			MOVED:
				var life := b.get_u32()
				var at := _read_place(b)
				z.move_to(Vector2(at.x, at.z))
				z.life = life
