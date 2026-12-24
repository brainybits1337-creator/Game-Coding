class_name MainMenu
extends CanvasLayer
## Everything before, between and after digging: title, saved games, playing together, the own worker and the pause.
## Only one page is open at a time.

const WIDTH := 500.0
const TITLE_SIZE := 66

var _game: Game
var _stage: Stage
var _root := Control.new()
## Darkens the picture behind the text.
var _shade := TextureRect.new()
var _column := VBoxContainer.new()
## What the key for "back" does on this page.
var _back := Callable()
## Called when there is news about the connection while a page about it is open.
var _update := Callable()


func _init(game: Game) -> void:
	_game = game
	_stage = Stage.new(game.view)


func _ready() -> void:
	layer = 2
	_game.add_child(_stage)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.theme = Ui.create_theme()
	_root.gui_input.connect(_turn_worker)
	add_child(_root)
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(0.03, 0.025, 0.02, 0.9), Color(0.03, 0.025, 0.02, 0.62), Color(0.03, 0.025, 0.02, 0.0)])
	fade.gradient.offsets = PackedFloat32Array([0.0, 0.32, 0.72])
	fade.gradient.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	_shade.texture = fade
	_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_shade)
	var frame := MarginContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	frame.add_theme_constant_override("margin_left", 56)
	frame.add_theme_constant_override("margin_top", 40)
	frame.add_theme_constant_override("margin_bottom", 28)
	_root.add_child(frame)
	_column.custom_minimum_size.x = WIDTH
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	_column.add_theme_constant_override("separation", 10)
	frame.add_child(_column)
	_game.team.changed.connect(func() -> void:
		if visible and _update.is_valid():
			_update.call())
	hide()


func _unhandled_input(event: InputEvent) -> void:
	if visible and _back.is_valid() and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_back.call()


func close() -> void:
	_update = Callable()
	_back = Callable()
	_stage.close()
	hide()


