class_name ShopBuilding
extends Node3D
## The shop beside the plot. The open side faces the negative z axis.

const FONT := preload("res://fonts/lilita_one.woff2")
const PLANK := Color(0.66, 0.46, 0.28)
const BEAM := Color(0.36, 0.23, 0.14)
const TILE := Color(0.7, 0.24, 0.17)
const CREAM := Color(0.97, 0.9, 0.76)
const GOLD := Color(1.0, 0.78, 0.22)
const STONE := Color(0.5, 0.49, 0.47)
const BULB := Color(1.0, 0.87, 0.55)

var _random := RandomNumberGenerator.new()
var _shape := LowPoly.new()
var _glow := LowPoly.new()
var _keeper := Node3D.new()
var _head := Node3D.new()
var _time := 0.0


func _ready() -> void:
	_random.seed = 5
	_build_walls()
	_build_roof()
	_build_awning()
	_build_counter()
	_build_sign()
	_build_yard()
	add_child(_shape.bake())
	add_child(_glow.bake(true))
	_fill_shelves()
	_build_keeper()
	_build_lights()


func _process(delta: float) -> void:
	_time += delta
	_keeper.position.y = 0.02 * sin(_time * 2.2)
	var camera := get_viewport().get_camera_3d()
	var turn := 0.35 * sin(_time * 0.5)
	if camera:
		var guest := to_local(camera.global_position) - _keeper.position
		if guest.length() < 9.0:
			turn = clampf(atan2(-guest.x, -guest.z), -0.9, 0.9)
	_head.rotation.y = lerp_angle(_head.rotation.y, turn, 1.0 - exp(-5.0 * delta))


func _build_walls() -> void:
	_shape.box(Vector3(6.4, 0.14, 4.0), Vector3(0.0, 0.07, 0.1), STONE)
	for i in 13:
		_shape.box(Vector3(0.45, 2.7, 0.12), Vector3(-2.76 + i * 0.46, 1.45, 1.8), _shade(PLANK))
	for side: float in [-1.0, 1.0]:
		for i in 7:
			_shape.box(Vector3(0.12, 2.7, 0.45), Vector3(side * 2.94, 1.45, -1.04 + i * 0.46), _shade(PLANK))
		for z: float in [-1.35, 1.85]:
			_shape.box(Vector3(0.24, 2.9, 0.24), Vector3(side * 2.98, 1.45, z), BEAM)
		_shape.box(Vector3(0.2, 0.2, 3.4), Vector3(side * 2.98, 2.85, 0.25), BEAM)
	for z: float in [-1.35, 1.85]:
		_shape.box(Vector3(6.2, 0.22, 0.24), Vector3(0.0, 2.88, z), BEAM)
	_solid(Vector3(6.2, 3.0, 0.3), Vector3(0.0, 1.5, 1.8))
	for side: float in [-2.95, 2.95]:
		_solid(Vector3(0.3, 3.0, 3.4), Vector3(side, 1.5, 0.25))


func _build_roof() -> void:
	var tilt := 0.6
	for side: float in [-1.0, 1.0]:
		_shape.prism(Vector3(3.5, 1.2, 0.12), Vector3(side * 2.9, 3.55, 0.25), PLANK.darkened(0.1), Vector3(0.0, PI / 2.0, 0.0))
		for row in 6:
			var along := 0.22 + row * 0.42
			var at := Vector3(0.0, 4.32 - along * sin(tilt) + 0.03 * row, 0.25 + side * along * cos(tilt))
			for i in 9:
				var shift := 0.18 if row % 2 == 0 else -0.18
				_shape.box(Vector3(0.74, 0.08, 0.5), at + Vector3(-2.96 + i * 0.74 + shift, 0.0, 0.0),
					_shade(TILE), Vector3(side * tilt * 0.86, 0.0, 0.0))
	_shape.box(Vector3(7.1, 0.16, 0.26), Vector3(0.0, 4.4, 0.25), TILE.darkened(0.3))
	_shape.box(Vector3(0.55, 1.5, 0.55), Vector3(1.9, 4.35, 1.1), STONE.darkened(0.15))
	_shape.box(Vector3(0.7, 0.14, 0.7), Vector3(1.9, 5.12, 1.1), STONE)


func _build_awning() -> void:
	for i in 11:
		var color := TILE.lightened(0.05) if i % 2 == 0 else CREAM
		var x := -2.9 + i * 0.58
		_shape.box(Vector3(0.58, 0.06, 1.25), Vector3(x, 2.5, -1.98), color, Vector3(-0.32, 0.0, 0.0))
		_shape.box(Vector3(0.58, 0.24, 0.05), Vector3(x, 2.2, -2.57), color)
		_shape.cylinder(0.29, 0.29, 0.05, Vector3(x, 2.09, -2.57), color, Vector3(PI / 2.0, 0.0, 0.0), 14)
	for side: float in [-2.95, 2.95]:
		_shape.cylinder(0.06, 0.06, 2.3, Vector3(side, 1.15, -2.5), BEAM)


