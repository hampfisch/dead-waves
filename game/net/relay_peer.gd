class_name RelayPeer
extends MultiplayerPeerExtension
## A connection to a friend anywhere, by way of the relay (relay/relay.gd). To the rest of the game it looks like any other
## multiplayer connection: the host is 1, the guests get numbers from the relay.

signal room_open(code: String)

const SPEAKS := 1  ## the same number stands in relay.gd
const CHANNELS := 16
const PATIENCE := 9000  ## ms to reach the relay

static var _fading: Array = []  ## closed connections that still say goodbye

var why := ""  ## the relay's words when it refused
var reached := false
var code := ""
var _net := ENetConnection.new()
var _relay: ENetPacketPeer
var _hosting := false
var _ask := ""
var _status := CONNECTION_CONNECTING
var _id := 0
var _in: Array = []  # [from, channel, mode, data]
var _known := {}  ## who has been announced
var _early: Array = []  ## messages that overtook the news of who sent them: on a poor line a friend's first word was lost that way
var _to := 0
var _mode := TRANSFER_MODE_RELIABLE
var _channel := 0
var _since := Time.get_ticks_msec()
var _look_up := -1
var _port := 0
var _refuse := false


func open(address: String, port: int, hosting: bool, room := "") -> Error:
	_hosting = hosting
	_ask = room
	_port = port
	var e := _net.create_host(1, CHANNELS)
	if e != OK:
		return e
	if address.is_valid_ip_address():
		return _reach(address)
	_look_up = IP.resolve_hostname_queue_item(address, IP.TYPE_IPV4)  # in the background: the menu goes on moving
	return OK if _look_up != IP.RESOLVER_INVALID_ID else FAILED


func _reach(address: String) -> Error:
	_relay = _net.connect_to_host(address, _port, CHANNELS)
	return OK if _relay else FAILED


## Milliseconds there and back to the relay.
func delay() -> float:
	return _relay.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME) if _relay and _relay.is_active() else 0.0


func _poll() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	if _look_up >= 0:
		var found := IP.get_resolve_item_status(_look_up)
		if found == IP.RESOLVER_STATUS_DONE:
			var address := IP.get_resolve_item_address(_look_up)
			IP.erase_resolve_item(_look_up)
			_look_up = -1
			if _reach(address) != OK:
				_gone()
				return
		elif found == IP.RESOLVER_STATUS_ERROR or found == IP.RESOLVER_STATUS_NONE:
			_gone()
			return
	if _status == CONNECTION_CONNECTING and Time.get_ticks_msec() - _since > PATIENCE:
		_gone()
		return
	if not _relay:
		return
	for i in 4000:
		var event := _net.service()
		match event[0]:
			ENetConnection.EVENT_CONNECT:
				reached = true
				_relay.set_timeout(32, 6000, 12000)
				_relay.throttle_configure(5000, 2, 0)  # never holds back what is only useful now
				var hello := PackedByteArray([SPEAKS, 0 if _hosting else 1])
				hello.append_array(_ask.rpad(5).left(5).to_ascii_buffer())
				_relay.send(0, hello, ENetPacketPeer.FLAG_RELIABLE)
			ENetConnection.EVENT_DISCONNECT:
				_gone()
				return
			ENetConnection.EVENT_RECEIVE:
				var data := _relay.get_packet()
				if data.size() < 5:
					continue
				if event[3] == 0:
					_told(data[0], data.decode_s32(1), data.slice(5))
				else:
					var p := [data.decode_s32(1), int(event[3]) - 1, data[0], data.slice(5)]
					if _known.has(p[0]):
						_in.append(p)
					elif _early.size() < 400:
						_early.append(p)
			_:
				return


func _told(what: int, id: int, rest: PackedByteArray) -> void:
	match what:
		0:
			_id = id
			code = rest.get_string_from_ascii()
			if _hosting:
				_status = CONNECTION_CONNECTED
				room_open.emit(code)
		1:
			why = rest.get_string_from_utf8().left(120)
		2:
			if id == 1:
				_status = CONNECTION_CONNECTED
			_known[id] = true
			peer_connected.emit(id)
			_in.append_array(_early.filter(func(p: Array) -> bool: return p[0] == id))
			_early = _early.filter(func(p: Array) -> bool: return p[0] != id)
		3:
			_known.erase(id)
			_in = _in.filter(func(p: Array) -> bool: return p[0] != id)
			peer_disconnected.emit(id)


func _gone() -> void:
	_status = CONNECTION_DISCONNECTED
	_in.clear()
	_net.destroy()


func _close() -> void:
	if _status == CONNECTION_DISCONNECTED:
		return
	_status = CONNECTION_DISCONNECTED
	_in.clear()
	if _relay and _relay.is_active():
		_relay.peer_disconnect_later()
		_fading.append([_net, Time.get_ticks_msec() + 1500])
	else:
		_net.destroy()


## Called every frame: a goodbye needs a moment to arrive.
static func fade() -> void:
	for f: Array in _fading.duplicate():
		var net: ENetConnection = f[0]
		var over: bool = Time.get_ticks_msec() > f[1]
		for i in 20:
			var event := net.service()
			if event[0] == ENetConnection.EVENT_DISCONNECT:
				over = true
			if event[0] != ENetConnection.EVENT_RECEIVE and event[0] != ENetConnection.EVENT_CONNECT:
				break
		if over:
			net.destroy()
			_fading.erase(f)


func _put_packet_script(data: PackedByteArray) -> Error:
	if _status != CONNECTION_CONNECTED or _relay.get_state() != ENetPacketPeer.STATE_CONNECTED:
		return ERR_UNCONFIGURED
	var out := PackedByteArray([_mode, 0, 0, 0, 0])
	out.encode_s32(1, _to)
	out.append_array(data)
	var flags := ENetPacketPeer.FLAG_RELIABLE if _mode == TRANSFER_MODE_RELIABLE else ENetPacketPeer.FLAG_UNSEQUENCED if _mode == TRANSFER_MODE_UNRELIABLE else 0
	return _relay.send(1 + mini(_channel, CHANNELS - 2), out, flags)


func _get_packet_script() -> PackedByteArray:
	return _in.pop_front()[3] if _in else PackedByteArray()


func _get_available_packet_count() -> int:
	return _in.size()


func _get_packet_peer() -> int:
	return _in[0][0] if _in else 0


func _get_packet_channel() -> int:
	return _in[0][1] if _in else 0


func _get_packet_mode() -> TransferMode:
	return _in[0][2] if _in else TRANSFER_MODE_RELIABLE


func _get_max_packet_size() -> int:
	return 200000


func _get_unique_id() -> int:
	return _id


func _get_connection_status() -> ConnectionStatus:
	return _status


func _is_server() -> bool:
	return _hosting


func _is_server_relay_supported() -> bool:
	return false


func _set_target_peer(id: int) -> void:
	_to = id


func _set_transfer_mode(mode: TransferMode) -> void:
	_mode = mode


func _get_transfer_mode() -> TransferMode:
	return _mode


func _set_transfer_channel(channel: int) -> void:
	_channel = channel


func _get_transfer_channel() -> int:
	return _channel


func _set_refuse_new_connections(on: bool) -> void:
	_refuse = on


func _is_refusing_new_connections() -> bool:
	return _refuse


func _disconnect_peer(_id_: int, _force: bool) -> void:
	pass  # the relay decides who is in the room
