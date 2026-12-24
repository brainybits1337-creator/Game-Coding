class_name Stage
extends Node3D
## The own worker in front of the heap: the picture behind the main menu.

## In front of the heap, where nobody can dig.
const FLOOR := Vector3(-4.5, -0.05, 13.7)
const FOV := 40.0
## Where the camera stands for the whole worker and for the face, seen from the floor below the worker. For the face
## it stands as high as the eyes.
const WHOLE := Vector3(-0.78, 1.25, 3.05)
const FACE := Vector3(-0.31, -0.03, 1.15)
## The worker turns a little, so that one can see the tool on the shoulder.
const PROUD_TURN := 0.55

var worker := Worker.new()

var _view: View
## Where the worker looks to, seen from the camera. The mouse turns it.
var _turn := 0.0
var _close := false


func _init(view: View) -> void:
	_view = view


func _ready() -> void:
	position = FLOOR
	worker.look = Profile.look
	add_child(worker)
	# The sun stands behind the heap, so the face needs a lamp.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(-1.7, 2.2, 2.0)
	lamp.omni_range = 4.5
	lamp.light_energy = 1.1
	lamp.light_color = Color(1.0, 0.98, 0.95)
	add_child(lamp)
	add_child(_soft_shadow())
	hide()


## The darkness below the soles, so that the worker stands firmly on the ground.
func _soft_shadow() -> MeshInstance3D:
	var fading := Gradient.new()
	fading.colors = PackedColorArray([Color(0.0, 0.0, 0.0, 0.62), Color(0.0, 0.0, 0.0, 0.34), Color(0.0, 0.0, 0.0, 0.0)])
	fading.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	var picture := GradientTexture2D.new()
	picture.gradient = fading
	picture.fill = GradientTexture2D.FILL_RADIAL
	picture.fill_from = Vector2(0.5, 0.5)
	picture.fill_to = Vector2(1.0, 0.5)
	picture.width = 128
	picture.height = 128
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.albedo_texture = picture
	var spot := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(0.95, 0.8)
	spot.mesh = plane
	spot.material_override = look
	spot.position.y = 0.004
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return spot


func _process(delta: float) -> void:
	if visible:
		worker.motion.gaze = _view.camera.global_position
		worker.rotation.y = lerp_angle(worker.rotation.y, PI + _turn, 1.0 - exp(-12.0 * delta))


## In the title the worker shows the crowbar. While getting dressed both hands are free.
func open(proud: bool) -> void:
	var at_once := not visible
	show()
	_turn = PROUD_TURN if proud else 0.12
	if at_once:
		worker.rotation.y = PI + _turn
	worker.motion.proud = proud
	worker.motion.tool = "crowbar" if proud else ""
	look_closely(false, at_once)


func close() -> void:
	hide()


## Brings the camera to the face or back to the whole worker.
func look_closely(closely: bool, at_once := false) -> void:
	_close = closely
	var offset := FACE + Vector3.UP * worker.motion.eye_height() if closely else WHOLE
	var goal := Vector3(offset.x, offset.y - (0.02 if closely else 0.3), 0.0)
	_view.visit(Transform3D(Basis.looking_at(goal - offset), FLOOR + offset), FOV, at_once)


func dress(look: Dictionary) -> void:
	worker.dress(look)
	look_closely(_close)


func turn(amount: float) -> void:
	_turn = wrapf(_turn + amount, -PI, PI)
