class_name ShopMenu
extends Control
## The screen of the shop computer: sell on the left, buy on the right, album at the bottom.

signal buy_pressed(key: String)
signal sell_pressed
signal close_pressed

const FONT := preload("res://fonts/lilita_one.woff2")
const TERMINAL := preload("res://fonts/dejavu_sans_mono.woff2")
## Covers exactly the glass of the computer model behind it.
const AREA := Vector2(1152, 648)
const CORNER := 36
const COLUMNS := 3
const WARES := ["UP_CLAW", "UP_GRINDER", "UP_LAMP", "UP_MAGNET", "UP_VACUUM", "UP_PACK", "UP_DETECTOR", "UP_MACHINE", "UP_DRILL"]
const DESK := Color(0.09, 0.33, 0.36)
const FACE := Color(0.83, 0.8, 0.73)
const PAGE := Color(0.95, 0.93, 0.87)
const TITLE := Color(0.08, 0.2, 0.34)
const INK := Color(0.13, 0.12, 0.11)
const GOLD := Color(1.0, 0.78, 0.26)
const GREEN := Color(0.2, 0.5, 0.2)
const RED := Color(0.7, 0.22, 0.16)
const LEVEL := Color(0.93, 0.55, 0.08)
const GREY := Color(0.5, 0.48, 0.44)
const PHOSPHOR := Color(0.5, 1.0, 0.55)

var _pictures := Pictures.new()
var _cards := {}
var _slots := {}
var _money: Label
var _speech: Label
var _clock: Label
var _album_title: Label
var _list := VBoxContainer.new()
var _sum: Label
var _sell: Button
var _close: Button
## Catches clicks while the camera is still on its way.
var _shield := Control.new()
var _fade: Tween
var _typing: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pictures)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var desk := PanelContainer.new()
	desk.custom_minimum_size = AREA
	desk.add_theme_stylebox_override("panel", _round(DESK, true))
	center.add_child(desk)
	var column := _stack(VBoxContainer.new(), 0)
	desk.add_child(column)
	var margin := MarginContainer.new()
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 14 if side != "bottom" else 8)
	column.add_child(margin)
	var windows := _stack(VBoxContainer.new(), 8)
	margin.add_child(windows)
	var top := _stack(HBoxContainer.new(), 10)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	windows.add_child(top)
	top.add_child(_window(_title(tr("SELL_TITLE")), _build_sell_side()))
	var shop := _window(_title(tr("BUY_TITLE")), _build_buy_side(), true)
	shop.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(shop)
	_album_title = _title("")
	windows.add_child(_window(_album_title, _build_album()))
	column.add_child(_build_taskbar())
	desk.add_child(create_glass(AREA))
	_shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_shield)
	hide()


func _process(_delta: float) -> void:
	if visible:
		_clock.text = Time.get_time_string_from_system().left(5)


func open(game: Game) -> void:
	refresh(game)
	if visible:
		return
	show()
	_speech.text = ""
	_shield.show()
	modulate.a = 0.0
	if _fade:
		_fade.kill()
	_fade = create_tween()
	_fade.tween_property(self, "modulate:a", 1.0, 0.12).set_delay(View.VISIT_TIME)
	_fade.tween_callback(_wake)


func close() -> void:
	if _fade:
		_fade.kill()
	hide()


func say(key: String, amount := -1) -> void:
	_speech.text = "> " + (tr(key) % amount if amount >= 0 else tr(key)) + "█"
	_speech.visible_ratio = 0.0
	if _typing:
		_typing.kill()
	_typing = create_tween()
	_typing.tween_property(_speech, "visible_ratio", 1.0, 0.014 * _speech.text.length())


func refresh(game: Game) -> void:
	_money.text = tr("MONEY") % game.money
	_fill_list(game)
	for key: String in _cards:
		_update_card(key, game)
	_album_title.text = tr("ALBUM") % [Album.count(), Find.specials().size()]
	for key: String in _slots:
		var known := Album.has(key)
		_slots[key].picture.modulate = Color.WHITE if known else Color(0.0, 0.0, 0.0, 0.4)
		_slots[key].label.text = tr(key) if known else "???"
		_slots[key].panel.add_theme_stylebox_override("panel", Bevel.new(PAGE if known else FACE.darkened(0.12), true, 4.0))


func celebrate(key: String) -> void:
	var card: Button = _cards[key].button
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2.ONE * 1.06
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)


## The camera has arrived in front of the screen.
func _wake() -> void:
	_shield.hide()
	say("SAY_HELLO" if _sell.disabled else "SAY_SELL")
	(_close if _sell.disabled else _sell).grab_focus()


func _window(title: Label, content: Control, closable := false) -> Control:
	var window := PanelContainer.new()
	window.add_theme_stylebox_override("panel", Bevel.new(FACE, false, 5.0))
	var column := _stack(VBoxContainer.new(), 5)
	window.add_child(column)
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", _flat(TITLE, 2, 10))
	bar.custom_minimum_size.y = 30
	column.add_child(bar)
	var row := _stack(HBoxContainer.new(), 4)
	bar.add_child(row)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	if closable:
		var button := Button.new()
		button.text = "×"
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(30, 24)
		_dress(button, FACE, INK, 0.0)
		button.add_theme_font_size_override("font_size", 20)
		button.pressed.connect(close_pressed.emit)
		row.add_child(button)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(content)
	return window


