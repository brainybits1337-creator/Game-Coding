class_name Terrain
extends Node3D
## Diggable scrap heap. A density grid is turned into smooth meshes ("surface nets").
## Density above zero is solid. Only chunks touched by digging are rebuilt.

const VOXEL := 0.5
const CHUNK := 16
const POINTS := Vector3i(49, 93, 49)
const ORIGIN := Vector3(-12.0, -40.0, -12.0)
const ROW := POINTS.x
const SLAB := POINTS.x * POINTS.y
## This close to the edge of the plot nothing can be dug.
const BORDER := 1.0

## Lower end of each layer in metres, with its colour. The index is its hardness.
const LAYERS := [
	{"depth": 8.0, "color": Color(1.0, 0.98, 0.94)},
	{"depth": 18.0, "color": Color(1.0, 0.68, 0.46)},
	{"depth": 28.0, "color": Color(0.66, 0.76, 0.92)},
	{"depth": 38.5, "color": Color(0.46, 0.7, 0.56)},
]
const BEDROCK := 99

## The dark ground between the objects lies this far below the walkable surface.
const SUNKEN := 0.3

const CORNERS: Array[Vector3i] = [
	Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 1, 0), Vector3i(1, 1, 0),
	Vector3i(0, 0, 1), Vector3i(1, 0, 1), Vector3i(0, 1, 1), Vector3i(1, 1, 1)]
const EDGES: Array[Vector2i] = [
	Vector2i(0, 1), Vector2i(2, 3), Vector2i(4, 5), Vector2i(6, 7),
	Vector2i(0, 2), Vector2i(1, 3), Vector2i(4, 6), Vector2i(5, 7),
	Vector2i(0, 4), Vector2i(1, 5), Vector2i(2, 6), Vector2i(3, 7)]

var _density := PackedFloat32Array()
var _chunks := {}
var _dirty := {}
## Finished meshes that wait until all chunks of the same cut are ready.
var _pending := {}
var _material := StandardMaterial3D.new()


## `saved` is the result of to_bytes(), or empty for an untouched heap.
func _init(saved := PackedByteArray()) -> void:
	_density = saved.to_float32_array()


func _ready() -> void:
	_material.albedo_texture = preload("res://textures/junk.jpg")
	_material.normal_enabled = true
	_material.normal_texture = preload("res://textures/junk_normal.png")
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.uv1_triplanar = true
	_material.uv1_triplanar_sharpness = 4.0
	_material.uv1_world_triplanar = true
	_material.uv1_scale = Vector3.ONE * 0.45
	_material.roughness = 1.0
	_material.albedo_color = Color(0.5, 0.48, 0.47)
	if _density.size() == POINTS.x * POINTS.y * POINTS.z:
		_mark(Vector3i.ZERO, POINTS - Vector3i.ONE)
	else:
		_fill()
	rebuild(1000)


func to_bytes() -> PackedByteArray:
	return _density.to_byte_array()


## Removes a ball of scrap, except for parts that are harder than the tool.
## Returns the objects that came loose. The order of several cuts makes no difference to the result.
func dig(center: Vector3, radius: float, power: int) -> Array[Junk.Item]:
	var gained: Array[Junk.Item] = []
	rebuild(1000)
	var local := (center - ORIGIN) / VOXEL
	var reach := radius / VOXEL + 1.0
	var from := Vector3i((local - Vector3.ONE * reach).ceil()).clamp(Vector3i.ZERO, POINTS - Vector3i.ONE)
	var to := Vector3i((local + Vector3.ONE * reach).floor()).clamp(Vector3i.ZERO, POINTS - Vector3i.ONE)
	var changed := false
	for z in range(from.z, to.z + 1):
		for y in range(from.y, to.y + 1):
			for x in range(from.x, to.x + 1):
				var index := x + y * ROW + z * SLAB
				var value := (Vector3(x, y, z) - local).length() - radius / VOXEL
				if value >= _density[index]:
					continue
				var point := ORIGIN + Vector3(x, y, z) * VOXEL
				if hardness_at(point) > power:
					continue
				if _density[index] > 0.0 and value <= 0.0:
					gained.append_array(Junk.slot(Vector3i(x, y, z), point, layer_at(point)))
				_density[index] = value
				changed = true
	if changed:
		_mark(from, to)
	return gained


func is_open(point: Vector3) -> bool:
	return density_at(point) <= 0.0


func density_at(point: Vector3) -> float:
	var local := Vector3i(((point - ORIGIN) / VOXEL).round())
	if local.y >= POINTS.y:
		return -1.0
	local = local.clamp(Vector3i.ZERO, POINTS - Vector3i.ONE)
	return _density[local.x + local.y * ROW + local.z * SLAB]


## Rebuilds up to `limit` changed chunks. Spreading them out keeps frames short.
## They are shown together, because a single updated chunk would leave a hole.
func rebuild(limit: int) -> void:
	for key: Vector3i in _dirty.keys():
		if limit <= 0:
			return
		limit -= 1
		_dirty.erase(key)
		_pending[key] = _build_chunk(key)
	for key: Vector3i in _pending:
		_show_chunk.callv([key] + _pending[key])
	_pending.clear()


