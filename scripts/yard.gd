class_name Yard
## The things made of sheet metal that stand around the heap. They come from models/yard.glb, see tools/yard.

static var _meshes := {}
static var _signs: ShaderMaterial


static func mesh(kind: String) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = preload("res://models/yard.glb").instantiate()
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(part.name)] = part.mesh
		scene.free()
	return _meshes[kind]


## `age` says how much more of the paint has come off, `shift` moves the pattern of the rust.
static func metal(paint: Color, age := 0.0, shift := Vector3.ZERO) -> ShaderMaterial:
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/sheet_metal.gdshader")
	look.set_shader_parameter("paint", paint)
	look.set_shader_parameter("age", age)
	look.set_shader_parameter("shift", shift)
	look.set_shader_parameter("rust", preload("res://textures/yard/rust.webp"))
	look.set_shader_parameter("bumps", preload("res://textures/yard/rust_normal.webp"))
	look.set_shader_parameter("wear", preload("res://textures/yard/wear.webp"))
	return look


static func thing(kind: String, look: Material) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh(kind)
	visual.material_override = look
	return visual


## The writing that belongs to a thing.
static func signs(kind: String) -> MeshInstance3D:
	if _signs == null:
		_signs = ShaderMaterial.new()
		_signs.shader = preload("res://shaders/signs.gdshader")
		_signs.set_shader_parameter("signs", preload("res://textures/yard/signs.webp"))
		_signs.set_shader_parameter("wear", preload("res://textures/yard/wear.webp"))
	var visual := thing(kind + "_signs", _signs)
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return visual


## Many copies of one mesh that are drawn at once.
static func crowd(shape: Mesh, look: Material, places: Array[Transform3D], colours: PackedColorArray, extras: PackedColorArray) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_colors = true
	many.use_custom_data = true
	many.mesh = shape
	many.instance_count = places.size()
	for i in places.size():
		many.set_instance_transform(i, places[i])
		many.set_instance_color(i, colours[i])
		many.set_instance_custom_data(i, extras[i])
	var visual := MultiMeshInstance3D.new()
	visual.multimesh = many
	visual.material_override = look
	return visual
