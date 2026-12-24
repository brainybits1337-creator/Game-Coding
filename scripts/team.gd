class_name Team
extends Node
## Two people in one yard. One computer opens its game, the other one joins and gets a copy of the world.
## Everything about the connection happens here. What happens in the yard is in Game and LooseScrap.

## The copy of the yard is complete.
signal world_received(world: Dictionary)
## The connection is over. The reason is a key in texts.csv.
signal lost(reason: String)
## Somebody came or went, or there is news about the connection.
signal changed

enum Link { NONE, OPEN, JOINING, JOINED }

## Both computers need the same rules. Raise this whenever the messages or the world change.
const VERSION := 1
const PORT := 24815
## So many ports are tried when one is in use.
const PORTS := 8
const GUESTS := 1
## Attempts of the same guest that got stuck must not block the only place.
const DOORS := 8
const REPORTS_PER_SECOND := 20.0
## Bytes of the world in one message.
const PART := 32000
const BAG_EVERY := 3.0
## Seconds to try one way to the other computer before the next one gets its turn.
const TRY_FOR := 4.0
## A game in the same network answers at once.
const NEAR_PATIENCE := 9.0
const KNOCK_EVERY := 0.3
const KNOCK_FOR := 90.0
const KEEP_OPEN_EVERY := 12.0
const FAREWELL := 0.5

var link := Link.NONE
## Everybody else in the yard, by their number in the network.
var partners := {}
## What guests carried when they left, by the id of their profile. Belongs to the saved game.
var bags := {}
## How much of the world has arrived, from 0 to 1.
var progress := 0.0
## How others can reach this computer. Null while that is not known yet.
var reach: Reach
var neighbours := Neighbours.new()

var _game: Game
## Guests have to know this number. It is part of the invitation.
var _token := 0
var _world := PackedByteArray()
var _report_wait := 0.0
var _bag_wait := 0.0
var _port := 0
var _client: MultiplayerPeer
## A connection that ends as soon as its last message has arrived.
var _farewell: MultiplayerPeer
var _farewell_left := 0.0
## Addresses of the other computer that are tried one after the other.
var _ways := []
var _way := 0
var _try_left := 0.0
var _patience := INF
## Addresses of a guest that this computer writes to, so that the router lets the guest in.
var _knock_at := []
var _knock_left := 0.0
var _knock_wait := 0.0
var _keep_wait := 0.0


func _init(game: Game) -> void:
	_game = game


func _ready() -> void:
	add_child(neighbours)
	multiplayer.peer_disconnected.connect(_on_left)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.server_disconnected.connect(_on_failed.bind("HOST_LEFT"))


func _process(delta: float) -> void:
	_say_farewell(delta)
	if link == Link.JOINING:
		_keep_trying(delta)
	elif link == Link.OPEN and reach:
		_keep_open(delta)
	if partners.is_empty():
		return
	_report_wait -= delta
	if _report_wait <= 0.0:
		_report_wait = 1.0 / REPORTS_PER_SECOND
		_report.rpc(_game.position_now(), Vector2(_game.view.yaw, _game.view.pitch), _game.activity())
	_bag_wait -= delta
	if link == Link.JOINED and _bag_wait <= 0.0:
		_hand_in_bag()


## True on computers that can open or join a game. Browsers cannot.
static func is_possible() -> bool:
	return ClassDB.can_instantiate("ENetMultiplayerPeer")


func is_together() -> bool:
	return not partners.is_empty()


func name_of(who: int) -> String:
	return partners[who].title if partners.has(who) else Profile.name


func effects_of(who: int) -> DigEffects:
	return partners[who].effects if partners.has(who) else null


## Lets somebody else into the running game.
func open() -> bool:
	if link == Link.OPEN:
		return true
	leave()
	link = Link.OPEN
	changed.emit()
	await _look_outside(PORT)
	if link != Link.OPEN:
		return false
	var peer := _create_peer()
	if reach == null or peer.create_server(_port, DOORS) != OK:
		link = Link.NONE
		changed.emit()
		return false
	multiplayer.multiplayer_peer = peer
	reach.token = randi_range(1, 0xffff)
	neighbours.announce(Profile.name, _port, reach.token)
	changed.emit()
	return true


