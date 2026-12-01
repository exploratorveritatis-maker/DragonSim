extends Control
## Pen Pad (the mobile layout's S Pen area)
## ---------------------------------------------------------------------------
## The square on the phone's screen where the S Pen is used. Pen Reader
## (pen_reader.gd) reads the pen and measures the slide from this square's
## center, so where this square sits is where you fly from. This script only
## draws it and lets it be dragged to a new spot:
##
##   PLAYING  - the square ignores touches itself (Pen Reader handles the pen).
##              It shows a cross through the middle (the slide's center) and a
##              dot where the pen tip is: solid while touching, a ring while
##              hovering.
##   EDITING  - (the LAYOUT button) the square takes touches: drag it with a
##              finger, the pen or the mouse to move it. It can't be dragged
##              off the screen.
## ---------------------------------------------------------------------------

## Sent whenever the square is dragged to a new spot.
signal moved

## The PenControls to show the pen's position from. Set by the scene.
var pen

## True while the layout is being edited (the square can be dragged).
var editing := false:
	set(v):
		editing = v
		mouse_filter = Control.MOUSE_FILTER_STOP if v else Control.MOUSE_FILTER_IGNORE
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	# Redrawn every frame so the pen dot follows the pen.
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not editing:
		return
	# Dragging moves the square by however far the finger / pen / mouse moved,
	# kept on the screen.
	if event is InputEventMouseMotion and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
		position += event.relative
		keep_on_screen()
		moved.emit()
		accept_event()
	elif event is InputEventMouseButton:
		accept_event()


## Pushes the square back inside the screen if any of it is off the edge.
func keep_on_screen() -> void:
	var screen := get_viewport_rect().size
	position.x = clampf(position.x, 0.0, maxf(screen.x - size.x, 0.0))
	position.y = clampf(position.y, 0.0, maxf(screen.y - size.y, 0.0))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var mid := size * 0.5
	# The square itself: see-through dark, so the game shows through it.
	draw_rect(r, Color(0.0, 0.0, 0.0, 0.3))
	var edge := Color(1.0, 0.85, 0.2, 0.95) if editing else Color(1.0, 1.0, 1.0, 0.5)
	draw_rect(r, edge, false, 4.0 if editing else 2.0)
	# The cross through the middle: the slide's center (no tuck, no flare).
	var faint := Color(1.0, 1.0, 1.0, 0.25)
	draw_line(Vector2(mid.x, 0.0), Vector2(mid.x, size.y), faint, 1.0)
	draw_line(Vector2(0.0, mid.y), Vector2(size.x, mid.y), faint, 1.0)
	var font := get_theme_default_font()
	if editing:
		draw_string(font, Vector2(12.0, 30.0), "Drag to move", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, edge)
		return
	draw_string(font, Vector2(10.0, 22.0), "PEN PAD", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, faint)
	# Where the pen is (the slide runs -1 to 1 each way, + y = toward the top).
	if pen == null:
		return
	var at := mid + Vector2(pen.pen_slide.x, -pen.pen_slide.y) * mid
	if pen.pen_touching:
		draw_circle(at, 12.0, Color(1.0, 0.6, 0.2, 0.9))
	else:
		draw_arc(at, 12.0, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.6), 2.0)
