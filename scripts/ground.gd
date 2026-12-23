class_name Ground
extends Node2D
## Endless forest floor. Every cell is generated from its coordinates.

const CELL := 160
const MARGIN := 2

var _origin := Vector2i(99999, 99999)
var _view := Vector2(1280, 720)


func follow(center: Vector2, view: Vector2) -> void:
	var origin := Vector2i((center / CELL).floor())
	if origin != _origin or view != _view:
		_origin = origin
		_view = view
		queue_redraw()


func _draw() -> void:
	var reach := Vector2i((_view / 2.0 / CELL).ceil()) + Vector2i.ONE * MARGIN
	var start := (_origin - reach) * CELL
	draw_rect(Rect2(start, reach * 2 * CELL + Vector2i.ONE * CELL), Color(0.2, 0.23, 0.22))
	for x in range(-reach.x, reach.x + 1):
		for y in range(-reach.y, reach.y + 1):
			_draw_cell(_origin + Vector2i(x, y))


func _draw_cell(cell: Vector2i) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = hash(cell)
	var base := Vector2(cell * CELL)
	for i in 4:
		var spot := base + Vector2(random.randf(), random.randf()) * CELL
		draw_circle(spot, random.randf_range(14.0, 44.0), Color(0.16, 0.2, 0.18, 0.5))
	for i in 9:
		var spot := base + Vector2(random.randf(), random.randf()) * CELL
		var blade := Vector2(random.randf_range(-4.0, 4.0), -random.randf_range(6.0, 14.0))
		draw_line(spot, spot + blade, Color(0.32, 0.42, 0.3), 2.0)
	if random.randf() < 0.35:
		var spot := base + Vector2(random.randf(), random.randf()) * CELL
		var size := random.randf_range(8.0, 20.0)
		draw_circle(spot + Vector2(3, 4), size, Color(0.08, 0.09, 0.1))
		draw_circle(spot, size, Color(0.4, 0.41, 0.45))
		draw_circle(spot - Vector2(size, size) * 0.25, size * 0.55, Color(0.5, 0.51, 0.55))