func _turn_worker(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_stage.turn(event.relative.x * 0.012)


# ---------------------------------------------------------------- title and saved games

func show_title() -> void:
	_stage.open(true)
	_open("TITLE", TITLE_SIZE)
	_text(tr("SUBTITLE"), 20, Ui.SOFT)
	_gap(10)
	var latest := SaveGame.latest()
	if latest:
		_action(tr("CONTINUE"), _continue.bind(latest), _describe(SaveGame.summary(latest)))
	_action(tr("NEW_GAME"), _first_dress.bind(_start_new))
	if latest:
		_action(tr("SAVED_GAMES"), show_saves)
	_action(tr("TOGETHER"), _first_dress.bind(show_together))
	_action(tr("WORKER"), show_worker.bind(show_title))
	if not OS.has_feature("web"):
		_action(tr("QUIT"), _game.quit)
	if not OS.is_userfs_persistent():
		_text(tr("NOT_PERSISTENT"), 15, Ui.SOFT)
	_focus()


## Nobody starts without a name and a face.
func _first_dress(next: Callable) -> void:
	if Profile.is_new():
		show_worker(next)
	else:
		next.call()


func show_worker(next: Callable) -> void:
	_stage.open(false)
	var room := DressingRoom.new(_stage)
	_open("WORKER", 40, room.finish)
	_column.add_child(room)
	room.done.connect(func() -> void:
		_game.player.dress(Profile.look)
		_stage.open(true)
		next.call())
	_focus()


func show_message(key: String) -> void:
	_open("TOGETHER", 44, show_title)
	_text(tr(key), 24)
	_action(tr("BACK"), show_title)
	_focus()


func show_saves() -> void:
	_open("SAVED_GAMES", 44, show_title)
	for slot in range(1, SaveGame.SLOTS + 1):
		var about := SaveGame.summary(slot)
		var name := tr("SLOT") % slot
		if about.is_empty():
			_action(name, _begin.bind(slot), tr("SLOT_EMPTY"))
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		_column.add_child(row)
		var play := _action(name, _continue.bind(slot), _describe(about), row)
		play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_action(tr("ERASE"), _ask.bind(tr("ERASE_SURE") % name, "ERASE", _erase.bind(slot), show_saves), "", row)
	_action(tr("BACK"), show_title)
	_focus()


func _start_new() -> void:
	var slot := SaveGame.free_slot()
	if slot:
		_begin(slot)
		return
	_open("NEW_GAME", 44, show_title)
	_text(tr("OVERWRITE"), 22)
	for used in range(1, SaveGame.SLOTS + 1):
		var name := tr("SLOT") % used
		_action(name, _ask.bind(tr("OVERWRITE_SURE") % name, "NEW_GAME", _begin.bind(used), _start_new), _describe(SaveGame.summary(used)))
	_action(tr("BACK"), show_title)
	_focus()


func _begin(slot: int) -> void:
	_wait_for(_game.start.bind(slot))


func _continue(slot: int) -> void:
	_wait_for(func() -> void:
		if not _game.continue_game(slot):
			show_saves())


func _erase(slot: int) -> void:
	SaveGame.erase(slot)
	show_saves()


func _ask(question: String, yes: String, action: Callable, no: Callable) -> void:
	_open(yes, 44, no)
	_text(question, 24)
	_action(tr("NO"), no)
	_action(tr("YES"), action)
	_focus()


## Money, depth and the day of a saved game.
func _describe(about: Dictionary) -> String:
	var zone: int = Time.get_time_zone_from_system().bias * 60
	var date := Time.get_datetime_dict_from_unix_time(int(about.date) + zone)
	return tr("SAVE_LINE") % [about.money, int(about.deepest), date.day, date.month, date.hour, date.minute]


# ---------------------------------------------------------------- playing together

func show_together() -> void:
	_open("TOGETHER", 44, show_title)
	if not Team.is_possible():
		_text(tr("TOGETHER_WEB"), 22)
		_action(tr("BACK"), show_title)
		_focus()
		return
	_text(tr("TOGETHER_TEXT"), 20, Ui.SOFT)
	_gap(6)
	var latest := SaveGame.latest()
	if latest:
		_action(tr("HOST_CONTINUE"), _host.bind(latest), _describe(SaveGame.summary(latest)))
	if SaveGame.free_slot():
		_action(tr("HOST_NEW"), _host.bind(0))
	_action(tr("JOIN"), show_join)
	_action(tr("BACK"), show_title)
	_focus()


func _host(slot: int) -> void:
	_wait_for(func() -> void:
		if slot == 0:
			_game.start(SaveGame.free_slot())
		elif not _game.continue_game(slot):
			show_saves()
			return
		_game.pause()
		show_invite())


## The code of this game and a field for the code of the other player.
func show_invite() -> void:
	_open("INVITE", 44, _game.resume)
	var news := _text("", 20, Ui.SOFT)
	var code := _code_line()
	var warning := _text(tr("FICKLE"), 18, Ui.RED)
	_gap(4)
	var hint := _text(tr("ANSWER_HINT"), 18, Ui.SOFT)
	var answer := LineEdit.new()
	answer.placeholder_text = tr("ANSWER_CODE")
	_column.add_child(answer)
	var enter := func(_text := "") -> void:
		var guest := Reach.from_text(answer.text)
		if guest == null:
			hint.text = tr("BAD_CODE")
			return
		_game.team.let_in(guest)
		hint.text = tr("LETTING_IN")
	answer.text_submitted.connect(enter)
	_action(tr("CONNECT"), enter)
	_gap(4)
	_action(tr("RESUME"), _game.resume)
	_update = func() -> void:
		var team := _game.team
		if team.is_together():
			_game.resume()
			return
		var known := team.reach != null and team.reach.token != 0
		news.text = tr("INVITE_TEXT") if known and not team.reach.ways().is_empty() \
			else tr("INVITE_NEAR") if known else tr("PREPARING")
		code.text = team.reach.to_code() if known and not team.reach.ways().is_empty() else ""
		code.get_parent().visible = code.text != ""
		warning.visible = known and not team.reach.is_steady()
	_update.call()
	_focus()
	if not await _game.team.open() and visible:
		show_message("NO_PORT")


func show_join() -> void:
	_open("JOIN", 44, _leave_join)
	_text(tr("NEAR_GAMES"), 20, Ui.SOFT)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	_column.add_child(list)
	_gap(4)
	var hint := _text(tr("JOIN_HINT"), 20, Ui.SOFT)
	var field := LineEdit.new()
	field.placeholder_text = tr("INVITE_CODE")
	_column.add_child(field)
	var enter := func(_text := "") -> void:
		var host := Reach.from_text(field.text)
		if host == null or host.ways().is_empty():
			hint.text = tr("BAD_CODE")
		elif host.token == 0:
			_game.team.join_near(host.ip4, host.port4, 0)
			_show_joining()
		else:
			_game.team.join_far(host)
			_show_joining()
	field.text_submitted.connect(enter)
	_action(tr("CONNECT"), enter)
	_action(tr("BACK"), _leave_join)
	_game.team.neighbours.listen()
	var shown := []
	var watch := Timer.new()
	watch.wait_time = 0.3
	watch.autostart = true
	list.add_child(watch)
	var refresh := func() -> void:
		var games: Array = _game.team.neighbours.games.values()
		var keys := games.map(func(game: Dictionary) -> String: return game.address)
		if keys == shown and list.get_child_count() > 1:
			return
		shown.assign(keys)
		for child in list.get_children():
			if child != watch:
				child.queue_free()
		for game: Dictionary in games:
			_action(tr("GAME_OF") % game.title, func() -> void:
				_game.team.join_near(game.address, game.port, game.token)
				_show_joining(), "", list)
		if games.is_empty():
			list.add_child(Ui.label(tr("NO_NEAR_GAMES"), 18, Color(Ui.SOFT, 0.7)))
	watch.timeout.connect(refresh)
	refresh.call()
	_focus()


func _leave_join() -> void:
	_game.team.neighbours.stop()
	show_together()


func _show_joining() -> void:
	_open("JOIN", 44, _cancel_joining)
	var news := _text(tr("CONNECTING"), 24)
	var hint := _text(tr("RETURN_CODE"), 20, Ui.SOFT)
	var code := _code_line()
	var warning := _text(tr("FICKLE"), 18, Ui.RED)
	_action(tr("CANCEL"), _cancel_joining)
	_update = func() -> void:
		var team := _game.team
		if team.progress > 0.0:
			news.text = tr("LOADING_WORLD") % int(team.progress * 100.0)
		var known := team.reach != null and not team.reach.ways().is_empty() and team.progress == 0.0
		hint.visible = known
		code.text = team.reach.to_code() if known else ""
		code.get_parent().visible = known
		warning.visible = known and not team.reach.is_steady()
	_update.call()
	_focus()


func _cancel_joining() -> void:
	_game.team.leave()
	show_join()


## A code that can be copied with one click.
func _code_line() -> LineEdit:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_column.add_child(row)
	var code := LineEdit.new()
	code.editable = false
	code.selecting_enabled = true
	code.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(code)
	var copy := _action(tr("COPY"), Callable(), "", row)
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(code.text)
		copy.text = tr("COPIED"))
	return code


