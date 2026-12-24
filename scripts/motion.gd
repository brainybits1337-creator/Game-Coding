class_name Motion
## Moves the body of a worker. Nothing is recorded: arms and legs are placed with a little geometry, so the same moves
## fit every body, every tool and every speed. All places are seen from the worker, who looks to -z.

## Where the right and the left hand hold a tool, and how the thumbs point along the handle.
const GRIPS := {
	"crowbar": [Vector3(0.0, 0.0, 0.24), Vector3.FORWARD, Vector3(0.0, 0.0, -0.12), Vector3.FORWARD],
	"claw": [Vector3(0.0, -0.07, 0.45), Vector3(0.0, 0.85, -0.5), Vector3(0.0, 0.0, -0.1), Vector3.FORWARD],
	"grinder": [Vector3(0.0, 0.0, 0.3), Vector3.FORWARD, Vector3(-0.14, 0.0, -0.145), Vector3.RIGHT],
}
## The handle of the suction pipe.
const NOZZLE_GRIP := Vector3(0.0, 0.11, -0.01)
## The seat, the levers and the pedals of the vehicle, seen from the middle of the vehicle. A driver has the same middle.
const SEAT := Vector3(0.0, 0.07, 0.36)
const LEVER := Vector3(0.12, 0.6, -0.22)
const PEDAL := Vector3(0.12, 0.0, -0.1)
## Where the eyes are in a body that stands straight, seen from the hips. The shoulders of the own arms are
## a little further ahead, so that they reach everything in front of the camera.
const EYES := Vector3(0.0, 0.82, -0.03)

# What the worker does. Others may set this at any time, and the body follows softly.
var velocity := Vector3.ZERO
var pitch := 0.0
var falling := false
var driving := false
var typing := false
var digging := false
var sucking := false
## Standing in the title with the tool on the shoulder and a hand on the hip.
var proud := false
## "crowbar", "claw", "grinder", or "" for empty hands.
var tool := "":
	set(value):
		tool = value
		_show(_tools, value)
## Seconds between two strokes.
var stroke := 0.36
## A place in the world that the eyes look at, or null.
var gaze: Variant = null
## Where the helmet sits on the head, or null.
var helmet: Variant = null
var helmet_color := Color.WHITE:
	set(value):
		if value != helmet_color:
			helmet_color = value
			_model("helmet").material_override = Tailor.helmet_material(value)
			_model("helmet").hide()

var _worker: Worker
var _skeleton: Skeleton3D
var _number := {}
var _parent := PackedInt32Array()
## Places of the bones while nothing is bent.
var _rest := PackedVector3Array()
var _tail := PackedVector3Array()
var _at := PackedVector3Array()
var _turned: Array[Basis] = []
## Directions of the hands: along the fingers, out of the palm, and from the little finger to the thumb.
var _hands := {}
var _tools := {}

var _time := randf() * 100.0
var _step := 0.0
var _swing := 0.0
var _blink := 2.0
var _glance := Vector2.ZERO
var _glance_goal := Vector2.ZERO
var _glance_wait := 0.0
var _look := Vector2.ZERO
var _pace := Vector3.ZERO
var _run := 0.0
var _air := 0.0
var _seat := 0.0
var _desk := 0.0
var _dig := 0.0
var _suck := 0.0
var _hold := 0.0


func _init(worker: Worker) -> void:
	_worker = worker


## Must be called whenever the body has changed.
func learn(skeleton: Skeleton3D, places: Array[Vector3]) -> void:
	_skeleton = skeleton
	var count := skeleton.get_bone_count()
	_rest.resize(count)
	_tail.resize(count)
	_at.resize(count)
	_parent.resize(count)
	_turned.resize(count)
	for i in count:
		_number[skeleton.get_bone_name(i)] = i
		_parent[i] = skeleton.get_bone_parent(i)
		_rest[i] = places[i * 2]
		_tail[i] = places[i * 2 + 1]
		_turned[i] = Basis.IDENTITY
	_at = _rest.duplicate()
	for side: String in ["l", "r"]:
		var along := _between("hand_" + side, "middle_01_" + side)
		var thumb := (_between("pinky_01_" + side, "index_01_" + side)).slide(along).normalized()
		var palm := along.cross(thumb) * (1.0 if side == "l" else -1.0)
		_hands[side] = {"along": along, "palm": palm, "thumb": thumb, "size": _length("hand_" + side, "middle_01_" + side)}


