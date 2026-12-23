class_name Projectile
extends Node2D
## A spark from the player or a spit from an enemy.

var velocity: Vector2
var damage: float
var pierce: int
var hostile: bool
var life: float
var struck := {}


static func create(origin: Vector2, motion: Vector2, power: float, through: int, enemy: bool) -> Projectile:
	var shot := Projectile.new()
	shot.position = origin
	shot.velocity = motion
	shot.damage = power
	shot.pierce = through
	shot.hostile = enemy
	shot.life = 3.5 if enemy else 0.9
	var color := Color(0.8, 0.25, 1.0) if enemy else Color(1.0, 0.7, 0.3)
	shot.add_child(Glow.create(26.0 if enemy else 22.0, color))
	shot.add_child(Glow.create(8.0, Color.WHITE))
	return shot


func step(delta: float) -> bool:
	position += velocity * delta
	life -= delta
	return life > 0.0