func _build_counter() -> void:
	for i in 11:
		_shape.box(Vector3(0.49, 0.92, 0.1), Vector3(-2.45 + i * 0.49, 0.56, -1.4), _shade(PLANK.darkened(0.18)))
	_shape.box(Vector3(5.7, 0.1, 0.85), Vector3(0.0, 1.06, -1.2), PLANK.lightened(0.18))
	_shape.box(Vector3(5.6, 0.08, 0.06), Vector3(0.0, 0.2, -1.47), BEAM)
	_solid(Vector3(5.7, 1.1, 0.8), Vector3(0.0, 0.55, -1.2))
	# Cash register, scales and a small heap of gold.
	_shape.box(Vector3(0.5, 0.26, 0.42), Vector3(1.05, 1.24, -1.15), TILE)
	_shape.box(Vector3(0.44, 0.24, 0.16), Vector3(1.05, 1.47, -1.05), TILE.darkened(0.2))
	_glow.box(Vector3(0.32, 0.12, 0.02), Vector3(1.05, 1.49, -1.14), Color(0.55, 1.0, 0.6))
	_shape.cylinder(0.12, 0.09, 0.08, Vector3(-1.05, 1.15, -1.2), BEAM)
	_shape.cylinder(0.02, 0.02, 0.42, Vector3(-1.05, 1.36, -1.2), GOLD)
	_shape.box(Vector3(0.6, 0.03, 0.03), Vector3(-1.05, 1.56, -1.2), GOLD, Vector3(0.0, 0.0, 0.1))
	for side: float in [-0.29, 0.29]:
		_shape.cylinder(0.06, 0.13, 0.05, Vector3(-1.05 + side, 1.36 + side * 0.1, -1.2), GOLD)
	for i in 14:
		_shape.ball(0.06, Vector3(-1.95 + _random.randf_range(-0.2, 0.2), 1.14 + 0.05 * (i % 3), -1.2 + _random.randf_range(-0.14, 0.14)),
			GOLD, Vector3(1.2, 0.8, 1.0))


func _build_sign() -> void:
	_shape.box(Vector3(3.9, 0.95, 0.14), Vector3(0.0, 3.35, -1.72), BEAM)
	_shape.box(Vector3(3.66, 0.72, 0.06), Vector3(0.0, 3.35, -1.8), Color(0.93, 0.66, 0.16))
	for side: float in [-1.5, 1.5]:
		_shape.box(Vector3(0.12, 0.8, 0.12), Vector3(side, 3.1, -1.55), BEAM)
	for i in 11:
		var x := -1.85 + i * 0.37
		_glow.ball(0.055, Vector3(x, 3.79, -1.81), BULB)
		_glow.ball(0.055, Vector3(x, 2.91, -1.81), BULB)
	var text := Label3D.new()
	text.text = tr("SHOP_NAME")
	text.font = FONT
	text.font_size = 120
	text.pixel_size = 0.0045
	text.modulate = Color(0.33, 0.17, 0.08)
	text.outline_size = 0
	text.position = Vector3(0.0, 3.34, -1.84)
	text.rotation.y = PI
	add_child(text)


func _build_yard() -> void:
	for spot: Vector3 in [Vector3(-3.75, 0.0, -0.9), Vector3(-3.7, 0.0, 0.0), Vector3(3.7, 0.0, 0.9)]:
		_shape.cylinder(0.33, 0.38, 0.45, spot + Vector3.UP * 0.225, PLANK.darkened(0.15))
		_shape.cylinder(0.38, 0.33, 0.45, spot + Vector3.UP * 0.675, PLANK.darkened(0.15))
		for height: float in [0.2, 0.7]:
			_shape.cylinder(0.385, 0.385, 0.07, spot + Vector3.UP * height, Color(0.35, 0.36, 0.4))
		_solid(Vector3(0.7, 0.9, 0.7), spot + Vector3.UP * 0.45)
	_crate(Vector3(-4.7, 0.35, -0.6), 0.7, 0.25)
	_crate(Vector3(-4.6, 0.95, -0.55), 0.5, -0.3)
	_glow.ball(0.09, Vector3(-3.75, 1.13, -0.9), BULB)
	_shape.cylinder(0.12, 0.12, 0.05, Vector3(-3.75, 0.93, -0.9), BEAM)
	_shape.cylinder(0.12, 0.03, 0.09, Vector3(-3.75, 1.28, -0.9), BEAM)
	# Stepping stones from the heap to the counter.
	for i in 5:
		_shape.cylinder(0.42, 0.38, 0.06, Vector3(0.25 * (1 if i % 2 == 0 else -1), 0.0, -2.3 - i * 0.62),
			_shade(STONE), Vector3(0.0, i * 0.7, 0.0), 8)


func _crate(at: Vector3, size: float, turn: float) -> void:
	_shape.box(Vector3.ONE * size, at, PLANK, Vector3(0.0, turn, 0.0))
	for height: float in [-0.42, 0.42]:
		_shape.box(Vector3(size * 1.05, size * 0.14, size * 1.05), at + Vector3.UP * size * height, BEAM, Vector3(0.0, turn, 0.0))
	_solid(Vector3.ONE * size, at)


