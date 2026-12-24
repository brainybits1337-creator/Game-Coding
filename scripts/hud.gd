class_name Hud
extends CanvasLayer
## Status display during the game and the screen of the shop computer.

const GOLD := Color(1.0, 0.82, 0.4)
const SOFT := Color(0.82, 0.8, 0.76)

var shop := ShopMenu.new()

var _status := Control.new()
var _money := Label.new()
var _pack := Label.new()
var _scrap := Label.new()
var _depth := Label.new()
var _detector := ProgressBar.new()
var _prompt := Label.new()
var _toast := Label.new()
var _saved := Ui.label("SAVED", 18, SOFT)
var _toast_left := 0.0
var _saved_left := 0.0


func _ready() -> void:
	_status.set_anchors_preset(Control.PRESET_FULL_RECT)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.hide()
	add_child(_status)
	_place(_money, 34, Control.PRESET_TOP_LEFT, Vector2(28, 18), GOLD)
	_money.add_theme_font_override("font", Ui.FONT)
	_toast.add_theme_font_override("font", Ui.FONT)
	_place(_pack, 20, Control.PRESET_TOP_LEFT, Vector2(28, 66))
	_place(_scrap, 20, Control.PRESET_TOP_LEFT, Vector2(28, 94))
	_place(_depth, 20, Control.PRESET_TOP_LEFT, Vector2(28, 122))
	_place(_prompt, 24, Control.PRESET_CENTER_BOTTOM, Vector2(0, -150))
	_place(_toast, 26, Control.PRESET_CENTER_TOP, Vector2(0, 160), GOLD)
	var name_label := Label.new()
	_place(name_label, 16, Control.PRESET_CENTER_BOTTOM, Vector2(0, -74), SOFT)
	name_label.text = "DETECTOR"
	_detector.show_percentage = false
	_detector.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detector.add_theme_stylebox_override("background", _flat(Color(0.08, 0.07, 0.06, 0.75)))
	_detector.add_theme_stylebox_override("fill", _flat(Color(0.35, 0.95, 0.5)))
	_status.add_child(_detector)
	_detector.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_detector.offset_left = -150
	_detector.offset_right = 150
	_detector.offset_top = -44
	_detector.offset_bottom = -30
	var cross := ColorRect.new()
	cross.color = Color(1, 1, 1, 0.75)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_child(cross)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.offset_left = -2
	cross.offset_top = -2
	cross.offset_right = 2
	cross.offset_bottom = 2

	_saved.modulate.a = 0.0
	add_child(_saved)
	_saved.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, 24)
	add_child(shop)


func _process(delta: float) -> void:
	_toast_left -= delta
	_toast.modulate.a = clampf(_toast_left, 0.0, 1.0)
	_saved_left -= delta
	_saved.modulate.a = clampf(_saved_left, 0.0, 1.0)


func update_status(game: Game, depth: float, signal_strength: float) -> void:
	_money.text = tr("MONEY") % game.money
	var carried := game.carried.size()
	var capacity := Shop.capacity(game.owned)
	var kilos := game.scrap_kilos()
	var limit := Shop.scrap_capacity(game.owned)
	_scrap.text = tr("SCRAP") % [kilos, limit]
	_scrap.modulate = Color(1.0, 0.5, 0.4) if kilos >= limit else Color.WHITE
	_pack.text = tr("PACK") % [carried, capacity]
	_pack.modulate = Color(1.0, 0.5, 0.4) if carried >= capacity else Color.WHITE
	_depth.text = tr("DEPTH") % int(maxf(depth, 0.0))
	_detector.value = signal_strength * 100.0


func prompt(text: String) -> void:
	_prompt.text = text


func toast(text: String, color := GOLD) -> void:
	_toast.add_theme_color_override("font_color", color)
	_toast.text = text
	_toast_left = 3.0


func show_saved() -> void:
	_saved_left = 2.0


func show_status() -> void:
	shop.close()
	_status.show()


func hide_status() -> void:
	shop.close()
	_status.hide()


func show_shop(game: Game) -> void:
	_status.hide()
	shop.open(game)


func _place(label: Label, size: int, preset: Control.LayoutPreset, offset: Vector2, color := Color.WHITE) -> void:
	Ui.style(label, size, color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_child(label)
	label.set_anchors_preset(preset)
	if preset != Control.PRESET_TOP_LEFT:
		label.grow_horizontal = Control.GROW_DIRECTION_BOTH
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.offset_left = offset.x
	label.offset_right = offset.x
	label.offset_top = offset.y
	label.offset_bottom = offset.y


func _flat(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(5)
	return box