## From the soles to the eyes of a worker who stands straight.
func eye_height() -> float:
	return _skeleton.position.y + _rest[_number.eye_l].y * _skeleton.scale.y


func update(delta: float) -> void:
	_time += delta
	_pace = _pace.lerp(velocity, 1.0 - exp(-10.0 * delta))
	var speed := Vector2(_pace.x, _pace.z).length()
	_run = smoothstep(0.2, 2.5, speed)
	_step = fposmod(_step + delta * speed / (0.95 + 0.34 * speed), 1.0)
	_air = move_toward(_air, 1.0 if falling else 0.0, delta * 6.0)
	_seat = 1.0 if driving else 0.0
	_desk = move_toward(_desk, 1.0 if typing else 0.0, delta * 4.0)
	_dig = move_toward(_dig, 1.0 if digging else 0.0, delta * 7.0)
	_suck = move_toward(_suck, 1.0 if sucking else 0.0, delta * 5.0)
	_hold = move_toward(_hold, 1.0 if tool != "" and not typing and not driving else 0.0, delta * 5.0)
	_swing = fposmod(_swing + delta / maxf(stroke, 0.1), 1.0) if _dig > 0.0 else 0.0
	_look_around(delta)
	_place_body()
	_place_legs()
	_place_arms()
	_place_tools()


## Moves only one arm, for the view out of the own eyes. `place` is where the camera sees the tool, or null for a
## hand that is not needed.
func hold(side: String, kind: String, place: Variant) -> void:
	_worker.position = -EYES
	_skeleton.position = Vector3.ZERO
	var out := -1.0 if side == "l" else 1.0
	var shoulder: int = _number["clavicle_" + side]
	_slide(shoulder, Vector3.ZERO)
	if place == null:
		_pose_hand(side, _at[_number["upperarm_" + side]] + Vector3(out * 0.1, -0.5, 0.1), Vector3.DOWN, Vector3(-out, 0.0, 0.0))
		return
	var seen: Transform3D = _skeleton.transform.affine_inverse() * (_worker.transform.affine_inverse() * (place as Transform3D))
	var at := seen.origin
	var thumb := Vector3(-out * 0.12, 1.0, 0.05)
	if kind != "lever":
		var grips: Array = GRIPS.get(kind, [NOZZLE_GRIP, Vector3.FORWARD, NOZZLE_GRIP, Vector3.FORWARD])
		var first := 0 if side == "r" else 2
		at = seen * (grips[first] as Vector3)
		thumb = seen.basis * (grips[first + 1] as Vector3)
	var missing := _grip(side, at, thumb, 1.0)
	if missing.length() > 0.004:
		# Nobody sees the shoulders, so they may come closer.
		_slide(shoulder, missing)
		_grip(side, at, thumb, 1.0)


## Moves a bone away from its place at the body.
func _slide(bone: int, way: Vector3) -> void:
	_at[bone] = _rest[bone] + way
	_skeleton.set_bone_pose_position(bone, _at[bone] - _rest[_parent[bone]])


# ---------------------------------------------------------------- parts of the body

