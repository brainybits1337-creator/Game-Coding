class_name ShopComputer
extends Node3D
## The computer that buys scrap and sells tools. Its screen faces the positive z axis.

## Size of the glass and its middle above the table, as in tools/junk/shop_models.py.
const SCREEN := Vector2(0.8, 0.45)
const MIDDLE := Vector3(0.0, 0.4, -0.014)
## Camera angle in front of the screen. A small one bends the picture less.
const FOV := 40.0
const FONT := preload("res://fonts/lilita_one.woff2")
const BLINK := 0.7

var _picture := SubViewport.new()
var _hint := PanelContainer.new()
var _time := 0.0


func _ready() -> void:
	add_child(Junk.model("computer"))
	_build_picture()
	var glass := StandardMaterial3D.new()
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glass.albedo_texture = _picture.get_texture()
	# Makes up for the tone mapping, so that the screen shines.
	glass.albedo_color = Color(1.25, 1.25, 1.25)
	glass.disable_fog = true
	var screen := MeshInstance3D.new()
	screen.mesh = Junk.mesh("computer_screen")
	screen.material_override = glass
	add_child(screen)
	var lights := LowPoly.new()
	lights.ball(0.007, Vector3(0.35, 0.122, 0.028), Color(0.45, 1.0, 0.45))
	add_child(lights.bake(true))
	var shine := OmniLight3D.new()
	shine.light_color = Color(0.7, 0.95, 1.0)
	shine.light_energy = 0.25
	shine.omni_range = 1.5
	shine.position = Vector3(0.0, 0.4, 0.4)
	add_child(shine)


func _process(delta: float) -> void:
	_time += delta
	var bright := fmod(_time, BLINK * 2.0) < BLINK
	if bright != (_hint.modulate.a > 0.9):
		_hint.modulate.a = 1.0 if bright else 0.25
		_picture.render_target_update_mode = SubViewport.UPDATE_ONCE


## Where the camera has to be so that the glass covers `area` pixels of a window with this height.
func viewpoint(window_height: float, area: Vector2) -> Transform3D:
	var distance := SCREEN.y * window_height / (2.0 * tan(deg_to_rad(FOV) / 2.0) * area.y)
	return global_transform * Transform3D(Basis.IDENTITY, MIDDLE + Vector3(0.0, 0.0, distance))


## A simple start page that can be read from a few steps away.
func _build_picture() -> void:
	_picture.size = Vector2i(576, 324)
	_picture.disable_3d = true
	_picture.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_picture)
	var desk := ColorRect.new()
	desk.color = ShopMenu.DESK
	desk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.add_child(desk)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desk.add_child(center)
	var window := PanelContainer.new()
	window.custom_minimum_size = Vector2(500, 0)
	window.add_theme_stylebox_override("panel", Bevel.new(ShopMenu.FACE, false, 5.0))
	center.add_child(window)
	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 16)
	window.add_child(column)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Bevel.new(ShopMenu.TITLE, false, 8.0))
	bar.add_child(_line(tr("SHOP_NAME"), 60, ShopMenu.GOLD))
	column.add_child(bar)
	column.add_child(_line(tr("PC_TEXT"), 34, ShopMenu.INK))
	_hint.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_hint.add_theme_stylebox_override("panel", Bevel.new(ShopMenu.GREEN, false, 8.0, 30.0))
	_hint.add_child(_line(tr("PC_HINT"), 40, Color.WHITE))
	column.add_child(_hint)
	column.add_child(Control.new())
	var tube := ShopMenu.create_glass(_picture.size)
	tube.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.add_child(tube)


func _line(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label
