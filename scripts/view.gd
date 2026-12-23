class_name View
extends Node3D
## Camera and headlamp, shared by walking and driving.

const MOUSE_SPEED := 0.0024
const STICK_SPEED := 2.6

var yaw := 0.0
var pitch := 0.0
## The machine cannot look as steeply as a person on foot.
var pitch_limit := 1.5
var enabled := false
var camera := Camera3D.new()
var lamp := SpotLight3D.new()


func _ready() -> void:
	camera.fov = 75.0
	camera.near = 0.05
	camera.far = 220.0
	add_child(camera)
	lamp.spot_range = 13.0
	lamp.spot_angle = 48.0
	lamp.spot_attenuation = 0.8
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.93, 0.8)
	lamp.position = Vector3(0.0, 0.15, 0.0)
	camera.add_child(lamp)


func _process(delta: float) -> void:
	if enabled:
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		turn(stick * STICK_SPEED * delta)


func _unhandled_input(event: InputEvent) -> void:
	if enabled and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turn((event as InputEventMouseMotion).relative * MOUSE_SPEED)


func turn(amount: Vector2) -> void:
	yaw = wrapf(yaw - amount.x, -PI, PI)
	pitch = clampf(pitch - amount.y, -pitch_limit, pitch_limit)
	camera.rotation = Vector3(pitch, yaw, 0.0)


func aim(new_yaw: float, new_pitch: float) -> void:
	yaw = new_yaw
	pitch = new_pitch
	turn(Vector2.ZERO)


func follow(point: Vector3) -> void:
	global_position = point


func direction() -> Vector3:
	return -camera.global_basis.z
