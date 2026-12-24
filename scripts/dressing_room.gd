class_name DressingRoom
extends VBoxContainer
## The page where the own worker gets a name, a face and clothes.

signal done

## Which choices belong together.
const TABS := {
	"TAB_BODY": ["body", "build", "size", "age", "skin"],
	"TAB_FACE": ["face", "eyes", "brows", "beard"],
	"TAB_HEAD": ["hair", "hair_color", "hat", "hat_color"],
	"TAB_CLOTHES": ["top", "top_color", "trousers", "trousers_color", "vest", "gloves", "shoes"],
}
const SKIN_TONES: Array[Color] = [
	Color(0.95, 0.79, 0.7), Color(0.9, 0.69, 0.56), Color(0.78, 0.56, 0.42), Color(0.62, 0.42, 0.31), Color(0.45, 0.29, 0.21), Color(0.31, 0.2, 0.15)]
const EYE_COLORS: Array[Color] = [
	Color(0.31, 0.19, 0.11), Color(0.52, 0.35, 0.18), Color(0.37, 0.48, 0.26), Color(0.3, 0.52, 0.5), Color(0.32, 0.5, 0.73), Color(0.57, 0.62, 0.65)]

var _stage: Stage
var _look := {}
var _name := LineEdit.new()
var _tabs := HBoxContainer.new()
var _rows := VBoxContainer.new()
var _tab := "TAB_BODY"


func _init(stage: Stage) -> void:
	_stage = stage
	_look = Profile.look.duplicate()


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	_name.text = Profile.name
	_name.placeholder_text = tr("YOUR_NAME")
	_name.max_length = 16
	add_child(_name)
	_tabs.add_theme_constant_override("separation", 6)
	add_child(_tabs)
	var group := ButtonGroup.new()
	for key: String in TABS:
		var tab := Ui.Tab.new(tr(key), group)
		tab.button_pressed = key == _tab
		tab.pressed.connect(_open.bind(key))
		_tabs.add_child(tab)
	_rows.add_theme_constant_override("separation", 6)
	# The buttons below stay where they are, no matter how many rows a tab has.
	_rows.custom_minimum_size.y = 7 * (Ui.Picker.HEIGHT + 6) - 6
	add_child(_rows)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for entry: Array in [["RANDOM", _shuffle], ["DONE", finish]]:
		var button := Ui.button(tr(entry[0]), entry[1])
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(button)
	_open(_tab)


## Keeps everything and leaves the page.
func finish() -> void:
	var title := Profile.tidy(_name.text)
	Profile.name = title if title != "" else tr("NO_NAME")
	Profile.look = _look
	Profile.save()
	done.emit()


func _open(tab: String) -> void:
	_tab = tab
	for child in _rows.get_children():
		child.queue_free()
	for key: String in TABS[tab]:
		if key == "hat_color" and _look.hat == 0:
			continue
		var picker := Ui.Picker.new(tr("LOOK_" + key.to_upper()), options(key), _look[key])
		picker.changed.connect(func(value: int) -> void:
			_look[key] = value
			_stage.dress(_look)
			if key == "hat":
				_open.call_deferred(tab))
		_rows.add_child(picker)
	_stage.look_closely(tab in ["TAB_FACE", "TAB_HEAD"])


func _shuffle() -> void:
	_look = Looks.random()
	_stage.dress(_look)
	_open(_tab)


## Names, colours, or null for "nothing".
func options(key: String) -> Array:
	match key:
		"skin":
			return SKIN_TONES
		"eyes":
			return EYE_COLORS
		"hair_color":
			return Looks.HAIR_COLORS
		"hat_color", "top_color", "trousers_color":
			return Looks.COLORS
		"vest":
			return [null] + Array(Looks.VESTS)
		"gloves":
			return [null] + Array(Looks.GLOVES)
		"face", "brows":
			return range(1, Looks.CHOICES[key] + 1).map(func(number: int) -> String: return "%d / %d" % [number, Looks.CHOICES[key]])
	return Array(tr("OPTIONS_" + key.to_upper()).split(";"))
