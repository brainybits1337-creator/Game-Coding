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
		_arms.visible = value
		velocity = Vector3.ZERO
## True while both hands are on the levers of the vehicle.
var steering := false:
	set(value):
		if value == steering:
			return
		steering = value
		_arms.visible = active or steering
		for side: String in ["l", "r"]:
			var lever := Motion.LEVER * Vector3(-1.0 if side == "l" else 1.0, 1.0, 1.0) - Machine.SEAT
			_arms.motion.hold(side, "lever", Transform3D(Basis.IDENTITY, lever))

## Set by automated tests to steer without real input devices.
var pilot: Callable

var _shape := CollisionShape3D.new()
var _arms := Worker.new()
var _hands := Node3D.new()
var _tools := {}
var _tool := "crowbar"
var _nozzle: MeshInstance3D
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
	collision_mask = 1 | Machine.LAYER
	floor_max_angle = deg_to_rad(56.0)
	floor_snap_length = 0.3
	_build_tools()
	_view.camera.add_child(_hands)
	_arms.only_arms = true
	_arms.look = Profile.look
	_view.camera.add_child(_arms)


## The own sleeves and gloves can be seen, too.
func dress(look: Dictionary) -> void:
	_arms.dress(look)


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
	_move_tool(orders.dig)


func use_tool(tool: String) -> void:
	_tool = tool
	for key: String in _tools:
		_tools[key].visible = key == tool


## The crowbar pries, the claw grabs, the grinder shakes.
func _move_tool(digging: bool) -> void:
	var swing := sin(_swing * PI)
	var hand := Vector3(0.27, -0.27, -0.42)
	var turn := Vector3.ZERO
	match _tool:
		"crowbar":
			hand.z -= 0.28 * swing
			turn = Vector3(0.45 - 0.85 * swing, 0.2, 0.1)
		"claw":
			hand.z -= 0.4 * swing
			turn = Vector3(0.14, 0.16, 2.5 * swing)
		"grinder":
			turn = Vector3(0.12, 0.3, -0.45)
			if digging:
				hand += Vector3(randf_range(-0.006, 0.006), randf_range(-0.006, 0.006), -0.1)
	_hands.basis = Basis.from_euler(turn)
	_hands.position = hand - _hands.basis * (Motion.GRIPS[_tool][0] as Vector3)
	var motion := _arms.motion
	motion.hold("r", _tool, _hands.transform)
	if _nozzle.visible:
		motion.hold("l", "nozzle", _nozzle.transform)
	else:
		# Only the grinder needs both hands.
		motion.hold("l", _tool, _hands.transform if _tool == "grinder" else null)


func show_vacuum(owned: bool, running: bool) -> void:
	_nozzle.visible = owned and active
	_nozzle.position = Vector3(-0.3, -0.36, -0.52)
	_nozzle.rotation = Vector3(0.1, -0.16, 0.0)
	if running:
		_nozzle.position += Vector3(randf_range(-0.006, 0.006), randf_range(-0.006, 0.006), -0.06)


func _dig() -> void:
	var from := _view.camera.global_position
	var to := from - _view.camera.global_basis.z * REACH
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit and not hit.collider.collision_layer & Machine.LAYER:
		dig_requested.emit(hit.position)


func _build_tools() -> void:
	for key: String in ["crowbar", "claw", "grinder"]:
		_tools[key] = Junk.model(key)
		_tools[key].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_hands.add_child(_tools[key])
	use_tool("crowbar")
	_nozzle = Junk.model("nozzle")
	_nozzle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_nozzle.visible = false
	_view.camera.add_child(_nozzle)
