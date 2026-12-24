class_name Reach
extends RefCounted
## Where a computer can be reached from the internet, and the code that tells somebody else.
##
## A router lets a message in only after something went out to the same address. That is why both players need
## the code of the other one: their computers write to each other until both routers have opened the way.
## The own address is asked from public STUN servers, which simply answer with the address they see.

const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const PATIENCE := 1.6
const ASK_EVERY := 0.4
const COOKIE := 0x2112A442
## Bits in the first byte of a code.
const HAS_IP4 := 1
const HAS_IP6 := 2
const IS_FICKLE := 4

## Automated tests put their own server here.
static var servers := ["stun.t-online.de:3478", "stun.1und1.de:3478", "stun.sipgate.net:3478", "stun.l.google.com:19302"]

var ip4 := ""
var port4 := 0
var ip6 := ""
var port6 := 0
## Has to be known to get into the game.
var token := 0
## The router uses another port for every address, so nobody can write to this computer.
var fickle := false
## A server that has answered. Writing to it keeps the way through the router open.
var beacon := []


## Asks from this port of the own computer. Returns null if another program is using it.
static func find(port: int, tree: SceneTree) -> Reach:
	var socket := PacketPeerUDP.new()
	if socket.bind(port) != OK:
		return null
	var reach := Reach.new()
	var lookups := []
	for server: String in servers:
		for family: IP.Type in [IP.TYPE_IPV4, IP.TYPE_IPV6]:
			lookups.append([IP.resolve_hostname_queue_item(server.get_slice(":", 0), family), int(server.get_slice(":", 1)), -INF])
	var question := create_question()
	var begin := Time.get_ticks_msec()
	var answers := 0
	while Time.get_ticks_msec() - begin < PATIENCE * 1000.0 and (answers < 2 or reach.ip6 == ""):
		var now := Time.get_ticks_msec() / 1000.0
		for lookup: Array in lookups:
			if now - lookup[2] < ASK_EVERY or IP.get_resolve_item_status(lookup[0]) != IP.RESOLVER_STATUS_DONE:
				continue
			lookup[2] = now
			var address := IP.get_resolve_item_address(lookup[0])
			if address != "" and socket.set_dest_address(address, lookup[1]) == OK:
				socket.put_packet(question)
		while socket.get_available_packet_count() > 0:
			var answer := socket.get_packet()
			answers += int(reach._read(answer, question, [socket.get_packet_ip(), socket.get_packet_port()]))
		await tree.process_frame
	for lookup: Array in lookups:
		IP.erase_resolve_item(lookup[0])
	socket.close()
	return reach


static func create_question() -> PackedByteArray:
	var question := PackedByteArray()
	question.resize(20)
	question.encode_u32(0, _swap32(0x00010000))
	question.encode_u32(4, _swap32(COOKIE))
	for i in range(8, 20):
		question[i] = randi() % 256
	return question


## Returns true if it was the answer of another IPv4 server.
func _read(answer: PackedByteArray, question: PackedByteArray, sender: Array) -> bool:
	if answer.size() < 20 or answer[0] != 1 or answer[1] != 1 or answer.slice(4, 20) != question.slice(4, 20):
		return false
	var at := 20
	while at + 4 <= answer.size():
		var type := answer[at] * 256 + answer[at + 1]
		var length := answer[at + 2] * 256 + answer[at + 3]
		var mixed := type == 0x0020
		if (mixed or type == 0x0001) and at + 4 + length <= answer.size() and length >= 8:
			var key := question.slice(4, 20)
			if not mixed:
				key.fill(0)
			var port := (answer[at + 6] ^ key[0]) * 256 + (answer[at + 7] ^ key[1])
			var bytes := answer.slice(at + 8, at + 4 + length)
			for i in bytes.size():
				bytes[i] = bytes[i] ^ key[i]
			if bytes.size() == 16:
				ip6 = _to_text(bytes)
				port6 = port
				return false
			fickle = fickle or (ip4 != "" and sender != beacon and port != port4)
			ip4 = _to_text(bytes)
			port4 = port
			var other := sender != beacon
			beacon = sender
			return other
		at += 4 + length + (4 - length % 4) % 4
	return false


