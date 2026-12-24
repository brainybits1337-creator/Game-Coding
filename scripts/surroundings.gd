class_name Surroundings
extends Node3D
## Everything above ground that is not diggable: the scrapyard, trees, shop and light.

const SHOP := Vector3(0.0, 0.0, 15.0)
const MACHINE_SPOT := Vector3(5.5, 1.2, 14.5)
## The fence stands this far from the middle. Nobody gets further out than the border.
const FENCE := 13.0
const BORDER := 34.0
## Piles of wrecks: place, direction, and the cars from the lowest to the highest.
const PILES := [
	[Vector2(-16.6, -7.2), 0.06, ["van", "saloon_flat", "hatch_flat"]],
	[Vector2(-16.4, -1.2), PI - 0.1, ["saloon_flat", "hatch_flat", "van_flat", "saloon_flat", "hatch"]],
	[Vector2(-16.9, 5.4), 0.12, ["saloon", "hatch", "saloon_flat"]],
	[Vector2(-20.2, 2.0), 1.4, ["van", "saloon"]],
	[Vector2(16.8, -9.4), PI + 0.08, ["hatch_flat", "saloon_flat", "hatch_flat", "van_flat", "saloon_flat", "hatch_flat"]],
	[Vector2(16.6, -3.4), 0.1, ["van", "hatch"]],
	[Vector2(20.6, -6.0), 0.5, ["saloon", "van_flat", "saloon_flat"]],
	[Vector2(-8.4, -16.8), PI / 2.0 + 0.06, ["hatch", "saloon"]],
	[Vector2(-2.4, -16.4), PI / 2.0 - 0.05, ["van_flat", "saloon_flat", "van_flat", "hatch_flat", "van"]],
	[Vector2(3.8, -16.7), -PI / 2.0 + 0.08, ["saloon", "hatch_flat", "saloon"]],
	[Vector2(10.2, -16.6), PI / 2.0 + 0.1, ["van", "van_flat", "hatch_flat"]],
	[Vector2(6.6, -20.8), PI / 2.0 - 0.3, ["van", "hatch"]],
	[Vector2(-13.6, 18.4), 0.75, ["hatch"]],
	[Vector2(-17.4, 15.0), 0.3, ["van"]],
	[Vector2(17.6, 14.2), 2.5, ["saloon"]],
]
## How much higher the next car lies.
const HEIGHTS := {"hatch": 1.24, "saloon": 1.0, "van": 1.76, "hatch_flat": 0.45, "saloon_flat": 0.43, "van_flat": 0.56}
const CAR_PAINTS := [Color(0.56, 0.12, 0.09), Color(0.16, 0.29, 0.45), Color(0.7, 0.66, 0.55), Color(0.26, 0.36, 0.24), Color(0.68, 0.5, 0.13),
	Color(0.62, 0.63, 0.64), Color(0.38, 0.15, 0.13), Color(0.22, 0.4, 0.42), Color(0.78, 0.76, 0.7), Color(0.12, 0.13, 0.16)]
const FENCE_PAINTS := [Color(0.6, 0.63, 0.64), Color(0.42, 0.49, 0.52), Color(0.46, 0.25, 0.18), Color(0.34, 0.43, 0.37), Color(0.64, 0.6, 0.51), Color(0.56, 0.59, 0.6)]
## Where the trees are on their sheet, and how high and wide the pictures are in metres.
const SPRUCES := [Rect2(0.0, 0.0, 0.125, 0.5), Rect2(0.125, 0.0, 0.125, 0.5), Rect2(0.25, 0.0, 0.125, 0.5), Rect2(0.375, 0.0, 0.125, 0.5),
	Rect2(0.5, 0.0, 0.125, 0.5), Rect2(0.625, 0.0, 0.125, 0.5)]
const BIRCHES := [Rect2(0.75, 0.0, 0.125, 0.5), Rect2(0.875, 0.0, 0.125, 0.5)]
const OAKS := [Rect2(0.0, 0.5, 0.25, 0.5), Rect2(0.25, 0.5, 0.25, 0.5), Rect2(0.5, 0.5, 0.25, 0.5)]
const BUSH := Rect2(0.75, 0.5, 0.25, 0.5)

var shop := ShopBuilding.new()

var _sun := DirectionalLight3D.new()
var _environment := Environment.new()
var _paint := 0
var _random := RandomNumberGenerator.new()


func _ready() -> void:
	_build_light()
	_random.seed = 7
	_build_ground()
	_build_fence()
	_build_yard()
	_build_weeds()
	_build_trees()
	_build_shop()


func _process(delta: float) -> void:
	# The clouds move on, slowly.
	_environment.sky_rotation.y += delta * 0.0006


