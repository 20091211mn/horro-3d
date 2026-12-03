class_name Net
extends Node
## LAN transport (ENet + UDP discovery). Lives directly under the root window so it
## survives scene reloads; every RPC of the game goes through this node.

const GAME_PORT := 47815
const DISCOVERY_PORT := 47816
const QUERY := "NIGHTSHIFT?"
const REPLY := "NIGHTSHIFT!"
const PROTOCOL := 3
const MAX_PLAYERS := 4

signal lobby_changed
signal host_found(ip: String, players: int)
signal ended(reason: String)
signal match_starting

var active := false
var is_host := false
var in_match := false
var players := {}            # peer id -> player number (1..4)
var coop: Node = null        # the Coop node of the running level, if any
var round_seed := 0          # the host's dice for this round, shared with everyone
var difficulty := 1
var _ready_peers := {}
var _beacon: PacketPeerUDP   # host: answers searches
var _search: PacketPeerUDP   # client: sends searches
var _search_next := 0          # ms

static func fetch(tree: SceneTree) -> Net:
	return tree.root.get_node_or_null("Net") as Net

func _ready() -> void:
	name = "Net"
	process_mode = Node.PROCESS_MODE_ALWAYS
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void:
		_quick_timeout(1)
		_hello.rpc_id(1, PROTOCOL))
	multiplayer.connection_failed.connect(func() -> void: _end(tr("تعذر الاتصال بالغرفة")))
	multiplayer.server_disconnected.connect(func() -> void: _end(tr("انقطع الاتصال بصاحب الغرفة")))

func my_id() -> int:
	return multiplayer.get_unique_id() if active else 1

func my_number() -> int:
	return players.get(my_id(), 1)

## Private IPv4 addresses of this device, the ones friends on the same Wi-Fi can reach.
static func local_ips() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		var p := a.split(".")
		if p.size() != 4:
			continue
		var second := p[1].to_int()
		if p[0] == "192" and second == 168 or p[0] == "10" or p[0] == "172" and second >= 16 and second <= 31:
			out.append(a)
	return out

# ------------------------------------------------------------------ session

func host() -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(GAME_PORT, MAX_PLAYERS - 1) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = true
	players = {1: 1}
	_beacon = PacketPeerUDP.new()
	if _beacon.bind(DISCOVERY_PORT, "0.0.0.0") != OK:
		_beacon = null       # joining by typing the address still works
	else:
		_beacon.set_broadcast_enabled(true)    # also takes Android's multicast lock
	lobby_changed.emit()
	return true

func join(ip: String) -> bool:
	leave()
	var peer := ENetMultiplayerPeer.new()
	if not ip.is_valid_ip_address() or peer.create_client(ip, GAME_PORT) != OK:
		return false
	multiplayer.multiplayer_peer = peer
	active = true
	is_host = false
	players = {}
	return true

func leave() -> void:
	stop_search()
	if _beacon:
		_beacon.close()
		_beacon = null
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	active = false
	is_host = false
	in_match = false
	players = {}
	_ready_peers = {}
	coop = null

func _end(reason: String) -> void:
	leave()
	ended.emit.call_deferred(reason)

func _on_peer_connected(id: int) -> void:
	_quick_timeout(id)    # a client counts once it has said hello with a matching version

## A vanished device is noticed in a few seconds, not half a minute.
func _quick_timeout(id: int) -> void:
	var enet := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	var link := enet.get_peer(id) if enet else null
	if link:
		link.set_timeout(32, 3000, 8000)

func _on_peer_disconnected(id: int) -> void:
	if not is_host or not players.has(id):
		return
	players.erase(id)
	_ready_peers.erase(id)
	_lobby.rpc(players)
	lobby_changed.emit()
	if coop:
		coop.peer_left(id)
		to_clients("left", [id])
	_check_all_ready()

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int) -> void:
	if not is_host:
		return
	var id := multiplayer.get_remote_sender_id()
	if version != PROTOCOL or in_match:
		_rejected.rpc_id(id, tr("نسخة اللعبة مختلفة") if version != PROTOCOL else tr("اللعبة بدأت بالفعل"))
		return
	var number := 2
	while number in players.values():
		number += 1
	players[id] = number
	_lobby.rpc(players)
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _rejected(reason: String) -> void:
	_end(reason)

@rpc("authority", "call_remote", "reliable")
func _lobby(list: Dictionary) -> void:
	players = list
	lobby_changed.emit()

