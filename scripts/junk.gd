class_name Junk
## The things the heap is made of. Every slot of the heap holds its own objects with a fixed
## place, so that exactly what you see is what comes loose when you dig there.

## Which things lie in which layer, and how common they are. "small" stands for a few small things.
const LAYERS := [
	{"small": 34, "bag_black": 9, "bag_blue": 6, "box_closed": 7, "box_open": 6, "pizza_box": 4, "newspapers": 4,
		"cushion": 4, "suitcase": 2, "crate": 4, "plank": 5, "plank_broken": 5, "pallet": 2, "toilet": 1.5, "cone": 2, "tyre": 2},
	{"small": 24, "sheet_rust": 11, "sheet_zinc": 7, "pipe": 9, "barrel_rust": 5, "barrel_blue": 4, "gear": 7, "tyre": 8,
		"exhaust": 5, "beam": 4, "plank_broken": 5, "crate": 2, "radiator": 2},
	{"small": 16, "car_door": 7, "hood": 6, "radiator": 9, "washer": 5, "fridge": 4, "stove": 5, "aircon": 6,
		"tyre": 6, "beam": 8, "exhaust": 8, "sheet_zinc": 7, "pipe": 5, "gear": 5},
	{"small": 14, "television": 8, "microwave": 9, "circuit": 16, "speaker": 9, "keyboard": 12, "server": 7,
		"cables_black": 12, "cables_red": 10},
]
const SMALL := [
	["can_soup", "can_peas", "can_cola", "can_lemonade", "can_volt", "juice", "milk", "cereal", "detergent",
		"bottle_green", "bottle_brown", "bottle_pet", "chips", "sardines", "cookies"],
	["oil_can", "paint_bucket", "can_soup", "can_peas", "sardines", "cookies", "bottle_brown"],
	["oil_can", "paint_bucket", "can_cola", "can_volt", "gear"],
	["circuit", "keyboard", "can_volt", "cables_black", "cables_red", "circuit"],
]
## Things that do not lie flat but point in any direction.
const TUMBLED := ["bag_black", "bag_blue", "can_soup", "can_peas", "can_cola", "can_lemonade", "can_volt", "juice", "milk",
	"bottle_green", "bottle_brown", "bottle_pet", "detergent", "gear", "cone", "cereal", "chips", "oil_can", "paint_bucket"]
## Kilos of everything that is not about 2 kg.
const KILOS := {
	"small": 0.6, "bag_black": 2.5, "bag_blue": 2.5, "pallet": 4.0, "toilet": 5.0, "tyre": 3.0, "suitcase": 3.0, "newspapers": 3.0,
	"box_open": 1.0, "pizza_box": 0.5, "cushion": 1.5, "crate": 1.5, "cone": 1.5,
	"barrel_rust": 4.0, "barrel_blue": 4.0, "gear": 2.5, "beam": 3.5, "car_door": 3.5, "hood": 3.0, "washer": 5.0,
	"fridge": 6.0, "stove": 5.0, "aircon": 3.5, "television": 4.0, "microwave": 3.0, "server": 4.0, "speaker": 3.0,
	"circuit": 0.8, "keyboard": 1.0, "cables_black": 1.0, "cables_red": 1.0,
}

## What is closer to the eyes than the first number is invisible, from the second one on everything is there.
const CLEAR_ON_FOOT := Vector2(0.3, 0.75)
const CLEAR_IN_CAB := Vector2(0.9, 1.4)

class Item:
	var kind: String
	var layer: int
	var kilos: float
	var transform: Transform3D
	var color: Color


static var _meshes := {}
static var _material: StandardMaterial3D
static var _slots := {}
static var _random := RandomNumberGenerator.new()


static func mesh(kind: String) -> Mesh:
	if _meshes.is_empty():
		var scene: Node = preload("res://models/junk.glb").instantiate()
		for part: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(part.name)] = part.mesh
		scene.free()
	return _meshes[kind]


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = create_material()
		_material.vertex_color_use_as_albedo = true
		_material.vertex_color_is_srgb = true
		_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
		keep_clear(CLEAR_ON_FOOT)
	return _material


## What sticks out of the heap right in front of the eyes must not block the view.
static func keep_clear(distances: Vector2) -> void:
	material().distance_fade_min_distance = distances.x
	material().distance_fade_max_distance = distances.y


static func create_material() -> StandardMaterial3D:
	var look := StandardMaterial3D.new()
	look.albedo_texture = preload("res://textures/objects.webp")
	look.normal_enabled = true
	look.normal_texture = preload("res://textures/objects_normal.webp")
	look.roughness_texture = preload("res://textures/objects_surface.webp")
	look.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	look.metallic = 0.8
	look.metallic_texture = look.roughness_texture
	look.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return look


static func model(kind: String) -> MeshInstance3D:
	var visual := MeshInstance3D.new()
	visual.mesh = mesh(kind)
	visual.material_override = create_material()
	return visual


## Everything that belongs to one point of the heap.
static func slot(cell: Vector3i, point: Vector3, layer: int) -> Array:
	if not _slots.has(cell):
		_slots[cell] = _fill_slot(cell, point, layer)
	return _slots[cell]


static func _fill_slot(cell: Vector3i, point: Vector3, layer: int) -> Array:
	_random.seed = hash(cell)
	var items := []
	var kind := _pick(LAYERS[layer])
	if kind != "small":
		items.append(_create(kind, layer, point, 0.16))
	# Small things fill the gaps between the large ones.
	for i in _random.randi_range(2, 3) if kind == "small" else _random.randi_range(0, 2):
		var small: String = SMALL[layer][_random.randi() % SMALL[layer].size()]
		items.append(_create(small, layer, point, 0.27))
	return items


static func _create(kind: String, layer: int, point: Vector3, spread: float) -> Item:
	var item := Item.new()
	item.kind = kind
	item.layer = layer
	item.kilos = KILOS.get(kind, KILOS.small if kind in SMALL[0] else 2.0)
	var turn := Basis(Vector3.UP, _random.randf() * TAU)
	if kind in TUMBLED:
		turn = Basis.from_euler(Vector3(_random.randf(), _random.randf(), _random.randf()) * TAU)
	else:
		turn = Basis.from_euler(Vector3(_random.randfn(0.0, 0.3), 0.0, _random.randfn(0.0, 0.3))) * turn
	var place := point + Vector3(_random.randf_range(-spread, spread), _random.randf_range(-0.05, 0.14), _random.randf_range(-spread, spread))
	item.transform = Transform3D(turn.scaled(Vector3.ONE * _random.randf_range(0.9, 1.12)), place)
	var light := _random.randf_range(0.72, 1.0)
	item.color = Color(light, light * _random.randf_range(0.94, 1.0), light * _random.randf_range(0.88, 1.0))
	return item


static func _pick(chances: Dictionary) -> String:
	var sum := 0.0
	for key: String in chances:
		sum += chances[key]
	var dice := _random.randf() * sum
	for key: String in chances:
		dice -= chances[key]
		if dice <= 0.0:
			return key
	return "small"
