class_name Terrain
extends Node3D
## Diggable ground. A density grid is turned into smooth meshes ("surface nets").
## Density above zero is solid. Only chunks touched by digging are rebuilt.

const VOXEL := 0.5
const CHUNK := 16
const POINTS := Vector3i(49, 85, 49)
const ORIGIN := Vector3(-12.0, -40.0, -12.0)
const ROW := POINTS.x
const SLAB := POINTS.x * POINTS.y
## Rock this close to the edge of the plot can never be dug.
const BORDER := 1.0

## Lower end of each layer in metres, with its colour. The index is its hardness.
const LAYERS := [
	{"depth": 8.0, "color": Color(0.50, 0.33, 0.20)},
	{"depth": 18.0, "color": Color(0.66, 0.38, 0.22)},
	{"depth": 28.0, "color": Color(0.46, 0.47, 0.52)},
	{"depth": 38.5, "color": Color(0.24, 0.22, 0.32)},
]
const BEDROCK := 99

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


func _ready() -> void:
	var noise := FastNoiseLite.new()
	noise.frequency = 0.022
	noise.fractal_octaves = 6
	noise.fractal_gain = 0.65
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.45, 0.45, 0.45))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var texture := NoiseTexture2D.new()
	texture.noise = noise
	texture.seamless = true
	texture.width = 512
	texture.height = 512
	texture.color_ramp = ramp
	_material.albedo_texture = texture
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.uv1_triplanar = true
	_material.uv1_world_triplanar = true
	_material.uv1_scale = Vector3.ONE * 0.35
	_material.roughness = 0.95
	_fill()
	rebuild(1000)


## Removes a ball of earth, except for parts that are harder than the tool.
func dig(center: Vector3, radius: float, power: int) -> void:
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
				if hardness_at(ORIGIN + Vector3(x, y, z) * VOXEL) > power:
					continue
				_density[index] = value
				changed = true
	if changed:
		_mark(from, to)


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


static func color_at(point: Vector3) -> Color:
	if point.y > -0.3:
		return Color(0.42, 0.62, 0.28)
	var depth := -point.y + _wave(point)
	for layer: Dictionary in LAYERS:
		if depth < layer.depth:
			return layer.color
	return Color(0.12, 0.11, 0.15)


static func _wave(point: Vector3) -> float:
	return 0.5 * sin(point.x * 0.6) + 0.5 * sin(point.z * 0.5 + 1.0)


func _fill() -> void:
	_density.resize(POINTS.x * POINTS.y * POINTS.z)
	for z in POINTS.z:
		for x in POINTS.x:
			var height := 0.08 * sin(x * 0.5) + 0.08 * sin(z * 0.37)
			for y in POINTS.y:
				_density[x + y * ROW + z * SLAB] = clampf((height - ORIGIN.y) / VOXEL - y, -2.0, 2.0)
	var top := int(-ORIGIN.y / VOXEL)
	_mark(Vector3i(0, top - 1, 0), Vector3i(POINTS.x - 1, top + 1, POINTS.z - 1))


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
	return [vertices, normals, colors, indices]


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
		colors: PackedColorArray, indices: PackedInt32Array) -> void:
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
		_chunks[key] = [visual, shape]
	var visual: MeshInstance3D = _chunks[key][0]
	var shape: CollisionShape3D = _chunks[key][1]
	shape.disabled = indices.is_empty()
	if indices.is_empty():
		visual.mesh = null
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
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
