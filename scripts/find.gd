class_name Find
extends Node3D
## Something valuable in the ground. It becomes visible when the earth around it is gone.

## layers: where it can appear, count: how many per layer.
const TYPES := {
	"COAL": {"value": 6, "layers": [0, 1], "count": 16, "color": Color(0.09, 0.09, 0.1)},
	"COPPER": {"value": 14, "layers": [0, 1], "count": 14, "color": Color(0.9, 0.45, 0.2)},
	"SILVER": {"value": 32, "layers": [1, 2], "count": 12, "color": Color(0.85, 0.88, 0.95)},
	"GOLD": {"value": 70, "layers": [2, 3], "count": 12, "color": Color(1.0, 0.76, 0.2)},
	"EMERALD": {"value": 120, "layers": [2, 3], "count": 7, "color": Color(0.15, 0.9, 0.45)},
	"RUBY": {"value": 200, "layers": [3], "count": 9, "color": Color(1.0, 0.15, 0.25)},
	"COINS": {"value": 60, "layers": [0], "count": 4, "treasure": true, "color": Color(1.0, 0.8, 0.25)},
	"SKULL": {"value": 180, "layers": [1], "count": 3, "treasure": true, "color": Color(0.93, 0.88, 0.75)},
	"MASK": {"value": 450, "layers": [2], "count": 3, "treasure": true, "color": Color(1.0, 0.78, 0.2)},
	"CROWN": {"value": 900, "layers": [3], "count": 2, "treasure": true, "color": Color(0.5, 0.85, 1.0)},
	"SARCOPHAGUS": {"value": 5000, "layers": [], "count": 1, "treasure": true, "color": Color(1.0, 0.74, 0.15)},
}

var type: String
var value: int
var treasure: bool


static func create(find_type: String) -> Find:
	var find := Find.new()
	var data: Dictionary = TYPES[find_type]
	find.type = find_type
	find.value = data.value
	find.treasure = data.get("treasure", false)
	find.rotation = Vector3(0.0, randf() * TAU, 0.0)
	return find


func _ready() -> void:
	var metal := StandardMaterial3D.new()
	metal.albedo_color = TYPES[type].color
	metal.metallic = 0.35
	metal.roughness = 0.3
	metal.emission_enabled = type != "COAL"
	metal.emission = TYPES[type].color
	metal.emission_energy_multiplier = 0.35
	match type:
		"COINS":
			var clay := StandardMaterial3D.new()
			clay.albedo_color = Color(0.7, 0.36, 0.2)
			_part(_cylinder(0.3, 0.2, 0.45), Vector3.ZERO, clay)
			for i in 6:
				_part(_cylinder(0.09, 0.09, 0.03), Vector3(randf_range(-0.16, 0.16), 0.24 + i * 0.015, randf_range(-0.16, 0.16)), metal)
		"SKULL":
			_part(_ball(0.34), Vector3.ZERO, metal, Vector3(0.85, 0.8, 1.1))
			_part(_box(Vector3(0.34, 0.2, 0.5)), Vector3(0.0, -0.1, 0.42), metal)
			var dark := StandardMaterial3D.new()
			dark.albedo_color = Color(0.1, 0.08, 0.07)
			for side: float in [-0.17, 0.17]:
				_part(_ball(0.09), Vector3(side, 0.08, 0.27), dark)
		"MASK":
			_part(_ball(0.36), Vector3.ZERO, metal, Vector3(0.85, 1.1, 0.45))
			var blue := StandardMaterial3D.new()
			blue.albedo_color = Color(0.1, 0.25, 0.7)
			for side: float in [-0.12, 0.12]:
				_part(_box(Vector3(0.14, 0.05, 0.05)), Vector3(side, 0.08, 0.15), blue)
			_part(_box(Vector3(0.8, 0.5, 0.08)), Vector3(0.0, 0.12, -0.06), blue)
		"CROWN":
			_part(_cylinder(0.3, 0.28, 0.16), Vector3.ZERO, metal)
			for i in 7:
				var angle := TAU * i / 7.0
				_part(_cylinder(0.0, 0.08, 0.34), Vector3(cos(angle) * 0.25, 0.24, sin(angle) * 0.25), metal)
		"SARCOPHAGUS":
			_part(_box(Vector3(1.0, 0.7, 2.3)), Vector3.ZERO, metal)
			_part(_box(Vector3(0.8, 0.25, 2.0)), Vector3(0.0, 0.45, 0.0), metal)
			var stripe := StandardMaterial3D.new()
			stripe.albedo_color = Color(0.1, 0.25, 0.7)
			for i in 5:
				_part(_box(Vector3(1.03, 0.72, 0.1)), Vector3(0.0, 0.0, -0.8 + i * 0.4), stripe)
			var shine := OmniLight3D.new()
			shine.light_color = Color(1.0, 0.8, 0.3)
			shine.omni_range = 5.0
			shine.position.y = 1.0
			add_child(shine)
		_:
			for i in 4:
				var chunk := _box(Vector3.ONE * randf_range(0.18, 0.32))
				var part := _part(chunk, Vector3(randf_range(-0.14, 0.14), randf_range(-0.12, 0.12), randf_range(-0.14, 0.14)), metal)
				part.rotation = Vector3(randf(), randf(), randf()) * TAU


## Places everything for a new game. Each find sits fully inside its own layer.
static func scatter(parent: Node3D) -> Array[Find]:
	var finds: Array[Find] = []
	var half := -Terrain.ORIGIN.x - Terrain.BORDER - 1.0
	for key: String in TYPES:
		for layer: int in TYPES[key].layers:
			var top: float = 1.0 if layer == 0 else Terrain.LAYERS[layer - 1].depth + 1.3
			var bottom: float = Terrain.LAYERS[layer].depth - 1.3
			for i in TYPES[key].count:
				var find := create(key)
				find.position = Vector3(randf_range(-half, half), -randf_range(top, bottom), randf_range(-half, half))
				finds.append(find)
				parent.add_child(find)
	var goal := create("SARCOPHAGUS")
	goal.position = Vector3(randf_range(-7.0, 7.0), -35.5, randf_range(-7.0, 7.0))
	finds.append(goal)
	parent.add_child(goal)
	return finds


func _part(mesh: Mesh, at: Vector3, material: Material, stretch := Vector3.ONE) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.mesh = mesh
	part.position = at
	part.scale = stretch
	part.material_override = material
	add_child(part)
	return part


static func _box(size: Vector3) -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = size
	return mesh


static func _ball(radius: float) -> SphereMesh:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 16
	mesh.rings = 8
	return mesh


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	return mesh