func is_settled() -> bool:
	return _dirty.is_empty()


static func hardness_at(point: Vector3) -> int:
	var half := -ORIGIN.x - BORDER
	if absf(point.x) > half or absf(point.z) > half:
		return BEDROCK
	var depth := -point.y + _wave(point)
	for i in LAYERS.size():
		if depth < LAYERS[i].depth:
			return i
	return BEDROCK


## The layer whose objects lie here, also where nobody can dig.
static func layer_at(point: Vector3) -> int:
	var depth := -point.y + _wave(point)
	var layer := 0
	while layer < LAYERS.size() - 1 and depth >= LAYERS[layer].depth:
		layer += 1
	return layer


## Height of the untouched heap above the yard.
static func height_at(x: float, z: float) -> float:
	var half := -ORIGIN.x - BORDER
	var inside := smoothstep(0.0, 6.0, half - maxf(absf(x), absf(z)))
	var bumps := 1.5 + 0.9 * sin(x * 0.55 + 1.0) * cos(z * 0.42) + 0.5 * sin(x * 1.3 + z * 0.9)
	return 0.06 + inside * maxf(bumps, 0.2)


static func color_at(point: Vector3) -> Color:
	var depth := -point.y + _wave(point)
	for layer: Dictionary in LAYERS:
		if depth < layer.depth:
			return layer.color
	return Color(0.3, 0.28, 0.3)


static func _wave(point: Vector3) -> float:
	return 0.5 * sin(point.x * 0.6) + 0.5 * sin(point.z * 0.5 + 1.0)


func _fill() -> void:
	_density.resize(POINTS.x * POINTS.y * POINTS.z)
	for z in POINTS.z:
		for x in POINTS.x:
			var height := height_at(ORIGIN.x + x * VOXEL, ORIGIN.z + z * VOXEL)
			for y in POINTS.y:
				_density[x + y * ROW + z * SLAB] = clampf((height - ORIGIN.y) / VOXEL - y, -2.0, 2.0)
	var top := int(-ORIGIN.y / VOXEL)
	_mark(Vector3i(0, top - 1, 0), Vector3i(POINTS.x - 1, top + 8, POINTS.z - 1))


func _mark(from: Vector3i, to: Vector3i) -> void:
	var first := (from - Vector3i.ONE).max(Vector3i.ZERO) / CHUNK
	var last := ((to + Vector3i.ONE).min(POINTS - Vector3i.ONE * 2)) / CHUNK
	for x in range(first.x, last.x + 1):
		for y in range(first.y, last.y + 1):
			for z in range(first.z, last.z + 1):
				_dirty[Vector3i(x, y, z)] = true


func _build_chunk(key: Vector3i) -> Array:
	var base := key * CHUNK
	var start := (base - Vector3i.ONE).max(Vector3i.ZERO)
	var end := (base + Vector3i.ONE * CHUNK).min(POINTS - Vector3i.ONE)
	var size := end - start
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var exposed := {}
	var lookup := PackedInt32Array()
	lookup.resize(size.x * size.y * size.z)
	lookup.fill(-1)

	# One vertex for every cell that the surface passes through.
	var values := PackedFloat32Array()
	values.resize(8)
	for z in size.z:
		for y in size.y:
			var line := start.x + (start.y + y) * ROW + (start.z + z) * SLAB
			for x in size.x:
				var i := line + x
				var solid := 0
				if _density[i] > 0.0: solid += 1
				if _density[i + 1] > 0.0: solid += 1
				if _density[i + ROW] > 0.0: solid += 1
				if _density[i + ROW + 1] > 0.0: solid += 1
				if _density[i + SLAB] > 0.0: solid += 1
				if _density[i + SLAB + 1] > 0.0: solid += 1
				if _density[i + SLAB + ROW] > 0.0: solid += 1
				if _density[i + SLAB + ROW + 1] > 0.0: solid += 1
				if solid == 0 or solid == 8:
					continue
				values[0] = _density[i]
				values[1] = _density[i + 1]
				values[2] = _density[i + ROW]
				values[3] = _density[i + ROW + 1]
				values[4] = _density[i + SLAB]
				values[5] = _density[i + SLAB + 1]
				values[6] = _density[i + SLAB + ROW]
				values[7] = _density[i + SLAB + ROW + 1]
				lookup[x + size.x * (y + size.y * z)] = vertices.size()
				var point := ORIGIN + (Vector3(start + Vector3i(x, y, z)) + _crossing(values)) * VOXEL
				vertices.append(point)
				normals.append(-Vector3(
					values[1] + values[3] + values[5] + values[7] - values[0] - values[2] - values[4] - values[6],
					values[2] + values[3] + values[6] + values[7] - values[0] - values[1] - values[4] - values[5],
					values[4] + values[5] + values[6] + values[7] - values[0] - values[1] - values[2] - values[3]
				).normalized())
				colors.append(color_at(point))
				for k in 8:
					if values[k] > 0.0:
						exposed[start + Vector3i(x, y, z) + CORNERS[k]] = true

	# One quad for every grid edge that the surface crosses.
	var indices := PackedInt32Array()
	var steps := [1, ROW, SLAB]
	var strides := [1, size.x, size.x * size.y]
	for z in range(base.z, end.z):
		for y in range(base.y, end.y):
			for x in range(base.x, end.x):
				var i := x + y * ROW + z * SLAB
				var solid := _density[i] > 0.0
				var cell := (x - start.x) + size.x * ((y - start.y) + size.y * (z - start.z))
				if solid != (_density[i + steps[0]] > 0.0) and y > 0 and z > 0:
					_quad(indices, lookup, cell, strides[1], strides[2], solid)
				if solid != (_density[i + steps[1]] > 0.0) and x > 0 and z > 0:
					_quad(indices, lookup, cell, strides[2], strides[0], solid)
				if solid != (_density[i + steps[2]] > 0.0) and x > 0 and y > 0:
					_quad(indices, lookup, cell, strides[0], strides[1], solid)
	return [vertices, normals, colors, indices, _find_objects(exposed, base)]


