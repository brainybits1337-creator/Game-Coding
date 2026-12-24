class_name Find
extends Node3D
## Something valuable in the heap. It becomes visible when the scrap around it is gone.

enum Rarity { COMMON, UNCOMMON, RARE, EPIC, SPECIAL }

const RARITY_COLORS := [
	Color(0.86, 0.86, 0.84), Color(0.45, 0.85, 0.4), Color(0.35, 0.65, 1.0), Color(0.78, 0.45, 1.0), Color(1.0, 0.72, 0.15)]

## layers: where it can appear, count: how many per layer.
## Special finds belong in the album. Only some of them are hidden in each heap.
const TYPES := {
	"CANS": {"value": 6, "layers": [0, 1], "count": 16, "rarity": Rarity.COMMON},
	"TYRE": {"value": 14, "layers": [0, 1], "count": 14, "rarity": Rarity.COMMON},
	"BATTERY": {"value": 32, "layers": [1, 2], "count": 12, "rarity": Rarity.UNCOMMON},
	"ENGINE": {"value": 70, "layers": [2, 3], "count": 12, "rarity": Rarity.UNCOMMON},
	"COMPUTER": {"value": 120, "layers": [2, 3], "count": 7, "rarity": Rarity.UNCOMMON},
	"COPPER": {"value": 200, "layers": [3], "count": 9, "rarity": Rarity.UNCOMMON},
	"RADIO": {"value": 60, "layers": [0], "count": 4, "rarity": Rarity.RARE},
	"JUKEBOX": {"value": 180, "layers": [1], "count": 3, "rarity": Rarity.RARE},
	"ARCADE": {"value": 450, "layers": [2], "count": 3, "rarity": Rarity.EPIC},
	"SAFE": {"value": 900, "layers": [3], "count": 2, "rarity": Rarity.EPIC},
	"DUCK": {"value": 150, "layers": [0], "count": 1, "rarity": Rarity.SPECIAL},
	"GNOME": {"value": 150, "layers": [0], "count": 1, "rarity": Rarity.SPECIAL},
	"ROBOT": {"value": 350, "layers": [1], "count": 1, "rarity": Rarity.SPECIAL},
	"DISCO": {"value": 350, "layers": [1], "count": 1, "rarity": Rarity.SPECIAL},
	"TROPHY": {"value": 800, "layers": [2], "count": 1, "rarity": Rarity.SPECIAL},
	"GUITAR": {"value": 800, "layers": [2], "count": 1, "rarity": Rarity.SPECIAL},
	"UFO": {"value": 2000, "layers": [3], "count": 1, "rarity": Rarity.SPECIAL},
	"GOLDCAR": {"value": 5000, "layers": [], "count": 1, "rarity": Rarity.SPECIAL},
}
const SPECIAL_CHANCE := 0.6
const GOAL := "GOLDCAR"

const DARK := Color(0.13, 0.13, 0.15)
const STEEL := Color(0.66, 0.69, 0.74)
const RED := Color(0.86, 0.2, 0.16)
const BLUE := Color(0.18, 0.36, 0.78)
const CREAM := Color(0.93, 0.88, 0.75)
const GOLD := Color(1.0, 0.76, 0.18)
const COPPER := Color(0.93, 0.5, 0.26)
const WOOD := Color(0.52, 0.31, 0.17)
const GLASS := Color(0.12, 0.17, 0.24)
const NEON := Color(0.35, 1.0, 0.9)
const PINK := Color(1.0, 0.4, 0.75)

var type: String
var value: int
var rarity: Rarity
## Rare enough for the detector.
var treasure: bool

var _sparkle: Node3D


static func create(find_type: String) -> Find:
	var find := Find.new()
	var data: Dictionary = TYPES[find_type]
	find.type = find_type
	find.value = data.value
	find.rarity = data.rarity
	find.treasure = find.rarity >= Rarity.RARE
	find.rotation = Vector3(randf_range(-0.25, 0.25), randf() * TAU, randf_range(-0.25, 0.25))
	find.add_child(model(find_type))
	if find.rarity >= Rarity.EPIC:
		find._add_sparkle()
	return find


func _process(delta: float) -> void:
	if _sparkle:
		_sparkle.rotate_y(delta * 1.4)


## All finds that have a place in the album.
static func specials() -> Array[String]:
	var keys: Array[String] = []
	for key: String in TYPES:
		if TYPES[key].rarity == Rarity.SPECIAL:
			keys.append(key)
	return keys


