class_name Hud
extends CanvasLayer
## Status display and all menus.

signal start_pressed
signal resume_pressed
signal upgrade_chosen(key: String)

const GOLD := Color(1.0, 0.78, 0.45)

var _status := Control.new()
var _light := ProgressBar.new()
var _level := ProgressBar.new()
var _level_label := Label.new()
var _clock := Label.new()
var _notice := Label.new()
var _menu := ColorRect.new()
var _box := VBoxContainer.new()
var _choices: Array[String] = []
var _notice_left := 0.0


func _ready() -> void:
	_status.set_anchors_preset(Control.PRESET_FULL_RECT)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_status)
	_bar(_light, 24.0, 22.0, Color(1.0, 0.6, 0.2))
	_bar(_level, 52.0, 8.0, Color(0.45, 0.75, 1.0))
	_style(_level_label, 16)
	_level_label.position = Vector2(24, 64)
	_status.add_child(_level_label)
	_style(_clock, 22)
	_clock.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_clock.offset_top = 20
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_child(_clock)
	_style(_notice, 38)
	_notice.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_notice.offset_top = 110
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_child(_notice)

	_menu.color = Color(0.01, 0.01, 0.03, 0.72)
	_menu.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu.add_child(center)
	_box.add_theme_constant_override("separation", 14)
	center.add_child(_box)


func _process(delta: float) -> void:
	_notice_left -= delta
	_notice.modulate.a = clampf(_notice_left, 0.0, 1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	if _choices.is_empty() or not event.is_pressed() or event.is_echo():
		return
	var index: int = (event as InputEventKey).physical_keycode - KEY_1
	if index >= 0 and index < _choices.size():
		_choose(_choices[index])


func update_status(player: Player, xp: float, level: int, time_left: float) -> void:
	_light.size.x = 2.6 * player.max_light
	_light.max_value = player.max_light
	_light.value = player.light
	_light.modulate = Color(1.0, 0.45, 0.4) if player.light < 25.0 else Color.WHITE
	_level.value = xp * 100.0
	_level_label.text = tr("LEVEL") % level
	_clock.text = tr("DAWN") % format_time(time_left)


func notice(key: String) -> void:
	_notice.text = tr(key)
	_notice_left = 3.5


func hide_menu() -> void:
	_menu.hide()
	_status.show()
	_choices = []


func show_title() -> void:
	_open("TITLE", 76)
	_status.hide()
	_text(tr("SUBTITLE"), 24)
	_button(tr("START"), start_pressed.emit).grab_focus()
	_quit_button()
	_text(tr("HELP"), 16, Color(0.7, 0.7, 0.78))


func show_pause() -> void:
	_open("PAUSED", 52)
	_button(tr("RESUME"), resume_pressed.emit).grab_focus()
	_button(tr("RESTART"), start_pressed.emit)
	_quit_button()
	_text(tr("HELP"), 16, Color(0.7, 0.7, 0.78))


func show_end(won: bool, time: float, kills: int, best: float) -> void:
	_open("WON" if won else "LOST", 48)
	_text(tr("RESULT") % [format_time(time), kills, format_time(best)], 22)
	_button(tr("RESTART"), start_pressed.emit).grab_focus()
	_quit_button()


func show_upgrades(keys: Array[String]) -> void:
	_open("CHOOSE", 40)
	_choices = keys
	for i in keys.size():
		var key := keys[i]
		var label := "%d   %s\n%s" % [i + 1, tr(key), tr(key + "_D")]
		var button := _button(label, _choose.bind(key))
		button.custom_minimum_size = Vector2(520, 84)
		if i == 0:
			button.grab_focus()


static func format_time(seconds: float) -> String:
	var whole := int(ceilf(maxf(seconds, 0.0)))
	return "%d:%02d" % [whole / 60, whole % 60]


func _choose(key: String) -> void:
	_choices = []
	upgrade_chosen.emit(key)


func _open(title: String, size: int) -> void:
	for child in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_choices = []
	_menu.show()
	_text(tr(title), size, GOLD)


func _text(text: String, size: int, color := Color.WHITE) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style(label, size)
	label.add_theme_color_override("font_color", color)
	_box.add_child(label)


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 56)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	_box.add_child(button)
	return button


func _quit_button() -> void:
	if not OS.has_feature("web"):
		_button(tr("QUIT"), get_tree().quit)


func _style(label: Label, size: int) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)


func _bar(bar: ProgressBar, top: float, height: float, color: Color) -> void:
	bar.show_percentage = false
	bar.position = Vector2(24, top)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.1, 0.16, 0.85)
	back.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", back)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_font_size_override("font_size", 1)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_child(bar)
	bar.size = Vector2(260, height)
