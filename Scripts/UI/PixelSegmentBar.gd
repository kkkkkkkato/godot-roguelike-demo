extends Control
class_name PixelSegmentBar

var _max_value: float = 100.0
var _value: float = 100.0
var _segment_count: int = 20
var _segment_rows: int = 1
var _fill_color: Color = Color(0.85, 0.08, 0.06, 1.0)
var _empty_color: Color = Color(0.12, 0.13, 0.14, 1.0)
var _border_color: Color = Color(0.0, 0.0, 0.0, 1.0)
var _inner_border_color: Color = Color(0.28, 0.29, 0.3, 1.0)
var _cell_gap: float = 3.0
var _border_size: float = 4.0
var _content_padding: float = 2.0
var _cell_padding: float = 2.0

@export var max_value: float = 100.0:
	get:
		return _max_value
	set(new_value):
		_max_value = maxf(new_value, 1.0)
		_value = clampf(_value, 0.0, _max_value)
		queue_redraw()
@export var value: float = 100.0:
	get:
		return _value
	set(new_value):
		_value = clampf(new_value, 0.0, _max_value)
		queue_redraw()
@export var segment_count: int = 20:
	get:
		return _segment_count
	set(new_value):
		_segment_count = maxi(new_value, 1)
		queue_redraw()
@export var segment_rows: int = 1:
	get:
		return _segment_rows
	set(new_value):
		_segment_rows = maxi(new_value, 1)
		queue_redraw()
@export var fill_color: Color = Color(0.85, 0.08, 0.06, 1.0):
	get:
		return _fill_color
	set(new_value):
		_fill_color = new_value
		queue_redraw()
@export var empty_color: Color = Color(0.12, 0.13, 0.14, 1.0):
	get:
		return _empty_color
	set(new_value):
		_empty_color = new_value
		queue_redraw()
@export var border_color: Color = Color(0.0, 0.0, 0.0, 1.0):
	get:
		return _border_color
	set(new_value):
		_border_color = new_value
		queue_redraw()
@export var inner_border_color: Color = Color(0.28, 0.29, 0.3, 1.0):
	get:
		return _inner_border_color
	set(new_value):
		_inner_border_color = new_value
		queue_redraw()
@export var cell_gap: float = 3.0:
	get:
		return _cell_gap
	set(new_value):
		_cell_gap = maxf(new_value, 0.0)
		queue_redraw()
@export var border_size: float = 4.0:
	get:
		return _border_size
	set(new_value):
		_border_size = maxf(new_value, 0.0)
		queue_redraw()
@export var content_padding: float = 2.0:
	get:
		return _content_padding
	set(new_value):
		_content_padding = maxf(new_value, 0.0)
		queue_redraw()
@export var cell_padding: float = 2.0:
	get:
		return _cell_padding
	set(new_value):
		_cell_padding = maxf(new_value, 0.0)
		queue_redraw()

func _ready() -> void:
	custom_minimum_size = custom_minimum_size.max(Vector2(80, 14))
	queue_redraw()

func set_values(current: float, maximum: float) -> void:
	max_value = maximum
	value = current

func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	if rect.size.x <= 4.0 or rect.size.y <= 4.0:
		return
	draw_rect(rect, border_color)
	var inner_rect := rect.grow(-border_size)
	draw_rect(inner_rect, Color(0.035, 0.04, 0.045, 0.96))
	_draw_segments(inner_rect.grow(-content_padding))

func _draw_segments(area: Rect2) -> void:
	var columns: int = maxi(ceili(float(segment_count) / float(segment_rows)), 1)
	var cell_width := (area.size.x - cell_gap * float(columns - 1)) / float(columns)
	var cell_height := (area.size.y - cell_gap * float(segment_rows - 1)) / float(segment_rows)
	if cell_width <= 1.0 or cell_height <= 1.0:
		return
	var fill_ratio := clampf(value / max_value, 0.0, 1.0)
	var filled_exact := fill_ratio * float(segment_count)
	for index in range(segment_count):
		var row := index / columns
		var column := index % columns
		var cell_position := area.position + Vector2(
			float(column) * (cell_width + cell_gap),
			float(row) * (cell_height + cell_gap)
		)
		var cell := Rect2(
			Vector2(floorf(cell_position.x), floorf(cell_position.y)),
			Vector2(floorf(cell_width), floorf(cell_height))
		)
		var fill_amount := clampf(filled_exact - float(index), 0.0, 1.0)
		_draw_cell(cell, fill_amount)

func _draw_cell(cell: Rect2, fill_amount: float) -> void:
	draw_rect(cell, inner_border_color)
	var padding := minf(cell_padding, maxf(minf(cell.size.x, cell.size.y) * 0.25, 0.0))
	var inset := cell.grow(-padding)
	if inset.size.x <= 0.0 or inset.size.y <= 0.0:
		return
	draw_rect(inset, empty_color)
	if fill_amount > 0.0:
		var filled_width := maxf(floorf(inset.size.x * fill_amount), 1.0)
		var filled_rect := Rect2(inset.position, Vector2(filled_width, inset.size.y))
		draw_rect(filled_rect, fill_color)
		var highlight := Rect2(filled_rect.position + Vector2(1, 1), Vector2(maxf(filled_rect.size.x - 2, 1), maxf(filled_rect.size.y * 0.38, 1)))
		draw_rect(highlight, fill_color.lightened(0.28))
		var shadow := Rect2(Vector2(filled_rect.position.x + 1, filled_rect.end.y - maxf(filled_rect.size.y * 0.28, 1)), Vector2(maxf(filled_rect.size.x - 2, 1), maxf(filled_rect.size.y * 0.24, 1)))
		draw_rect(shadow, fill_color.darkened(0.34))
	if fill_amount <= 0.0:
		var hollow := inset.grow(-minf(padding, 1.0))
		if hollow.size.x > 1.0 and hollow.size.y > 1.0:
			draw_rect(hollow, Color(0.035, 0.04, 0.045, 1.0))