## The guest's code opens the way through the own router.
func let_in(guest: Reach) -> void:
	_knock_at = guest.ways()
	_knock_left = KNOCK_FOR


## Goes to a game in the same network.
func join_near(address: String, port: int, token: int) -> void:
	leave()
	_start_trying([[address, port]], token, 0)
	_patience = NEAR_PATIENCE


## Goes to a game somewhere else. The own code is in `reach` as soon as it is known.
func join_far(host: Reach) -> void:
	leave()
	link = Link.JOINING
	changed.emit()
	await _look_outside(PORT + PORTS)
	if link == Link.JOINING:
		_start_trying(host.ways(), host.token, _port)


## With `now`, the program is about to end, so nothing can be done later.
func leave(now := false) -> void:
	if link == Link.NONE:
		return
	if link == Link.JOINED and _client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		_hand_in_bag()
		# The bag has to arrive before the connection ends.
		_client.get_peer(1).peer_disconnect_later()
		_farewell = _client
		_farewell_left = FAREWELL
	else:
		multiplayer.multiplayer_peer.close()
	link = Link.NONE
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	while now and _farewell:
		OS.delay_msec(10)
		_say_farewell(0.01)
	for who: int in partners.keys():
		_remove(who)
	_world.clear()
	_client = null
	_ways = []
	_knock_at = []
	neighbours.stop()
	reach = null
	progress = 0.0
	changed.emit()


func _say_farewell(delta: float) -> void:
	if _farewell == null:
		return
	_farewell_left -= delta
	_farewell.poll()
	if _farewell_left <= 0.0 or _farewell.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		_farewell.close()
		_farewell = null


# ---------------------------------------------------------------- the way to the other computer

static func _create_peer() -> MultiplayerPeer:
	return ClassDB.instantiate("ENetMultiplayerPeer")


## Finds a free port of this computer and the address that others see. The network has to use the same port
## afterwards, because routers remember which port was used.
func _look_outside(first: int) -> void:
	for port in range(first, first + PORTS):
		_port = port
		reach = await Reach.find(port, get_tree())
		if reach:
			break
	changed.emit()


func _start_trying(ways: Array, token: int, port: int) -> void:
	link = Link.JOINING
	_ways = ways
	_way = -1
	_token = token
	_port = port
	_try_left = 0.0
	_patience = INF
	changed.emit()


func _keep_trying(delta: float) -> void:
	if _ways.is_empty() or (_client and _client.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED):
		return
	_patience -= delta
	if _patience <= 0.0:
		_on_failed("NO_ANSWER")
		return
	_try_left -= delta
	if _try_left > 0.0:
		return
	_try_left = TRY_FOR
	_way = (_way + 1) % _ways.size()
	if _client:
		_client.close()
	_client = _create_peer()
	if _client.create_client(_ways[_way][0], _ways[_way][1], 0, 0, 0, _port) == OK:
		multiplayer.multiplayer_peer = _client


## Routers forget a connection that nobody uses, and they let nobody in who was not written to before.
func _keep_open(delta: float) -> void:
	var host: Object = multiplayer.multiplayer_peer.get("host")
	if host == null:
		return
	_keep_wait -= delta
	if _keep_wait <= 0.0 and not reach.beacon.is_empty():
		_keep_wait = KEEP_OPEN_EVERY
		host.socket_send(reach.beacon[0], reach.beacon[1], Reach.create_question())
	_knock_left -= delta
	_knock_wait -= delta
	if _knock_left > 0.0 and _knock_wait <= 0.0 and partners.is_empty():
		_knock_wait = KNOCK_EVERY
		for way: Array in _knock_at:
			host.socket_send(way[0], way[1], PackedByteArray([0, 0, 0, 0]))


