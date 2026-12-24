class_name LooseScrap
extends Node3D
## Objects that were dug up and now lie around. They fall, settle and fly to whoever attracts them.
## Hundreds of real physics bodies would be too slow for browsers, so this moves simple points.
## In a game for two, everybody moves the pieces on their own, but only the host hands them out.

## Kilos per layer that arrived in the bag of this player.
signal caught(kilos: PackedFloat32Array)

const LIMIT := 260
## More than this many new objects at once would only be confusing.
const PER_DIG := 14
const GRAVITY := 17.0
## Close enough to disappear in the bag.
const CATCH := 0.75

class Piece:
	var id: int
	var item: Junk.Item
	var kilos: float
	var position: Vector3
	var velocity := Vector3.ZERO
	var turn: Basis
	var size: float
	var spin := Vector3.ZERO
	## Half the thickness, so that things lie on the ground and not in it.
	var height: float
	var resting := false
	## Somebody here has reached it, and the host has not answered yet.
	var claimed := false


	func to_data() -> Array:
		return [id, item.kind, item.layer, kilos, position, velocity, turn.get_rotation_quaternion(), size, spin, item.color]


	static func from_data(data: Array) -> Piece:
		var piece := Piece.new()
		piece.item = Junk.Item.new()
		piece.id = data[0]
		piece.item.kind = data[1]
		piece.item.layer = data[2]
		piece.kilos = data[3]
		piece.position = data[4]
		piece.velocity = data[5]
		piece.turn = Basis(data[6])
		piece.size = data[7]
		piece.spin = data[8]
		piece.item.color = data[9]
		var extent := Junk.mesh(piece.item.kind).get_aabb().size
		piece.height = minf(extent.x, minf(extent.y, extent.z)) * 0.5 * piece.size
		return piece


## Where scrap flies to, and how far away it is attracted.
class Pull:
	var target: Vector3
	var magnet := 0.0
	## Only while the vacuum is running.
	var vacuum := 0.0
	var direction := Vector3.FORWARD
	var speed := 9.0
	## Room for more scrap in the bag.
	var space := 0.0
	## Also attracts finds.
	var finds := false
	## False for what the other player attracts.
	var mine := true

	func attracts(point: Vector3) -> bool:
		var way := point - target
		var distance := way.length()
		if distance <= magnet:
			return true
		return distance <= vacuum and way.dot(direction) > distance * 0.82


var terrain: Terrain
var pieces: Array[Piece] = []

var _groups := {}
var _last_id := 0


func clear() -> void:
	pieces.clear()
	_draw_pieces()


func to_data() -> Array:
	return pieces.map(func(piece: Piece) -> Array: return piece.to_data())


func restore(data: Array) -> void:
	pieces.clear()
	for entry: Array in data:
		pieces.append(Piece.from_data(entry))
		_last_id = maxi(_last_id, entry[0])
	_draw_pieces()


## Lets the objects of one dig tumble out of the hole, towards `towards`. Only for the host.
func spill(at: Vector3, towards: Vector3, items: Array[Junk.Item], share := 1.0) -> void:
	# The nearest ones are the ones that were visible.
	items.sort_custom(func(a: Junk.Item, b: Junk.Item) -> bool:
		return a.transform.origin.distance_squared_to(towards) < b.transform.origin.distance_squared_to(towards))
	var fresh := []
	for item: Junk.Item in items.slice(0, PER_DIG):
		_last_id += 1
		fresh.append([_last_id, item.kind, item.layer, item.kilos * share, item.transform.origin,
			(towards - at).normalized() * randf_range(1.0, 3.0)
				+ Vector3(randf_range(-1.2, 1.2), randf_range(1.0, 3.0), randf_range(-1.2, 1.2)),
			item.transform.basis.get_rotation_quaternion(), item.transform.basis.get_scale().x,
			Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0)), item.color])
	_add.rpc(at, fresh)
	for item: Junk.Item in items.slice(PER_DIG):
		_give_away(item.kilos * share, item.layer)
	var surplus := PackedInt32Array()
	while pieces.size() > LIMIT:
		var old: Piece = pieces.pop_front()
		_give_away(old.kilos, old.item.layer)
		surplus.append(old.id)
	if not surplus.is_empty():
		_remove.rpc(surplus)


## Moves everything. What arrives is announced with the signal `caught`.
func advance(delta: float, pulls: Array[Pull]) -> void:
	for pull in pulls:
		if pull.mine:
			for piece in pieces:
				if piece.claimed:
					pull.space -= piece.kilos
	var reached := PackedInt32Array()
	var room := 0.0
	for piece in pieces:
		var puller: Pull = null
		for pull in pulls:
			if pull.space > 0.0 and pull.attracts(piece.position):
				puller = pull
				break
		if puller:
			piece.resting = false
			var way := puller.target - piece.position
			var speed := puller.speed + 6.0 / maxf(way.length(), 0.5)
			piece.velocity = piece.velocity.lerp(way.normalized() * speed, 1.0 - exp(-10.0 * delta))
			piece.position += piece.velocity * delta
			piece.turn = piece.turn.rotated(Vector3.UP, delta * 9.0)
			if puller.mine and not piece.claimed and way.length() < CATCH + speed * delta:
				if reached.is_empty():
					room = puller.space
				reached.append(piece.id)
				piece.claimed = true
				puller.space -= piece.kilos
		elif not piece.resting:
			_fall(piece, delta)
	if not reached.is_empty():
		_claim.rpc_id(1, reached, room)
	_draw_pieces()