## The objects at the surface of a chunk, as data for one MultiMesh per kind.
func _find_objects(exposed: Dictionary, base: Vector3i) -> Dictionary:
	var objects := {}
	var limit := base + Vector3i.ONE * CHUNK
	for cell: Vector3i in exposed:
		if cell.x < base.x or cell.y < base.y or cell.z < base.z or cell.x >= limit.x or cell.y >= limit.y or cell.z >= limit.z:
			continue
		var point := ORIGIN + Vector3(cell) * VOXEL
		for item: Junk.Item in Junk.slot(cell, point, layer_at(point)):
			if not objects.has(item.kind):
				objects[item.kind] = PackedFloat32Array()
			var turn := item.transform.basis
			var place := item.transform.origin
			var tone := item.color
			objects[item.kind].append_array([
				turn.x.x, turn.y.x, turn.z.x, place.x,
				turn.x.y, turn.y.y, turn.z.y, place.y,
				turn.x.z, turn.y.z, turn.z.z, place.z,
				tone.r, tone.g, tone.b, 1.0])
	return objects


func _crossing(values: PackedFloat32Array) -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for edge in EDGES:
		var a := values[edge.x]
		var b := values[edge.y]
		if (a > 0.0) != (b > 0.0):
			sum += Vector3(CORNERS[edge.x]).lerp(Vector3(CORNERS[edge.y]), a / (a - b))
			count += 1
	return sum / count


func _quad(indices: PackedInt32Array, lookup: PackedInt32Array, cell: int, u: int, v: int, solid: bool) -> void:
	var a := lookup[cell - u - v]
	var b := lookup[cell - v]
	var c := lookup[cell]
	var d := lookup[cell - u]
	if solid:
		indices.append_array([a, c, b, a, d, c])
	else:
		indices.append_array([a, b, c, a, c, d])


func _show_chunk(key: Vector3i, vertices: PackedVector3Array, normals: PackedVector3Array,
		colors: PackedColorArray, indices: PackedInt32Array, objects: Dictionary) -> void:
	if not _chunks.has(key):
		if indices.is_empty():
			return
		var body := StaticBody3D.new()
		var visual := MeshInstance3D.new()
		var shape := CollisionShape3D.new()
		visual.material_override = _material
		shape.shape = ConcavePolygonShape3D.new()
		body.add_child(visual)
		body.add_child(shape)
		add_child(body)
		_chunks[key] = [visual, shape, {}]
	var visual: MeshInstance3D = _chunks[key][0]
	var shape: CollisionShape3D = _chunks[key][1]
	shape.disabled = indices.is_empty()
	_show_objects(visual.get_parent(), _chunks[key][2], objects)
	if indices.is_empty():
		visual.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var sunken := vertices.duplicate()
	for i in sunken.size():
		sunken[i] -= normals[i] * SUNKEN
	arrays[Mesh.ARRAY_VERTEX] = sunken
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	visual.mesh = mesh
	var faces := PackedVector3Array()
	faces.resize(indices.size())
	for i in indices.size():
		faces[i] = vertices[indices[i]]
	(shape.shape as ConcavePolygonShape3D).set_faces(faces)


func _show_objects(body: Node, groups: Dictionary, objects: Dictionary) -> void:
	for kind: String in groups:
		groups[kind].visible = objects.has(kind)
	for kind: String in objects:
		if not groups.has(kind):
			var group := MultiMeshInstance3D.new()
			group.material_override = Junk.material()
			group.multimesh = MultiMesh.new()
			group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			group.multimesh.use_colors = true
			group.multimesh.mesh = Junk.mesh(kind)
			body.add_child(group)
			groups[kind] = group
		var target: MultiMesh = groups[kind].multimesh
		var data: PackedFloat32Array = objects[kind]
		target.instance_count = data.size() / 16
		target.buffer = data
