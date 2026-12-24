extends Node
## Registers all input actions for keyboard, mouse and gamepad.

func _enter_tree() -> void:
	_action("left", [KEY_A, KEY_LEFT], [], JOY_AXIS_LEFT_X, -1.0)
	_action("right", [KEY_D, KEY_RIGHT], [], JOY_AXIS_LEFT_X, 1.0)
	_action("forward", [KEY_W, KEY_UP], [], JOY_AXIS_LEFT_Y, -1.0)
	_action("back", [KEY_S, KEY_DOWN], [], JOY_AXIS_LEFT_Y, 1.0)
	_action("look_left", [], [], JOY_AXIS_RIGHT_X, -1.0)
	_action("look_right", [], [], JOY_AXIS_RIGHT_X, 1.0)
	_action("look_up", [], [], JOY_AXIS_RIGHT_Y, -1.0)
	_action("look_down", [], [], JOY_AXIS_RIGHT_Y, 1.0)
	_action("dig", [], [], JOY_AXIS_TRIGGER_RIGHT, 1.0)
	_action("suck", [KEY_Q], [], JOY_AXIS_TRIGGER_LEFT, 1.0)
	_action("jump", [KEY_SPACE], [JOY_BUTTON_A])
	_action("use", [KEY_E], [JOY_BUTTON_X])
	_action("winch", [KEY_F], [JOY_BUTTON_Y])
	_action("pause", [KEY_ESCAPE, KEY_P], [JOY_BUTTON_START])
	_action("fullscreen", [KEY_F11], [])
	_click("dig", MOUSE_BUTTON_LEFT)
	_click("suck", MOUSE_BUTTON_RIGHT)


func _click(action: String, button: MouseButton) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = button
	InputMap.action_add_event(action, click)


func _action(action: String, keys: Array, buttons: Array, axis := -1, direction := 0.0) -> void:
	InputMap.add_action(action, 0.2)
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