## Daylight fades on the way down, so that the lamp matters.
func set_depth(depth: float) -> void:
	var daylight := 1.0 - clampf((depth - 1.0) / 8.0, 0.0, 1.0)
	_sun.light_energy = 0.6 * daylight
	_environment.ambient_light_energy = lerpf(0.12, 0.36, daylight)
	_environment.fog_light_energy = lerpf(0.0, 1.0, daylight)
	# Metal reflects the sky, which would look wrong deep down.
	_environment.background_energy_multiplier = lerpf(0.25, 1.0, daylight)


func _build_light() -> void:
	var sky_look := ShaderMaterial.new()
	sky_look.shader = preload("res://shaders/sky.gdshader")
	sky_look.set_shader_parameter("clouds", preload("res://textures/yard/clouds.webp"))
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
	_environment.fog_density = 0.0032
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
	var ground := ShaderMaterial.new()
	ground.shader = preload("res://shaders/yard_ground.gdshader")
	for picture: String in ["gravel", "earth", "lawn"]:
		ground.set_shader_parameter(picture, load("res://textures/yard/%s.webp" % picture))
		ground.set_shader_parameter(picture + "_bumps", load("res://textures/yard/%s_normal.webp" % picture))
	ground.set_shader_parameter("noise", preload("res://textures/yard/noise.webp"))
	var inner := 11.6
	var outer := 90.0
	var width := outer - inner
	var middle := (outer + inner) / 2.0
	for side: float in [-1.0, 1.0]:
		_slab(Vector3(outer * 2.0, 4.0, width), Vector3(0.0, -2.05, side * middle), ground)
		_slab(Vector3(width, 4.0, inner * 2.0), Vector3(side * middle, -2.05, 0.0), ground)
		_solid(Vector3(BORDER * 2.0, 8.0, 1.0), Vector3(0.0, 4.0, side * BORDER))
		_solid(Vector3(1.0, 8.0, BORDER * 2.0), Vector3(side * BORDER, 4.0, 0.0))


## Corrugated metal around the heap, open towards the shop.
func _build_fence() -> void:
	var kinds := ["fence_a", "fence_b", "fence_c", "fence_frame"]
	var places := {}
	for kind: String in kinds:
		places[kind] = [[] as Array[Transform3D], PackedColorArray(), PackedColorArray()]
	for side in 4:
		var turn := Basis(Vector3.UP, side * PI / 2.0)
		for i in 20:
			var along := -12.35 + i * 1.3
			# Side 2 faces the shop.
			if side == 2 and absf(along) < 8.5:
				continue
			var at := turn * Vector3(along, -0.06, -FENCE)
			var kind: String = kinds[_random.randi() % 3]
			var flip := -1.0 if _random.randf() < 0.5 else 1.0
			var look := turn * Basis(Vector3.FORWARD, _random.randfn(0.0, 0.012)).scaled(Vector3(flip, _random.randf_range(0.9, 1.05), 1.0))
			var light := _random.randf_range(0.85, 1.05)
			for part: Array in [[kind, look, FENCE_PAINTS[_random.randi() % FENCE_PAINTS.size()] * light], ["fence_frame", turn, Color.WHITE]]:
				places[part[0]][0].append(Transform3D(part[1], at))
				places[part[0]][1].append(Color(part[2], 1.0))
				places[part[0]][2].append(Color(_random.randf(), _random.randf(), _random.randf(), _random.randf_range(0.0, 0.3)))
	var metal := Yard.metal(Color.WHITE)
	for kind: String in kinds:
		add_child(Yard.crowd(Yard.mesh(kind), metal, places[kind][0], places[kind][1], places[kind][2]))
	for side: float in [-1.0, 1.0]:
		_solid(Vector3(0.3, 3.0, 26.0), Vector3(side * 13.05, 1.5, 0.0))
		_solid(Vector3(4.5, 3.0, 0.3), Vector3(side * 10.9, 1.5, 13.05))
	_solid(Vector3(26.0, 3.0, 0.3), Vector3(0.0, 1.5, -13.05))


