class_name Partner
extends Node3D
## The other player, as this computer shows them. Their computer reports many times a second what they do.

enum { DRIVING = 1, SUCKING = 2, DIGGING = 4, FULL = 8, SHOPPING = 16 }

var title := ""
## Tells the same person apart from others the next time they join.
var id := ""
var effects := DigEffects.new()
var worker := Worker.new()

var _game: Game
var _at := Vector3.ZERO
var _turn := Vector2.ZERO
var _flags := 0
## Nothing is shown before the first report.
var _known := false


func _init(game: Game, new_id: String, new_title: String, look: Dictionary) -> void:
	_game = game
	id = new_id
	title = new_title
	worker.look = look


func _ready() -> void:
	add_child(worker)
	add_child(effects)
	worker.add_child(effects.stream)
	hide()


func _process(delta: float) -> void:
	if not _known:
		return
	var driving := is_doing(DRIVING)
	if driving and _game.machine:
		_game.machine.follow([_at, Vector3(_turn.y, _turn.x, 0.0)], is_doing(DIGGING))
		global_position = _game.machine.global_position
	else:
		var way := _at - global_position
		global_position += way if way.length() > 6.0 else way * (1.0 - exp(-14.0 * delta))
	worker.rotation.y = lerp_angle(worker.rotation.y, _turn.x, 1.0 - exp(-14.0 * delta))
	effects.stream.emitting = is_doing(SUCKING)


func take_report(at: Vector3, turn: Vector2, flags: int) -> void:
	_at = at
	_turn = turn
	_flags = flags
	if not _known:
		_known = true
		global_position = at
		show()


func is_doing(what: int) -> bool:
	return _flags & what != 0


## What this player attracts. Only their own computer decides what they really get.
func create_pull() -> LooseScrap.Pull:
	var direction := Vector3.FORWARD.rotated(Vector3.RIGHT, _turn.y).rotated(Vector3.UP, _turn.x)
	var pull := _game.create_pull(global_position, direction, is_doing(DRIVING), is_doing(SUCKING))
	pull.mine = false
	pull.space = 0.0 if is_doing(FULL) or not _known else INF
	return pull
