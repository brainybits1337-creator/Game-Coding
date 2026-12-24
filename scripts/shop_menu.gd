class_name ShopMenu
extends ColorRect
## The shop window: sell on the left, buy on the right, album at the bottom.

signal buy_pressed(key: String)
signal sell_pressed
signal close_pressed

const FONT := preload("res://fonts/lilita_one.woff2")
const ROWS := [["UP_SHOVEL", "UP_HAMMER", "UP_MAGNET", "UP_VACUUM", "UP_PACK"], ["UP_LAMP", "UP_DETECTOR", "UP_MACHINE", "UP_DRILL"]]
const WOOD := Color(0.36, 0.23, 0.14)
const WOOD_DARK := Color(0.22, 0.13, 0.08)
const PAPER := Color(0.97, 0.9, 0.76)
const INK := Color(0.28, 0.16, 0.09)
const GOLD := Color(1.0, 0.78, 0.26)
const GREEN := Color(0.27, 0.56, 0.24)
const RED := Color(0.72, 0.27, 0.2)
const LEVEL := Color(0.93, 0.58, 0.1)
const GREY := Color(0.5, 0.45, 0.4)

var _pictures := Pictures.new()
var _cards := {}
var _slots := {}
var _money: Label
var _speech: Label
var _album_title: Label
var _list := VBoxContainer.new()
var _sum: Label
var _sell: Button
var _close: Button


func _ready() -> void:
	color = Color(0.05, 0.03, 0.02, 0.62)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_pictures)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var board := PanelContainer.new()
	board.custom_minimum_size = Vector2(1200, 676)
	board.add_theme_stylebox_override("panel", _style(WOOD, 14, WOOD_DARK, 6, 18))
	center.add_child(board)
	var column := _stack(VBoxContainer.new(), 12)
	board.add_child(column)
	column.add_child(_build_header())
	var middle := _stack(HBoxContainer.new(), 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(middle)
	middle.add_child(_build_sell_side())
	middle.add_child(_build_buy_side())
	column.add_child(_build_album())
	hide()


func open(game: Game) -> void:
	show()
	refresh(game)
	say("SAY_HELLO" if _sell.disabled else "SAY_SELL")
	(_close if _sell.disabled else _sell).grab_focus()


func say(key: String, amount := -1) -> void:
	_speech.text = "„%s“" % (tr(key) % amount if amount >= 0 else tr(key))


func refresh(game: Game) -> void:
	_money.text = tr("MONEY") % game.money
	_fill_list(game)
	for key: String in _cards:
		_update_card(key, game)
	_album_title.text = tr("ALBUM") % [Album.count(), Find.specials().size()]
	for key: String in _slots:
		var known := Album.has(key)
		_slots[key].picture.modulate = Color.WHITE if known else Color(0.0, 0.0, 0.0, 0.45)
		_slots[key].label.text = tr(key) if known else "???"
		_slots[key].panel.add_theme_stylebox_override("panel",
			_style(PAPER if known else Color(0.62, 0.5, 0.38), 8, GOLD if known else WOOD_DARK, 2, 4))


func celebrate(key: String) -> void:
	var card: Button = _cards[key].button
	card.pivot_offset = card.size / 2.0
	card.scale = Vector2.ONE * 1.08
	create_tween().tween_property(card, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK)


func _build_header() -> Control:
	var row := _stack(HBoxContainer.new(), 24)
	row.custom_minimum_size.y = 52
	row.add_child(_label(tr("SHOP_NAME"), 42, GOLD, true))
	_speech = _label("", 18, PAPER)
	_speech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_speech)
	var purse := PanelContainer.new()
	purse.add_theme_stylebox_override("panel", _style(WOOD_DARK, 22, GOLD, 2, 6, 20))
	_money = _label("", 28, GOLD, true)
	purse.add_child(_money)
	row.add_child(purse)
	return row


func _build_sell_side() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 310
	panel.add_theme_stylebox_override("panel", _style(PAPER, 10, WOOD_DARK, 3, 14))
	var column := _stack(VBoxContainer.new(), 8)
	panel.add_child(column)
	column.add_child(_label(tr("SELL_TITLE"), 24, INK, true))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_stack(_list, 4)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	_sum = _label("", 20, INK, true)
	_sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	column.add_child(_sum)
	_sell = _action(tr("SELL_ALL"), GREEN, sell_pressed.emit)
	column.add_child(_sell)
	_close = _action(tr("CLOSE"), WOOD, close_pressed.emit)
	column.add_child(_close)
	return panel