func _build_yard() -> void:
	for pile: Array in PILES:
		_pile(pile[0], pile[1], pile[2])
	_container("container_a", Vector3(17.4, -0.05, 5.6), 0.0, Color(0.13, 0.29, 0.46))
	_container("container_b", Vector3(17.6, 2.56, 5.4), PI + 0.05, Color(0.66, 0.3, 0.1))
	_container("container_c", Vector3(12.2, -0.05, 21.6), 1.35 + PI, Color(0.2, 0.37, 0.24))
	# Stacks of tyres.
	for spot: Vector2 in [Vector2(-9.5, 16.0), Vector2(-10.4, 16.7), Vector2(9.6, 15.6), Vector2(-15.0, 10.4), Vector2(14.8, 10.2)]:
		for level in _random.randi_range(3, 6):
			_object("tyre", Vector3(spot.x + _random.randf_range(-0.06, 0.06), 0.07 + level * 0.23, spot.y + _random.randf_range(-0.06, 0.06)))
	# Sorted goods between the fence and the shop.
	for level in 5:
		_object("pallet", Vector3(7.6, 0.03 + level * 0.15, 16.6), 0.1 + level * 0.03)
	for spot: Vector2 in [Vector2(-6.6, 16.6), Vector2(-7.3, 16.2), Vector2(-6.9, 17.4), Vector2(8.6, 14.4)]:
		_object("barrel_blue" if _random.randf() < 0.5 else "barrel_rust", Vector3(spot.x, 0.45, spot.y), _random.randf() * TAU)
	var row := ["washer", "stove", "fridge", "washer", "stove"]
	var turns := [PI + 0.1, 0.25, -0.15, PI - 0.2, 0.05]
	for i in row.size():
		_object(row[i], Vector3(-9.2 + i * 0.95, 0.55 if row[i] == "fridge" else 0.4, 20.5), turns[i])
	_object("washer", Vector3(-8.65, 1.24, 20.5), 0.3)
	_object("television", Vector3(-5.4, 1.1, 20.5), PI - 0.2)
	_object("cone", Vector3(7.0, 0.2, 13.2))
	_object("cone", Vector3(-5.9, 0.2, 14.0), 0.6)
	for i in 5:
		_object("wheel", Vector3(5.6 + i * 0.28, 0.33, 18.6), PI / 2.0, 1.45)
	var crane := Crane.new()
	crane.position = Vector3(-16.5, -0.05, -16.0)
	add_child(crane)
	_solid(Vector3(2.0, 12.0, 2.0), crane.position + Vector3.UP * 6.0)
	_solid(Vector3(4.2, 1.6, 4.2), crane.position + Vector3.UP * 0.8, PI / 4.0)


## One of the realistic models of the heap. They look to the shop side by default.
func _object(kind: String, at: Vector3, turn := 0.0, lean := 0.0) -> void:
	var visual := Junk.model(kind)
	visual.position = at
	visual.basis = Basis(Vector3.UP, turn) * Basis(Vector3.RIGHT, lean)
	add_child(visual)


## Cars on top of each other. The upper ones never lie quite straight.
func _pile(spot: Vector2, turn: float, cars: Array) -> void:
	var height := -0.05
	for i in cars.size():
		var kind: String = cars[i]
		var shift := Vector3(_random.randf(), _random.randf(), _random.randf()) * 7.0
		# Every paint comes up once before one repeats.
		_paint = (_paint + 3) % CAR_PAINTS.size()
		var visual := Yard.thing(kind, Yard.metal(CAR_PAINTS[_paint], _random.randf_range(-0.04, 0.12), shift))
		visual.position = Vector3(spot.x, height, spot.y)
		var facing := turn + (PI if _random.randf() < 0.5 else 0.0)
		if i > 0:
			visual.position += Vector3(_random.randf_range(-0.16, 0.16), -0.16 if kind in ["hatch", "saloon", "van"] else -0.05, _random.randf_range(-0.16, 0.16))
			facing += _random.randfn(0.0, 0.07)
		visual.basis = Basis.from_euler(Vector3(_random.randfn(0.0, 0.015), facing, _random.randfn(0.0, 0.015)))
		add_child(visual)
		height = visual.position.y + HEIGHTS[kind]
	_solid(Vector3(1.9, height, 4.5), Vector3(spot.x, height / 2.0, spot.y), turn)


func _container(kind: String, at: Vector3, turn: float, paint: Color) -> void:
	var visual := Yard.thing(kind, Yard.metal(paint, _random.randf_range(0.02, 0.1), Vector3(_random.randf(), 0.0, _random.randf()) * 5.0))
	visual.add_child(Yard.signs(kind))
	visual.position = at
	visual.rotation.y = turn
	add_child(visual)
	_solid(Vector3(2.5, 2.6, 6.1), at + Vector3.UP * 1.3, turn)


