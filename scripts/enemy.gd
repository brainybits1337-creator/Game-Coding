class_name Enemy
extends Node2D
## A creature of the dark. The body needs light to be seen, the eyes do not.

signal spat(origin: Vector2, direction: Vector2)

const TYPES := {
	"shade": {"hp": 4.0, "speed": 92.0, "radius": 16.0, "hurt": 14.0, "embers": 1,
		"color": Color(0.45, 0.42, 0.7), "eyes": Color(1.0, 0.35, 0.3)},
	"runner": {"hp": 2.0, "speed": 175.0, "radius": 11.0, "hurt": 9.0, "embers": 1,
		"color": Color(0.35, 0.65, 0.6), "eyes": Color(0.4, 1.0, 0.8)},
	"brute": {"hp": 22.0, "speed": 58.0, "radius": 30.0, "hurt": 26.0, "embers": 5,
		"color": Color(0.6, 0.35, 0.4), "eyes": Color(1.0, 0.75, 0.2)},
	"spitter": {"hp": 7.0, "speed": 80.0, "radius": 17.0, "hurt": 12.0, "embers": 2,
		"color": Color(0.6, 0.4, 0.75), "eyes": Color(0.9, 0.4, 1.0)},
	"boss": {"hp": 420.0, "speed": 66.0, "radius": 64.0, "hurt": 35.0, "embers": 30,
		"color": Color(0.35, 0.25, 0.45), "eyes": Color(1.0, 0.15, 0.15)},
}
const SPIT_RANGE := 330.0

var type: String
var hp: float
var speed: float
var radius: float
var hurt: float
var embers: int
var push := Vector2.ZERO
## Stops one dash from hitting the same enemy on every frame.
var burn_wait := 0.0

var _phase := randf() * TAU
var _spit_wait := randf_range(1.0, 2.5)
var _flash := 0.0
var _eyes := Node2D.new()

static var _unshaded: CanvasItemMaterial


static func create(enemy_type: String, strength: float) -> Enemy:
	var enemy := Enemy.new()
	var data: Dictionary = TYPES[enemy_type]
	enemy.type = enemy_type
	enemy.hp = data.hp * strength
	enemy.speed = data.speed * randf_range(0.9, 1.1)
	enemy.radius = data.radius
	enemy.hurt = data.hurt
	enemy.embers = data.embers
	return enemy


func _ready() -> void:
	if _unshaded == null:
		_unshaded = CanvasItemMaterial.new()
		_unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_eyes.material = _unshaded
	_eyes.draw.connect(_draw_eyes)
	add_child(_eyes)


func step(delta: float, target: Vector2) -> void:
	_phase += delta
	burn_wait -= delta
	_flash = maxf(_flash - delta * 8.0, 0.0)
	var offset := target - position
	var direction := offset.normalized()
	var move := direction
	match type:
		"runner":
			move = direction.rotated(sin(_phase * 5.0) * 0.8)
		"spitter":
			if offset.length() < SPIT_RANGE:
				move = direction.orthogonal() * 0.6
			_spit(delta, direction, offset.length(), 1, 2.3)
		"boss":
			_spit(delta, direction, offset.length(), 14, 2.6)
	position += (move * speed + push) * delta
	push *= exp(-7.0 * delta)

	_eyes.position = direction * radius * 0.25
	scale = Vector2.ONE * (1.0 + 0.05 * sin(_phase * 6.0))
	modulate = Color.WHITE.lerp(Color(4.0, 3.0, 2.0), _flash)


func take(damage: float, from_direction: Vector2) -> bool:
	hp -= damage
	_flash = 1.0
	push += from_direction * 2600.0 / radius
	return hp <= 0.0


func _spit(delta: float, direction: Vector2, distance: float, count: int, wait: float) -> void:
	_spit_wait -= delta
	if _spit_wait > 0.0 or distance > SPIT_RANGE * 1.8:
		return
	_spit_wait = wait
	for i in count:
		spat.emit(position, direction.rotated(TAU * i / count))


func _draw() -> void:
	var points := PackedVector2Array()
	var corners := 18
	for i in corners:
		var spike := 1.0 if i % 2 == 0 else 0.78
		points.append(Vector2.from_angle(TAU * i / corners) * radius * spike * randf_range(0.95, 1.12))
	var color: Color = TYPES[type].color
	draw_colored_polygon(points, color.darkened(0.35))
	draw_circle(Vector2.ZERO, radius * 0.72, color)


func _draw_eyes() -> void:
	var color: Color = TYPES[type].eyes
	for side: float in [-1.0, 1.0]:
		var spot := Vector2(side * radius * 0.32, -radius * 0.1)
		_eyes.draw_circle(spot, radius * 0.26, Color(color, 0.25))
		_eyes.draw_circle(spot, radius * 0.13, color)
