extends Control
## Touch Controls
## ---------------------------------------------------------------------------
## On-screen controls for players who'd rather not use the S Pen. They drive
## the same PenControls the pen does, so the dragon flies exactly the same:
##
##   STICK     (left)   = the pen's TILT. Lets go back to center when released.
##   SLIDE BOX (right)  = the pen's SLIDE (tuck forward, flare back, one-wing
##                        rolls and pivots to the sides). Lets go back to
##                        center when released.
##   THROTTLE  (right)  = the pen's PRESSURE, 0 at the bottom (gliding) to 1 at
##                        the top. It STAYS where you leave it.
##   BREATH    (button) = the breath weapon (hold to inhale, release to fire).
##
## The phone's own tilt (from its motion sensor) still turns his head.
## Every control can be used with a different finger at the same time.
## (On a PC, the mouse can work one control at a time.)
## ---------------------------------------------------------------------------

## The PenControls these drive. Set by the scene.
var pen
## True while the breath button is held. (Read by the scene, which passes it
## to the breath weapon.)
var breath_held := false

@export_group("Touch control layout")
## Size of the stick's circle, in pixels.
@export_range(80.0, 500.0, 5.0) var stick_size: float = 220.0
## Size of the slide box, in pixels.
@export_range(80.0, 500.0, 5.0) var slide_box_size: float = 200.0
## Height of the throttle slider, in pixels (its width is a third of this).
@export_range(100.0, 600.0, 5.0) var throttle_height: float = 260.0
## Size of the breath button, in pixels.
@export_range(50.0, 300.0, 5.0) var breath_button_size: float = 110.0
## Space between the controls and the left/right edges of the play area, and
## from its bottom edge, in pixels.
@export_range(0.0, 600.0, 5.0) var side_margin: float = 350.0
@export_range(0.0, 400.0, 5.0) var bottom_margin: float = 30.0
## How much of the stick's or box's middle does nothing, as a share of its
## size (the same idea as the pen's dead zones; those still apply on top).
@export_range(0.0, 0.5, 0.01) var center_dead_zone: float = 0.0

var _stick: _Pad
var _box: _Pad
var _throttle: _Throttle
var _button: _Hold


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stick = _Pad.new()
	_stick.is_round = true
	_stick.title = "TILT"
	add_child(_stick)
	_box = _Pad.new()
	_box.title = "TUCK / FLARE"
	add_child(_box)
	_throttle = _Throttle.new()
	add_child(_throttle)
	_button = _Hold.new()
	add_child(_button)
	_lay_out()
	resized.connect(_lay_out)


## Places the controls: stick bottom-left, then throttle, slide box and breath
## button along the bottom-right.
func _lay_out() -> void:
	if _stick == null:
		return
	var w := size.x
	var h := size.y
	_stick.size = Vector2(stick_size, stick_size)
	_stick.position = Vector2(side_margin, h - bottom_margin - stick_size)
	_box.size = Vector2(slide_box_size, slide_box_size)
	_box.position = Vector2(w - side_margin - slide_box_size, h - bottom_margin - slide_box_size)
	_throttle.size = Vector2(throttle_height / 3.0, throttle_height)
	_throttle.position = Vector2(_box.position.x - 20.0 - _throttle.size.x, h - bottom_margin - throttle_height)
	_button.size = Vector2(breath_button_size, breath_button_size)
	_button.position = Vector2(_box.position.x + (slide_box_size - breath_button_size) * 0.5, _box.position.y - 20.0 - breath_button_size)


func _process(_delta: float) -> void:
	if not visible or pen == null:
		breath_held = false
		return
	_lay_out()
	_stick.dead = center_dead_zone
	_box.dead = center_dead_zone
	# The touch controls stand in for a pen held on the screen.
	pen.pen_touching = true
	pen.pen_pressure = _throttle.value
	pen.pen_tilt = _stick.output()
	pen.pen_slide = _box.output()
	breath_held = _button.held


# ---------------------------------------------------------------------------
# The widgets. Each one follows its own finger (touch index), so several can
# be used at once; with a mouse, whichever one was clicked.
# ---------------------------------------------------------------------------

## Finds which finger (or the mouse, as -2) an event belongs to, and where:
## [finger, position, is the finger down, is this a press/release event].
class _Ptr:
	static func read(event: InputEvent) -> Array:
		if event is InputEventScreenTouch:
			return [event.index, event.position, event.pressed, true]
		if event is InputEventScreenDrag:
			return [event.index, event.position, true, false]
		# Phones also send pretend mouse events for the first finger; ignore those.
		if DisplayServer.is_touchscreen_available():
			return []
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			return [-2, event.position, event.pressed, true]
		if event is InputEventMouseMotion:
			return [-2, event.position, true, false]
		return []