## Every address to try, the most promising one first. With IPv6 there is no address translation in between.
func ways() -> Array:
	var list := []
	if ip6 != "":
		list.append([ip6, port6])
	if ip4 != "":
		list.append([ip4, port4])
	return list


## False if the other computer will probably write to the wrong port.
func is_steady() -> bool:
	return ip6 != "" or not fickle


func to_code() -> String:
	var bytes := PackedByteArray([0, token >> 8, token & 255])
	if ip4 != "":
		bytes[0] |= HAS_IP4
		bytes.append_array(_to_bytes(ip4))
		bytes.append_array([port4 >> 8, port4 & 255])
	if ip6 != "":
		bytes[0] |= HAS_IP6
		bytes.append_array(_to_bytes(ip6))
		bytes.append_array([port6 >> 8, port6 & 255])
	if fickle:
		bytes[0] |= IS_FICKLE
	bytes.append(_checksum(bytes))
	var code := ""
	var rest := 0
	var bits := 0
	for byte in bytes:
		rest = (rest << 8) | byte
		bits += 8
		while bits >= 5:
			bits -= 5
			code += LETTERS[(rest >> bits) & 31]
		rest &= (1 << bits) - 1
	if bits > 0:
		code += LETTERS[(rest << (5 - bits)) & 31]
	var groups := PackedStringArray()
	for i in range(0, code.length(), 5):
		groups.append(code.substr(i, 5))
	return "-".join(groups)


## Reads a code, or an address such as 192.168.1.20. Returns null if it is neither.
static func from_text(text: String) -> Reach:
	var reach := Reach.new()
	var plain := text.strip_edges()
	var address := plain.get_slice(":", 0) if plain.count(":") == 1 else plain
	if address.is_valid_ip_address():
		reach.ip4 = address
		reach.port4 = int(plain.get_slice(":", 1)) if plain.count(":") == 1 else Team.PORT
		return reach
	var bytes := PackedByteArray()
	var rest := 0
	var bits := 0
	for letter in plain.to_upper():
		var value := LETTERS.find(letter)
		if value < 0:
			continue
		rest = (rest << 5) | value
		bits += 5
		if bits >= 8:
			bits -= 8
			bytes.append(rest >> bits)
			rest &= (1 << bits) - 1
	if bytes.size() < 4:
		return null
	var length := 4 + (6 if bytes[0] & HAS_IP4 else 0) + (18 if bytes[0] & HAS_IP6 else 0)
	if bytes.size() != length or bytes[-1] != _checksum(bytes.slice(0, -1)):
		return null
	reach.fickle = bytes[0] & IS_FICKLE != 0
	reach.token = bytes[1] * 256 + bytes[2]
	var at := 3
	if bytes[0] & HAS_IP4:
		reach.ip4 = _to_text(bytes.slice(at, at + 4))
		reach.port4 = bytes[at + 4] * 256 + bytes[at + 5]
		at += 6
	if bytes[0] & HAS_IP6:
		reach.ip6 = _to_text(bytes.slice(at, at + 16))
		reach.port6 = bytes[at + 16] * 256 + bytes[at + 17]
	return reach


static func _checksum(bytes: PackedByteArray) -> int:
	var sum := 77
	for byte in bytes:
		sum = (sum * 31 + byte) % 251
	return sum


static func _to_text(bytes: PackedByteArray) -> String:
	if bytes.size() == 4:
		return "%d.%d.%d.%d" % Array(bytes)
	var parts := PackedStringArray()
	for i in range(0, 16, 2):
		parts.append("%x" % (bytes[i] * 256 + bytes[i + 1]))
	return ":".join(parts)


static func _to_bytes(address: String) -> PackedByteArray:
	var bytes := PackedByteArray()
	if address.contains("."):
		for part in address.split("."):
			bytes.append(int(part))
		return bytes
	for part in address.split(":"):
		var value := part.hex_to_int()
		bytes.append(value >> 8)
		bytes.append(value & 255)
	return bytes


static func _swap32(value: int) -> int:
	return (value & 255) << 24 | (value >> 8 & 255) << 16 | (value >> 16 & 255) << 8 | value >> 24 & 255
