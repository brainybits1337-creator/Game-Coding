class_name LowPoly
extends RefCounted
## Collects simple coloured shapes and turns them into one mesh, so that a
## detailed model still costs only a single draw call.

var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _indices := PackedInt32Array()


func box(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(mesh, at, color, turn)


func prism(size: Vector3, at: Vector3, color: Color, turn := Vector3.ZERO) -> void:
	var mesh := PrismMesh.new()
	mesh.size = size
	_add(mesh, at, color, turn)


func cylinder(bottom: float, top: float, height: float, at: Vector3, color: Color,
		turn := Vector3.ZERO, sides := 12) -> void:
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	_add(mesh, at, color, turn)


func ball(radius: float, at: Vector3, color: Color, stretch := Vector3.ONE) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	_add(mesh, at, color, Vector3.ZERO, stretch)


func ring(inner: float, outer: float, at: Vector3, color: Color, turn := Vector3.ZERO) -> void:
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 20
	mesh.ring_segments = 8
	_add(mesh, at, color, turn)


func is_empty() -> bool:
	return _vertices.is_empty()


## `glow` ignores all light, `lift` keeps a model readable in the dark.
func bake(glow := false, lift := 0.0) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	arrays[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.75
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		add_grime(material)
	if lift > 0.0:
		material.emission_enabled = true
		material.emission = Color.WHITE * lift
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	return visual


## Scratches and dirt, so that plain colours do not look like plastic toys.
static func add_grime(material: StandardMaterial3D, scale := 0.9) -> void:
	material.albedo_texture = preload("res://textures/grime.webp")
	material.uv1_triplanar = true
	material.uv1_scale = Vector3.ONE * scale


func _add(mesh: PrimitiveMesh, at: Vector3, color: Color, turn: Vector3, stretch := Vector3.ONE) -> void:
	var arrays := mesh.get_mesh_arrays()
	var place := Transform3D(Basis.from_euler(turn) * Basis.from_scale(stretch), at)
	var straight := place.basis.inverse().transposed()
	var first := _vertices.size()
	for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
		_vertices.append(place * vertex)
		_colors.append(color)
	for normal: Vector3 in arrays[Mesh.ARRAY_NORMAL]:
		_normals.append((straight * normal).normalized())
	for index: int in arrays[Mesh.ARRAY_INDEX]:
		_indices.append(first + index)
