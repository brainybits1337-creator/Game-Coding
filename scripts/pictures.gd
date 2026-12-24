class_name Pictures
extends Node
## Renders small pictures of models for the shop. Each one is drawn once and kept.

const SIZE := Vector2i(256, 224)
## Models that point away from the viewer by default.
const TURNS := {"UP_MACHINE": 2.6, "UP_DRILL": 2.6, "UP_DETECTOR": 2.4, "UP_LAMP": 0.2, "GOLDCAR": 0.3}

var _views := {}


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
	holder.rotation.y = TURNS.get(key, 0.0)
	holder.add_child(Wares.create(key) if Shop.ITEMS.has(key) else Find.model(key))
	view.add_child(holder)

	var bounds := AABB()
	for part: MeshInstance3D in holder.find_children("*", "MeshInstance3D", true, false):
		var box := part.global_transform * part.get_aabb()
		bounds = box if bounds.size == Vector3.ZERO else bounds.merge(box)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = bounds.size.length() * 0.82
	view.add_child(camera)
	camera.look_at_from_position(bounds.get_center() + Vector3(1.2, 1.1, 2.4), bounds.get_center())
	var surroundings := Environment.new()
	surroundings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	surroundings.ambient_light_color = Color(1.0, 0.96, 0.9)
	surroundings.ambient_light_energy = 0.55
	camera.environment = surroundings
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.5, 0.0)
	sun.light_energy = 0.9
	view.add_child(sun)
	return view