## Places everything for a new game. Each find sits fully inside its own layer.
static func scatter(parent: Node3D) -> Array[Find]:
	var finds: Array[Find] = []
	var half := -Terrain.ORIGIN.x - Terrain.BORDER - 1.0
	for key: String in TYPES:
		for layer: int in TYPES[key].layers:
			var top: float = 0.7 if layer == 0 else Terrain.LAYERS[layer - 1].depth + 1.3
			var bottom: float = Terrain.LAYERS[layer].depth - 1.3
			if TYPES[key].rarity == Rarity.SPECIAL and randf() > SPECIAL_CHANCE:
				continue
			for i in TYPES[key].count:
				var find := create(key)
				find.position = Vector3(randf_range(-half, half), -randf_range(top, bottom), randf_range(-half, half))
				finds.append(find)
				parent.add_child(find)
	var goal := create(GOAL)
	goal.position = Vector3(randf_range(-7.0, 7.0), -35.5, randf_range(-7.0, 7.0))
	goal.rotation = Vector3(0.0, goal.rotation.y, 0.0)
	var shine := OmniLight3D.new()
	shine.light_color = GOLD
	shine.omni_range = 5.0
	shine.position.y = 1.2
	goal.add_child(shine)
	finds.append(goal)
	parent.add_child(goal)
	return finds


func _add_sparkle() -> void:
	var stars := LowPoly.new()
	for i in 7:
		var angle := i * TAU / 7.0
		var at := Vector3(cos(angle) * 0.62, 0.35 * sin(i * 2.4), sin(angle) * 0.62)
		stars.cylinder(0.0, 0.035, 0.07, at + Vector3.DOWN * 0.035, RARITY_COLORS[rarity], Vector3.ZERO, 4)
		stars.cylinder(0.035, 0.0, 0.07, at + Vector3.UP * 0.035, RARITY_COLORS[rarity], Vector3.ZERO, 4)
	_sparkle = Node3D.new()
	_sparkle.add_child(stars.bake(true))
	add_child(_sparkle)


