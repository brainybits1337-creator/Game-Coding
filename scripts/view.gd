class_name View
extends Node3D
## Camera and headlamp, shared by walking and driving.

const MOUSE_SPEED := 0.0024
const STICK_SPEED := 2.6
const FOV := 75.0
## Seconds that the camera needs to a place such as the computer and back.
const VISIT_TIME := 0.4

var yaw := 0.0
var pitch := 0.0
## The machine cannot look as steeply as a person on foot.
var pitch_limit := 1.5
var enabled := false
var camera := Camera3D.new()
var lamp := SpotLight3D.new()

var _place := Transform3D.IDENTITY
var _place_fov := FOV
## Glides after the place, if somebody shows another one.
var _shown := Transform3D.IDENTITY
var _shown_fov := FOV
var _visiting := false
## 0 at the eyes, 1 at the visited place.
var _way := 0.0
## Frames in which the mouse is not followed.
var _deaf := 0


func _ready() -> void:
	camera.fov = FOV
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
	_deaf = maxi(_deaf - 1, 0)
	if enabled:
		var stick := Input.get_vector("look_left", "look_right", "look_up", "look_down")
		turn(stick * STICK_SPEED * delta)
	_travel(delta)


func _unhandled_input(event: InputEvent) -> void:
	if enabled and _deaf == 0 and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		turn((event as InputEventMouseMotion).relative * MOUSE_SPEED)


## Some browsers report a big jump right after they have caught the mouse.
func ignore_jump() -> void:
	_deaf = 4


func turn(amount: Vector2) -> void:
	yaw = wrapf(yaw - amount.x, -PI, PI)
	pitch = clampf(pitch - amount.y, -pitch_limit, pitch_limit)
	camera.rotation = Vector3(pitch, yaw, 0.0)


func aim(new_yaw: float, new_pitch: float) -> void:
	yaw = new_yaw
	pitch = new_pitch
	turn(Vector2.ZERO)


## Moves the camera away from the eyes until leave() is called.
func visit(place: Transform3D, fov: float, at_once := false) -> void:
	_place = place
	_place_fov = fov
	if at_once or _way == 0.0:
		_shown = place
		_shown_fov = fov
	_visiting = true
	if at_once:
		_way = 1.0


func leave(at_once := false) -> void:
	_visiting = false
	if at_once and _way > 0.0:
		# The last bit brings the camera exactly back to the eyes.
		_way = 0.001


func follow(point: Vector3) -> void:
	global_position = point


func direction() -> Vector3:
	return -camera.global_basis.z


func _travel(delta: float) -> void:
	if not _visiting and _way == 0.0:
		return
	_way = move_toward(_way, 1.0 if _visiting else 0.0, delta / VISIT_TIME)
	var share := smoothstep(0.0, 1.0, _way)
	var eyes := global_transform * Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0)), Vector3.ZERO)
	var glide := 1.0 - exp(-7.0 * delta)
	_shown = _shown.interpolate_with(_place, glide)
	_shown_fov = lerpf(_shown_fov, _place_fov, glide)
	camera.global_transform = eyes.interpolate_with(_shown, share)
	camera.fov = lerpf(FOV, _shown_fov, share)
