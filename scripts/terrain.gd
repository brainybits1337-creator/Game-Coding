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

## Loose pieces that stick out of the surface: which ones, and in which colours, per layer.
const LOOSE_KINDS := [
	["can", "bag", "box", "plank", "can", "sheet", "bag"],
	["pipe", "sheet", "can", "sheet", "plank", "pipe", "tyre"],
	["tyre", "pipe", "sheet", "box", "pipe", "tyre", "sheet"],
	["box", "sheet", "pipe", "box", "can", "sheet", "pipe"],
]
const LOOSE_COLORS := [
	[Color(0.85, 0.25, 0.2), Color(0.9, 0.88, 0.82), Color(0.2, 0.4, 0.7), Color(0.72, 0.55, 0.36), Color(0.3, 0.6, 0.32), Color(0.95, 0.75, 0.2)],
	[Color(0.62, 0.33, 0.18), Color(0.75, 0.46, 0.25), Color(0.5, 0.5, 0.52), Color(0.45, 0.26, 0.17), Color(0.7, 0.68, 0.64)],
	[Color(0.62, 0.66, 0.72), Color(0.25, 0.42, 0.66), Color(0.7, 0.2, 0.18), Color(0.4, 0.43, 0.48), Color(0.85, 0.87, 0.9)],
	[Color(0.16, 0.5, 0.3), Color(0.2, 0.2, 0.23), Color(0.85, 0.5, 0.25), Color(0.8, 0.78, 0.68), Color(0.12, 0.36, 0.26)],
]
## One loose piece for this many cells of the surface.
const LOOSE_SPACING := 5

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
var _loose_material := StandardMaterial3D.new()

static var _loose_meshes := {}


func _ready() -> void:
	_material.albedo_texture = preload("res://textures/junk.jpg")
	_material.normal_enabled = true
	_material.normal_texture = preload("res://textures/junk_normal.png")
	_material.vertex_color_use_as_albedo = true
	_material.vertex_color_is_srgb = true
	_material.uv1_triplanar = true
	_material.uv1_triplanar_sharpness = 4.0
	_material.uv1_world_triplanar = true
	_material.uv1_scale = Vector3.ONE * 0.3
	_material.roughness = 0.7
	_loose_material.vertex_color_use_as_albedo = true
	_loose_material.vertex_color_is_srgb = true
	_loose_material.roughness = 0.6
	_fill()
	rebuild(1000)


## Removes a ball of scrap, except for parts that are harder than the tool.
## Returns how much came loose from each layer.
func dig(center: Vector3, radius: float, power: int) -> PackedInt32Array:
	var gained := PackedInt32Array([0, 0, 0, 0])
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
				var hardness := hardness_at(ORIGIN + Vector3(x, y, z) * VOXEL)
				if hardness > power:
					continue
				if _density[index] > 0.0 and value <= 0.0:
					gained[hardness] += 1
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
	var loose := {}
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
				var cell := start + Vector3i(x, y, z)
				if cell.x >= base.x and cell.y >= base.y and cell.z >= base.z:
					_add_loose(loose, cell, point)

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
	return [vertices, normals, colors, indices, loose]


## Decides from the coordinates alone whether a loose piece lies here, so that
## the same piece comes back whenever the chunk is rebuilt.
func _add_loose(loose: Dictionary, cell: Vector3i, point: Vector3) -> void:
	var dice := hash(cell)
	if dice % LOOSE_SPACING != 0:
		return
	var layer := 0
	while layer < LAYERS.size() - 1 and -point.y + _wave(point) >= LAYERS[layer].depth:
		layer += 1
	var random := RandomNumberGenerator.new()
	random.seed = dice
	var turn := Basis.from_euler(Vector3(random.randf(), random.randf(), random.randf()) * TAU)
	var look := loose_piece(layer, dice)
	var kind: String = look[0]
	if not loose.has(kind):
		loose[kind] = []
	loose[kind].append([Transform3D(turn.scaled(Vector3.ONE * random.randf_range(0.75, 1.35)), point), look[1]])


