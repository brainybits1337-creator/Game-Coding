class_name Crane
extends Node3D
## The crane of the yard. It turns slowly to and fro, and its magnet carries a wreck that swings below it.

## From the middle of the tower: how high the arm stands, how far out the ropes hang and how long they are.
const TOWER := 11.0
const TROLLEY := Vector3(0.0, 12.28, 14.0)
const LENGTH := 5.0
const MAGNET := 5.57
## Where the arm looks to on average, and how far it turns to both sides.
const HEADING := PI / 4.0
const SWEEP := 0.42
## Seconds for one way, and how long it rests at the ends.
const TURN_TIME := 26.0
const REST := 9.0

var _top := Node3D.new()
var _load := Node3D.new()
var _clock := 0.0
var _swing := Vector2.ZERO
var _speed := Vector2.ZERO
var _before := Vector3.ZERO
var _velocity := Vector3.ZERO


func _ready() -> void:
	var yellow := Yard.metal(Color(0.88, 0.62, 0.12), 0.02)
	add_child(Yard.thing("crane_tower", yellow))
	add_child(Yard.signs("crane_tower"))
	_top.position.y = TOWER
	_top.add_child(Yard.thing("crane_top", yellow))
	_top.add_child(Yard.signs("crane_top"))
	add_child(_top)
	_load.position = TROLLEY - Vector3(0.0, TOWER, 0.0)
	_load.add_child(Yard.thing("crane_magnet", yellow))
	_top.add_child(_load)
	var wreck := Yard.thing("saloon", Yard.metal(Color(0.6, 0.13, 0.1), 0.04))
	wreck.position = Vector3(0.05, -MAGNET - 1.17, 0.1)
	wreck.rotation = Vector3(0.05, 0.9, -0.03)
	_load.add_child(wreck)
	_turn()
	_before = _load.global_position


func _process(delta: float) -> void:
	_clock += delta
	_turn()
	if delta <= 0.0:
		return
	# The load lags behind when the arm starts and swings on when it stops.
	var velocity := (_load.global_position - _before) / delta
	var push := (velocity - _velocity) / delta
	_before = _load.global_position
	_velocity = velocity
	var pull := Vector2(push.x, push.z).limit_length(2.0)
	_speed += (-_swing * 9.8 / LENGTH - _speed * 0.12 - pull / LENGTH) * delta
	_swing = (_swing + _speed * delta).limit_length(0.2)
	var hang := Vector3(_swing.x, -1.0, _swing.y).normalized()
	_load.global_basis = Basis(Quaternion(Vector3.DOWN, hang)) * _top.global_basis


## Up to speed, across, slower again and a rest at the end.
func _turn() -> void:
	var lap := fposmod(_clock, 2.0 * (TURN_TIME + REST))
	var back := lap > TURN_TIME + REST
	var way := smoothstep(0.0, 1.0, clampf((lap - (TURN_TIME + REST if back else 0.0)) / TURN_TIME, 0.0, 1.0))
	_top.rotation.y = HEADING + SWEEP * (1.0 - 2.0 * way if back else 2.0 * way - 1.0)
