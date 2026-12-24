class_name Machine
extends CharacterBody3D
## Drivable drill. It moves where the driver looks and cuts its own tunnel.

signal drill_requested(point: Vector3)

const SPEED := 4.2
const DRILL_SPEED := 2.4
const DRILL_RADIUS := 1.7
const DRILL_DELAY := 0.14
const PITCH_LIMIT := 0.7
const GRAVITY := 17.0
const SEAT := Vector3(0.0, 0.75, 0.25)

var driven := false

## Set by automated tests to steer without real input devices.
var pilot: Callable

var _view: View
var _body := Node3D.new()
var _drill := Node3D.new()
var _wait := 0.0


func _init(view: View) -> void:
	_view = view


func _ready() -> void:
	var shape := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	shape.shape = ball
	add_child(shape)
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.4
	add_child(_body)
	_build()


func _physics_process(delta: float) -> void:
	var orders := {"drive": 0.0, "drill": false}
	if driven:
		orders = pilot.call() if pilot.is_valid() else {
			"drive": Input.get_axis("back", "forward"),
			"drill": Input.is_action_pressed("dig"),
		}
		_body.rotation = Vector3(_view.pitch, _view.yaw, 0.0)
	var forward := -_body.global_basis.z
	var speed: float = orders.drive * (DRILL_SPEED if orders.drill else SPEED)
	var flat := Vector3(forward.x, 0.0, forward.z).normalized() * speed
	velocity.x = lerpf(velocity.x, flat.x, 1.0 - exp(-8.0 * delta))
	velocity.z = lerpf(velocity.z, flat.z, 1.0 - exp(-8.0 * delta))
	velocity.y = maxf(velocity.y - GRAVITY * delta, -20.0)
	move_and_slide()

	if driven:
		_view.follow(_body.to_global(SEAT))
		_wait -= delta
		if orders.drill:
			_drill.rotate_z(delta * 14.0)
			if _wait <= 0.0:
				_wait = DRILL_DELAY
				# Slightly above the axis, so that the tunnel floor meets the tracks.
				drill_requested.emit(global_position + forward * 1.5 + Vector3.UP * 0.5)


func _build() -> void:
	var yellow := _paint(Color(0.95, 0.65, 0.08), 0.5)
	var dark := _paint(Color(0.13, 0.13, 0.15), 0.8)
	var steel := _paint(Color(0.68, 0.7, 0.75), 0.3)
	_box(Vector3(1.2, 0.5, 1.5), Vector3(0.0, -0.25, 0.2), yellow)
	_box(Vector3(1.0, 0.12, 0.7), Vector3(0.0, 0.1, -0.45), yellow)
	for side: float in [-0.72, 0.72]:
		_box(Vector3(0.3, 0.5, 1.9), Vector3(side, -0.65, 0.1), dark)
		_box(Vector3(0.07, 1.1, 0.07), Vector3(side * 0.75, 0.75, 0.85), dark)
	_box(Vector3(1.2, 0.06, 0.8), Vector3(0.0, 1.32, 0.6), yellow)
	_body.add_child(_drill)
	_drill.position = Vector3(0.0, -0.15, -0.95)
	for i in 5:
		var ring := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = 0.55 - i * 0.11
		mesh.top_radius = mesh.bottom_radius - 0.14 if i < 4 else 0.0
		mesh.height = 0.24
		mesh.radial_segments = 7
		ring.mesh = mesh
		ring.material_override = steel if i % 2 == 0 else dark
		ring.rotation = Vector3(-PI / 2.0, 0.0, i * 0.4)
		ring.position.z = -0.22 * i
		_drill.add_child(ring)


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = at
	part.material_override = material
	_body.add_child(part)


func _paint(color: Color, roughness: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = 0.2
	LowPoly.add_grime(material)
	return material
