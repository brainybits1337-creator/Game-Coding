class_name Ui
## The look of all menus outside the shop computer: black and yellow like the signs in a scrapyard.

const FONT := preload("res://fonts/lilita_one.woff2")
const YELLOW := Color(1.0, 0.76, 0.12)
const BLACK := Color(0.07, 0.065, 0.06)
const SOFT := Color(0.84, 0.82, 0.78)
const RED := Color(1.0, 0.45, 0.35)


## A black and yellow strip like the ones around a construction site.
class Stripe:
	extends Control

	const WIDTH := 22.0

	func _init(height := 10.0) -> void:
		custom_minimum_size.y = height
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = true

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BLACK)
		var lean := size.y
		for i in range(-1, int(size.x / WIDTH) + 1, 2):
			var x := i * WIDTH
			draw_colored_polygon(PackedVector2Array([
				Vector2(x + lean, 0.0), Vector2(x + lean + WIDTH, 0.0), Vector2(x + WIDTH, size.y), Vector2(x, size.y)]), YELLOW)


## A button with a smaller second line that explains it.
class Choice:
	extends Button

	var _title := Label.new()
	var _detail := Label.new()

	func _init(title: String, detail: String) -> void:
		custom_minimum_size.y = 66.0
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_theme_constant_override("separation", -2)
		lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lines.offset_left = 20.0
		lines.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(lines)
		_title.text = title
		_title.add_theme_font_override("font", FONT)
		_title.add_theme_font_size_override("font_size", 22)
		_detail.text = detail
		_detail.add_theme_font_size_override("font_size", 15)
		lines.add_child(_title)
		lines.add_child(_detail)

	## Buttons are drawn again whenever they light up or go dark.
	func _draw() -> void:
		var lit := has_focus() or is_hovered()
		_title.modulate = BLACK if lit else Color.WHITE
		_detail.modulate = Color(BLACK, 0.85) if lit else SOFT


## Style of all buttons and input fields.
static func create_theme() -> Theme:
	var theme := Theme.new()
	var plain := _box(Color(BLACK, 0.8), 7)
	var lit := _box(YELLOW, 7)
	for type: String in ["Button", "LineEdit"]:
		theme.set_font_size("font_size", type, 22)
	theme.set_font("font", "Button", FONT)
	for state: String in ["normal", "disabled"]:
		theme.set_stylebox(state, "Button", plain)
	for state: String in ["hover", "focus", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "Button", lit)
	theme.set_color("font_color", "Button", Color.WHITE)
	theme.set_color("font_disabled_color", "Button", Color(SOFT, 0.4))
	for state: String in ["font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(state, "Button", BLACK)
	var field := _box(Color(0.0, 0.0, 0.0, 0.7), 0)
	field.set_border_width_all(2)
	field.border_color = Color(SOFT, 0.5)
	var active := field.duplicate() as StyleBoxFlat
	active.border_color = YELLOW
	theme.set_stylebox("normal", "LineEdit", field)
	theme.set_stylebox("focus", "LineEdit", active)
	theme.set_color("font_placeholder_color", "LineEdit", Color(SOFT, 0.5))
	return theme


static func label(text: String, size: int, color := Color.WHITE, fancy := false) -> Label:
	var line := Label.new()
	line.text = text
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style(line, size, color, fancy)
	return line


static func style(line: Label, size: int, color := Color.WHITE, fancy := false) -> void:
	line.add_theme_font_size_override("font_size", size)
	line.add_theme_color_override("font_color", color)
	line.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.85))
	line.add_theme_constant_override("outline_size", 7)
	if fancy:
		line.add_theme_font_override("font", FONT)


static func button(text: String, action: Callable, detail := "") -> Button:
	var knob := Button.new() if detail == "" else Choice.new(text, detail)
	if detail == "":
		knob.text = text
		knob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		knob.custom_minimum_size.y = 50.0
	if action.is_valid():
		knob.pressed.connect(action)
	# Only one button at a time is lit, no matter if it was found with the mouse or with a gamepad.
	knob.mouse_entered.connect(knob.grab_focus)
	return knob


static func _box(color: Color, edge: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = YELLOW
	box.border_width_left = edge
	box.set_corner_radius_all(3)
	box.content_margin_left = 20.0
	box.content_margin_right = 20.0
	box.content_margin_top = 7.0
	box.content_margin_bottom = 7.0
	return box