func _place_body() -> void:
	var breath := sin(_time * 1.7)
	var rock := sin(_time * 0.45) * (1.0 - _run) * (1.0 - _seat)
	var bounce := cos(_step * TAU * 2.0)
	var way := _pace.normalized()
	# Whoever runs sideways turns the hips and keeps looking ahead.
	var sideways := 0.0
	if _run > 0.0:
		sideways = atan2(-way.x, absf(way.z) + 0.001) * (1.0 if way.z <= 0.1 else -1.0) * 0.55 * _run
	var stroke_lean := _stroke_lean()
	var hips := Vector3(rock * 0.012, -0.012 - 0.03 * _run + 0.022 * bounce * _run - 0.05 * _dig * (1.0 - _run), 0.0)
	var lean := 0.05 + 0.13 * _run * -way.z + 0.1 * _dig + stroke_lean
	var hip_turn := Basis.from_euler(Vector3(-lean * 0.45, sideways + 0.1 * sin(_step * TAU) * _run, rock * 0.02 + 0.03 * sin(_step * TAU) * _run))
	if driving:
		hips = _from_worker(SEAT)
		hip_turn = Basis(Vector3.RIGHT, 0.12)
		lean = -0.02
	_turn("Root", Basis.IDENTITY)
	_at[_number.pelvis] = _rest[_number.pelvis] + hips
	_turned[_number.pelvis] = hip_turn
	_skeleton.set_bone_pose_position(_number.pelvis, _at[_number.pelvis] - _rest[0])
	_skeleton.set_bone_pose_rotation(_number.pelvis, hip_turn.get_rotation_quaternion())

	var up := _look.y
	var bend := -lean + up * 0.25
	var chest := Vector3(bend, _look.x * 0.2 - 0.12 * sin(_step * TAU) * _run, 0.0)
	for i in 3:
		var share := (i + 1) / 3.0
		var turn := Vector3(lerpf(-lean * 0.45, chest.x + breath * 0.006, share), lerpf(sideways * 0.6, chest.y, share), -rock * 0.012 * share)
		_turn("spine_0%d" % (i + 1), Basis.from_euler(turn))
	_turn("neck_01", Basis.from_euler(Vector3(lerpf(chest.x * 0.6, up, 0.45), _look.x * 0.5, 0.0)))
	_turn("head", Basis.from_euler(Vector3(up, _look.x, 0.0)))
	var eyes := _turned[_number.head] * Basis.from_euler(Vector3(_glance.y, _glance.x, 0.0) * 0.5)
	var lids := clampf(-up * 0.15 - _glance.y * 0.3, -0.05, 0.2) + (0.62 if _blink < 0.13 else 0.0)
	for side: String in ["l", "r"]:
		_turn("eye_" + side, eyes)
		_turn("lid_" + side, _turned[_number.head] * Basis(Vector3.RIGHT, -lids))


func _place_legs() -> void:
	var speed := Vector2(_pace.x, _pace.z).length()
	var way := Vector3(_pace.x, 0.0, _pace.z).normalized()
	for side: String in ["l", "r"]:
		var out := -1.0 if side == "l" else 1.0
		var ankle := _rest[_number["foot_" + side]].y
		var hip := _rest[_number["thigh_" + side]]
		var stand := Vector3(out * 0.125, ankle, 0.02)
		stand.z += out * 0.07 * _dig
		var foot := Vector3(-0.0, out * -0.16, 0.0)
		# One round of the step: on the ground from the front to the back, then through the air to the front again.
		var phase := fposmod(_step + (0.0 if side == "l" else 0.5), 1.0)
		var ground := lerpf(0.58, 0.36, smoothstep(1.5, 4.5, speed))
		var reach := minf(ground * (0.95 + 0.34 * speed) * 0.5, 0.52)
		var along := 0.0
		var lift := 0.0
		var tip := 0.0
		if phase < ground:
			var t := phase / ground
			along = lerpf(reach, -reach, t)
			lift = 0.1 * smoothstep(0.55, 1.0, t)
			tip = lerpf(0.25, 0.0, smoothstep(0.0, 0.2, t)) - 0.75 * smoothstep(0.55, 1.0, t)
		else:
			var t := (phase - ground) / (1.0 - ground)
			along = lerpf(-reach, reach, smoothstep(0.0, 1.0, t))
			lift = 0.1 * (1.0 - t) + sin(t * PI) * lerpf(0.12, 0.3, smoothstep(1.5, 4.5, speed))
			tip = lerpf(-0.75, 0.25, smoothstep(0.1, 0.9, t))
		var place := stand.lerp(Vector3(out * 0.07, ankle + lift, 0.0) + way * along, _run)
		foot.x = tip * _run * absf(way.z)
		# In the air one knee is drawn up.
		place = place.lerp(Vector3(out * 0.12, ankle + (0.3 if side == "l" else 0.1), -0.12 if side == "l" else 0.16), _air)
		foot.x = lerpf(foot.x, -0.35, _air)
		if driving:
			place = _from_worker(Vector3(out * PEDAL.x, PEDAL.y, PEDAL.z))
			foot = Vector3(0.45, 0.0, 0.0)
		var turn := Basis.from_euler(foot)
		var knee := turn * Vector3(out * 0.08, 0.0, -1.0) if not driving else Vector3(out * 0.35, 1.0, -0.6)
		_bend("thigh_" + side, "calf_" + side, "foot_" + side, place, knee, Vector3.FORWARD)
		_turn("foot_" + side, turn)
		_turn("ball_" + side, Basis.from_euler(Vector3(maxf(foot.x, -0.1) if _air < 0.5 else foot.x, foot.y, 0.0)))


