class_name PenField
extends Control
## Pen Field
## ---------------------------------------------------------------------------
## A square box for the Pose Test that stands in for one part of the S Pen.
## A line down the middle and a line across the middle mark the four quadrants.
## Click or drag inside it to set a position; the dot stays where you let go,
## the way a pen would be held there. Double-click to snap back to the center.
##
## "value" runs from -1 to 1 on each axis: x = left (-1) to right (1),
## y = back / bottom of the box (-1) to forward / top of the box (1).
## ---------------------------------------------------------------------------

## Sent whenever the position changes.
signal changed(value: Vector2)

## Words drawn in the top-left corner of the box.
var title := ""
## Words drawn at each edge (top, bottom, left, right), to say what they mean.
var edge_labels := ["", "", "", ""]
## Current position, -1 to 1 on each axis.
var value := Vector2.ZERO
## Size of the dead zone, as a share of the distance from center to edge.
## Each axis has its own dead band, so together they make a "+" across the
## whole box: inside the vertical band, side-to-side does nothing; inside the
## horizontal band, forward/back does nothing. Drawn shaded so you can see it.
var dead_zone := 0.0:
	set(v):
		if v != dead_zone:
			dead_zone = v
			queue_redraw()
## Size of a round dead zone at the center (same scale as dead_zone), drawn
## shaded too. 0 = none.
var center_dead_zone := 0.0:
	set(v):
		if v != center_dead_zone:
			center_dead_zone = v
			queue_redraw()
## Set false to grey the field out (for example, Slide while the pen hovers).
var active := true:
	set(v):
		active = v
		queue_redraw()

var _dragging := false


func _ready() -> void:
	custom_minimum_size = Vector2(260, 260)
	mouse_filter = Control.MOUSE_FILTER_STOP


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.double_click:
			_set_value(Vector2.ZERO)
			_dragging = false
		elif event.pressed:
			_dragging = true
			_set_from_mouse(event.position)
		else:
			_dragging = false
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		_set_from_mouse(event.position)
		accept_event()


func _set_from_mouse(p: Vector2) -> void:
	var s := _box()
	var x := (p.x - s.position.x) / s.size.x * 2.0 - 1.0
	var y := 1.0 - (p.y - s.position.y) / s.size.y * 2.0
	_set_value(Vector2(clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0)))


func _set_value(v: Vector2) -> void:
	value = v
	queue_redraw()
	changed.emit(value)


## The square drawing area, centered in the control with room for edge words.
func _box() -> Rect2:
	var side := minf(size.x, size.y) - 36.0
	return Rect2((size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _draw() -> void:
	var b := _box()
	var font := get_theme_default_font()
	var dim := 1.0 if active else 0.35
	draw_rect(b, Color(0.1, 0.1, 0.12, 0.9))
	draw_rect(b, Color(1, 1, 1, 0.5 * dim), false, 1.0)
	var c := b.get_center()
	if dead_zone > 0.0:
		# The "+" dead zone: a vertical band and a horizontal band, edge to edge.
		var half_w := dead_zone * b.size.x * 0.5
		var half_h := dead_zone * b.size.y * 0.5
		var shade := Color(1, 1, 1, 0.08 * dim)
		draw_rect(Rect2(c.x - half_w, b.position.y, half_w * 2.0, b.size.y), shade)
		draw_rect(Rect2(b.position.x, c.y - half_h, b.size.x, half_h * 2.0), shade)
	if center_dead_zone > 0.0:
		draw_circle(c, center_dead_zone * b.size.x * 0.5, Color(1, 1, 1, 0.12 * dim))
	draw_line(Vector2(c.x, b.position.y), Vector2(c.x, b.end.y), Color(1, 1, 1, 0.35 * dim), 1.0)
	draw_line(Vector2(b.position.x, c.y), Vector2(b.end.x, c.y), Color(1, 1, 1, 0.35 * dim), 1.0)
	var col := Color(1, 1, 1, 0.75 * dim)
	draw_string(font, b.position + Vector2(4, 14), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, col)
	draw_string(font, Vector2(b.position.x, b.position.y - 4), edge_labels[0], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 12, col)
	draw_string(font, Vector2(b.position.x, b.end.y + 14), edge_labels[1], HORIZONTAL_ALIGNMENT_CENTER, b.size.x, 12, col)
	draw_string(font, Vector2(0, c.y + 4), edge_labels[2], HORIZONTAL_ALIGNMENT_CENTER, b.position.x, 11, col)
	draw_string(font, Vector2(b.end.x, c.y + 4), edge_labels[3], HORIZONTAL_ALIGNMENT_CENTER, size.x - b.end.x, 11, col)
	var dot := c + Vector2(value.x, -value.y) * b.size * 0.5
	draw_circle(dot, 7.0, Color(1.0, 0.55, 0.2, dim))
	draw_string(font, Vector2(b.position.x, b.end.y - 4), "%.2f, %.2f" % [value.x, value.y], HORIZONTAL_ALIGNMENT_RIGHT, b.size.x - 4, 11, col)
