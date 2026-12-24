class_name ShopBuilding
extends Node3D
## The hut beside the plot with the shop computer. The open side faces the negative z axis.

const FONT := preload("res://fonts/lilita_one.woff2")
const BULB := Color(1.0, 0.87, 0.55)
## Height of the table top.
const COUNTER := 1.11

var computer := ShopComputer.new()


func _ready() -> void:
	var hut := Junk.model("hut")
	add_child(hut)
	computer.position = Vector3(0.0, COUNTER, -1.12)
	computer.rotation.y = PI
	add_child(computer)
	_build_sign()
	_build_lights()
	_fill_shelves()
	_build_yard()
	_solid(Vector3(6.3, 3.0, 0.4), Vector3(0.0, 1.5, 1.85))
	for side: float in [-3.0, 3.0]:
		_solid(Vector3(0.3, 3.0, 3.5), Vector3(side, 1.5, 0.25))
	_solid(Vector3(5.8, 1.1, 1.1), Vector3(0.0, 0.55, -1.1))
	_solid(Vector3(2.2, 1.0, 0.9), Vector3(0.0, COUNTER + 0.4, -1.0))


func _build_sign() -> void:
	var text := Label3D.new()
	text.text = tr("SHOP_NAME")
	text.font = FONT
	text.font_size = 120
	text.pixel_size = 0.0043
	text.modulate = Color(0.2, 0.1, 0.06)
	text.outline_size = 0
	text.position = Vector3(0.0, 3.36, -1.74)
	text.rotation.y = PI
	add_child(text)


func _build_lights() -> void:
	var bulbs := LowPoly.new()
	for i in 11:
		var x := -1.85 + i * 0.37
		bulbs.ball(0.04, Vector3(x, 3.79, -1.73), BULB)
		bulbs.ball(0.04, Vector3(x, 2.95, -1.73), BULB)
	for x: float in [-1.45, 1.45]:
		bulbs.ball(0.055, Vector3(x, 2.28, -1.4), BULB)
		# In front of the shades, so that the light also falls on the front of the counter.
		_light(Vector3(x, 2.1, -2.0), 1.6)
	_light(Vector3(0.0, 2.3, 0.5), 1.1)
	var glow := bulbs.bake(true)
	# Brighter than white paint in the sun.
	(glow.material_override as StandardMaterial3D).albedo_color = Color(2.2, 2.1, 1.8)
	add_child(glow)


func _light(at: Vector3, energy: float) -> void:
	var light := OmniLight3D.new()
	light.light_color = BULB
	light.light_energy = energy
	light.omni_range = 4.8
	light.position = at
	add_child(light)


func _fill_shelves() -> void:
	_ware("UP_PACK", Vector3(-2.3, 1.64, 1.4), Vector3(0.0, PI + 0.1, 0.0))
	_ware("UP_PACK", Vector3(-1.6, 1.64, 1.4), Vector3(0.0, PI - 0.25, 0.0))
	_ware("UP_LAMP", Vector3(1.4, 1.41, 1.4), Vector3(0.0, PI + 0.3, 0.0))
	_ware("UP_LAMP", Vector3(1.86, 1.41, 1.42), Vector3(0.0, PI - 0.15, 0.0))
	_ware("UP_LAMP", Vector3(2.32, 1.41, 1.4), Vector3(0.0, PI - 0.4, 0.0))
	_ware("UP_GRINDER", Vector3(-1.95, 2.22, 1.4), Vector3(0.0, PI / 2.0 + 0.15, 0.0))
	_ware("UP_MAGNET", Vector3(1.45, 2.32, 1.42), Vector3(0.0, PI + 0.15, 0.0))
	_ware("UP_MAGNET", Vector3(2.1, 2.32, 1.42), Vector3(0.0, PI - 0.2, 0.0))
	# These hang on nails in the wall.
	_ware("UP_CLAW", Vector3(-0.7, 1.95, 1.58), Vector3(PI / 2.0, 0.0, 0.1))
	_ware("UP_DETECTOR", Vector3(0.75, 2.0, 1.4), Vector3(0.0, PI / 2.0, 0.0))
	_ware("UP_VACUUM", Vector3(2.15, 0.42, -2.05), Vector3(0.0, PI, 0.0))
	_ware("UP_DRILL", Vector3(-4.7, 0.0, 0.0), Vector3(PI / 2.0, 0.0, 0.0))
	_solid(Vector3(0.7, 0.9, 0.5), Vector3(2.15, 0.45, -2.05))
	_solid(Vector3(0.9, 1.1, 0.9), Vector3(-4.7, 0.55, 0.0))


func _ware(key: String, at: Vector3, turn: Vector3) -> void:
	var visual := Wares.create(key)
	visual.position = at
	visual.rotation = turn
	add_child(visual)


## Things around the hut that were too good for the heap.
func _build_yard() -> void:
	for kind: Array in [
		["battery", Vector3(-1.6, COUNTER + 0.13, -1.1), 2.9],
		["circuit", Vector3(-2.2, COUNTER + 0.02, -1.25), 2.4],
		["cables_red", Vector3(1.75, COUNTER + 0.05, -1.15), 1.0],
		["boombox", Vector3(2.35, COUNTER + 0.2, -0.95), PI - 0.3],
		["barrel_blue", Vector3(3.75, 0.44, -1.0), 0.4],
		["barrel_rust", Vector3(3.95, 0.44, -0.2), 2.0],
		["barrel_rust", Vector3(-3.75, 0.44, 0.9), 1.0],
		["box_closed", Vector3(-3.8, 0.2, -0.9), PI + 0.3],
		["box_closed", Vector3(-3.9, 0.2, -0.2), PI - 0.2],
		["box_open", Vector3(-3.82, 0.62, -0.6), PI + 0.7],
		["bottle_crate", Vector3(3.72, 1.04, -0.98), 2.8],
	]:
		var visual := Junk.model(kind[0])
		visual.position = kind[1]
		visual.rotation.y = kind[2]
		add_child(visual)
	# Beside the keyboard in its real size.
	var drink := Junk.model("can_volt")
	drink.position = Vector3(0.5, COUNTER + 0.07, -1.42)
	drink.rotation.y = 2.7
	drink.scale = Vector3.ONE * 0.56
	add_child(drink)
	for side: float in [-3.85, 3.85]:
		_solid(Vector3(0.8, 0.9, 2.0), Vector3(side, 0.45, -0.2))
	# A way of old pallets from the heap to the counter.
	for i in 3:
		var pallet := Junk.model("pallet")
		pallet.position = Vector3(0.05 * (i % 2), -0.03, -2.45 - i * 0.92)
		pallet.rotation.y = 0.05 * (i - 1)
		add_child(pallet)


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.add_child(shape)
	add_child(body)
