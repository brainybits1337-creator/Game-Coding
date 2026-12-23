class_name Player
extends CharacterBody3D
## First-person digger on foot.

signal dig_requested(point: Vector3)

const SPEED := 5.0
const JUMP := 6.2
const GRAVITY := 17.0
const REACH := 3.4
const EYES := 0.65

var tool_delay := 0.36
var active := false:
	set(value):
		active = value
		_shape.disabled = not value
		_hands.visible = value
		velocity = Vector3.ZERO

## Set by automated tests to steer without real input devices.
var pilot: Callable

var _shape := CollisionShape3D.new()
var _hands := Node3D.new()
var _shovel := Node3D.new()
var _hammer := Node3D.new()
var _wait := 0.0
var _swing := 0.0
var _view: View


func _init(view: View) -> void:
	_view = view


func _ready() -> void:
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.38
	capsule.height = 1.7
	_shape.shape = capsule
	add_child(_shape)
	floor_max_angle = deg_to_rad(56.0)
	floor_snap_length = 0.3
	_build_tools()
	_view.camera.add_child(_hands)


func _physics_process(delta: float) -> void:
	if not active:
		return
	var orders: Dictionary = pilot.call() if pilot.is_valid() else {
		"move": Input.get_vector("left", "right", "forward", "back"),
		"jump": Input.is_action_pressed("jump"),
		"dig": Input.is_action_pressed("dig"),
	}
	var move: Vector2 = orders.move
	var wish := Basis(Vector3.UP, _view.yaw) * Vector3(move.x, 0.0, move.y) * SPEED
	velocity.x = lerpf(velocity.x, wish.x, 1.0 - exp(-12.0 * delta))
	velocity.z = lerpf(velocity.z, wish.z, 1.0 - exp(-12.0 * delta))
	if is_on_floor() and orders.jump:
		velocity.y = JUMP
	else:
		velocity.y = maxf(velocity.y - GRAVITY * delta, -25.0)
	move_and_slide()
	_view.follow(global_position + Vector3.UP * EYES)

	_wait -= delta
	if orders.dig and _wait <= 0.0:
		_wait = tool_delay
		_swing = 1.0
		_dig()
	_swing = move_toward(_swing, 0.0, delta / maxf(tool_delay, 0.1))
	_hands.position = Vector3(0.42, -0.38, -0.75 - 0.22 * sin(_swing * PI))
	_hands.rotation.x = -0.5 * sin(_swing * PI)


func use_hammer(owned: bool) -> void:
	_hammer.visible = owned
	_shovel.visible = not owned


func _dig() -> void:
	var from := _view.camera.global_position
	var to := from - _view.camera.global_basis.z * REACH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit:
		dig_requested.emit(hit.position)


func _build_tools() -> void:
	var wood := _paint(Color(0.55, 0.36, 0.2))
	var steel := _paint(Color(0.65, 0.68, 0.72))
	var yellow := _paint(Color(0.95, 0.7, 0.1))
	_part(_shovel, Vector3(0.045, 0.045, 0.9), Vector3(0.0, 0.0, 0.1), wood)
	_part(_shovel, Vector3(0.24, 0.03, 0.3), Vector3(0.0, 0.0, -0.45), steel)
	_shovel.rotation = Vector3(0.15, 0.25, 0.3)
	_part(_hammer, Vector3(0.17, 0.2, 0.5), Vector3(0.0, 0.0, 0.1), yellow)
	_part(_hammer, Vector3(0.4, 0.05, 0.06), Vector3(0.0, 0.08, 0.3), steel)
	_part(_hammer, Vector3(0.05, 0.05, 0.5), Vector3(0.0, 0.0, -0.35), steel)
	_hammer.rotation = Vector3(0.1, 0.2, 0.0)
	_hands.add_child(_shovel)
	_hands.add_child(_hammer)
	use_hammer(false)


func _part(parent: Node3D, size: Vector3, at: Vector3, material: Material) -> void:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.position = at
	part.material_override = material
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part)


func _paint(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.6
	return material