func _place_arms() -> void:
	var chest: Basis = _turned[_number.spine_03]
	for side: String in ["l", "r"]:
		var out := -1.0 if side == "l" else 1.0
		var arm := sin(_step * TAU) * -out
		# Hanging or, while running, bent and swinging.
		_turn("clavicle_" + side, chest)
		var shoulder := _at[_number["upperarm_" + side]]
		var rest_place := shoulder + chest * Vector3(out * 0.085, -0.52, -0.045)
		var run_place := shoulder + chest * Vector3(out * 0.05 - 0.07 * out * maxf(arm, 0.0), -0.3 + 0.1 * maxf(arm, 0.0), -0.17 - 0.24 * arm)
		var place := rest_place.lerp(run_place, _run)
		var along := (chest * Vector3(out * -0.04, -1.0, -0.12).lerp(Vector3(-out * 0.25, 0.25 * arm, -1.0), _run)).normalized()
		var palm := chest * Vector3(-out, 0.0, 0.1)
		if _air > 0.0:
			place = place.lerp(shoulder + chest * Vector3(out * 0.32, -0.26, -0.16), _air)
			along = along.lerp(chest * Vector3(out * 0.5, -0.4, -0.6), _air).normalized()
		if _desk > 0.0:
			place = place.lerp(shoulder + Vector3(-out * 0.06, -0.3 + 0.008 * sin(_time * 11.0 + out), -0.36), _desk)
			along = along.lerp(Vector3(-out * 0.2, -0.05, -1.0), _desk).normalized()
			palm = palm.lerp(Vector3.DOWN, _desk)
		if proud and side == "l":
			place = shoulder + chest * Vector3(-0.02, -0.41, -0.02)
			along = chest * Vector3(0.62, -0.45, -0.62).normalized()
			palm = chest * Vector3(0.55, -0.1, 0.65)
		if driving:
			var shake := Vector3(sin(_time * 61.0), sin(_time * 53.0), sin(_time * 47.0)) * (0.004 if digging else 0.0)
			place = _from_worker(Vector3(out * LEVER.x, LEVER.y, LEVER.z)) + shake
			_grip(side, place, Vector3(-out * 0.12, 1.0, 0.05), 1.0)
			continue
		_pose_hand(side, place, along, palm, lerpf(0.3, 0.55, _run))
		_curl(side, lerpf(lerpf(0.28, 0.75, _run), 0.35, _desk))