## Grass and weeds grow where nobody walks: at the fence, below the wrecks and on the meadow.
func _build_weeds() -> void:
	var places: Array[Transform3D] = []
	var colours := PackedColorArray()
	var kinds := PackedColorArray()
	var sow := func(spot: Vector2, size: float) -> void:
		var turn := Basis(Vector3.UP, _random.randf() * TAU).scaled(Vector3(size, size * _random.randf_range(0.8, 1.2), size))
		places.append(Transform3D(turn, Vector3(spot.x, -0.07, spot.y)))
		var light := _random.randf_range(0.8, 1.15)
		colours.append(Color(light * _random.randf_range(0.92, 1.12), light, light * 0.94))
		# Plain grass is the most common, flowers are rare.
		var dice := _random.randf()
		kinds.append(Color(0.05 if dice < 0.5 else (0.3 if dice < 0.76 else (0.55 if dice < 0.9 else 0.8)), 0.0, 0.0))
	for i in 330:
		var side := Basis(Vector3.UP, (_random.randi() % 4) * PI / 2.0)
		var at := side * Vector3(_random.randf_range(-13.0, 13.0), 0.0, -FENCE - (0.25 + 0.5 * absf(_random.randfn()) if _random.randf() < 0.72 else -0.12))
		if at.z < 12.0 or absf(at.x) > 8.6:
			sow.call(Vector2(at.x, at.z), _random.randf_range(0.35, 0.95))
	for pile: Array in PILES:
		for i in 14:
			var away := Vector2(_random.randf_range(0.8, 1.3) * (1.0 if _random.randf() < 0.5 else -1.0), _random.randf_range(-2.3, 2.3)).rotated(-pile[1])
			sow.call(pile[0] + away, _random.randf_range(0.35, 0.9))
	for i in 700:
		var way := Vector2.from_angle(_random.randf() * TAU)
		sow.call(way * lerpf(27.0, 46.0, _random.randf() ** 1.5), _random.randf_range(0.6, 1.3))
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/weeds.gdshader")
	look.set_shader_parameter("leaves", preload("res://textures/yard/weeds.webp"))
	var weeds := Yard.crowd(_crossed_cards(), look, places, colours, kinds)
	weeds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(weeds)


## Two pictures that stand across each other, one metre high.
func _crossed_cards() -> Mesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn: float in [0.0, PI / 2.0]:
		var basis_turn := Basis(Vector3.UP, turn)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			tool.set_uv(Vector2(corner.x, 1.0 - corner.y))
			tool.set_normal(basis_turn * Vector3.BACK)
			tool.add_vertex(basis_turn * Vector3(corner.x - 0.5, corner.y, 0.0))
	return tool.commit()


## A forest all around. The far trees are drawn first, because their edges are soft.
func _build_trees() -> void:
	var trees := []
	for i in 300:
		var far := lerpf(43.0, 86.0, _random.randf() ** 0.8)
		var way := Vector2.from_angle(_random.randf() * TAU)
		var dice := _random.randf()
		var picture: Rect2 = SPRUCES[_random.randi() % SPRUCES.size()]
		var size := Vector2(7.0, 14.0) * _random.randf_range(0.8, 1.35)
		if dice > 0.62:
			picture = OAKS[_random.randi() % OAKS.size()]
			size = Vector2(12.0, 12.0) * _random.randf_range(0.8, 1.2)
		if dice > 0.88:
			picture = BIRCHES[_random.randi() % BIRCHES.size()]
			size = Vector2(7.0, 14.0) * _random.randf_range(0.7, 1.0)
		trees.append([far, way * far, picture, size])
	for i in 90:
		var far := _random.randf_range(39.0, 48.0)
		trees.append([far, Vector2.from_angle(_random.randf() * TAU) * far, BUSH, Vector2(6.0, 6.0) * _random.randf_range(0.5, 1.1)])
	trees.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var places: Array[Transform3D] = []
	var colours := PackedColorArray()
	var pictures := PackedColorArray()
	for tree: Array in trees:
		places.append(Transform3D(Basis.from_scale(Vector3(tree[3].x, tree[3].y, 1.0)), Vector3(tree[1].x, -0.1, tree[1].y)))
		var light := _random.randf_range(0.82, 1.1)
		colours.append(Color(light * _random.randf_range(0.94, 1.1), light, light * _random.randf_range(0.88, 1.04)))
		var picture: Rect2 = tree[2]
		pictures.append(Color(picture.position.x, picture.position.y, picture.size.x * (-1.0 if _random.randf() < 0.5 else 1.0), picture.size.y))
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/trees.gdshader")
	look.set_shader_parameter("leaves", preload("res://textures/yard/trees.webp"))
	look.set_shader_parameter("bumps", preload("res://textures/yard/trees_normal.webp"))
	var card := QuadMesh.new()
	card.center_offset = Vector3(0.0, 0.5, 0.0)
	var forest := Yard.crowd(card, look, places, colours, pictures)
	forest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(forest)


func _build_shop() -> void:
	shop.position = SHOP + Vector3(0.0, 0.0, 2.6)
	add_child(shop)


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


func _solid(size: Vector3, at: Vector3, turn := 0.0) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.rotation.y = turn
	body.add_child(shape)
	add_child(body)
