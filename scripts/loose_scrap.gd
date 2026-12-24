class_name LooseScrap
extends Node3D
## Objects that were dug up and now lie around. They fall, settle and fly to whoever attracts them.
## Hundreds of real physics bodies would be too slow for browsers, so this moves simple points.

const LIMIT := 260
## More than this many new objects at once would only be confusing.
const PER_DIG := 14
const GRAVITY := 17.0
## Close enough to disappear in the bag.
const CATCH := 0.75

class Piece:
	var item: Junk.Item
	var kilos: float
	var position: Vector3
	var velocity: Vector3
	var turn: Basis
	var size: float
	var spin: Vector3
	## Half the thickness, so that things lie on the ground and not in it.
	var height: float
	var resting := false


## Where scrap flies to, and how far away it is attracted.
class Pull:
	var target: Vector3
	var magnet := 0.0
	## Only while the vacuum is running.
	var vacuum := 0.0
	var direction := Vector3.FORWARD
	var speed := 9.0

	func attracts(point: Vector3) -> bool:
		var way := point - target
		var distance := way.length()
		if distance <= magnet:
			return true
		return distance <= vacuum and way.dot(direction) > distance * 0.82


var terrain: Terrain
var pieces: Array[Piece] = []

var _groups := {}


func clear() -> void:
	pieces.clear()
	_draw_pieces()


## Lets the objects of one dig tumble out of the hole, towards `towards`.
func spill(at: Vector3, towards: Vector3, items: Array[Junk.Item], share := 1.0) -> void:
	for piece in pieces:
		# What lay here may have lost its support.
		if piece.resting and piece.position.distance_squared_to(at) < 16.0:
			piece.resting = false
	# The nearest ones are the ones that were visible.
	items.sort_custom(func(a: Junk.Item, b: Junk.Item) -> bool:
		return a.transform.origin.distance_squared_to(towards) < b.transform.origin.distance_squared_to(towards))
	for i in items.size():
		var item := items[i]
		if i >= PER_DIG:
			_give_away(item.kilos * share, item.layer)
			continue
		var piece := Piece.new()
		piece.item = item
		piece.kilos = item.kilos * share
		piece.position = item.transform.origin
		piece.size = item.transform.basis.get_scale().x
		piece.turn = item.transform.basis.orthonormalized()
		piece.velocity = (towards - at).normalized() * randf_range(1.0, 3.0) \
			+ Vector3(randf_range(-1.2, 1.2), randf_range(1.0, 3.0), randf_range(-1.2, 1.2))
		piece.spin = Vector3(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		var extent := Junk.mesh(item.kind).get_aabb().size
		piece.height = minf(extent.x, minf(extent.y, extent.z)) * 0.5 * piece.size
		pieces.append(piece)
	while pieces.size() > LIMIT:
		var old: Piece = pieces.pop_front()
		_give_away(old.kilos, old.item.layer)


## Nothing gets lost: what is not shown is added to the newest piece of the same layer.
func _give_away(kilos: float, layer: int) -> void:
	for i in range(pieces.size() - 1, -1, -1):
		if pieces[i].item.layer == layer:
			pieces[i].kilos += kilos
			return


## Moves everything and returns the kilos per layer that arrived, at most `space` together.
func advance(delta: float, pull: Pull, space: float) -> Array[float]:
	var caught: Array[float] = [0.0, 0.0, 0.0, 0.0]
	for i in range(pieces.size() - 1, -1, -1):
		var piece := pieces[i]
		if space > 0.0 and pull.attracts(piece.position):
			piece.resting = false
			var way := pull.target - piece.position
			var speed := pull.speed + 6.0 / maxf(way.length(), 0.5)
			piece.velocity = piece.velocity.lerp(way.normalized() * speed, 1.0 - exp(-10.0 * delta))
			piece.position += piece.velocity * delta
			piece.turn = piece.turn.rotated(Vector3.UP, delta * 9.0)
			if way.length() < CATCH + speed * delta:
				var kilos := minf(piece.kilos, space)
				caught[piece.item.layer] += kilos
				space -= kilos
				piece.kilos -= kilos
				if piece.kilos <= 0.001:
					pieces.remove_at(i)
		elif not piece.resting:
			_fall(piece, delta)
	_draw_pieces()
	return caught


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