@rpc("authority", "call_local", "reliable")
func _add(at: Vector3, fresh: Array) -> void:
	for piece in pieces:
		# What lay here may have lost its support.
		if piece.resting and piece.position.distance_squared_to(at) < 16.0:
			piece.resting = false
	for data: Array in fresh:
		pieces.append(Piece.from_data(data))


@rpc("authority", "reliable")
func _remove(ids: PackedInt32Array) -> void:
	pieces = pieces.filter(func(piece: Piece) -> bool: return not piece.id in ids)


## Somebody has reached these pieces and has room for so many kilos.
@rpc("any_peer", "call_local", "reliable")
func _claim(ids: PackedInt32Array, room: float) -> void:
	if not multiplayer.is_server():
		return
	var rests := PackedFloat32Array()
	var gained := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	for id in ids:
		var piece := _find_piece(id)
		var kilos := minf(piece.kilos, room) if piece else 0.0
		room -= kilos
		rests.append(piece.kilos - kilos if piece else 0.0)
		if piece:
			gained[piece.item.layer] += kilos
	_hand_out.rpc(multiplayer.get_remote_sender_id(), ids, rests, gained)


## Tells everybody who got how much, and what is left of the pieces.
@rpc("authority", "call_local", "reliable")
func _hand_out(who: int, ids: PackedInt32Array, rests: PackedFloat32Array, gained: PackedFloat32Array) -> void:
	for i in ids.size():
		var piece := _find_piece(ids[i])
		if piece == null:
			continue
		piece.kilos = rests[i]
		piece.claimed = false
		if piece.kilos <= 0.001:
			pieces.erase(piece)
	if who == multiplayer.get_unique_id():
		caught.emit(gained)


func _find_piece(id: int) -> Piece:
	for piece in pieces:
		if piece.id == id:
			return piece
	return null


## Nothing gets lost: what is not shown is added to the newest piece of the same layer.
func _give_away(kilos: float, layer: int) -> void:
	for i in range(pieces.size() - 1, -1, -1):
		if pieces[i].item.layer == layer:
			pieces[i].kilos += kilos
			return


func _fall(piece: Piece, delta: float) -> void:
	piece.velocity.y = maxf(piece.velocity.y - GRAVITY * delta, -22.0)
	var next := piece.position + piece.velocity * delta
	var foot := Vector3.DOWN * piece.height
	if _is_free(next + foot):
		piece.position = next
		piece.turn = (Basis.from_euler(piece.spin * delta) * piece.turn).orthonormalized()
		return
	# Lie down on the flat side.
	var flat := Basis(Vector3.UP, piece.turn.get_euler().y)
	piece.turn = piece.turn.slerp(flat, 1.0 - exp(-14.0 * delta)).orthonormalized()
	var sideways := Vector3(next.x, piece.position.y, next.z)
	if _is_free(sideways + foot):
		piece.position = sideways
		if piece.velocity.y < 0.0 and piece.velocity.length() < 1.2 and piece.turn.y.y > 0.98:
			piece.resting = true
		piece.velocity *= Vector3(0.7, -0.25, 0.7)
	else:
		piece.velocity *= Vector3(-0.4, 0.5, -0.4)
		if not _is_free(piece.position + foot):
			# Squeezed out by a moving vehicle or a rounding error.
			piece.position.y += 0.12
	piece.spin *= 0.6


func _is_free(point: Vector3) -> bool:
	var half := -Terrain.ORIGIN.x - 0.5
	if maxf(absf(point.x), absf(point.z)) > half:
		return point.y > -0.05
	return terrain.is_open(point)


func _draw_pieces() -> void:
	var counts := {}
	for piece in pieces:
		var kind := piece.item.kind
		if not _groups.has(kind):
			_groups[kind] = _create_group(kind)
		var target: MultiMesh = _groups[kind].multimesh
		var index: int = counts.get(kind, 0)
		if index == target.instance_count:
			continue
		counts[kind] = index + 1
		target.set_instance_transform(index, Transform3D(piece.turn.scaled(Vector3.ONE * piece.size), piece.position))
		target.set_instance_color(index, piece.item.color)
	for kind: String in _groups:
		_groups[kind].multimesh.visible_instance_count = counts.get(kind, 0)
		_groups[kind].visible = counts.has(kind)


func _create_group(kind: String) -> MultiMeshInstance3D:
	var group := MultiMeshInstance3D.new()
	group.multimesh = MultiMesh.new()
	group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	group.multimesh.use_colors = true
	group.multimesh.mesh = Junk.mesh(kind)
	group.multimesh.instance_count = LIMIT + PER_DIG + 1
	# The pieces are spread over the whole heap and move all the time.
	group.custom_aabb = AABB(Vector3(-60.0, -45.0, -60.0), Vector3(120.0, 90.0, 120.0))
	group.material_override = Junk.material()
	add_child(group)
	return group
