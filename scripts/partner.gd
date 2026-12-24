class_name Partner
extends Node3D
## The other player, as this computer shows them. Their computer reports many times a second what they do.

enum { DRIVING = 1, SUCKING = 2, DIGGING = 4, FULL = 8, SHOPPING = 16, FALLING = 32 }

## The reported place is the middle of a person.
const FEET := 0.85

var title := ""
## Tells the same person apart from others the next time they join.
var id := ""
var effects := DigEffects.new()
var worker := Worker.new()

var _game: Game
## Moves with the eyes and carries the headlamp and the stream of the vacuum.
var _eyes := Node3D.new()
var _lamp := SpotLight3D.new()
var _name := Label3D.new()
var _hum := AudioStreamPlayer3D.new()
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
	_eyes.position = Vector3(0.0, FEET + Player.EYES, 0.0)
	worker.add_child(_eyes)
	_eyes.add_child(effects.stream)
	_lamp.spot_range = 13.0
	_lamp.spot_angle = 42.0
	_lamp.light_color = Color(1.0, 0.93, 0.8)
	_eyes.add_child(_lamp)
	_name.text = title
	_name.font = Ui.FONT
	_name.font_size = 44
	_name.outline_size = 14
	_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# Two people who dig in different tunnels can find each other by the name.
	_name.no_depth_test = true
	_name.fixed_size = true
	_name.pixel_size = 0.0007
	add_child(_name)
	_hum.stream = Sfx.hum
	_hum.unit_size = 4.0
	_hum.volume_db = -6.0
	worker.add_child(_hum)
	hide()


func _process(delta: float) -> void:
	if not _known:
		return
	var smooth := 1.0 - exp(-14.0 * delta)
	var before := global_position
	var driving := is_doing(DRIVING) and _game.machine != null
	if driving:
		_game.machine.follow([_at, Vector3(_turn.y, _turn.x, 0.0)], is_doing(DIGGING))
		global_position = _game.machine.global_position
		worker.global_transform = _game.machine.body_place()
	else:
		var way := _at - global_position
		global_position += way if way.length() > 6.0 else way * smooth
		worker.position = Vector3.DOWN * FEET
		worker.rotation = Vector3(0.0, lerp_angle(worker.rotation.y, _turn.x, smooth), 0.0)
	var motion := worker.motion
	motion.tool = Shop.tool_name(_game.owned)
	motion.stroke = Shop.hand_tool(_game.owned).delay
	motion.driving = driving
	motion.digging = is_doing(DIGGING)
	motion.sucking = is_doing(SUCKING) and not driving
	motion.typing = is_doing(SHOPPING)
	motion.falling = is_doing(FALLING)
	motion.pitch = 0.0 if driving else _turn.y
	motion.velocity = Vector3.ZERO if driving else (worker.global_basis.inverse() * (global_position - before) / maxf(delta, 0.001)).limit_length(7.0)
	_eyes.rotation.x = 0.0 if driving else _turn.y
	_name.position.y = 1.5 if driving else 1.08
	_lamp.light_energy = (5.5 if _game.owned.has("UP_LAMP") else 3.0) * clampf(-global_position.y / 2.5, 0.0, 1.0)
	_lamp.visible = _lamp.light_energy > 0.0
	effects.stream.emitting = is_doing(SUCKING)
	if is_doing(SUCKING) != _hum.playing:
		_hum.playing = is_doing(SUCKING)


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