# ---------------------------------------------------------------- pause and the end

func show_pause() -> void:
	_open("PAUSED", 52, _game.resume)
	_action(tr("RESUME"), _game.resume)
	if Team.is_possible() and multiplayer.is_server() and not _game.team.is_together():
		_action(tr("INVITE"), show_invite)
	_action(tr("TO_TITLE"), _game.to_title, tr("IS_SAVED") if _game.slot else "")
	if not OS.has_feature("web"):
		_action(tr("QUIT"), _game.quit)
	_gap(8)
	_text(tr("HELP"), 17, Ui.SOFT)
	_focus()


func show_win() -> void:
	_open("WON", 44, _game.resume)
	_text(tr("WON_TEXT") % ["%d:%02d" % [int(_game.time) / 60, int(_game.time) % 60], _game.earned], 24)
	_gap(6)
	_action(tr("KEEP_GOING"), _game.resume)
	_action(tr("TO_TITLE"), _game.to_title)
	_focus()


# ---------------------------------------------------------------- building blocks

func _open(title: String, size: int, back := Callable()) -> void:
	for child in _column.get_children():
		_column.remove_child(child)
		child.queue_free()
	_update = Callable()
	_back = back
	show()
	_column.add_child(Ui.label(tr(title), size, Ui.YELLOW, true))
	_column.add_child(Ui.Stripe.new())
	_gap(4)


## Shows a word of patience first, because building the yard takes a moment.
func _wait_for(action: Callable) -> void:
	_open("TITLE", TITLE_SIZE)
	_text(tr("LOADING"), 24)
	await get_tree().process_frame
	await get_tree().process_frame
	action.call()


func _text(text: String, size: int, color := Color.WHITE) -> Label:
	var line := Ui.label(text, size, color)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	line.custom_minimum_size.x = WIDTH
	_column.add_child(line)
	return line


func _gap(height: float) -> void:
	var space := Control.new()
	space.custom_minimum_size.y = height
	_column.add_child(space)


## A button, with a smaller second line if there is something to explain.
func _action(text: String, action: Callable, detail := "", parent: Control = _column) -> Button:
	var button := Ui.button(text, action, detail)
	parent.add_child(button)
	return button


## Lets keyboard and gamepad start at the first button.
func _focus() -> void:
	var button: Button = _column.find_children("*", "Button", true, false)[0]
	button.grab_focus()
