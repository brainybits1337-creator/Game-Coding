class_name Pictures
extends Node
## Renders small pictures of models for the shop. Each one is drawn once and kept.

const SIZE := Vector2i(256, 224)
## How the models are turned towards the viewer.
const TURNS := {
	"UP_CLAW": Vector3(1.0, -0.75, 0.3),
	"UP_GRINDER": Vector3(0.5, -0.9, 0.0),
	"UP_MACHINE": Vector3(0.0, 2.6, 0.0),
	"UP_DRILL": Vector3(0.0, 2.6, 0.0),
	"UP_DETECTOR": Vector3(0.0, 2.5, 0.0),
	"UP_LAMP": Vector3(0.0, 0.2, 0.0),
	"GOLDCAR": Vector3(0.0, 0.3, 0.0),
}

## The direction in which all pictures are taken.
const VIEW := Vector3(-1.2, -1.1, -2.4)

var _views := {}
var _studio := Environment.new()


func _ready() -> void:
	_studio.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_studio.ambient_light_color = Color(1.0, 0.96, 0.9)
	_studio.ambient_light_energy = 0.55
	# Metal needs something bright to reflect.
	var walls := ProceduralSkyMaterial.new()
	walls.sky_top_color = Color(0.95, 0.97, 1.0)
	walls.sky_horizon_color = Color(0.62, 0.66, 0.72)
	walls.ground_horizon_color = Color(0.4, 0.38, 0.36)
	walls.ground_bottom_color = Color(0.2, 0.18, 0.16)
	_studio.sky = Sky.new()
	_studio.sky.sky_material = walls
	_studio.reflected_light_source = Environment.REFLECTION_SOURCE_SKY


func get_picture(key: String) -> Texture2D:
	if not _views.has(key):
		_views[key] = _create(key)
	return (_views[key] as SubViewport).get_texture()


func _create(key: String) -> SubViewport:
	var view := SubViewport.new()
	view.size = SIZE
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(view)

	var holder := Node3D.new()
	holder.rotation = TURNS.get(key, Vector3.ZERO)
	holder.add_child(Wares.create(key) if Shop.ITEMS.has(key) else Find.model(key))
	view.add_child(holder)

	var camera := Camera3D.new()
	camera.basis = Basis.looking_at(VIEW)
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = _studio
	view.add_child(camera)
	_fit(camera, holder)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	sun.light_energy = 0.9
	view.add_child(sun)
	return view


## Moves the camera so that the model fills the picture.
func _fit(camera: Camera3D, model: Node3D) -> void:
	var low := Vector3.INF
	var high := -Vector3.INF
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var place := Transform3D(camera.basis.inverse(), Vector3.ZERO) * part.global_transform
		for surface in part.mesh.get_surface_count():
			var points: PackedVector3Array = part.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			# Some of the points are enough to know the outline.
			for i in range(0, points.size(), 1 + points.size() / 1500):
				var point := place * points[i]
				low = low.min(point)
				high = high.max(point)
	var middle := (low + high) / 2.0
	camera.position = camera.basis * Vector3(middle.x, middle.y, high.z + 1.0)
	camera.far = high.z - low.z + 2.0
	camera.size = maxf(high.y - low.y, (high.x - low.x) * SIZE.y / SIZE.x) * 1.08
