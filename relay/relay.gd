extends SceneTree
## The little server between players on different networks. Everybody connects out to it, so no one opens their own Mac to anybody,
## and the players never learn each other's address. It keeps rooms, and passes on what players of one room send each other
## without looking inside. It stores nothing and writes no addresses into its log.
##   godot --headless --path relay -s relay.gd -- port=24816
## Channel 0 is for talking with the relay itself, all others are passed on. The other side: game/net/relay_peer.gd

enum {HOST, JOIN}  ## what a player may ask
enum {ROOM, REFUSED, CAME, WENT}  ## what the relay says
const SPEAKS := 1  ## the same number stands in relay_peer.gd
const LETTERS := "ABCDEFGHJKMNPQRSTUVWXYZ"  ## none that are easily mixed up
const CODE := 5
const CHANNELS := 16
const MOST_PEERS := 160
const MOST_ROOMS := 40
const MOST_IN_ROOM := 4
const MOST_PER_ADDRESS := 6
const HELLO_WITHIN := 6000  ## ms until somebody who only connects is thrown out
const RATE := 400000.0  ## bytes a second from one player, far more than a game sends
const BURST := 2000000.0
const BIGGEST := 262144
const WRONG_CODES := 12  ## from one address in ten minutes: nobody guesses their way into a room


class Player:
	var peer: ENetPacketPeer
	var address := ""
	var since := 0
	var room := ""
	var id := 0
	var budget := BURST
	var seen := 0


class Room:
	var players := {}  # id -> Player; 1 is the host


var _net := ENetConnection.new()
var _players := {}  # ENetPacketPeer -> Player
var _rooms := {}  # code -> Room
var _wrong := {}  # address -> [how often, until when]
var _dice := Crypto.new()
var _said := ""
var _look := 0


func _initialize() -> void:
	# looks 200 times a second and sleeps in between: waiting inside service() is not built into Godot and burns a whole core
	Engine.max_fps = 200
	OS.low_processor_usage_mode = true
	OS.low_processor_usage_mode_sleep_usec = 5000
	var port := 24816
	var at := "*"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("port="):
			port = int(arg.trim_prefix("port="))
		if arg.begins_with("bind="):
			at = arg.trim_prefix("bind=")
	var e := _net.create_host_bound(at, port, MOST_PEERS, CHANNELS)
	if e != OK:
		printerr("Port %d is taken" % port)
		quit(1)
		return
	print("RELAY listens on port %d" % port)


func _process(_delta: float) -> bool:
	for i in 2000:
		var event := _net.service()
		match event[0]:
			ENetConnection.EVENT_CONNECT:
				_came(event[1])
			ENetConnection.EVENT_DISCONNECT:
				_went(event[1])
			ENetConnection.EVENT_RECEIVE:
				var peer: ENetPacketPeer = event[1]
				_heard(peer, peer.get_packet(), event[3])
			_:
				break
	_net.flush()
	var now := Time.get_ticks_msec()
	if now > _look:
		_look = now + 1000
		_tidy(now)
	return false


func _came(peer: ENetPacketPeer) -> void:
	var p := Player.new()
	p.peer = peer
	p.address = peer.get_remote_address()
	p.since = Time.get_ticks_msec()
	p.seen = p.since
	peer.set_timeout(32, 6000, 12000)
	peer.throttle_configure(5000, 2, 0)
	_players[peer] = p
	if _players.values().filter(func(o: Player) -> bool: return o.address == p.address).size() > MOST_PER_ADDRESS:
		_refuse(p, "Too many games from your network.")


func _went(peer: ENetPacketPeer) -> void:
	var p: Player = _players.get(peer)
	_players.erase(peer)
	if p:
		_leave(p)


func _leave(p: Player) -> void:
	var room: Room = _rooms.get(p.room)
	p.room = ""
	if not room or room.players.get(p.id) != p:
		return
	room.players.erase(p.id)
	if p.id == 1:  # without a host there is no game
		for code: String in _rooms.keys():
			if _rooms[code] == room:
				_rooms.erase(code)
		for o: Player in room.players.values():
			o.room = ""
			o.peer.peer_disconnect_later()
		return
	for o: Player in room.players.values():
		_say(o, WENT, p.id)


