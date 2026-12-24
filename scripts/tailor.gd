class_name Tailor
## Builds the bodies of workers and lets their clothes and hair fit. The parts come from tools/worker/make_worker.py.
## There is only one body. Sex, age, build and face move its points, and everything else hangs on these points.

const PATH := "res://models/worker.bin"

static var _content := {}
static var _data := PackedByteArray()
static var _shapes := {}
static var _materials := {}


## Bones that are needed to move a body: name -> number of the parent.
static func bones() -> Array:
	_load()
	return _content.bones


## The points of the bare body. All other functions need them.
static func measure(look: Dictionary) -> PackedVector3Array:
	_load()
	var sex := "woman" if look.body == 1 else "man"
	var points := _shape(sex).duplicate()
	_change(points, sex + "_face_%d" % look.face, 1.0)
	if look.build != 1:
		_change(points, sex + ["_thin", "", "_strong", "_heavy"][look.build], [0.8, 0.0, 0.8, 0.75][look.build])
	if look.age > 0:
		_change(points, sex + "_old", look.age * 0.5)
	return points


## Where the bones begin and end.
static func joints(points: PackedVector3Array) -> Array[Vector3]:
	var places: Array[Vector3] = []
	for bone: Array in _content.bones:
		for ends: Array in [bone[2], bone[3]]:
			var sum := Vector3.ZERO
			for number: int in ends:
				sum += points[number]
			places.append(sum / ends.size())
	return places


## Joins pieces into one mesh. An entry holds the name of the piece, its tint and the clothes that are worn over it.
## `how` may hold: "hat", which makes the head and its hair small enough for this hat, "place", the part of the texture
## that is used, and "arms", if only the arms are needed.
static func sew(points: PackedVector3Array, pieces: Array, material: Material, how := {}) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var follows := PackedInt32Array()
	var strengths := PackedFloat32Array()
	var triangles := PackedInt32Array()
	for entry: Array in pieces:
		var piece: Dictionary = _content.pieces[entry[0]]
		var first := vertices.size()
		vertices.append_array(_fit(piece, points, entry[2] if entry.size() > 2 else []))
		uvs.append_array(_part(piece.uv).to_vector2_array())
		var tints := PackedColorArray()
		tints.resize(int(piece.size))
		tints.fill(entry[1])
		if piece.has("shade"):
			var shades := _part(piece.shade).to_float32_array()
			for i in shades.size():
				tints[i].a = shades[i]
		colors.append_array(tints)
		follows.append_array(_part(piece.bones).to_int32_array())
		strengths.append_array(_part(piece.strength).to_float32_array())
		var corners := _part(piece.triangles).to_int32_array()
		if first > 0:
			for i in corners.size():
				corners[i] += first
		triangles.append_array(corners)
	if how.has("place"):
		for i in uvs.size():
			uvs[i] = how.place.position + uvs[i] * how.place.size
	if how.get("hat", "") != "":
		_press(vertices, rim(points, how.hat))
	if how.has("arms"):
		triangles = _only_arms(triangles, follows, strengths)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_BONES] = follows
	arrays[Mesh.ARRAY_WEIGHTS] = strengths
	arrays[Mesh.ARRAY_INDEX] = triangles
	var tool := SurfaceTool.new()
	tool.create_from_arrays(arrays)
	tool.generate_normals()
	tool.generate_tangents()
	tool.set_material(material)
	return tool.commit()


## Where a hat begins: its middle lies between the forehead and the back of the head, -z looks ahead.
static func rim(points: PackedVector3Array, hat: String) -> Transform3D:
	var front := points[_content.rims[hat][0]]
	var back := points[_content.rims[hat][1]]
	return Transform3D(Basis.looking_at(front - back), (front + back) / 2.0)


static func skin_material(look: Dictionary) -> Material:
	var kind: Array = Looks.SKIN[look.skin]
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/skin.gdshader")
	material.set_shader_parameter("beard", load("res://textures/worker/beard.webp"))
	material.set_shader_parameter("strands", load("res://textures/worker/strands.webp"))
	material.set_shader_parameter("beard_kind", [Vector3.ZERO, Vector3(0.45, 0, 0), Vector3(0, 0.6, 0), Vector3(0, 0, 0.6), Vector3(0.6, 0, 0)][look.beard])
	material.set_shader_parameter("beard_tone", Looks.HAIR_COLORS[look.hair_color])
	material.set_shader_parameter("skin", load("res://textures/worker/skin_%s_%d.webp" % [
		"woman" if look.body == 1 else "man", look.age + 3 * kind[0]]))
	material.set_shader_parameter("tone", kind[1])
	return material


