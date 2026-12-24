class_name Surroundings
extends Node3D
## Everything above ground that is not diggable: the scrapyard, trees, shop and light.

const SHOP := Vector3(0.0, 0.0, 15.0)
const MACHINE_SPOT := Vector3(5.5, 1.2, 14.5)

var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _shape := LowPoly.new()
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_build_light()
	_random.seed = 7
	_build_ground()
	_build_fence()
	_build_yard()
	_build_trees()
	add_child(_shape.bake())
	_build_shop()


## Daylight fades on the way down, so that the lamp matters.
func set_depth(depth: float) -> void:
	var daylight := 1.0 - clampf((depth - 1.0) / 8.0, 0.0, 1.0)
	_sun.light_energy = 0.6 * daylight
	_environment.ambient_light_energy = lerpf(0.12, 0.36, daylight)
	_environment.fog_light_energy = lerpf(0.0, 1.0, daylight)
	# Metal reflects the sky, which would look wrong deep down.
	_environment.background_energy_multiplier = lerpf(0.25, 1.0, daylight)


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
	_environment.tonemap_white = 3.0
	_environment.fog_enabled = true
	_environment.fog_light_color = Color(0.75, 0.84, 0.9)
	_environment.fog_density = 0.004
	_environment.fog_sky_affect = 0.0
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)
	_sun.rotation = Vector3(-0.95, 2.45, 0.0)
	_sun.light_color = Color(1.0, 0.94, 0.82)
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sun.directional_shadow_split_1 = 0.22
	_sun.directional_shadow_max_distance = 38.0
	add_child(_sun)
	set_depth(0.0)


func _build_ground() -> void:
	var gravel := StandardMaterial3D.new()
	gravel.albedo_texture = preload("res://textures/gravel.jpg")
	gravel.albedo_color = Color(0.86, 0.82, 0.76)
	gravel.uv1_triplanar = true
	gravel.uv1_world_triplanar = true
	gravel.uv1_scale = Vector3.ONE * 0.28
	gravel.roughness = 1.0
	var inner := 11.6
	var outer := 90.0
	var width := outer - inner
	var middle := (outer + inner) / 2.0
	for side: float in [-1.0, 1.0]:
		_slab(Vector3(outer * 2.0, 4.0, width), Vector3(0.0, -2.05, side * middle), gravel)
		_slab(Vector3(width, 4.0, inner * 2.0), Vector3(side * middle, -2.05, 0.0), gravel)


## Corrugated metal around the heap, open towards the shop.
func _build_fence() -> void:
	var paints := [Color(0.42, 0.5, 0.53), Color(0.55, 0.36, 0.25), Color(0.36, 0.45, 0.42), Color(0.6, 0.58, 0.53), Color(0.48, 0.3, 0.22)]
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for i in 20:
			var along := -12.35 + i * 1.3
			# Side 2 faces the shop.
			if side == 2 and absf(along) < 8.5:
				continue
			var paint: Color = paints[_random.randi() % paints.size()]
			var height := _random.randf_range(1.7, 2.1)
			for rib in 6:
				_shape.box(Vector3(0.217, height, 0.05), turn * Vector3(along - 0.54 + rib * 0.217, height / 2.0, -13.0 - 0.04 * (rib % 2)),
					paint.darkened(0.12 * (rib % 2)), Vector3(0.0, side * PI / 2.0, 0.0))
			_shape.box(Vector3(0.1, 2.2, 0.1), turn * Vector3(along - 0.65, 1.1, -13.08), Color(0.25, 0.24, 0.24))
	for side: float in [-1.0, 1.0]:
		_solid(Vector3(0.3, 3.0, 26.0), Vector3(side * 13.05, 1.5, 0.0))
		_solid(Vector3(4.5, 3.0, 0.3), Vector3(side * 10.9, 1.5, 13.05))
	_solid(Vector3(26.0, 3.0, 0.3), Vector3(0.0, 1.5, -13.05))


