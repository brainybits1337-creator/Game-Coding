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
const SEAT := Vector3(0.0, 0.86, 0.25)
## Where the drill head turns.
const DRILL := Vector3(0.0, -0.15, -0.95)
## The collision layer of the vehicle. Only people on foot notice it.
const LAYER := 2
## How far behind the vehicle the driver gets out.
const EXIT := 2.4

## Somebody at this computer drives.
var driven := false
## The other player drives, so this computer only shows the vehicle where they are.
var towed := false:
	set(value):
		towed = value
		_goal = to_data()
var drilling := false

## Set by automated tests to steer without real input devices.
var pilot: Callable

var _view: View
var _body := create_model()
var _drill: MeshInstance3D = _body.get_node("Drill")
var _wait := 0.0
## Position and heading that the other player reported last.
var _goal := []


func _init(view: View) -> void:
	_view = view


func _ready() -> void:
	# The vehicle rolls on a ball, so that it never gets stuck.
	var ball := SphereShape3D.new()
	ball.radius = 1.0
	_add_shape(self, ball, Vector3.ZERO)
	collision_layer = LAYER
	floor_max_angle = deg_to_rad(58.0)
	floor_snap_length = 0.4
	add_child(_body)
	# A little narrower than the tracks, because there is not much room beside them in a tunnel.
	var hull := StaticBody3D.new()
	hull.collision_layer = LAYER
	hull.collision_mask = 0
	var cab := BoxShape3D.new()
	cab.size = Vector3(1.5, 2.4, 2.3)
	_add_shape(hull, cab, Vector3(0.0, 0.2, 0.1))
	var cone := BoxShape3D.new()
	cone.size = Vector3(0.9, 0.9, 1.1)
	_add_shape(hull, cone, DRILL + Vector3.FORWARD * 0.6)
	_body.add_child(hull)


static func create_model() -> Node3D:
	var body := Junk.model("machine")
	var lights := Junk.model("machine_lights")
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_texture = preload("res://textures/objects.webp")
	glow.albedo_color = Color(1.3, 1.25, 1.1)
	lights.material_override = glow
	lights.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(lights)
	var drill := Junk.model("drill")
	drill.name = "Drill"
	drill.position = DRILL
	body.add_child(drill)
	return body


func use_drill(kind: String) -> void:
	_drill.mesh = Junk.mesh(kind)


## Where the vehicle stands and where it looks.
func to_data() -> Array:
	return [global_position, _body.rotation]


func restore(place: Array) -> void:
	global_position = place[0]
	_body.rotation = place[1]
	velocity = Vector3.ZERO


## Where the driver sits, with every turn of the vehicle.
func body_place() -> Transform3D:
	return _body.global_transform


## News from the other player who drives.
func follow(place: Array, is_drilling: bool) -> void:
	_goal = place
	drilling = is_drilling


## The place where the driver gets out: behind the vehicle, or beside it if something is in the way.
func exit() -> Vector3:
	var middle := global_position + Vector3.UP * 0.6
	var space := get_world_3d().direct_space_state
	for turn: float in [0.0, PI / 2.0, -PI / 2.0]:
		var way := Vector3.BACK.rotated(Vector3.UP, _body.rotation.y + turn)
		var query := PhysicsRayQueryParameters3D.create(middle, middle + way * (EXIT + 0.6), 1)
		if space.intersect_ray(query).is_empty():
			return middle + way * EXIT
	# In a tunnel only the way back has been cut.
	return middle + Vector3.BACK.rotated(Vector3.UP, _body.rotation.y) * EXIT


func _add_shape(body: CollisionObject3D, shape: Shape3D, at: Vector3) -> void:
	var holder := CollisionShape3D.new()
	holder.shape = shape
	holder.position = at
	body.add_child(holder)


func _physics_process(delta: float) -> void:
	if towed:
		_tow(delta)
		return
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

	drilling = orders.drill
	if driven:
		_view.follow(global_position + _body.basis * SEAT)
		# Everything around the driver rattles while the drill turns.
		var rattle := 0.004 if orders.drill else 0.0
		_body.position = Vector3(randf_range(-rattle, rattle), randf_range(-rattle, rattle), 0.0)
		_wait -= delta
		if orders.drill:
			_drill.rotate_z(-delta * 14.0)
			if _wait <= 0.0:
				_wait = DRILL_DELAY
				# Slightly above the axis, so that the tunnel floor meets the tracks.
				drill_requested.emit(global_position + forward * 1.5 + Vector3.UP * 0.5)


func _tow(delta: float) -> void:
	var share := 1.0 - exp(-14.0 * delta)
	var way: Vector3 = _goal[0] - global_position
	# After the winch has pulled it up, the vehicle does not fly through the heap.
	global_position += way if way.length() > 6.0 else way * share
	_body.quaternion = _body.quaternion.slerp(Quaternion.from_euler(_goal[1]), share)
	if drilling:
		_drill.rotate_z(-delta * 14.0)
