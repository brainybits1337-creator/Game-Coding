class_name Quality
extends Node
## Lowers the picture quality step by step when the computer cannot keep up.

const LOW_FPS := 40.0
## Seconds that are measured before every decision.
const PERIOD := 4.0

var level := 0
var _time := 0.0
var _frames := 0


## Counts one frame of the running game.
func measure(delta: float) -> void:
	# A long break is a loading or hidden window, not a slow computer.
	if delta > 0.5:
		return
	_time += delta
	_frames += 1
	if _time < PERIOD:
		return
	if _frames / _time < LOW_FPS and level < 3:
		level += 1
		_apply()
	_time = 0.0
	_frames = 0


func _apply() -> void:
	var window := get_viewport()
	match level:
		1:
			window.msaa_3d = Viewport.MSAA_DISABLED
			window.scaling_3d_scale = 0.8
		2:
			for sun: DirectionalLight3D in get_tree().root.find_children("*", "DirectionalLight3D", true, false):
				sun.directional_shadow_max_distance = 16.0
				sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		3:
			window.scaling_3d_scale = 0.6
