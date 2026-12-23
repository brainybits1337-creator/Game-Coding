class_name Ember
extends Node2D
## Dropped by enemies. Feeds light and experience.

const LIGHT := 5.0
const LIFE := 14.0

var life := LIFE
var drift := Vector2.from_angle(randf() * TAU) * randf_range(40.0, 150.0)
var pulled := false

var _glow := Glow.create(24.0, Color(1.0, 0.5, 0.15))


func _ready() -> void:
	add_child(_glow)
	add_child(Glow.create(7.0, Color(1.0, 0.95, 0.8)))


## Returns true once the player has collected this ember.
func step(delta: float, player: Player) -> bool:
	life -= delta
	var offset := player.position - position
	pulled = pulled or offset.length() < player.magnet
	if pulled:
		drift = drift.lerp(offset.normalized() * 620.0, 1.0 - exp(-9.0 * delta))
	else:
		drift *= exp(-4.0 * delta)
	position += drift * delta
	modulate.a = clampf(life / 3.0, 0.0, 1.0)
	_glow.set_radius(24.0 + 4.0 * sin(life * 7.0))
	return offset.length() < Player.RADIUS + 12.0