## A stick (round) or slide box (square) that springs back to center.
class _Pad extends Control:
	var is_round := false
	var title := ""
	var dead := 0.0
	var value := Vector2.ZERO   # -1..1; y + = up / forward
	var _finger := -99

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func output() -> Vector2:
		if value.length() <= dead:
			return Vector2.ZERO
		return value

	func _input(event: InputEvent) -> void:
		var p: Array = _Ptr.read(event)
		if p.is_empty():
			return
		var idx: int = p[0]
		var pos: Vector2 = p[1]
		var down: bool = p[2]
		var is_press_event: bool = p[3]
		if _finger == -99:
			if is_press_event and down and get_global_rect().has_point(pos):
				_finger = idx
				_set_from(pos)
		elif idx == _finger:
			if is_press_event and not down:
				_finger = -99
				value = Vector2.ZERO   # let go: back to center
				queue_redraw()
			else:
				_set_from(pos)

	func _set_from(pos: Vector2) -> void:
		var r := get_global_rect()
		var v := (pos - r.get_center()) / (r.size * 0.5)
		v.y = -v.y
		if is_round and v.length() > 1.0:
			v = v.normalized()
		value = Vector2(clampf(v.x, -1.0, 1.0), clampf(v.y, -1.0, 1.0))
		queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var font := get_theme_default_font()
		if is_round:
			draw_circle(c, size.x * 0.5, Color(0.1, 0.1, 0.12, 0.55))
			draw_arc(c, size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.5), 2.0)
		else:
			draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.12, 0.55))
			draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.5), false, 2.0)
		draw_line(Vector2(c.x, 0), Vector2(c.x, size.y), Color(1, 1, 1, 0.25))
		draw_line(Vector2(0, c.y), Vector2(size.x, c.y), Color(1, 1, 1, 0.25))
		var knob := c + Vector2(value.x, -value.y) * size * 0.5
		draw_circle(knob, size.x * 0.14, Color(1.0, 0.55, 0.2, 0.9))
		draw_string(font, Vector2(4, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1, 0.8))


## The throttle: a vertical slider that stays where it's left.
class _Throttle extends Control:
	var value := 0.0   # 0 (bottom, gliding) to 1 (top, full)
	var _finger := -99

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _input(event: InputEvent) -> void:
		var p: Array = _Ptr.read(event)
		if p.is_empty():
			return
		var idx: int = p[0]
		var pos: Vector2 = p[1]
		var down: bool = p[2]
		var is_press_event: bool = p[3]
		if _finger == -99:
			if is_press_event and down and get_global_rect().has_point(pos):
				_finger = idx
				_set_from(pos)
		elif idx == _finger:
			if is_press_event and not down:
				_finger = -99   # let go: it stays where it is
			else:
				_set_from(pos)

	func _set_from(pos: Vector2) -> void:
		var r := get_global_rect()
		value = clampf(1.0 - (pos.y - r.position.y) / r.size.y, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var font := get_theme_default_font()
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.1, 0.1, 0.12, 0.55))
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.5), false, 2.0)
		var fill_h := size.y * value
		draw_rect(Rect2(0, size.y - fill_h, size.x, fill_h), Color(1.0, 0.55, 0.2, 0.5))
		draw_line(Vector2(0, size.y - fill_h), Vector2(size.x, size.y - fill_h), Color(1.0, 0.7, 0.3), 3.0)
		draw_string(font, Vector2(2, 14), "THRUST", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.8))
		draw_string(font, Vector2(2, size.y - 4), "%.2f" % value, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.8))


## The breath button: held while a finger is on it.
class _Hold extends Control:
	var held := false
	var _finger := -99

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _input(event: InputEvent) -> void:
		var p: Array = _Ptr.read(event)
		if p.is_empty():
			return
		var idx: int = p[0]
		var pos: Vector2 = p[1]
		var down: bool = p[2]
		var is_press_event: bool = p[3]
		if not is_press_event:
			return
		if down and _finger == -99 and get_global_rect().has_point(pos):
			_finger = idx
			held = true
			queue_redraw()
		elif not down and idx == _finger:
			_finger = -99
			held = false
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var font := get_theme_default_font()
		draw_circle(c, size.x * 0.5, Color(0.8, 0.25, 0.1, 0.85 if held else 0.5))
		draw_arc(c, size.x * 0.5, 0.0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		draw_string(font, Vector2(0, c.y + 5), "BREATH", HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(1, 1, 1, 0.95))