func _heard(peer: ENetPacketPeer, data: PackedByteArray, channel: int) -> void:
	var p: Player = _players.get(peer)
	if not p or not peer.is_active():
		return
	var now := Time.get_ticks_msec()
	p.budget = minf(p.budget + (now - p.seen) * RATE / 1000.0, BURST) - data.size() - 40
	p.seen = now
	if p.budget < 0.0 or data.size() > BIGGEST:
		peer.peer_disconnect()
		return
	if channel == 0:
		if not p.room and data.size() == 2 + CODE:
			_enter(p, data)
		return
	var room: Room = _rooms.get(p.room)
	if not room or data.size() < 5:
		return
	# one byte how, four bytes to whom; it leaves with the sender in their place, so nobody can pretend to be somebody else
	var how := data[0]
	var to := data.decode_s32(1)
	data.encode_s32(1, p.id)
	var flags := ENetPacketPeer.FLAG_RELIABLE if how == 2 else ENetPacketPeer.FLAG_UNSEQUENCED if how == 0 else 0
	for id: int in room.players:
		if id != p.id and (to == 0 or to == id or (to < 0 and id != -to)):
			var o: ENetPacketPeer = room.players[id].peer
			if o.get_state() == ENetPacketPeer.STATE_CONNECTED:  # somebody just leaving gets nothing more
				o.send(channel, data, flags)


func _enter(p: Player, data: PackedByteArray) -> void:
	if data[0] != SPEAKS:
		return _refuse(p, "Sorry, your game is too old or too new. Both of you need the newest version.")
	if data[1] == HOST:
		if _rooms.size() >= MOST_ROOMS:
			return _refuse(p, "Sorry, the server is full. Try again later.")
		p.room = _new_code()
		p.id = 1
		_rooms[p.room] = Room.new()
		_rooms[p.room].players[1] = p
		_say(p, ROOM, 1, p.room)
		return
	var now := Time.get_ticks_msec()
	var wrong: Array = _wrong.get(p.address, [0, 0])
	if wrong[0] >= WRONG_CODES and now < wrong[1]:
		return _refuse(p, "Too many wrong codes. Wait a few minutes.")
	var code := data.slice(2).get_string_from_ascii().to_upper()
	var room: Room = _rooms.get(code)
	if not room:
		_wrong[p.address] = [int(wrong[0]) + 1 if now < wrong[1] else 1, now + 600000]
		return _refuse(p, "There is no game with that code. Check it with your friend.")
	if room.players.size() >= MOST_IN_ROOM:
		return _refuse(p, "Sorry, that game is full.")
	p.room = code
	p.id = 2 + _dice.generate_random_bytes(4).decode_u32(0) % 2000000000
	while room.players.has(p.id):
		p.id += 1
	_say(p, ROOM, p.id, code)
	for o: Player in room.players.values():
		_say(p, CAME, o.id)
		_say(o, CAME, p.id)
	room.players[p.id] = p


func _new_code() -> String:
	while true:
		var code := ""
		while code.length() < CODE:
			var b := _dice.generate_random_bytes(1)[0]
			if b < 253:  # 11 times 23: every letter as likely
				code += LETTERS[b % LETTERS.length()]
		if not _rooms.has(code):
			return code
	return ""


func _say(p: Player, what: int, id: int, words := "") -> void:
	var b := StreamPeerBuffer.new()
	b.put_u8(what)
	b.put_32(id)
	b.put_data(words.to_utf8_buffer())
	if p.peer.get_state() == ENetPacketPeer.STATE_CONNECTED:
		p.peer.send(0, b.data_array, ENetPacketPeer.FLAG_RELIABLE)


func _refuse(p: Player, why: String) -> void:
	_say(p, REFUSED, 0, why)
	p.peer.peer_disconnect_later()


func _tidy(now: int) -> void:
	for p: Player in _players.values():
		if not p.room and now - p.since > HELLO_WITHIN and p.peer.is_active():
			p.peer.peer_disconnect_later()
	for a: String in _wrong.keys():
		if now > _wrong[a][1]:
			_wrong.erase(a)
	var say := "%d rooms, %d players" % [_rooms.size(), _players.size()]
	if say != _said:
		_said = say
		print(say)