func _build_buy_side() -> Control:
	var column := _stack(VBoxContainer.new(), 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for keys: Array in ROWS:
		var row := _stack(HBoxContainer.new(), 12)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(row)
		for key: String in keys:
			row.add_child(_build_card(key))
	return column


func _build_card(key: String) -> Control:
	var button := Button.new()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	button.custom_minimum_size = Vector2(150, 200)
	if key == "UP_MACHINE":
		button.size_flags_stretch_ratio = 1.35
	button.add_theme_stylebox_override("normal", _style(PAPER, 10, WOOD_DARK, 3, 8))
	button.add_theme_stylebox_override("hover", _style(PAPER.lightened(0.45), 10, GOLD, 4, 8))
	button.add_theme_stylebox_override("pressed", _style(PAPER.darkened(0.08), 10, GOLD, 4, 8))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, 10, GOLD, 4, 8))
	button.pressed.connect(buy_pressed.emit.bind(key))
	var column := _stack(VBoxContainer.new(), 2)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 9)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(column)
	var picture := _picture(key, 84)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(picture)
	var title := _label(tr(key), 18, INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var steps: int = Shop.ITEMS[key].prices.size()
	var levels: Array[ColorRect] = []
	if steps > 1:
		var bar := _stack(HBoxContainer.new(), 3)
		bar.alignment = BoxContainer.ALIGNMENT_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(bar)
		for i in steps:
			var step := ColorRect.new()
			step.custom_minimum_size = Vector2(18, 7)
			step.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bar.add_child(step)
			levels.append(step)
	var text := _label(tr(key + "_D"), 13, INK.lightened(0.15))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.y = 40
	column.add_child(text)
	var tag := PanelContainer.new()
	tag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var price := _label("", 17, Color.WHITE, true)
	tag.add_child(price)
	column.add_child(tag)
	_cards[key] = {"button": button, "content": column, "tag": tag, "price": price, "levels": levels}
	return button


func _build_album() -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(WOOD_DARK, 10, WOOD_DARK, 0, 10))
	var row := _stack(HBoxContainer.new(), 8)
	panel.add_child(row)
	_album_title = _label("", 20, GOLD, true)
	_album_title.custom_minimum_size.x = 122
	_album_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_album_title)
	for key in Find.specials():
		var slot := PanelContainer.new()
		slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(slot)
		var column := _stack(VBoxContainer.new(), 0)
		slot.add_child(column)
		var picture := _picture(key, 62)
		column.add_child(picture)
		var label := _label("", 12, INK)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.clip_text = true
		column.add_child(label)
		_slots[key] = {"panel": slot, "picture": picture, "label": label}
	return panel


func _update_card(key: String, game: Game) -> void:
	var card: Dictionary = _cards[key]
	var level: int = game.owned.get(key, 0)
	for i in card.levels.size():
		card.levels[i].color = LEVEL if i < level else Color(INK, 0.22)
	card.content.modulate = Color.WHITE
	card.price.add_theme_font_size_override("font_size", 17)
	var tint := GREEN
	if Shop.is_sold_out(key, game.owned):
		card.price.text = tr("OWNED")
		tint = GREY
	elif Shop.is_locked(key, game.owned):
		card.price.add_theme_font_size_override("font_size", 13)
		card.price.text = tr("NEEDS") % tr(Shop.ITEMS[key].needs)
		card.content.modulate = Color(1.0, 1.0, 1.0, 0.55)
		tint = GREY
	else:
		var price := Shop.price(key, game.owned)
		card.price.text = tr("LEVEL") % [level + 1, price] if card.levels.size() > 0 and level > 0 else tr("MONEY") % price
		tint = GREEN if price <= game.money else RED
	card.tag.add_theme_stylebox_override("panel", _style(tint, 12, tint, 0, 2, 14))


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
			swatch.add_theme_stylebox_override("panel", _style(WOOD_DARK, 4, WOOD_DARK, 0, 2))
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


func _action(text: String, tint: Color, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size.y = 46
	button.add_theme_font_override("font", FONT)
	button.add_theme_font_size_override("font_size", 20)
	for state: String in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		button.add_theme_color_override(state, Color.WHITE)
	button.add_theme_color_override("font_disabled_color", Color(1.0, 1.0, 1.0, 0.6))
	button.add_theme_stylebox_override("normal", _style(tint, 8, tint.darkened(0.3), 2, 6))
	button.add_theme_stylebox_override("hover", _style(tint.lightened(0.15), 8, GOLD, 3, 6))
	button.add_theme_stylebox_override("pressed", _style(tint.darkened(0.15), 8, GOLD, 3, 6))
	button.add_theme_stylebox_override("focus", _style(Color.TRANSPARENT, 8, GOLD, 3, 6))
	button.add_theme_stylebox_override("disabled", _style(GREY, 8, GREY, 0, 6))
	button.pressed.connect(action)
	return button


func _label(text: String, size: int, tone: Color, fancy := false) -> Label:
	var label := Label.new()
	label.text = text
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", tone)
	if fancy:
		label.add_theme_font_override("font", FONT)
	return label


func _stack(box: BoxContainer, gap: int) -> BoxContainer:
	box.add_theme_constant_override("separation", gap)
	return box


func _style(fill: Color, radius: int, border: Color, width: int, padding: int, side_padding := -1) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = border
	box.set_border_width_all(width)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	if side_padding >= 0:
		box.content_margin_left = side_padding
		box.content_margin_right = side_padding
	return box