func _build_yard() -> void:
	# Car wrecks in piles behind the fence.
	for spot: Vector2 in [Vector2(-17.0, -6.0), Vector2(-17.5, 1.5), Vector2(-17.0, 9.0), Vector2(17.5, -9.0), Vector2(17.0, -2.0),
			Vector2(-5.0, -17.5), Vector2(3.5, -17.0), Vector2(10.5, -18.0), Vector2(-14.0, 18.0)]:
		var pile := _random.randi_range(1, 3)
		for level in pile:
			_wreck(Vector3(spot.x, 0.1 + level * 1.18, spot.y), _random.randf() * TAU if level == 0 else _random.randf_range(-0.3, 0.3) + spot.x)
	# Shipping containers.
	_container(Vector3(17.5, 0.0, 6.5), 0.0, Color(0.2, 0.42, 0.62))
	_container(Vector3(17.7, 2.6, 6.3), 0.05, Color(0.75, 0.36, 0.16))
	_container(Vector3(12.0, 0.0, 21.5), 1.35, Color(0.3, 0.5, 0.32))
	# Stacks of tyres.
	for spot: Vector2 in [Vector2(-9.5, 16.0), Vector2(-10.4, 16.7), Vector2(9.6, 15.6), Vector2(-15.0, 5.5), Vector2(15.2, 2.6)]:
		for level in _random.randi_range(3, 6):
			_object("tyre", Vector3(spot.x + _random.randf_range(-0.06, 0.06), 0.07 + level * 0.23, spot.y + _random.randf_range(-0.06, 0.06)))
	# Sorted goods between the fence and the shop.
	for level in 5:
		_object("pallet", Vector3(7.6, 0.03 + level * 0.15, 16.6), 0.1 + level * 0.03)
	for spot: Vector2 in [Vector2(-6.6, 16.6), Vector2(-7.3, 16.2), Vector2(-6.9, 17.4), Vector2(8.6, 14.4)]:
		_object("barrel_blue" if _random.randf() < 0.5 else "barrel_rust", Vector3(spot.x, 0.45, spot.y), _random.randf() * TAU)
	var row := ["washer", "stove", "fridge", "washer", "stove"]
	for i in row.size():
		_object(row[i], Vector3(-9.0 + i * 0.85, 0.55 if row[i] == "fridge" else 0.4, 20.5), PI)
	_object("washer", Vector3(-8.5, 1.24, 20.5), PI + 0.2)
	_object("television", Vector3(-5.6, 1.1, 20.5), PI - 0.2)
	_object("cone", Vector3(4.6, 0.2, 14.0))
	_object("cone", Vector3(-4.4, 0.2, 14.2), 0.6)
	for i in 5:
		_object("wheel", Vector3(5.6 + i * 0.28, 0.33, 18.6), PI / 2.0, 1.45)
	_crane(Vector3(-16.5, 0.0, -16.0))


## One of the realistic models of the heap. They look to the shop side by default.
func _object(kind: String, at: Vector3, turn := 0.0, lean := 0.0) -> void:
	var visual := Junk.model(kind)
	visual.position = at
	visual.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, lean)
	add_child(visual)


func _wreck(at: Vector3, turn: float) -> void:
	var paint: Color = [Color(0.6, 0.2, 0.16), Color(0.25, 0.4, 0.55), Color(0.72, 0.68, 0.6), Color(0.35, 0.45, 0.33),
		Color(0.7, 0.52, 0.2), Color(0.45, 0.3, 0.22)][_random.randi() % 6]
	var rust := Color(0.42, 0.25, 0.16)
	var basis_turn := Basis(Vector3.UP, turn)
	var add := func(size: Vector3, offset: Vector3, color: Color) -> void:
		_shape.box(size, at + basis_turn * offset, color, Vector3(0.0, turn, 0.0))
	add.call(Vector3(1.7, 0.5, 3.9), Vector3(0.0, 0.42, 0.0), paint)
	add.call(Vector3(1.6, 0.08, 1.1), Vector3(0.0, 0.69, 1.3), paint.lerp(rust, 0.5))
	add.call(Vector3(1.45, 0.46, 1.8), Vector3(0.0, 0.88, -0.25), Color(0.1, 0.12, 0.14))
	add.call(Vector3(1.5, 0.07, 1.6), Vector3(0.0, 1.13, -0.25), paint.lerp(rust, 0.25))
	for side: float in [-1.0, 1.0]:
		for z: float in [-1.15, -0.25, 0.62]:
			add.call(Vector3(0.07, 0.5, 0.09), Vector3(side * 0.72, 0.88, z), paint)
		add.call(Vector3(0.03, 0.3, 1.0), Vector3(side * 0.86, 0.42, -0.2), paint.lerp(rust, 0.7))
		add.call(Vector3(0.36, 0.16, 0.05), Vector3(side * 0.55, 0.5, 1.96), Color(0.85, 0.85, 0.8))
		for z: float in [-1.2, 1.25]:
			if _random.randf() < 0.6:
				_shape.cylinder(0.32, 0.32, 0.22, at + basis_turn * Vector3(side * 0.78, 0.25, z), Color(0.12, 0.12, 0.13),
					Vector3(0.0, turn, PI / 2.0), 12)
	_solid(Vector3(2.0, 1.2, 2.0), at + Vector3.UP * 0.6)