func _build_sell_side() -> Control:
	var column := _stack(VBoxContainer.new(), 6)
	column.custom_minimum_size.x = 288
	var page := PanelContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_stylebox_override("panel", Bevel.new(PAGE, true, 8.0))
	column.add_child(page)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	_stack(_list, 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_sum = _label("", 20, INK, FONT)
	_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var indent := StyleBoxEmpty.new()
	indent.content_margin_right = 14
	_sum.add_theme_stylebox_override("normal", indent)
	column.add_child(_sum)
	_sell = _action(tr("SELL_ALL"), GREEN, Color.WHITE, sell_pressed.emit)
	column.add_child(_sell)
	_close = _action(tr("CLOSE"), FACE, INK, close_pressed.emit)
	column.add_child(_close)
	return column


func _build_buy_side() -> Control:
	var grid := GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	for key: String in WARES:
		grid.add_child(_build_card(key))
	return grid


## Picture on the left, text on the right, price in the corner.
func _build_card(key: String) -> Control:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(240, 110)
	_dress(button, PAGE, INK, 6.0)
	button.pressed.connect(buy_pressed.emit.bind(key))
	var row := _stack(HBoxContainer.new(), 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	var picture := _picture(key, 80)
	picture.custom_minimum_size.x = 92
	row.add_child(picture)
	var column := _stack(VBoxContainer.new(), 1)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(column)
	var title := _label(tr(key), 18, INK, FONT)
	column.add_child(title)
	var text := _label(tr(key + "_D"), 13, INK.lightened(0.18))
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	text.add_theme_constant_override("line_spacing", 0)
	column.add_child(text)
	var bottom := _stack(HBoxContainer.new(), 3)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(bottom)
	var steps: int = Shop.ITEMS[key].prices.size()
	var levels: Array[Panel] = []
	for i in steps if steps > 1 else 0:
		var step := Panel.new()
		step.custom_minimum_size = Vector2(12, 12)
		step.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		step.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom.add_child(step)
		levels.append(step)
	var tag := PanelContainer.new()
	tag.size_flags_horizontal = Control.SIZE_EXPAND | Control.SIZE_SHRINK_END
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var price := _label("", 17, Color.WHITE, FONT)
	tag.add_child(price)
	bottom.add_child(tag)
	_cards[key] = {"button": button, "parts": [picture, title, text], "tag": tag, "price": price, "levels": levels}
	return button


func _build_album() -> Control:
	var row := _stack(HBoxContainer.new(), 5)
	for key in Find.specials():
		var slot := PanelContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slot)
		var column := _stack(VBoxContainer.new(), 0)
		slot.add_child(column)
		var picture := _picture(key, 54)
		column.add_child(picture)
		var label := _label("", 12, INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		column.add_child(label)
		_slots[key] = {"panel": slot, "picture": picture, "label": label}
	return row


## Name of the shop, messages, money and time.
func _build_taskbar() -> Control:
	var bar := PanelContainer.new()
	bar.custom_minimum_size.y = 48
	bar.add_theme_stylebox_override("panel", _round(FACE, false))
	var row := _stack(HBoxContainer.new(), 8)
	bar.add_child(row)
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", Bevel.new(TITLE, false, 2.0, 14.0))
	badge.add_child(_label(tr("SHOP_NAME"), 22, GOLD, FONT))
	row.add_child(badge)
	var messages := PanelContainer.new()
	messages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	messages.add_theme_stylebox_override("panel", Bevel.new(Color(0.03, 0.07, 0.05), true, 2.0, 12.0))
	_speech = _label("", 17, PHOSPHOR, TERMINAL)
	_speech.clip_text = true
	messages.add_child(_speech)
	row.add_child(messages)
	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", Bevel.new(Color(0.07, 0.06, 0.04), true, 2.0, 16.0))
	_money = _label("", 26, GOLD, FONT)
	purse.add_child(_money)
	row.add_child(purse)
	_clock = _label("", 17, INK, TERMINAL)
	row.add_child(_clock)
	return bar


## Fine lines and dark corners of an old picture tube.
static func create_glass(area: Vector2) -> Control:
	var glass := ColorRect.new()
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := ShaderMaterial.new()
	look.shader = preload("res://shaders/picture_tube.gdshader")
	look.set_shader_parameter("size", area)
	look.set_shader_parameter("corner", CORNER * area.x / AREA.x)
	glass.material = look
	return glass


func _update_card(key: String, game: Game) -> void:
	var card: Dictionary = _cards[key]
	var level: int = game.owned.get(key, 0)
	for i in card.levels.size():
		card.levels[i].add_theme_stylebox_override("panel", Bevel.new(LEVEL if i < level else FACE, i >= level, 0.0))
	card.price.add_theme_font_size_override("font_size", 17)
	var tint := GREEN
	for part: Control in card.parts:
		part.modulate.a = 0.45 if Shop.is_locked(key, game.owned) else 1.0
	if Shop.is_sold_out(key, game.owned):
		card.price.text = tr("OWNED")
		tint = GREY
	elif Shop.is_locked(key, game.owned):
		card.price.add_theme_font_size_override("font_size", 13)
		card.price.text = tr("NEEDS") % tr(Shop.ITEMS[key].needs)
		tint = GREY
	else:
		var price := Shop.price(key, game.owned)
		card.price.text = tr("MONEY") % price
		tint = GREEN if price <= game.money else RED
	card.tag.add_theme_stylebox_override("panel", Bevel.new(tint, false, 1.0, 10.0))


func _fill_list(game: Game) -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for layer in game.scrap.size():
		if game.scrap[layer] > 0.0:
			var swatch := PanelContainer.new()
			swatch.custom_minimum_size = Vector2(44, 34)
			var pile := TextureRect.new()
			pile.texture = preload("res://textures/junk.jpg")
			pile.modulate = Terrain.LAYERS[layer].color
			pile.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pile.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			swatch.add_theme_stylebox_override("panel", Bevel.new(INK, true, 2.0))
			swatch.add_child(pile)
			_add_row(swatch, tr("KILOS") % [ceili(game.scrap[layer]), tr("SCRAP_%d" % layer)],
				Shop.scrap_value(layer, game.scrap[layer]), INK)
	var amounts := {}
	for key in game.carried:
		amounts[key] = amounts.get(key, 0) + 1
	var keys := amounts.keys()
	keys.sort_custom(func(a: String, b: String) -> bool:
		return amounts[a] * Find.TYPES[a].value > amounts[b] * Find.TYPES[b].value)
	for key: String in keys:
		var tone: Color = Find.RARITY_COLORS[Find.TYPES[key].rarity]
		_add_row(_picture(key, 36), "%d × %s" % [amounts[key], tr(key)], amounts[key] * Find.TYPES[key].value,
			INK if Find.TYPES[key].rarity == Find.Rarity.COMMON else tone.darkened(0.5))
	var total := game.load_value()
	_sell.disabled = total == 0
	if total == 0 and _sell.has_focus():
		_close.grab_focus()
	_sum.text = tr("SUM") % total if total > 0 else ""
	if total == 0:
		var empty := _label(tr("SELL_EMPTY"), 17, INK.lightened(0.2))
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_list.add_child(empty)


func _add_row(icon: Control, text: String, value: int, tone: Color) -> void:
	var row := _stack(HBoxContainer.new(), 8)
	icon.custom_minimum_size.x = 44
	row.add_child(icon)
	var label := _label(text, 16, tone)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.clip_text = true
	row.add_child(label)
	row.add_child(_label(tr("MONEY") % value, 16, INK))
	# Keeps the prices clear of the scroll bar.
	row.add_child(Control.new())
	_list.add_child(row)


func _picture(key: String, height: float) -> TextureRect:
	var picture := TextureRect.new()
	picture.texture = _pictures.get_picture(key)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.custom_minimum_size.y = height
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture


func _action(text: String, tint: Color, tone: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 42
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 20)
	_dress(button, tint, tone, 6.0)
	button.pressed.connect(action)
	return button


## Raised at rest, sunken while it is held down.
func _dress(button: Button, tint: Color, tone: Color, padding: float) -> void:
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(state, tone)
	button.add_theme_color_override("font_disabled_color", Color(FACE.lightened(0.4), 0.8))
	button.add_theme_stylebox_override("normal", Bevel.new(tint, false, padding))
	button.add_theme_stylebox_override("hover", Bevel.new(tint.lightened(0.3), false, padding).with_outline(GOLD))
	button.add_theme_stylebox_override("pressed", Bevel.new(tint.darkened(0.08), true, padding))
	button.add_theme_stylebox_override("focus", Bevel.new(Color.TRANSPARENT, false, padding).with_outline(GOLD))
	button.add_theme_stylebox_override("disabled", Bevel.new(GREY, false, padding))


func _title(text: String) -> Label:
	return _label(text, 17, Color.WHITE, FONT)


func _label(text: String, size: int, tone: Color, font: Font = null) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tone)
	if font:
		label.add_theme_font_override("font", font)
	return label


func _stack(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	return box


func _flat(fill: Color, padding: int, side_padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_content_margin_all(padding)
	box.content_margin_left = side_padding
	return box


## The picture tube has round corners, so the areas at its edge need them too.
func _round(fill: Color, top: bool) -> StyleBoxFlat:
	var box := _flat(fill, 0 if top else 6, 0 if top else 22)
	box.content_margin_right = box.content_margin_left
	box.corner_radius_bottom_left = CORNER
	box.corner_radius_bottom_right = CORNER
	if top:
		box.corner_radius_top_left = CORNER
		box.corner_radius_top_right = CORNER
	return box
