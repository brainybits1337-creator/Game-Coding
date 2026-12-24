class_name Neighbours
extends Node
## Finds games in the same network, so that people at home need no code. An open game calls out once a second.

const PORT := 24816
const CALL_EVERY := 1.0
## A game that has been silent for so long is gone.
const FORGET := 3.5
const MAGIC := "SCHROTT"

## Address -> what the game over there says about itself: title, port, token and when it was heard last.
var games := {}

var _socket := PacketPeerUDP.new()
var _message := PackedByteArray()
var _wait := 0.0


func _process(delta: float) -> void:
	if not _message.is_empty():
		_wait -= delta
		if _wait <= 0.0:
			_wait = CALL_EVERY
			_call_out()
	elif _socket.is_bound():
		_listen()


func announce(title: String, port: int, token: int) -> void:
	stop()
	_message = var_to_bytes([MAGIC, Team.VERSION, title, port, token])
	_socket.set_broadcast_enabled(true)


func listen() -> void:
	stop()
	_socket.bind(PORT)


func stop() -> void:
	_message.clear()
	_socket.close()
	games.clear()


func _call_out() -> void:
	var goals := {"255.255.255.255": true, "127.0.0.1": true}
	for address in IP.get_local_addresses():
		# With several network cards the general address would reach only one of the networks.
		if address.count(".") == 3 and not address.begins_with("127."):
			goals[address.get_basename() + ".255"] = true
	for goal: String in goals:
		if _socket.set_dest_address(goal, PORT) == OK:
			_socket.put_packet(_message)


func _listen() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	while _socket.get_available_packet_count() > 0:
		var packet := _socket.get_packet()
		var news: Variant = bytes_to_var(packet) if packet.size() > 8 and packet.size() < 400 else null
		if not news is Array or news.size() != 5 or news[0] is not String or news[0] != MAGIC or news[1] != Team.VERSION:
			continue
		var address := _socket.get_packet_ip().trim_prefix("::ffff:")
		# The same game may be heard at several addresses.
		var known := games.values().any(func(game: Dictionary) -> bool: return game.token == news[4] and game.address != address)
		if not known:
			games[address] = {"address": address, "title": Profile.tidy(str(news[2])), "port": int(news[3]), "token": int(news[4]), "heard": now}
	for address: String in games.keys():
		if now - games[address].heard > FORGET:
			games.erase(address)
