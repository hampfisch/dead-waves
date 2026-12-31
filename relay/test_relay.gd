extends SceneTree
## Rude visitors for a relay on this Mac, in 25 seconds:
##   godot --headless --path relay -s relay.gd -- port=24819 bind=127.0.0.1 &
##   godot --headless --path relay -s test_relay.gd

var _bad := 0


class Guest:
	var net := ENetConnection.new()
	var peer: ENetPacketPeer
	var up := false
	var told := []  # [what, id, words]
	var got := []  # [channel, from, data]

	func _init() -> void:
		net.create_host(1, 16)
		peer = net.connect_to_host("127.0.0.1", 24819, 16)

	func poll() -> void:
		for i in 500:
			var e := net.service()
			if e[0] == ENetConnection.EVENT_CONNECT:
				up = true
			elif e[0] == ENetConnection.EVENT_DISCONNECT:
				up = false
			elif e[0] == ENetConnection.EVENT_RECEIVE:
				var d := peer.get_packet()
				if e[3] == 0:
					told.append([d[0], d.decode_s32(1), d.slice(5).get_string_from_utf8()])
				else:
					got.append([e[3], d.decode_s32(1), d.slice(5)])
			else:
				return

	func ask(kind: int, code := "AAAAA", speaks := 1) -> void:
		var b := PackedByteArray([speaks, kind])
		b.append_array(code.to_ascii_buffer())
		peer.send(0, b, ENetPacketPeer.FLAG_RELIABLE)

	func send(to: int, words: String) -> void:
		var b := PackedByteArray([2, 0, 0, 0, 0])
		b.encode_s32(1, to)
		b.append_array(words.to_utf8_buffer())
		peer.send(1, b, ENetPacketPeer.FLAG_RELIABLE)


func _initialize() -> void:
	_run()


func _expect(ok: bool, words: String) -> void:
	_bad += 0 if ok else 1
	print("%s  %s" % ["ok  " if ok else "FAIL", words])


func _pass(all: Array, seconds: float) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000
	while Time.get_ticks_msec() < end:
		for g: Guest in all:
			g.poll()
		await process_frame


func _run() -> void:
	var a := Guest.new()
	var b := Guest.new()
	var c := Guest.new()
	var d := Guest.new()
	var all := [a, b, c, d]
	await _pass(all, 0.6)
	a.ask(0)
	d.ask(0)
	await _pass(all, 0.4)
	var code: String = a.told[0][2]
	_expect(code.length() == 5 and a.told[0][1] == 1 and d.told[0][2] != code, "every host gets a room of their own")
	b.ask(1, code)
	c.ask(1, code)
	await _pass(all, 0.4)
	var ib: int = b.told[0][1]
	var ic: int = c.told[0][1]
	_expect(ib > 1 and ic > 1 and ib != ic and [2, 1, ""] in b.told and [2, ic, ""] in b.told and [2, ib, ""] in a.told, "three in a room know of each other")
	b.send(1, "to host")
	b.send(0, "to all")
	b.send(-1, "not host")
	await _pass(all, 0.4)
	_expect(a.got.size() == 2 and c.got.size() == 2 and a.got[0][1] == ib and a.got[0][2].get_string_from_utf8() == "to host", "passed on to the right ones, under the true sender")
	_expect(d.got.is_empty() and b.got.is_empty(), "the other room hears nothing")
	b.ask(0)
	b.ask(1, d.told[0][2])
	await _pass(all, 0.4)
	_expect(b.told.filter(func(t: Array) -> bool: return t[0] == 0).size() == 1, "nobody sits in two rooms")
	# nonsense of every length on every channel
	for i in 400:
		c.peer.send(i % 16, OS.get_entropy(1 + i % 60), ENetPacketPeer.FLAG_RELIABLE)
	c.peer.send(3, PackedByteArray([1]), ENetPacketPeer.FLAG_RELIABLE)
	await _pass(all, 0.6)
	a.got.clear()
	b.send(1, "still here")
	await _pass(all, 0.3)
	_expect(a.got.size() >= 1 and a.up, "nonsense does no harm")
	# far too much
	var big := OS.get_entropy(100000)
	for i in 60:
		c.peer.send(2, big, ENetPacketPeer.FLAG_RELIABLE)
	await _pass(all, 3.0)
	_expect(not c.up and a.up and b.up and [3, ic, ""] in a.told, "who floods is thrown out, the others stay")
	# from one address: two more places are left beside a, b and d
	var more := []
	for i in 5:
		more.append(Guest.new())
	await _pass(all + more, 0.8)
	_expect(more.filter(func(g: Guest) -> bool: return g.told.is_empty()).size() == 3, "six at most from one address")
	# whoever only connects is sent away
	await _pass(all + more, 7.5)
	_expect(more.all(func(g: Guest) -> bool: return not g.up) and a.up, "silent visitors are sent away")
	var words := ""
	for i in 14:
		var g := Guest.new()
		await _pass(all + [g], 0.12)
		g.ask(1, "ZZZZZ", 1)
		await _pass(all + [g], 0.12)
		words = g.told[0][2] if g.told else ""
		if g.peer.is_active():
			g.peer.peer_disconnect_now()
		g.net.flush()
	_expect(words.begins_with("Too many wrong"), "nobody guesses codes")
	a.peer.peer_disconnect()
	await _pass(all, 0.6)
	_expect(not b.up and d.up, "without its host a room closes, the other stays")
	print("RELAYTEST %s" % ("PASSED" if _bad == 0 else "FAILED %d" % _bad))
	quit(_bad)
