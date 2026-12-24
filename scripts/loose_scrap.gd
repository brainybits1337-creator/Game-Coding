class_name LooseScrap
extends Node3D
## Scrap that was dug up and now lies around. It falls, rolls and flies to whoever attracts it.
## Hundreds of real physics bodies would be too slow for browsers, so this moves simple points.

const LIMIT := 260
const GRAVITY := 17.0
## Close enough to disappear in the bag.
const CATCH := 0.75
## Pieces this close to the eyes would cover everything.
const HIDE := 1.0

class Piece:
	var position: Vector3
	var velocity: Vector3
	var turn: Basis
	var spin: Vector3
	var size: float
	var layer: int
	var kilos: float
	var kind: String
	var color: Color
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


## Lets the scrap of one dig tumble out of the hole, towards `towards`.
func spill(at: Vector3, towards: Vector3, kilos_per_layer: Array[float]) -> void:
	for piece in pieces:
		# What lay here may have lost its support.
		if piece.resting and piece.position.distance_squared_to(at) < 16.0:
			piece.resting = false
	for layer in kilos_per_layer.size():
		var kilos := kilos_per_layer[layer]
		if kilos <= 0.0:
			continue
		var count := clampi(ceili(kilos / 1.2), 1, 5)
		for i in count:
			var piece := Piece.new()
			var look := Terrain.loose_piece(layer, randi())
			piece.kind = look[0]
			piece.color = look[1]
			piece.layer = layer
			piece.kilos = kilos / count
			piece.size = randf_range(0.8, 1.2)
			piece.position = at + Vector3(randf_range(-0.3, 0.3), randf_range(-0.1, 0.3), randf_range(-0.3, 0.3))
			piece.velocity = (towards - at).normalized() * randf_range(1.0, 3.0) \
				+ Vector3(randf_range(-1.5, 1.5), randf_range(1.5, 3.5), randf_range(-1.5, 1.5))
			piece.turn = Basis.from_euler(Vector3(randf(), randf(), randf()) * TAU)
			piece.spin = Vector3(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
			pieces.append(piece)
	# Nothing gets lost: the oldest pieces are added to newer ones of the same layer.
	while pieces.size() > LIMIT:
		var old: Piece = pieces.pop_front()
		for i in range(pieces.size() - 1, -1, -1):
			if pieces[i].layer == old.layer:
				pieces[i].kilos += old.kilos
				break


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
				caught[piece.layer] += kilos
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
	if _is_free(next):
		piece.position = next
		piece.turn = Basis.from_euler(piece.spin * delta) * piece.turn
		return
	var sideways := Vector3(next.x, piece.position.y, next.z)
	if _is_free(sideways):
		piece.position = sideways
		if piece.velocity.y < 0.0 and piece.velocity.length() < 1.6:
			piece.resting = true
		piece.velocity *= Vector3(0.6, -0.3, 0.6)
	else:
		piece.velocity *= Vector3(-0.4, 0.5, -0.4)
		if not _is_free(piece.position):
			# Squeezed out by a moving vehicle or a rounding error.
			piece.position.y += 0.25
	piece.spin *= 0.6


func _is_free(point: Vector3) -> bool:
	var half := -Terrain.ORIGIN.x - 0.5
	if maxf(absf(point.x), absf(point.z)) > half:
		return point.y > 0.1
	return terrain.is_open(point)


func _draw_pieces() -> void:
	var counts := {}
	var camera := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eyes := camera.global_position if camera else Vector3.INF
	for piece in pieces:
		if piece.position.distance_squared_to(eyes) < HIDE * HIDE:
			continue
		if not _groups.has(piece.kind):
			_groups[piece.kind] = _create_group(piece.kind)
		var target: MultiMesh = _groups[piece.kind].multimesh
		var index: int = counts.get(piece.kind, 0)
		counts[piece.kind] = index + 1
		target.set_instance_transform(index, Transform3D(piece.turn.scaled(Vector3.ONE * piece.size), piece.position))
		target.set_instance_color(index, piece.color)
	for kind: String in _groups:
		_groups[kind].multimesh.visible_instance_count = counts.get(kind, 0)


func _create_group(kind: String) -> MultiMeshInstance3D:
	var group := MultiMeshInstance3D.new()
	group.multimesh = MultiMesh.new()
	group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	group.multimesh.use_colors = true
	group.multimesh.mesh = Terrain.loose_mesh(kind)
	group.multimesh.instance_count = LIMIT + 1
	# The pieces are spread over the whole heap and move all the time.
	group.custom_aabb = AABB(Vector3(-60.0, -45.0, -60.0), Vector3(120.0, 90.0, 120.0))
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.6
	# Slightly brighter than the heap, so that it is clear what can be picked up.
	material.emission_enabled = true
	material.emission = Color(0.07, 0.065, 0.055)
	group.material_override = material
	add_child(group)
	return group