func _fill_shelves() -> void:
	var shelf := LowPoly.new()
	for height: float in [1.25, 2.05]:
		for side: float in [-1.85, 1.85]:
			shelf.box(Vector3(1.8, 0.07, 0.5), Vector3(side, height, 1.45), BEAM.lightened(0.15))
	add_child(shelf.bake())
	_ware("UP_PACK", Vector3(-2.3, 1.67, 1.4), 0.55, PI)
	_ware("UP_PACK", Vector3(-1.5, 1.67, 1.4), 0.55, PI + 0.3)
	_ware("UP_LAMP", Vector3(1.45, 1.45, 1.4), 0.42, PI - 0.3)
	_ware("UP_LAMP", Vector3(2.2, 1.45, 1.4), 0.42, PI + 0.2)
	_ware("UP_HAMMER", Vector3(-1.9, 2.5, 1.5), 0.6, PI)
	_ware("UP_DRILL", Vector3(1.9, 2.4, 1.35), 0.42, 0.7)
	_ware("UP_SHOVEL", Vector3(-0.55, 2.15, 1.65), 0.95, PI)
	_ware("UP_DETECTOR", Vector3(0.6, 2.05, 1.45), 0.8, 0.9)


func _ware(key: String, at: Vector3, size: float, turn: float) -> void:
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = turn
	holder.scale = Vector3.ONE * size
	holder.add_child(Wares.create(key))
	add_child(holder)


func _build_keeper() -> void:
	var skin := Color(0.93, 0.7, 0.53)
	var denim := Color(0.2, 0.34, 0.55)
	var shirt := Color(0.85, 0.32, 0.22)
	var hair := Color(0.9, 0.88, 0.84)
	var body := LowPoly.new()
	body.cylinder(0.36, 0.33, 0.75, Vector3(0.0, 0.55, 0.0), denim)
	body.cylinder(0.34, 0.26, 0.55, Vector3(0.0, 1.15, 0.0), shirt)
	body.box(Vector3(0.36, 0.36, 0.06), Vector3(0.0, 1.05, -0.3), denim)
	for side: float in [-1.0, 1.0]:
		body.box(Vector3(0.07, 0.5, 0.05), Vector3(side * 0.15, 1.24, -0.25), denim, Vector3(0.25, 0.0, 0.0))
		body.ball(0.03, Vector3(side * 0.15, 1.16, -0.33), GOLD)
		body.cylinder(0.09, 0.1, 0.42, Vector3(side * 0.37, 1.2, -0.06), shirt, Vector3(0.35, 0.0, side * 0.3))
		body.cylinder(0.075, 0.075, 0.36, Vector3(side * 0.4, 1.06, -0.32), skin, Vector3(1.25, 0.0, side * -0.15))
		body.ball(0.095, Vector3(side * 0.37, 1.13, -0.5), skin)
	_keeper.add_child(body.bake())
	var face := LowPoly.new()
	face.ball(0.25, Vector3(0.0, 0.18, 0.0), skin, Vector3(1.0, 1.08, 0.98))
	face.ball(0.06, Vector3(0.0, 0.15, -0.26), skin.darkened(0.08))
	for side: float in [-1.0, 1.0]:
		face.ball(0.032, Vector3(side * 0.09, 0.23, -0.225), Color(0.1, 0.08, 0.08))
		face.box(Vector3(0.1, 0.025, 0.03), Vector3(side * 0.09, 0.3, -0.235), hair, Vector3(0.0, 0.0, side * -0.15))
		face.ball(0.075, Vector3(side * 0.07, 0.075, -0.235), hair, Vector3(1.3, 0.6, 0.6))
		face.ball(0.06, Vector3(side * 0.245, 0.18, 0.0), skin)
	face.ball(0.17, Vector3(0.0, 0.0, -0.12), hair, Vector3(1.0, 0.75, 0.75))
	face.cylinder(0.4, 0.4, 0.035, Vector3(0.0, 0.36, 0.0), BEAM.lightened(0.12), Vector3(-0.06, 0.0, 0.0), 20)
	face.cylinder(0.24, 0.19, 0.22, Vector3(0.0, 0.47, 0.0), BEAM.lightened(0.12), Vector3.ZERO, 16)
	face.cylinder(0.245, 0.24, 0.06, Vector3(0.0, 0.4, 0.0), TILE, Vector3.ZERO, 16)
	_head.position = Vector3(0.0, 1.45, 0.0)
	_head.add_child(face.bake())
	_keeper.add_child(_head)
	_keeper.position = Vector3(0.0, 0.0, -0.35)
	add_child(_keeper)


func _build_lights() -> void:
	for at: Vector3 in [Vector3(0.0, 2.55, -0.6), Vector3(0.0, 2.0, -3.0)]:
		var light := OmniLight3D.new()
		light.light_color = BULB
		light.light_energy = 1.1
		light.omni_range = 5.0
		light.position = at
		add_child(light)


func _shade(color: Color) -> Color:
	return color.darkened(_random.randf_range(0.0, 0.16))


func _solid(size: Vector3, at: Vector3) -> void:
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.position = at
	body.add_child(shape)
	add_child(body)