## The hands reach for the tools after the tools have their place.
func _place_tools() -> void:
	var chest := Transform3D(_turned[_number.spine_03], (_at[_number.upperarm_l] + _at[_number.upperarm_r]) / 2.0)
	var aim := Transform3D(Basis.from_euler(Vector3(clampf(_look.y * 0.8, -0.9, 0.8), _look.x * 0.5, 0.0)), chest.origin)
	if _hold > 0.0 and tool != "":
		var place := aim * _tool_place()
		var grips: Array = GRIPS[tool]
		_tools[tool].transform = _to_worker(place)
		_grip("r", place * grips[0], place.basis * grips[1], _hold)
		if _suck < 0.5 and not proud:
			_grip("l", place * grips[2], place.basis * grips[3], _hold * (1.0 - _suck * 2.0))
	if _suck > 0.0:
		var shake := Vector3(sin(_time * 61.0), sin(_time * 53.0), sin(_time * 47.0)) * 0.003
		var place := aim * Transform3D(Basis.from_euler(Vector3(0.05, -0.1, 0.0)), Vector3(-0.2, -0.36, -0.36) + shake)
		_model("nozzle").transform = _to_worker(place)
		_grip("l", place * NOZZLE_GRIP, place.basis * Vector3.FORWARD, _suck)
	if _tools.has("nozzle"):
		_tools.nozzle.visible = _suck > 0.4
	if _tools.has(tool):
		_tools[tool].visible = _hold > 0.4
	if helmet != null:
		var hat := _model("helmet")
		var head: int = _number.head
		var sits: Transform3D = helmet
		hat.transform = _to_worker(Transform3D(_turned[head], _at[head]) * Transform3D(sits.basis, sits.origin - _rest[head])
			* Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * 0.72), Vector3(0.0, 0.052, 0.01)))
		hat.show()
	elif _tools.has("helmet"):
		_tools.helmet.hide()


# ---------------------------------------------------------------- moves

## How the tool is held, seen from between the shoulders.
func _tool_place() -> Transform3D:
	if proud:
		# The right hand is in front of the chest, the bar lies on the shoulder behind it.
		var bar := Basis.from_euler(Vector3(2.35, 0.12, 0.0))
		return Transform3D(bar, Vector3(0.2, -0.17, -0.24) - bar * (GRIPS[tool][0] as Vector3))
	var carry: Array
	var back: Array
	var hit: Array
	match tool:
		"crowbar":
			carry = [Vector3(0.02, -0.4, -0.3), Vector3(0.55, 0.75, 0.0)]
			back = [Vector3(0.12, 0.02, -0.26), Vector3(1.35, 0.35, 0.2)]
			hit = [Vector3(0.05, -0.3, -0.52), Vector3(-0.35, 0.1, 0.0)]
		"claw":
			carry = [Vector3(0.1, -0.36, -0.28), Vector3(0.4, 0.6, 0.0)]
			back = [Vector3(0.14, -0.3, -0.28), Vector3(0.05, 0.12, 0.0)]
			hit = [Vector3(0.12, -0.24, -0.62), Vector3(-0.05, 0.08, 1.2)]
		_:
			carry = [Vector3(0.06, -0.42, -0.34), Vector3(-0.15, 0.5, 0.0)]
			back = [Vector3(0.08, -0.32, -0.42), Vector3(0.0, 0.2, -0.5)]
			hit = [Vector3(0.05, -0.3, -0.5), Vector3(-0.08, 0.1, -0.5)]
	var share := _hit()
	var at: Vector3 = (carry[0] as Vector3).lerp((back[0] as Vector3).lerp(hit[0], share), _dig)
	var turn := Quaternion.from_euler(carry[1]).slerp(Quaternion.from_euler(back[1]).slerp(Quaternion.from_euler(hit[1]), share), _dig)
	if _dig < 1.0:
		at += Vector3(0.0, 0.015 * cos(_step * TAU * 2.0), 0.0) * _run
	if tool == "grinder" and _dig > 0.5:
		at += Vector3(sin(_time * 61.0), sin(_time * 53.0), sin(_time * 47.0)) * 0.003
	return Transform3D(Basis(turn), at)


## 0 while a stroke is drawn back, 1 when it hits.
func _hit() -> float:
	if tool == "grinder":
		return 0.5 + 0.5 * sin(_time * 3.0)
	return smoothstep(0.35, 0.6, _swing) * (1.0 - smoothstep(0.72, 1.0, _swing))


func _stroke_lean() -> float:
	return (_hit() - 0.4) * 0.16 * _dig if tool == "crowbar" else 0.0


