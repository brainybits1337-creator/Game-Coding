class_name Bevel
extends StyleBox
## The raised and sunken surfaces of an old computer desktop.

const LIGHT := Color(1.0, 0.99, 0.95)
const SHADE := Color(0.33, 0.3, 0.26)
const EDGE := 2.0

var fill: Color
var sunken: bool
## Drawn around the edge when it is visible.
var outline := Color.TRANSPARENT


func _init(new_fill := Color.GRAY, is_sunken := false, padding := 6.0, side_padding := -1.0) -> void:
	fill = new_fill
	sunken = is_sunken
	set_content_margin_all(padding)
	if side_padding >= 0.0:
		content_margin_left = side_padding
		content_margin_right = side_padding


func with_outline(color: Color) -> Bevel:
	outline = color
	return self


func _draw(item: RID, area: Rect2) -> void:
	var end := area.end
	var first := SHADE if sunken else LIGHT
	var second := LIGHT if sunken else SHADE
	var add := func(x: float, y: float, width: float, height: float, color: Color) -> void:
		RenderingServer.canvas_item_add_rect(item, Rect2(x, y, width, height), color)
	add.call(area.position.x, area.position.y, area.size.x, area.size.y, fill)
	add.call(area.position.x, end.y - EDGE, area.size.x, EDGE, second)
	add.call(end.x - EDGE, area.position.y, EDGE, area.size.y, second)
	add.call(area.position.x, area.position.y, area.size.x - 1.0, EDGE, first)
	add.call(area.position.x, area.position.y, EDGE, area.size.y - 1.0, first)
	if outline.a > 0.0:
		var frame := area.grow(1.0)
		add.call(frame.position.x, frame.position.y, frame.size.x, 3.0, outline)
		add.call(frame.position.x, frame.end.y - 3.0, frame.size.x, 3.0, outline)
		add.call(frame.position.x, frame.position.y, 3.0, frame.size.y, outline)
		add.call(frame.end.x - 3.0, frame.position.y, 3.0, frame.size.y, outline)
