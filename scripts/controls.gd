extends Node
## Registers all input actions for keyboard, mouse and gamepad.

func _enter_tree() -> void:
	_action("left", [KEY_A, KEY_LEFT], [], JOY_AXIS_LEFT_X, -1.0)
	_action("right", [KEY_D, KEY_RIGHT], [], JOY_AXIS_LEFT_X, 1.0)
	_action("up", [KEY_W, KEY_UP], [], JOY_AXIS_LEFT_Y, -1.0)
	_action("down", [KEY_S, KEY_DOWN], [], JOY_AXIS_LEFT_Y, 1.0)
	_action("aim_left", [], [], JOY_AXIS_RIGHT_X, -1.0)
	_action("aim_right", [], [], JOY_AXIS_RIGHT_X, 1.0)
	_action("aim_up", [], [], JOY_AXIS_RIGHT_Y, -1.0)
	_action("aim_down", [], [], JOY_AXIS_RIGHT_Y, 1.0)
	_action("dash", [KEY_SPACE, KEY_SHIFT], [JOY_BUTTON_RIGHT_SHOULDER])
	_action("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_action("fullscreen", [KEY_F11], [])
	_action("shoot", [], [])
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("shoot", click)


func _action(action: String, keys: Array, buttons: Array, axis := -1, direction := 0.0) -> void:
	InputMap.add_action(action, 0.25)
	for key: Key in keys:
		var event := InputEventKey.new()
		event.physical_keycode = key
		InputMap.action_add_event(action, event)
	for button: JoyButton in buttons:
		var event := InputEventJoypadButton.new()
		event.button_index = button
		InputMap.action_add_event(action, event)
	if axis >= 0:
		var event := InputEventJoypadMotion.new()
		event.axis = axis as JoyAxis
		event.axis_value = direction
		InputMap.action_add_event(action, event)