## The model alone, also used for the pictures in the shop.
static func model(find_type: String) -> Node3D:
	var root := Node3D.new()
	var shape := LowPoly.new()
	var glow := LowPoly.new()
	var side_turn := Vector3(0.0, 0.0, PI / 2.0)
	var front_turn := Vector3(PI / 2.0, 0.0, 0.0)
	match find_type:
		"CANS":
			var colors := [RED, BLUE, Color(0.25, 0.65, 0.32), GOLD, STEEL]
			var spots := [Vector3(-0.16, 0.0, 0.05), Vector3(0.05, 0.0, 0.14), Vector3(0.14, 0.0, -0.08), Vector3(-0.05, 0.0, -0.14), Vector3(0.0, 0.25, 0.0)]
			for i in 5:
				shape.cylinder(0.09, 0.09, 0.24, spots[i], colors[i], Vector3.ZERO, 10)
				shape.cylinder(0.08, 0.08, 0.255, spots[i], STEEL.lightened(0.2), Vector3.ZERO, 10)
		"TYRE":
			shape.ring(0.19, 0.42, Vector3.ZERO, DARK, front_turn)
			shape.cylinder(0.2, 0.2, 0.12, Vector3.ZERO, STEEL, front_turn, 14)
			shape.cylinder(0.07, 0.07, 0.16, Vector3.ZERO, DARK, front_turn)
			for i in 5:
				shape.cylinder(0.03, 0.03, 0.14, Vector3(cos(i * TAU / 5.0), sin(i * TAU / 5.0), 0.0) * 0.13, DARK, front_turn, 6)
		"BATTERY":
			shape.box(Vector3(0.56, 0.36, 0.34), Vector3.ZERO, DARK)
			shape.box(Vector3(0.58, 0.07, 0.36), Vector3(0.0, 0.19, 0.0), Color(0.24, 0.24, 0.28))
			shape.box(Vector3(0.42, 0.2, 0.02), Vector3(0.0, -0.02, 0.175), GOLD)
			shape.prism(Vector3(0.09, 0.14, 0.02), Vector3(0.0, -0.02, 0.187), DARK)
			shape.cylinder(0.05, 0.045, 0.1, Vector3(-0.19, 0.27, 0.05), RED)
			shape.cylinder(0.05, 0.045, 0.1, Vector3(0.19, 0.27, 0.05), BLUE)
		"ENGINE":
			shape.box(Vector3(0.46, 0.4, 0.66), Vector3.ZERO, STEEL.darkened(0.2))
			for side: float in [-1.0, 1.0]:
				shape.box(Vector3(0.2, 0.18, 0.64), Vector3(side * 0.2, 0.27, 0.0), RED, Vector3(0.0, 0.0, side * -0.6))
				for i in 4:
					shape.cylinder(0.045, 0.045, 0.24, Vector3(side * 0.31, 0.04, -0.23 + i * 0.155), COPPER, side_turn, 8)
			shape.cylinder(0.14, 0.14, 0.14, Vector3(0.0, 0.42, 0.0), DARK)
			shape.cylinder(0.17, 0.17, 0.07, Vector3(0.0, -0.05, 0.37), DARK, front_turn)
			shape.cylinder(0.08, 0.08, 0.09, Vector3(0.12, 0.17, 0.37), STEEL, front_turn)
		"COMPUTER":
			shape.box(Vector3(0.62, 0.5, 0.16), Vector3(0.0, 0.16, 0.16), CREAM)
			shape.box(Vector3(0.46, 0.4, 0.32), Vector3(0.0, 0.16, -0.06), CREAM.darkened(0.12))
			glow.box(Vector3(0.48, 0.34, 0.02), Vector3(0.0, 0.18, 0.245), Color(0.1, 0.3, 0.2))
			for i in 3:
				glow.box(Vector3(0.3 - i * 0.07, 0.03, 0.01), Vector3(-0.06 - i * 0.035, 0.27 - i * 0.08, 0.258), Color(0.45, 1.0, 0.55))
			shape.box(Vector3(0.68, 0.14, 0.5), Vector3(0.0, -0.17, 0.0), CREAM.darkened(0.06))
			shape.box(Vector3(0.24, 0.03, 0.02), Vector3(0.16, -0.15, 0.255), DARK)
			shape.box(Vector3(0.6, 0.04, 0.2), Vector3(0.0, -0.23, 0.4), CREAM.darkened(0.2))
		"COPPER":
			for i in 3:
				shape.ring(0.2, 0.4, Vector3(0.0, -0.15 + i * 0.15, 0.0), COPPER.darkened(0.12 * (i % 2)))
			shape.box(Vector3(0.24, 0.5, 0.06), Vector3(0.0, 0.0, 0.3), DARK)
		"RADIO":
			shape.box(Vector3(0.86, 0.42, 0.22), Vector3.ZERO, RED)
			shape.box(Vector3(0.88, 0.05, 0.24), Vector3(0.0, 0.14, 0.0), STEEL)
			for side: float in [-0.27, 0.27]:
				shape.cylinder(0.15, 0.15, 0.03, Vector3(side, -0.05, 0.115), DARK, front_turn, 16)
				shape.cylinder(0.07, 0.07, 0.04, Vector3(side, -0.05, 0.12), STEEL, front_turn, 12)
				shape.box(Vector3(0.05, 0.18, 0.06), Vector3(side * 1.4, 0.29, 0.0), DARK)
			shape.box(Vector3(0.82, 0.05, 0.06), Vector3(0.0, 0.38, 0.0), DARK)
			glow.box(Vector3(0.18, 0.1, 0.02), Vector3(0.0, -0.01, 0.115), NEON)
			shape.cylinder(0.012, 0.012, 0.6, Vector3(0.4, 0.45, -0.05), STEEL, Vector3(0.0, 0.0, -0.5), 6)
		"JUKEBOX":
			shape.box(Vector3(0.78, 0.8, 0.46), Vector3(0.0, -0.2, 0.0), WOOD)
			shape.cylinder(0.39, 0.39, 0.46, Vector3(0.0, 0.2, 0.0), WOOD, front_turn, 20)
			glow.cylinder(0.33, 0.33, 0.02, Vector3(0.0, 0.2, 0.24), GOLD, front_turn, 20)
			shape.cylinder(0.24, 0.24, 0.05, Vector3(0.0, 0.2, 0.24), CREAM, front_turn, 18)
			shape.cylinder(0.17, 0.17, 0.06, Vector3(0.0, 0.2, 0.25), DARK, front_turn, 18)
			for side: float in [-0.32, 0.32]:
				glow.box(Vector3(0.07, 0.72, 0.03), Vector3(side, -0.2, 0.24), PINK)
			glow.box(Vector3(0.5, 0.05, 0.03), Vector3(0.0, -0.1, 0.24), NEON)
			for i in 5:
				shape.box(Vector3(0.05, 0.34, 0.03), Vector3(-0.2 + i * 0.1, -0.36, 0.24), GOLD)
		"ARCADE":
			shape.box(Vector3(0.7, 0.62, 0.62), Vector3(0.0, -0.45, 0.0), BLUE)
			shape.box(Vector3(0.7, 0.72, 0.42), Vector3(0.0, 0.2, -0.1), BLUE)
			shape.box(Vector3(0.7, 0.2, 0.56), Vector3(0.0, 0.62, -0.03), DARK)
			glow.box(Vector3(0.62, 0.14, 0.02), Vector3(0.0, 0.62, 0.26), PINK)
			glow.box(Vector3(0.52, 0.42, 0.02), Vector3(0.0, 0.26, 0.12), Color(0.08, 0.1, 0.3))
			for spot: Vector3 in [Vector3(-0.12, 0.38, 0.0), Vector3(0.0, 0.38, 0.0), Vector3(0.12, 0.38, 0.0), Vector3(-0.06, 0.28, 0.0), Vector3(0.06, 0.28, 0.0)]:
				glow.box(Vector3(0.06, 0.05, 0.01), spot + Vector3.BACK * 0.135, GOLD)
			glow.box(Vector3(0.1, 0.04, 0.01), Vector3(0.02, 0.11, 0.135), NEON)
			shape.box(Vector3(0.7, 0.08, 0.36), Vector3(0.0, -0.1, 0.2), DARK, Vector3(0.2, 0.0, 0.0))
			shape.cylinder(0.02, 0.02, 0.14, Vector3(-0.18, 0.0, 0.2), STEEL, Vector3.ZERO, 6)
			shape.ball(0.05, Vector3(-0.18, 0.08, 0.2), RED)
			for i in 3:
				shape.cylinder(0.035, 0.035, 0.05, Vector3(0.04 + i * 0.1, -0.05, 0.22), [GOLD, RED, NEON][i])
			shape.box(Vector3(0.22, 0.2, 0.02), Vector3(0.0, -0.5, 0.32), DARK)
		"SAFE":
			shape.box(Vector3(0.82, 0.86, 0.74), Vector3.ZERO, Color(0.2, 0.32, 0.28))
			shape.box(Vector3(0.68, 0.7, 0.06), Vector3(0.0, 0.0, 0.38), Color(0.26, 0.42, 0.36))
			shape.cylinder(0.12, 0.12, 0.05, Vector3(-0.17, 0.14, 0.42), GOLD, front_turn, 20)
			shape.cylinder(0.07, 0.05, 0.1, Vector3(-0.17, 0.14, 0.45), DARK, front_turn, 14)
			shape.ring(0.13, 0.17, Vector3(0.08, -0.12, 0.47), GOLD, front_turn)
			for i in 3:
				shape.box(Vector3(0.3, 0.035, 0.035), Vector3(0.08, -0.12, 0.46), GOLD, Vector3(0.0, 0.0, i * PI / 3.0))
			for height: float in [-0.24, 0.24]:
				shape.cylinder(0.04, 0.04, 0.16, Vector3(0.36, height, 0.4), GOLD)
			for x: float in [-0.32, 0.32]:
				for z: float in [-0.28, 0.28]:
					shape.cylinder(0.06, 0.06, 0.08, Vector3(x, -0.46, z), DARK)
		"DUCK":
			shape.ball(0.34, Vector3(0.0, -0.12, -0.05), GOLD, Vector3(0.9, 0.75, 1.15))
			shape.ball(0.22, Vector3(0.0, 0.24, 0.14), GOLD.lightened(0.1))
			shape.prism(Vector3(0.2, 0.2, 0.1), Vector3(0.0, 0.0, -0.44), GOLD, Vector3(-0.6, 0.0, 0.0))
			shape.ball(0.1, Vector3(0.0, 0.2, 0.36), Color(1.0, 0.42, 0.1), Vector3(1.2, 0.5, 1.0))
			for side: float in [-1.0, 1.0]:
				shape.ball(0.035, Vector3(side * 0.1, 0.3, 0.32), DARK)
				shape.ball(0.2, Vector3(side * 0.28, -0.06, -0.08), GOLD.darkened(0.12), Vector3(0.4, 0.6, 1.0))
		"GNOME":
			shape.cylinder(0.27, 0.19, 0.46, Vector3(0.0, -0.22, 0.0), BLUE)
			shape.cylinder(0.275, 0.265, 0.07, Vector3(0.0, -0.22, 0.0), DARK)
			shape.box(Vector3(0.1, 0.09, 0.03), Vector3(0.0, -0.22, 0.26), GOLD)
			shape.ball(0.18, Vector3(0.0, 0.12, 0.0), Color(0.95, 0.72, 0.56))
			shape.cylinder(0.0, 0.17, 0.34, Vector3(0.0, -0.06, 0.12), Color.WHITE)
			shape.ball(0.045, Vector3(0.0, 0.11, 0.2), Color(0.95, 0.55, 0.45))
			shape.cylinder(0.2, 0.0, 0.5, Vector3(0.0, 0.45, 0.0), RED)
			for side: float in [-1.0, 1.0]:
				shape.ball(0.024, Vector3(side * 0.07, 0.17, 0.165), DARK)
				shape.ball(0.1, Vector3(side * 0.12, -0.46, 0.08), DARK, Vector3(1.0, 0.7, 1.4))
				shape.cylinder(0.06, 0.07, 0.3, Vector3(side * 0.25, -0.12, 0.04), BLUE.lightened(0.1), Vector3(0.3, 0.0, side * 0.4))
		"ROBOT":
			shape.box(Vector3(0.42, 0.42, 0.3), Vector3(0.0, -0.08, 0.0), STEEL)
			shape.box(Vector3(0.34, 0.26, 0.28), Vector3(0.0, 0.3, 0.0), RED)
			shape.cylinder(0.015, 0.015, 0.2, Vector3(0.0, 0.52, 0.0), STEEL, Vector3.ZERO, 6)
			glow.ball(0.04, Vector3(0.0, 0.62, 0.0), GOLD)
			for side: float in [-1.0, 1.0]:
				glow.cylinder(0.055, 0.055, 0.02, Vector3(side * 0.08, 0.33, 0.145), NEON, front_turn)
				shape.box(Vector3(0.1, 0.36, 0.12), Vector3(side * 0.28, -0.1, 0.0), RED)
				shape.box(Vector3(0.14, 0.26, 0.2), Vector3(side * 0.12, -0.42, 0.02), RED.darkened(0.2))
			shape.box(Vector3(0.18, 0.03, 0.02), Vector3(0.0, 0.23, 0.145), DARK)
			shape.box(Vector3(0.26, 0.18, 0.02), Vector3(0.0, -0.05, 0.155), DARK)
			for i in 3:
				glow.box(Vector3(0.05, 0.05, 0.02), Vector3(-0.07 + i * 0.07, -0.05, 0.165), [GOLD, PINK, NEON][i])
		"DISCO":
			shape.ball(0.36, Vector3.ZERO, DARK)
			for ring in 7:
				var tilt := -1.2 + ring * 0.4
				var tiles := maxi(int(14.0 * cos(tilt)), 4)
				for i in tiles:
					var out := Vector3(cos(tilt) * cos(i * TAU / tiles), sin(tilt), cos(tilt) * sin(i * TAU / tiles))
					var tile: Color = [Color.WHITE, Color(0.7, 0.85, 1.0), Color(1.0, 0.75, 0.95), STEEL][(i + ring) % 4]
					shape.box(Vector3(0.12, 0.12, 0.03), out * 0.36, tile, Vector3(-tilt, atan2(out.x, out.z), 0.0))
			shape.cylinder(0.07, 0.07, 0.08, Vector3(0.0, 0.39, 0.0), STEEL)
			shape.cylinder(0.012, 0.012, 0.24, Vector3(0.0, 0.54, 0.0), STEEL, Vector3.ZERO, 6)
		"TROPHY":
			shape.box(Vector3(0.4, 0.16, 0.4), Vector3(0.0, -0.46, 0.0), WOOD)
			shape.box(Vector3(0.22, 0.08, 0.02), Vector3(0.0, -0.46, 0.205), GOLD)
			shape.cylinder(0.16, 0.05, 0.12, Vector3(0.0, -0.32, 0.0), GOLD)
			shape.cylinder(0.045, 0.045, 0.2, Vector3(0.0, -0.18, 0.0), GOLD)
			shape.cylinder(0.1, 0.32, 0.46, Vector3(0.0, 0.13, 0.0), GOLD, Vector3.ZERO, 18)
			shape.cylinder(0.33, 0.33, 0.05, Vector3(0.0, 0.37, 0.0), GOLD.lightened(0.25), Vector3.ZERO, 18)
			for side: float in [-0.32, 0.32]:
				shape.ring(0.11, 0.17, Vector3(side, 0.16, 0.0), GOLD, front_turn)
		"GUITAR":
			shape.cylinder(0.26, 0.26, 0.1, Vector3(0.0, -0.4, 0.0), RED, front_turn, 18)
			shape.cylinder(0.19, 0.19, 0.1, Vector3(0.0, -0.14, 0.0), RED, front_turn, 18)
			shape.prism(Vector3(0.18, 0.24, 0.09), Vector3(-0.14, 0.05, 0.0), RED, Vector3(0.0, 0.0, 0.4))
			shape.box(Vector3(0.24, 0.3, 0.02), Vector3(0.02, -0.3, 0.055), Color.WHITE)
			shape.box(Vector3(0.09, 0.78, 0.05), Vector3(0.0, 0.3, 0.05), WOOD)
			shape.box(Vector3(0.15, 0.24, 0.05), Vector3(0.02, 0.76, 0.05), DARK)
			for i in 3:
				shape.box(Vector3(0.012, 1.1, 0.01), Vector3(-0.025 + i * 0.025, 0.15, 0.085), STEEL)
				shape.box(Vector3(0.05, 0.03, 0.03), Vector3(0.12, 0.69 + i * 0.07, 0.05), GOLD)
			for height: float in [-0.24, -0.38]:
				shape.box(Vector3(0.16, 0.045, 0.03), Vector3(0.0, height, 0.075), DARK)
		"UFO":
			shape.cylinder(0.5, 0.26, 0.14, Vector3(0.0, 0.05, 0.0), STEEL, Vector3.ZERO, 24)
			shape.cylinder(0.2, 0.5, 0.16, Vector3(0.0, -0.1, 0.0), STEEL.darkened(0.25), Vector3.ZERO, 24)
			glow.ball(0.24, Vector3(0.0, 0.14, 0.0), Color(0.35, 0.95, 0.55), Vector3(1.0, 0.9, 1.0))
			for i in 10:
				var angle := i * TAU / 10.0
				glow.ball(0.045, Vector3(cos(angle) * 0.47, -0.02, sin(angle) * 0.47), [PINK, NEON][i % 2])
			for i in 3:
				var angle := i * TAU / 3.0
				shape.cylinder(0.025, 0.025, 0.28, Vector3(cos(angle) * 0.24, -0.28, sin(angle) * 0.24), DARK, Vector3.ZERO, 6)
		"GOLDCAR":
			shape.box(Vector3(1.2, 0.26, 2.7), Vector3(0.0, -0.12, 0.0), GOLD)
			shape.box(Vector3(1.14, 0.16, 0.9), Vector3(0.0, 0.04, 0.82), GOLD.lightened(0.15), Vector3(0.12, 0.0, 0.0))
			shape.box(Vector3(1.14, 0.2, 0.6), Vector3(0.0, 0.08, -1.0), GOLD.lightened(0.1))
			shape.prism(Vector3(1.5, 0.42, 0.98), Vector3(0.0, 0.2, -0.2), GLASS, Vector3(0.0, PI / 2.0, 0.0))
			shape.box(Vector3(0.94, 0.05, 0.5), Vector3(0.0, 0.36, -0.22), GOLD)
			shape.box(Vector3(1.24, 0.05, 0.26), Vector3(0.0, 0.36, -1.24), GOLD)
			for side: float in [-1.0, 1.0]:
				shape.box(Vector3(0.05, 0.16, 0.1), Vector3(side * 0.45, 0.26, -1.22), DARK)
				glow.box(Vector3(0.26, 0.08, 0.04), Vector3(side * 0.4, -0.04, 1.35), Color(1.0, 0.97, 0.8))
				glow.box(Vector3(0.26, 0.06, 0.04), Vector3(side * 0.4, 0.0, -1.35), RED)
				for z: float in [-0.85, 0.85]:
					shape.cylinder(0.27, 0.27, 0.2, Vector3(side * 0.56, -0.24, z), DARK, side_turn, 18)
					shape.cylinder(0.15, 0.15, 0.22, Vector3(side * 0.56, -0.24, z), GOLD, side_turn, 10)
			shape.box(Vector3(0.7, 0.1, 0.04), Vector3(0.0, -0.16, 1.35), DARK)
	root.add_child(shape.bake(false, 0.05))
	if not glow.is_empty():
		root.add_child(glow.bake(true))
	return root
