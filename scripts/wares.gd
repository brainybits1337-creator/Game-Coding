class_name Wares
## Models of everything the shop sells. Used on the shelves and as pictures in the menu.
## Every model is roughly 1.4 units big and centred on its origin.

const WOOD := Color(0.62, 0.41, 0.23)
const STEEL := Color(0.72, 0.75, 0.8)
const DARK := Color(0.16, 0.16, 0.19)
const YELLOW := Color(0.98, 0.72, 0.12)
const RED := Color(0.82, 0.22, 0.17)
const LEATHER := Color(0.45, 0.27, 0.15)
const CANVAS := Color(0.42, 0.52, 0.28)
const DIAMOND := Color(0.5, 0.9, 1.0)
const LIGHT := Color(1.0, 0.95, 0.7)


static func create(key: String) -> Node3D:
	var model := Node3D.new()
	var shape := LowPoly.new()
	var glow := LowPoly.new()
	match key:
		"UP_SHOVEL":
			shape.cylinder(0.04, 0.04, 0.95, Vector3(0.0, 0.18, 0.0), WOOD)
			shape.box(Vector3(0.3, 0.06, 0.07), Vector3(0.0, 0.68, 0.0), RED)
			shape.box(Vector3(0.52, 0.34, 0.05), Vector3(0.0, -0.38, 0.0), STEEL)
			shape.prism(Vector3(0.52, 0.24, 0.05), Vector3(0.0, -0.67, 0.0), STEEL, Vector3(0.0, 0.0, PI))
			shape.cylinder(0.065, 0.055, 0.22, Vector3(0.0, -0.16, 0.0), DARK)
			model.rotation.z = -0.5
		"UP_HAMMER":
			shape.box(Vector3(0.36, 0.62, 0.32), Vector3(0.0, 0.14, 0.0), YELLOW)
			shape.box(Vector3(0.38, 0.1, 0.34), Vector3(0.0, 0.02, 0.0), DARK)
			shape.box(Vector3(0.22, 0.14, 0.22), Vector3(0.0, 0.5, 0.0), DARK)
			shape.cylinder(0.045, 0.045, 0.94, Vector3(0.0, 0.58, 0.0), DARK, Vector3(0.0, 0.0, PI / 2.0))
			for side: float in [-0.38, 0.38]:
				shape.cylinder(0.065, 0.065, 0.24, Vector3(side, 0.58, 0.0), RED, Vector3(0.0, 0.0, PI / 2.0))
			shape.cylinder(0.12, 0.14, 0.14, Vector3(0.0, -0.23, 0.0), STEEL)
			shape.cylinder(0.0, 0.065, 0.5, Vector3(0.0, -0.53, 0.0), STEEL)
			model.rotation.z = -0.25
		"UP_MAGNET":
			# A horseshoe with bare steel ends.
			for i in 9:
				var angle := PI + i * PI / 8.0
				shape.box(Vector3(0.24, 0.24, 0.2), Vector3(cos(angle), sin(angle), 0.0) * 0.42, RED, Vector3(0.0, 0.0, angle))
			for side: float in [-0.42, 0.42]:
				shape.box(Vector3(0.24, 0.34, 0.2), Vector3(side, 0.16, 0.0), RED)
				shape.box(Vector3(0.245, 0.24, 0.205), Vector3(side, 0.45, 0.0), STEEL)
				for i in 3:
					glow.box(Vector3(0.035, 0.12, 0.035), Vector3(side + (i - 1) * 0.12, 0.68 + 0.05 * (i % 2), 0.0),
						YELLOW, Vector3(0.0, 0.0, (i - 1) * -0.4))
			model.rotation.z = -0.3
		"UP_VACUUM":
			shape.cylinder(0.38, 0.38, 0.5, Vector3(0.0, -0.24, 0.0), STEEL, Vector3.ZERO, 16)
			shape.cylinder(0.4, 0.4, 0.07, Vector3(0.0, 0.02, 0.0), DARK, Vector3.ZERO, 16)
			shape.cylinder(0.4, 0.3, 0.26, Vector3(0.0, 0.18, 0.0), RED, Vector3.ZERO, 16)
			shape.box(Vector3(0.34, 0.06, 0.08), Vector3(0.0, 0.38, 0.0), DARK)
			for i in 4:
				shape.ball(0.09, Vector3(cos(i * PI / 2.0 + 0.8), 0.0, sin(i * PI / 2.0 + 0.8)) * 0.36 + Vector3.DOWN * 0.55, DARK)
			# The hose climbs out of the front and ends in a wide nozzle.
			for i in 9:
				var bend := i / 8.0
				shape.ball(0.075, Vector3(0.36 + 0.34 * sin(bend * PI * 0.6), -0.1 + 0.75 * bend * bend, 0.2 + 0.2 * bend), DARK)
			shape.cylinder(0.05, 0.05, 0.6, Vector3(0.68, 0.36, 0.44), YELLOW, Vector3(0.3, 0.0, 0.0))
			shape.box(Vector3(0.36, 0.09, 0.14), Vector3(0.68, 0.06, 0.36), DARK)
		"UP_PACK":
			shape.box(Vector3(0.78, 0.86, 0.4), Vector3(0.0, -0.08, 0.0), CANVAS)
			shape.box(Vector3(0.84, 0.3, 0.48), Vector3(0.0, 0.32, 0.02), CANVAS.darkened(0.25))
			shape.box(Vector3(0.5, 0.36, 0.16), Vector3(0.0, -0.24, 0.27), CANVAS.lightened(0.12))
			for side: float in [-0.22, 0.22]:
				shape.box(Vector3(0.09, 0.6, 0.03), Vector3(side, 0.16, 0.27), LEATHER)
				shape.box(Vector3(0.12, 0.09, 0.05), Vector3(side, 0.02, 0.29), YELLOW)
				shape.box(Vector3(0.12, 0.8, 0.08), Vector3(side * 1.1, -0.04, -0.25), LEATHER)
			shape.cylinder(0.16, 0.16, 0.92, Vector3(0.0, 0.6, 0.0), RED, Vector3(0.0, 0.0, PI / 2.0))
			for side: float in [-0.26, 0.26]:
				shape.cylinder(0.17, 0.17, 0.08, Vector3(side, 0.6, 0.0), LEATHER, Vector3(0.0, 0.0, PI / 2.0))
		"UP_LAMP":
			shape.ball(0.52, Vector3(0.0, 0.0, 0.0), YELLOW, Vector3(1.0, 0.85, 1.12))
			shape.cylinder(0.64, 0.6, 0.09, Vector3(0.0, -0.12, 0.05), YELLOW.darkened(0.12), Vector3.ZERO, 20)
			shape.box(Vector3(0.12, 0.1, 1.0), Vector3(0.0, 0.41, -0.05), YELLOW.darkened(0.2))
			shape.box(Vector3(0.3, 0.3, 0.12), Vector3(0.0, 0.16, 0.55), DARK)
			shape.cylinder(0.22, 0.17, 0.18, Vector3(0.0, 0.16, 0.68), STEEL, Vector3(-PI / 2.0, 0.0, 0.0))
			glow.cylinder(0.18, 0.18, 0.03, Vector3(0.0, 0.16, 0.78), LIGHT, Vector3(-PI / 2.0, 0.0, 0.0), 16)
		"UP_DETECTOR":
			shape.cylinder(0.035, 0.035, 1.2, Vector3(0.0, 0.05, 0.0), STEEL, Vector3(0.75, 0.0, 0.0))
			shape.ring(0.2, 0.34, Vector3(0.0, -0.45, -0.52), RED)
			shape.cylinder(0.08, 0.08, 0.05, Vector3(0.0, -0.45, -0.46), DARK)
			shape.box(Vector3(0.24, 0.2, 0.32), Vector3(0.0, 0.5, 0.36), DARK, Vector3(0.75, 0.0, 0.0))
			shape.cylinder(0.05, 0.05, 0.22, Vector3(0.0, 0.42, 0.14), RED)
			glow.box(Vector3(0.17, 0.03, 0.18), Vector3(0.0, 0.58, 0.29), Color(0.4, 1.0, 0.55), Vector3(0.75, 0.0, 0.0))
		"UP_MACHINE":
			for side: float in [-0.36, 0.36]:
				shape.box(Vector3(0.18, 0.28, 1.0), Vector3(side, -0.42, 0.1), DARK)
				for i in 4:
					shape.cylinder(0.1, 0.1, 0.2, Vector3(side, -0.42, -0.24 + i * 0.23), STEEL, Vector3(0.0, 0.0, PI / 2.0))
				shape.box(Vector3(0.05, 0.62, 0.05), Vector3(side * 0.8, 0.22, 0.48), DARK)
				shape.box(Vector3(0.05, 0.62, 0.05), Vector3(side * 0.8, 0.22, 0.02), DARK)
			shape.box(Vector3(0.62, 0.32, 0.9), Vector3(0.0, -0.22, 0.12), YELLOW)
			shape.box(Vector3(0.36, 0.3, 0.12), Vector3(0.0, 0.08, 0.42), RED)
			shape.box(Vector3(0.74, 0.06, 0.66), Vector3(0.0, 0.55, 0.25), YELLOW)
			_drill(shape, Vector3(0.0, -0.18, -0.36), 0.32, STEEL, DARK)
			for side: float in [-0.2, 0.2]:
				glow.ball(0.055, Vector3(side, 0.0, -0.34), LIGHT)
		"UP_DRILL":
			shape.cylinder(0.3, 0.3, 0.2, Vector3(0.0, 0.0, 0.52), DARK, Vector3(-PI / 2.0, 0.0, 0.0))
			_drill(shape, Vector3(0.0, 0.0, 0.36), 0.52, STEEL, DIAMOND)
	model.add_child(shape.bake())
	if not glow.is_empty():
		model.add_child(glow.bake(true))
	return model


## A stepped cone that points along the negative z axis.
static func _drill(shape: LowPoly, at: Vector3, radius: float, first: Color, second: Color) -> void:
	for i in 5:
		var bottom := radius * (1.0 - i * 0.2)
		var top := maxf(bottom - radius * 0.26, 0.0)
		shape.cylinder(bottom, top, radius * 0.44, at + Vector3(0.0, 0.0, -radius * 0.4 * i),
			first if i % 2 == 0 else second, Vector3(-PI / 2.0, 0.0, 0.0), 8)