# ---------------------------------------------------------------- how a guest gets in

func _on_connected() -> void:
	_hello.rpc_id(1, VERSION, _token, Profile.id, Profile.name, Profile.look)


@rpc("any_peer", "reliable")
func _hello(version: int, token: int, id: String, title: String, look: Dictionary) -> void:
	var who := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or partners.has(who):
		return
	var problem := "OTHER_VERSION" if version != VERSION \
		else "WRONG_CODE" if token != reach.token and not _is_near(who) \
		else "GAME_FULL" if partners.size() >= GUESTS else ""
	if problem != "":
		_refuse.rpc_id(who, problem)
		return
	var world := _game.to_world()
	var bag: Dictionary = bags.get(id, {})
	world.carried = bag.get("carried", [])
	world.scrap = bag.get("scrap", [0.0, 0.0, 0.0, 0.0])
	world.erase("place")
	world.erase("bags")
	_meet.rpc_id(who, 1, Profile.id, Profile.name, Profile.look)
	var packed := SaveGame.pack(world)
	for from in range(0, packed.size(), PART):
		_take_part.rpc_id(who, packed.slice(from, from + PART), packed.size())
	_add(who, id, title, look)
	_game.greet(who)


## In the own network nobody needs a code.
func _is_near(who: int) -> bool:
	var address: String = multiplayer.multiplayer_peer.get_peer(who).get_remote_address().trim_prefix("::ffff:")
	return address == "::1" or address.begins_with("127.") or address.begins_with("192.168.") or address.begins_with("10.") \
		or (address.begins_with("172.") and int(address.get_slice(".", 1)) in range(16, 32))


@rpc("authority", "reliable")
func _refuse(reason: String) -> void:
	_on_failed(reason)


@rpc("authority", "reliable")
func _meet(who: int, id: String, title: String, look: Dictionary) -> void:
	_add(who, id, title, look)


## All messages arrive in the order in which they were sent. So whatever happens in the yard
## while the world is on its way is told afterwards, when the copy is ready for it.
@rpc("authority", "reliable")
func _take_part(part: PackedByteArray, total: int) -> void:
	_world.append_array(part)
	progress = float(_world.size()) / maxf(total, 1.0)
	changed.emit()
	if _world.size() < total:
		return
	var world := SaveGame.unpack(_world)
	_world.clear()
	if world.is_empty():
		_on_failed("BROKEN_WORLD")
		return
	link = Link.JOINED
	world_received.emit(world)


func _add(who: int, id: String, title: String, look: Dictionary) -> void:
	var partner := Partner.new(_game, id.left(32), Profile.tidy(title), Looks.repair(look))
	partners[who] = partner
	add_child(partner)
	changed.emit()


func _remove(who: int) -> void:
	partners[who].queue_free()
	partners.erase(who)


func _on_left(who: int) -> void:
	if partners.has(who):
		_game.say_goodbye(who)
		_remove(who)
		changed.emit()


func _on_failed(reason: String) -> void:
	leave()
	lost.emit(reason)


# ---------------------------------------------------------------- news about each other

@rpc("any_peer", "unreliable_ordered")
func _report(at: Vector3, turn: Vector2, flags: int) -> void:
	var partner: Partner = partners.get(multiplayer.get_remote_sender_id())
	if partner:
		partner.take_report(at, turn, flags)


func _hand_in_bag() -> void:
	_bag_wait = BAG_EVERY
	_keep_bag.rpc_id(1, PackedStringArray(_game.carried), PackedFloat32Array(_game.scrap))


## The host keeps what a guest carries, so that it is still there the next time.
@rpc("any_peer", "reliable")
func _keep_bag(carried: PackedStringArray, scrap: PackedFloat32Array) -> void:
	var partner: Partner = partners.get(multiplayer.get_remote_sender_id())
	if partner and multiplayer.is_server() and scrap.size() == 4:
		bags[partner.id] = {"carried": Array(carried), "scrap": Array(scrap)}