## Host: starts (or restarts) the level on every device.
func start_match(level_choice := -1) -> void:
	if not is_host:
		return
	if level_choice >= 0:
		difficulty = level_choice
	in_match = true
	_ready_peers = {}
	var dice := randi()
	_begin.rpc(dice, difficulty)
	_begin(dice, difficulty)

@rpc("authority", "call_remote", "reliable")
func _begin(dice: int, level_choice: int) -> void:
	round_seed = dice
	difficulty = level_choice
	in_match = true
	coop = null
	match_starting.emit()

## Called by each device once its level is built; play begins when everyone is there.
func report_ready() -> void:
	if is_host:
		_ready_peers[1] = true
		_check_all_ready()
	else:
		_loaded.rpc_id(1)

@rpc("any_peer", "call_remote", "reliable")
func _loaded() -> void:
	if is_host and players.has(multiplayer.get_remote_sender_id()):
		_ready_peers[multiplayer.get_remote_sender_id()] = true
		_check_all_ready()

func _check_all_ready() -> void:
	if not is_host or not in_match or coop == null or coop.running:
		return
	for id in players:
		if not _ready_peers.has(id):
			return
	_go.rpc()
	_go()

@rpc("authority", "call_remote", "reliable")
func _go() -> void:
	if coop:
		coop.go()

# ------------------------------------------------------------------ discovery

func start_search() -> void:
	stop_search()
	_search = PacketPeerUDP.new()
	if _search.bind(0, "0.0.0.0") != OK:
		_search = null
		return
	_search.set_broadcast_enabled(true)
	_search_next = 0

func stop_search() -> void:
	if _search:
		_search.close()
		_search = null

func _send_query() -> void:
	var targets := PackedStringArray(["255.255.255.255", "127.0.0.1"])
	for ip in local_ips():       # per-subnet broadcast also works over phone hotspots
		var p := ip.split(".")
		targets.append("%s.%s.%s.255" % [p[0], p[1], p[2]])
	for t in targets:
		_search.set_dest_address(t, DISCOVERY_PORT)
		_search.put_packet(QUERY.to_utf8_buffer())

func _process(_delta: float) -> void:
	if _beacon:
		while _beacon.get_available_packet_count() > 0:
			var data := _beacon.get_packet()
			var ip := _beacon.get_packet_ip()
			var port := _beacon.get_packet_port()
			if data.get_string_from_utf8() == QUERY and not in_match:
				_beacon.set_dest_address(ip, port)
				_beacon.put_packet(("%s%d" % [REPLY, players.size()]).to_utf8_buffer())
	if _search:
		if Time.get_ticks_msec() >= _search_next:
			_search_next = Time.get_ticks_msec() + 1000
			_send_query()
		while _search and _search.get_available_packet_count() > 0:
			var text := _search.get_packet().get_string_from_utf8()
			if text.begins_with(REPLY):
				host_found.emit(_search.get_packet_ip(), text.trim_prefix(REPLY).to_int())

# ------------------------------------------------------------------ in-game messages

## Client -> host: something this player did.
func to_host(kind: String, args: Array = []) -> void:
	if not active:
		return
	if is_host:
		if coop:
			coop.host_event(1, kind, args)
	else:
		_up.rpc_id(1, kind, args)

## Host -> every client: what happened in the world.
func to_clients(kind: String, args: Array = []) -> void:
	if active and is_host:
		_down.rpc(kind, args)

func to_one(id: int, kind: String, args: Array = []) -> void:
	if not active or not is_host:
		return
	if id == 1:
		if coop:
			coop.client_event(kind, args)
	elif players.has(id):
		_down.rpc_id(id, kind, args)

@rpc("any_peer", "call_remote", "reliable")
func _up(kind: String, args: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if is_host and coop and players.has(id):
		coop.host_event(id, kind, args)

@rpc("authority", "call_remote", "reliable")
func _down(kind: String, args: Array) -> void:
	if coop:
		coop.client_event(kind, args)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _player_state(pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if coop:
		coop.player_state(multiplayer.get_remote_sender_id(), pos, yaw, pitch, flags)

func send_player_state(pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if active:
		_player_state.rpc(pos, yaw, pitch, flags)

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _monster_state(pos: Vector3, rot: float, st: int, gait: float, reach: float, shown: bool) -> void:
	if coop:
		coop.monster_state(pos, rot, st, gait, reach, shown)

func send_monster_state(pos: Vector3, rot: float, st: int, gait: float, reach: float, shown: bool) -> void:
	if active and is_host:
		_monster_state.rpc(pos, rot, st, gait, reach, shown)
