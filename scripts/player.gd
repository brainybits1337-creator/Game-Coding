class_name Player
extends Node2D
## The ember. Its light is health, ammunition and field of view at once.

signal fired(origin: Vector2, direction: Vector2)
signal died

const RADIUS := 13.0
const DRAIN := 1.1
const DASH_COST := 6.0
const DASH_TIME := 0.16
const DASH_COOLDOWN := 0.8
const DASH_SPEED := 950.0
const HURT_TIME := 0.7

var max_light := 100.0
var light := 100.0
var speed := 235.0
var damage := 2.0
var fire_delay := 0.2
var shot_cost := 0.9
var shots := 1
var pierce := 0
var magnet := 90.0
var dash_damage := 0.0

var safe_time := 0.0
var dash_left := 0.0
var velocity := Vector2.ZERO
var facing := Vector2.RIGHT

## Set by automated tests to steer without real input devices.
var pilot: Callable

var _fire_wait := 0.0
var _dash_wait := 0.0
var _time := 0.0
var _lamp := PointLight2D.new()
var _halo := Glow.create(70.0, Color(1.0, 0.55, 0.2, 0.8))
var _core := Glow.create(20.0, Color(1.0, 0.9, 0.7))


func _ready() -> void:
	_lamp.texture = Glow.texture_radial()
	_lamp.color = Color(1.0, 0.72, 0.42)
	_lamp.energy = 1.5
	add_child(_lamp)
	add_child(_halo)
	add_child(_core)
	_update_look()


func step(delta: float) -> void:
	_time += delta
	_fire_wait -= delta
	_dash_wait -= delta
	safe_time -= delta

	var orders := _read_input()
	var move: Vector2 = orders.move
	if orders.aim != Vector2.ZERO:
		facing = orders.aim

	if dash_left > 0.0:
		dash_left -= delta
	else:
		velocity = velocity.lerp(move * speed, 1.0 - exp(-14.0 * delta))
		if orders.dash and _dash_wait <= 0.0 and light > DASH_COST:
			_dash(move if move != Vector2.ZERO else facing)
	position += velocity * delta

	if orders.shoot and _fire_wait <= 0.0 and light > shot_cost:
		_fire_wait = fire_delay
		light -= shot_cost
		fired.emit(position, facing)

	light -= DRAIN * delta
	if light <= 0.0:
		light = 0.0
		died.emit()
	_update_look()


func hurt(amount: float, from: Vector2) -> bool:
	if safe_time > 0.0 or dash_left > 0.0:
		return false
	safe_time = HURT_TIME
	light = maxf(light - amount, 0.0)
	velocity = (position - from).normalized() * 480.0
	return true


func feed(amount: float) -> void:
	light = minf(light + amount, max_light)


func sight() -> float:
	return lerpf(130.0, 560.0, light / max_light)


func _dash(direction: Vector2) -> void:
	light -= DASH_COST
	dash_left = DASH_TIME
	_dash_wait = DASH_COOLDOWN
	velocity = direction.normalized() * DASH_SPEED
	Sfx.play("dash")


func _read_input() -> Dictionary:
	if pilot.is_valid():
		return pilot.call()
	var stick := Input.get_vector("aim_left", "aim_right", "aim_up", "aim_down")
	var aim := stick.normalized()
	if stick == Vector2.ZERO and Input.is_action_pressed("shoot"):
		aim = (get_global_mouse_position() - global_position).normalized()
	return {
		"move": Input.get_vector("left", "right", "up", "down"),
		"aim": aim,
		"shoot": aim != Vector2.ZERO,
		"dash": Input.is_action_just_pressed("dash"),
	}


func _update_look() -> void:
	var flicker := 1.0 + 0.025 * sin(_time * 11.0) + 0.015 * sin(_time * 27.0)
	_lamp.texture_scale = sight() * flicker / 128.0
	_halo.set_radius(lerpf(35.0, 85.0, light / max_light) * flicker)
	_core.visible = safe_time <= 0.0 or fmod(safe_time, 0.14) > 0.05