func _look_around(delta: float) -> void:
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(1.8, 5.5)
	_glance_wait -= delta
	if _glance_wait < 0.0:
		_glance_wait = randf_range(1.2, 4.0)
		_glance_goal = Vector2(randf_range(-0.35, 0.35), randf_range(-0.12, 0.1)) if randf() < 0.6 else Vector2.ZERO
	var goal := Vector2(0.0, clampf(pitch, -1.0, 0.9))
	if gaze != null:
		var way: Vector3 = _worker.global_basis.inverse() * (gaze - _worker.to_global(_skeleton.transform * (_at[_number.head] + Vector3(0.0, 0.07, 0.0))))
		var turn := atan2(-way.x, -way.z)
		# Nobody looks over their own back.
		if absf(turn) < 1.5:
			goal = Vector2(clampf(turn, -1.0, 1.0), clampf(atan2(way.y, Vector2(way.x, way.z).length()), -0.5, 0.5))
		_glance_goal = Vector2.ZERO if fposmod(_time, 9.0) < 6.5 else _glance_goal
	elif velocity == Vector3.ZERO and not (digging or sucking or typing or driving) and pitch == 0.0:
		goal += _glance_goal * Vector2(1.2, 0.8)
	_glance = _glance.lerp(_glance_goal, 1.0 - exp(-16.0 * delta))
	_look = _look.lerp(goal, 1.0 - exp(-6.0 * delta))


# ---------------------------------------------------------------- geometry

func _between(from: String, to: String) -> Vector3:
	return (_rest[_number[to]] - _rest[_number[from]]).normalized()


func _length(from: String, to: String) -> float:
	return _rest[_number[from]].distance_to(_rest[_number[to]])


## Turns a bone, seen from the worker and not from its parent.
func _turn(bone: String, turn: Basis) -> void:
	var i: int = _number[bone]
	var parent := _parent[i]
	_turned[i] = turn
	if parent < 0:
		_skeleton.set_bone_pose_rotation(i, turn.get_rotation_quaternion())
		return
	_at[i] = _at[parent] + _turned[parent] * (_rest[i] - _rest[parent])
	_skeleton.set_bone_pose_rotation(i, (_turned[parent].transposed() * turn).get_rotation_quaternion())


## Brings the end of two bones to a place. The joint between them bends towards `side`.
func _bend(upper: String, lower: String, end: String, place: Vector3, side: Vector3, rest_side: Vector3) -> void:
	var start: Vector3 = _at[_parent[_number[upper]]] + _turned[_parent[_number[upper]]] * (_rest[_number[upper]] - _rest[_parent[_number[upper]]])
	var first := _length(upper, lower)
	var second := _length(lower, end)
	var way := place - start
	var far := clampf(way.length(), absf(first - second) + 0.02, first + second - 0.001)
	way = way.normalized()
	side = side.slide(way).normalized()
	var angle := acos(clampf((first * first + far * far - second * second) / (2.0 * first * far), -1.0, 1.0))
	var joint := start + (way * cos(angle) + side * sin(angle)) * first
	var goal := start + way * far
	var axis := way.cross(side)
	var rest_way := _between(upper, end)
	var rest_axis := rest_way.cross(rest_side.slide(rest_way)).normalized()
	_turn(upper, _frame(joint - start, axis) * _frame(_between(upper, lower), rest_axis).transposed())
	_turn(lower, _frame(goal - joint, axis) * _frame(_between(lower, end), rest_axis).transposed())


func _frame(along: Vector3, axis: Vector3) -> Basis:
	var y := along.normalized()
	var x := axis.slide(y).normalized()
	return Basis(x, y, x.cross(y))