func _container(at: Vector3, turn: float, paint: Color) -> void:
	var spin := Basis(Vector3.UP, turn)
	_shape.box(Vector3(2.4, 2.5, 6.0), at + Vector3.UP * 1.25, paint, Vector3(0.0, turn, 0.0))
	for side: float in [-1.22, 1.22]:
		for i in 14:
			_shape.box(Vector3(0.08, 2.2, 0.2), at + spin * Vector3(side, 1.25, -2.7 + i * 0.415), paint.darkened(0.15), Vector3(0.0, turn, 0.0))
	for end: float in [-3.02, 3.02]:
		for x: float in [-0.6, -0.2, 0.2, 0.6]:
			_shape.box(Vector3(0.05, 2.2, 0.05), at + spin * Vector3(x, 1.25, end), Color(0.7, 0.7, 0.7), Vector3(0.0, turn, 0.0))
	_solid(Vector3(3.0, 2.6, 6.0), at + Vector3.UP * 1.3)


## A yellow crane that holds a wreck above the heap with its magnet.
func _crane(at: Vector3) -> void:
	var yellow := Color(0.93, 0.66, 0.12)
	var steel := Color(0.3, 0.31, 0.34)
	for x: float in [-0.8, 0.8]:
		for z: float in [-0.8, 0.8]:
			_shape.box(Vector3(0.18, 11.0, 0.18), at + Vector3(x, 5.5, z), yellow)
	for i in 8:
		var height := 0.7 + i * 1.35
		for side: float in [-0.8, 0.8]:
			_shape.box(Vector3(1.6, 0.1, 0.1), at + Vector3(0.0, height, side), yellow)
			_shape.box(Vector3(0.1, 0.1, 1.6), at + Vector3(side, height, 0.0), yellow)
			_shape.box(Vector3(2.05, 0.08, 0.08), at + Vector3(0.0, height + 0.67, side), yellow, Vector3(0.0, 0.0, 0.7 if i % 2 == 0 else -0.7))
	_shape.box(Vector3(2.4, 1.9, 2.4), at + Vector3(0.0, 11.8, 0.0), yellow)
	_shape.box(Vector3(2.0, 0.9, 0.1), at + Vector3(0.9, 11.9, 0.9), Color(0.15, 0.2, 0.26), Vector3(0.0, PI / 4.0, 0.0))
	var aim := Vector3(1.0, 0.0, 1.0).normalized()
	for offset: float in [-0.35, 0.35]:
		_shape.box(Vector3(0.18, 0.18, 14.0), at + aim * 6.5 + Vector3(-offset, 12.9, offset), yellow, Vector3(0.0, PI / 4.0, 0.0))
	for i in 11:
		_shape.box(Vector3(1.0, 0.1, 0.1), at + aim * (0.6 + i * 1.2) + Vector3.UP * 12.9, yellow, Vector3(0.0, PI / 4.0, 0.0))
	_shape.box(Vector3(1.6, 1.2, 1.4), at - aim * 2.2 + Vector3.UP * 12.4, steel, Vector3(0.0, PI / 4.0, 0.0))
	var hook := at + aim * 12.6
	_shape.cylinder(0.05, 0.05, 4.4, hook + Vector3.UP * 10.7, steel, Vector3.ZERO, 6)
	_shape.cylinder(0.95, 0.8, 0.4, hook + Vector3.UP * 8.4, steel, Vector3.ZERO, 18)
	_wreck(hook + Vector3.UP * 7.0, 0.6)
	_solid(Vector3(2.0, 12.0, 2.0), at + Vector3.UP * 6.0)


func _build_trees() -> void:
	var bark := Color(0.4, 0.28, 0.18)
	var greens := [Color(0.24, 0.4, 0.22), Color(0.31, 0.46, 0.24), Color(0.2, 0.35, 0.25)]
	for i in 60:
		var spot := Vector3.FORWARD.rotated(Vector3.UP, _random.randf() * TAU) * _random.randf_range(38.0, 80.0)
		var size := _random.randf_range(0.9, 1.9)
		_shape.cylinder(0.28 * size, 0.22 * size, 1.6 * size, spot + Vector3.UP * 0.8 * size, bark, Vector3.ZERO, 7)
		for level in 3:
			_shape.cylinder((1.7 - level * 0.4) * size, 0.0, 1.8 * size,
				spot + Vector3.UP * (2.0 + level * 1.05) * size, greens[_random.randi() % 3], Vector3.ZERO, 8)


func _build_shop() -> void:
	var building := ShopBuilding.new()
	building.position = SHOP + Vector3(0.0, 0.0, 2.6)
	add_child(building)


func _slab(size: Vector3, at: Vector3, material: Material) -> void:
	var visual := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	visual.mesh = mesh
	visual.material_override = material
	visual.position = at
	visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(visual)
	_solid(size, at)


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.add_child(shape)
	add_child(body)
