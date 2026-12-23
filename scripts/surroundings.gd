class_name Surroundings
extends Node3D
## Everything above ground that is not diggable: meadow, fence, trees, shop and light.

const SHOP := Vector3(0.0, 0.0, 15.0)
const MACHINE_SPOT := Vector3(5.5, 1.2, 14.5)

var _sun := DirectionalLight3D.new()
var _environment := Environment.new()


func _ready() -> void:
	_build_light()
	_build_meadow()
	_build_fence()
	_build_trees()
	_build_shop()


## Daylight fades on the way down, so that the lamp matters.
func set_depth(depth: float) -> void:
	var daylight := 1.0 - clampf((depth - 1.0) / 8.0, 0.0, 1.0)
	_sun.light_energy = 0.85 * daylight
	_environment.ambient_light_energy = lerpf(0.10, 0.42, daylight)
	_environment.fog_light_energy = lerpf(0.0, 1.0, daylight)


func _build_light() -> void:
	var sky_look := ProceduralSkyMaterial.new()
	sky_look.sky_top_color = Color(0.28, 0.52, 0.85)
	sky_look.sky_horizon_color = Color(0.78, 0.86, 0.92)
	sky_look.ground_horizon_color = Color(0.7, 0.78, 0.75)
	sky_look.ground_bottom_color = Color(0.35, 0.42, 0.3)
	var sky := Sky.new()
	sky.sky_material = sky_look
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.78, 0.84, 1.0)
	_environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_environment.tonemap_white = 2.0
	_environment.fog_enabled = true
	_environment.fog_light_color = Color(0.75, 0.84, 0.9)
	_environment.fog_density = 0.004
	_environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sun.rotation = Vector3(-0.95, 0.7, 0.0)
	_sun.light_color = Color(1.0, 0.94, 0.82)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 60.0
	add_child(_sun)
	set_depth(0.0)


func _build_meadow() -> void:
	var grass := _paint(Color(0.38, 0.58, 0.25))
	var inner := 11.6
	var outer := 90.0
	var width := outer - inner
	var middle := (outer + inner) / 2.0
	for side: float in [-1.0, 1.0]:
		_block(Vector3(outer * 2.0, 4.0, width), Vector3(0.0, -2.05, side * middle), grass)
		_block(Vector3(width, 4.0, inner * 2.0), Vector3(side * middle, -2.05, 0.0), grass)


func _build_fence() -> void:
	var wood := _paint(Color(0.6, 0.42, 0.26))
	for i in range(-6, 7):
		for side: float in [-13.0, 13.0]:
			_block(Vector3(0.16, 1.1, 0.16), Vector3(side, 0.5, i * 2.17), wood, false)
			if side < 0.0 or absi(i) > 3:
				_block(Vector3(0.16, 1.1, 0.16), Vector3(i * 2.17, 0.5, side), wood, false)
	for height: float in [0.45, 0.85]:
		for side: float in [-13.0, 13.0]:
			_block(Vector3(0.07, 0.12, 26.0), Vector3(side, height, 0.0), wood, false)
		_block(Vector3(26.0, 0.12, 0.07), Vector3(0.0, height, -13.0), wood, false)
		for side: float in [-1.0, 1.0]:
			_block(Vector3(4.4, 0.12, 0.07), Vector3(side * 10.8, height, 13.0), wood, false)


func _build_trees() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 7
	var bark := _paint(Color(0.4, 0.28, 0.18))
	var greens := [_paint(Color(0.2, 0.42, 0.2)), _paint(Color(0.28, 0.5, 0.22)), _paint(Color(0.16, 0.36, 0.24))]
	for i in 70:
		var spot := Vector3.FORWARD.rotated(Vector3.UP, random.randf() * TAU) * random.randf_range(25.0, 75.0)
		var size := random.randf_range(0.8, 1.7)
		_cone(0.22 * size, 0.28 * size, 1.6 * size, spot + Vector3.UP * 0.8 * size, bark)
		for level in 3:
			_cone(0.0, (1.7 - level * 0.4) * size, 1.8 * size,
				spot + Vector3.UP * (2.0 + level * 1.05) * size, greens[random.randi() % 3])


func _build_shop() -> void:
	var wall := _paint(Color(0.72, 0.5, 0.32))
	var roof := _paint(Color(0.68, 0.2, 0.16))
	var dark := _paint(Color(0.25, 0.17, 0.12))
	var gold := _paint(Color(1.0, 0.78, 0.2))
	var at := SHOP + Vector3(0.0, 0.0, 2.2)
	_block(Vector3(5.0, 2.6, 0.2), at + Vector3(0.0, 1.3, 1.4), wall)
	for side: float in [-2.4, 2.4]:
		_block(Vector3(0.2, 2.6, 2.8), at + Vector3(side, 1.3, 0.0), wall)
	_block(Vector3(4.6, 1.0, 0.5), at + Vector3(0.0, 0.5, -1.2), dark)
	_block(Vector3(4.8, 0.1, 0.8), at + Vector3(0.0, 1.05, -1.25), wall)
	_block(Vector3(5.8, 0.2, 4.0), at + Vector3(0.0, 2.75, -0.2), roof)
	_block(Vector3(2.6, 0.7, 0.12), at + Vector3(0.0, 3.25, -2.0), gold, false)
	var sign_text := Label3D.new()
	sign_text.text = tr("SHOP")
	sign_text.font_size = 96
	sign_text.pixel_size = 0.006
	sign_text.modulate = Color(0.25, 0.14, 0.06)
	sign_text.outline_size = 0
	sign_text.position = at + Vector3(0.0, 3.25, -2.08)
	sign_text.rotation.y = PI
	add_child(sign_text)


func _block(size: Vector3, at: Vector3, material: Material, solid := true) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if size.x > 50.0 or size.z > 50.0 \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(visual)
	if solid:
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		shape.shape = box
		body.position = at
		body.add_child(shape)
		add_child(body)


func _cone(top: float, bottom: float, height: float, at: Vector3, material: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	add_child(visual)


func _paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