## Places the wrist and turns the hand. `along` is the direction of the fingers.
func _pose_hand(side: String, wrist: Vector3, along: Vector3, palm: Vector3, twist := 0.5) -> void:
	var out := -1.0 if side == "l" else 1.0
	var names := ["upperarm_" + side, "lowerarm_" + side, "hand_" + side]
	var chest: Basis = _turned[_number.spine_03]
	var elbow_rest := _rest[_number[names[1]]] - _rest[_number[names[0]]].lerp(_rest[_number[names[2]]], 0.5)
	# The own arms come from the edge of the picture.
	var wide := 1.1 if _worker.only_arms else 0.45
	_bend(names[0], names[1], names[2], wrist, chest * Vector3(out * wide, -1.0, 0.75), elbow_rest)
	var hand: Dictionary = _hands[side]
	var turn := _frame(along, palm) * _frame(hand.along, hand.palm).transposed()
	# The forearm takes over a part of the turn.
	var lower: int = _number[names[1]]
	var bone := _between(names[1], names[2])
	var rest_turn := (_turned[lower].transposed() * turn).get_rotation_quaternion()
	var angle := wrapf(2.0 * atan2(Vector3(rest_turn.x, rest_turn.y, rest_turn.z).dot(bone), rest_turn.w), -PI, PI)
	_turn(names[1], _turned[lower] * Basis(bone, angle * twist))
	_turn(names[2], turn)


## Closes a hand around a handle. `thumb` points along the handle to the side where the thumb is.
## Returns what is missing if the arm is too short.
func _grip(side: String, place: Vector3, thumb: Vector3, share: float) -> Vector3:
	var hand: Dictionary = _hands[side]
	var out := -1.0 if side == "l" else 1.0
	var shoulder := _at[_number["upperarm_" + side]]
	thumb = thumb.normalized()
	# The hand comes from the elbow, which hangs beside the body.
	var along := (place - shoulder - _turned[_number.spine_03] * Vector3(out * 0.12, -0.3, 0.05)).slide(thumb).normalized()
	var palm := along.cross(thumb) * (1.0 if side == "l" else -1.0)
	var turn := _frame(along, palm) * _frame(hand.along, hand.palm).transposed()
	var wrist: Vector3 = place - turn * (hand.along * hand.size * 0.9 + hand.palm * 0.032)
	if share < 1.0:
		var i: int = _number["hand_" + side]
		wrist = _at[i].lerp(wrist, share)
		var mixed := _turned[i].get_rotation_quaternion().slerp(turn.get_rotation_quaternion(), share)
		along = mixed * hand.along
		palm = mixed * hand.palm
	_pose_hand(side, wrist, along, palm)
	_curl(side, lerpf(0.3, 1.0, share))
	return wrist - _at[_number["hand_" + side]]


## 0 is a flat hand, 1 a fist around a handle.
func _curl(side: String, share: float) -> void:
	var hand: Dictionary = _hands[side]
	var axis: Vector3 = (hand.along as Vector3).cross(hand.palm)
	for finger: String in ["index", "middle", "ring", "pinky"]:
		var angle := 0.0
		for i in 3:
			angle += [0.95, 1.15, 0.7][i] * share * (0.92 if finger == "index" else 1.0)
			_turn("%s_0%d_%s" % [finger, i + 1, side], _turned[_number["hand_" + side]] * Basis(axis, angle))
	# The thumb closes around the other side.
	var thumb_axis := (hand.along as Vector3).rotated(axis, 0.5)
	var sign := 1.0 if side == "l" else -1.0
	for i in 3:
		var turn := Basis(thumb_axis, sign * [0.35, 0.6, 0.85][i] * share) * Basis(axis, [0.25, 0.45, 0.8][i] * share)
		_turn("thumb_0%d_%s" % [i + 1, side], _turned[_number["hand_" + side]] * turn)


# ---------------------------------------------------------------- things in the hands

func _from_worker(place: Vector3) -> Vector3:
	return _skeleton.transform.affine_inverse() * place


func _to_worker(place: Transform3D) -> Transform3D:
	return _skeleton.transform * place


func _model(kind: String) -> MeshInstance3D:
	if not _tools.has(kind):
		_tools[kind] = Junk.model(kind)
		_worker.add_child(_tools[kind])
	return _tools[kind]


func _show(models: Dictionary, kind: String) -> void:
	for key: String in GRIPS:
		if models.has(key) and key != kind:
			models[key].hide()
	if kind != "":
		_model(kind)