## Kind and colour of a random piece from a layer.
static func loose_piece(layer: int, dice: int) -> Array:
	var random := RandomNumberGenerator.new()
	random.seed = dice + 1
	var kinds: Array = LOOSE_KINDS[layer]
	var kind: String = kinds[random.randi() % kinds.size()]
	var color: Color = LOOSE_COLORS[layer][random.randi() % LOOSE_COLORS[layer].size()]
	if kind == "tyre":
		color = Color(0.13, 0.13, 0.14)
	elif kind == "bag":
		color = [Color(0.14, 0.14, 0.17), Color(0.2, 0.33, 0.6), Color(0.85, 0.85, 0.82)][random.randi() % 3]
	return [kind, color]


static func loose_mesh(kind: String) -> Mesh:
	if not _loose_meshes.has(kind):
		var shape := LowPoly.new()
		match kind:
			"can":
				shape.cylinder(0.075, 0.075, 0.2, Vector3.ZERO, Color.WHITE, Vector3.ZERO, 8)
				shape.cylinder(0.066, 0.066, 0.212, Vector3.ZERO, Color(0.75, 0.75, 0.75), Vector3.ZERO, 8)
			"bag":
				shape.cylinder(0.2, 0.26, 0.2, Vector3.DOWN * 0.1, Color.WHITE, Vector3.ZERO, 7)
				shape.cylinder(0.26, 0.05, 0.24, Vector3.UP * 0.12, Color.WHITE, Vector3.ZERO, 7)
				shape.cylinder(0.04, 0.1, 0.12, Vector3.UP * 0.28, Color(0.8, 0.8, 0.8), Vector3.ZERO, 7)
			"box":
				shape.box(Vector3(0.38, 0.26, 0.3), Vector3.ZERO, Color.WHITE)
				shape.box(Vector3(0.385, 0.265, 0.06), Vector3.ZERO, Color(0.7, 0.7, 0.7))
			"plank":
				shape.box(Vector3(0.12, 0.04, 0.95), Vector3.ZERO, Color(0.95, 0.85, 0.7))
			"pipe":
				shape.cylinder(0.04, 0.04, 0.9, Vector3.ZERO, Color.WHITE, Vector3.ZERO, 8)
				shape.cylinder(0.055, 0.055, 0.08, Vector3.UP * 0.4, Color(0.75, 0.75, 0.75), Vector3.ZERO, 8)
			"sheet":
				for i in 5:
					shape.box(Vector3(0.12, 0.025, 0.5), Vector3(-0.24 + i * 0.12, 0.02 * (i % 2), 0.0), Color.WHITE if i % 2 == 0 else Color(0.8, 0.8, 0.8))
			"tyre":
				shape.ring(0.15, 0.33, Vector3.ZERO, Color.WHITE)
		_loose_meshes[kind] = shape.bake().mesh
	return _loose_meshes[kind]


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
		colors: PackedColorArray, indices: PackedInt32Array, loose: Dictionary) -> void:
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
	_show_loose(visual.get_parent(), _chunks[key][2], loose)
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


func _show_loose(body: Node, groups: Dictionary, loose: Dictionary) -> void:
	for kind: String in groups:
		groups[kind].visible = loose.has(kind)
	for kind: String in loose:
		if not groups.has(kind):
			var group := MultiMeshInstance3D.new()
			group.material_override = _loose_material
			group.multimesh = MultiMesh.new()
			group.multimesh.transform_format = MultiMesh.TRANSFORM_3D
			group.multimesh.use_colors = true
			group.multimesh.mesh = loose_mesh(kind)
			body.add_child(group)
			groups[kind] = group
		var pieces: Array = loose[kind]
		var target: MultiMesh = groups[kind].multimesh
		target.instance_count = pieces.size()
		for i in pieces.size():
			target.set_instance_transform(i, pieces[i][0])
			target.set_instance_color(i, pieces[i][1])