static func clothes_material() -> Material:
	if not _materials.has("clothes"):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/clothes.gdshader")
		material.set_shader_parameter("colours", load("res://textures/worker/clothes.webp"))
		material.set_shader_parameter("folds", load("res://textures/worker/clothes_normal.webp"))
		_materials.clothes = material
	return _materials.clothes


## `picture` is "lines" for brows and lashes, or the name of a hairstyle.
static func hair_material(picture: String) -> Material:
	if not _materials.has(picture):
		var strands: Texture2D = load("res://textures/worker/%s.webp" % picture)
		var edges := _hair(preload("res://shaders/hair_edges.gdshader"), strands)
		_materials[picture] = edges
		if picture != "lines":
			_materials[picture] = _hair(preload("res://shaders/hair.gdshader"), strands)
			_materials[picture].next_pass = edges
	return _materials[picture]


static func beard_material() -> Material:
	if not _materials.has("beard"):
		_materials.beard = _hair(preload("res://shaders/beard.gdshader"), load("res://textures/worker/strands.webp"))
	return _materials.beard


static func _hair(shader: Shader, strands: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("strands", strands)
	return material


static func helmet_material(tint: Color) -> Material:
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/helmet.gdshader")
	material.set_shader_parameter("colours", preload("res://textures/objects.webp"))
	material.set_shader_parameter("bumps", preload("res://textures/objects_normal.webp"))
	material.set_shader_parameter("surface", preload("res://textures/objects_surface.webp"))
	# Plastic is brighter than cloth.
	material.set_shader_parameter("tint", Color.from_hsv(tint.h, minf(tint.s * 1.35, 1.0), minf(tint.v * 1.25, 1.0)))
	return material


static func eye_material() -> Material:
	if not _materials.has("eyes"):
		var material := StandardMaterial3D.new()
		material.albedo_texture = load("res://textures/worker/eyes.webp")
		material.roughness = 0.12
		material.metallic_specular = 0.6
		_materials.eyes = material
	return _materials.eyes


static func _fit(piece: Dictionary, points: PackedVector3Array, covers: Array) -> PackedVector3Array:
	var refs := _part(piece.refs).to_int32_array()
	var weights := _part(piece.weights).to_vector3_array()
	var fitted := _part(piece.offsets).to_vector3_array()
	for cover: String in covers:
		if piece.get("tucks", {}).has(cover):
			var moves := _part(piece.tucks[cover]).to_vector3_array()
			for i in fitted.size():
				fitted[i] += moves[i]
	var stretch := Vector3.ONE
	for scale: Array in piece.scales:
		stretch[int(scale[0])] = absf(points[scale[1]][scale[0]] - points[scale[2]][scale[0]]) / scale[3]
	var at := 0
	for i in fitted.size():
		var weight := weights[i]
		fitted[i] = fitted[i] * stretch + points[refs[at]] * weight.x + points[refs[at + 1]] * weight.y + points[refs[at + 2]] * weight.z
		at += 3
	return fitted


static func _only_arms(triangles: PackedInt32Array, follows: PackedInt32Array, strengths: PackedFloat32Array) -> PackedInt32Array:
	var on_arm := []
	for bone: Array in _content.bones:
		var title: String = bone[0]
		# All bones of the hand have the hand as a parent, the arm begins at the shoulder.
		on_arm.append(title.begins_with("upperarm") or (bone[1] >= 0 and on_arm[bone[1]]))
	var left := PackedInt32Array()
	for i in range(0, triangles.size(), 3):
		var share := 0.0
		for k in 3:
			for j in 4:
				var at := triangles[i + k] * 4 + j
				if on_arm[follows[at]]:
					share += strengths[at]
		if share > 1.2:
			left.append_array(triangles.slice(i, i + 3))
	return left


static func _press(vertices: PackedVector3Array, rim: Transform3D) -> void:
	for i in vertices.size():
		var way := vertices[i] - rim.origin
		var above := smoothstep(-0.025, 0.005, way.dot(rim.basis.y))
		if above > 0.0:
			vertices[i] -= way * 0.22 * above


static func _change(points: PackedVector3Array, title: String, share: float) -> void:
	var change := _shape(title)
	for i in points.size():
		points[i] += change[i] * share


static func _shape(title: String) -> PackedVector3Array:
	if not _shapes.has(title):
		_shapes[title] = _part(_content.shapes[title]).to_vector3_array()
	return _shapes[title]


static func _part(place: Array) -> PackedByteArray:
	return _data.slice(place[0], place[0] + place[1])


static func _load() -> void:
	if not _content.is_empty():
		return
	var file := FileAccess.open(PATH, FileAccess.READ)
	var size := file.get_32()
	var plain := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var head := plain.decode_u32(0)
	_content = JSON.parse_string(plain.slice(4, 4 + head).get_string_from_utf8())
	_data = plain.slice(4 + head)
