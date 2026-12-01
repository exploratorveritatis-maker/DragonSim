extends Node
## Pen Reader (the real S Pen, on the phone)
## ---------------------------------------------------------------------------
## Reads the actual S Pen and the phone's own tilt, and writes them into
## PenControls - the same values the Pose Test's mouse fields write on the PC.
## Nothing else in the game needs to know whether it's the real pen or not.
##
## What it reads (Godot reports the pen like this on Android):
##   tip on the screen  -> screen touch / drag events, with pressure (0 to 1)
##                         and tilt (-1 to 1 each way)
##   tip hovering       -> mouse-motion events with no button held, with tilt
##   side button        -> a mouse-button event (which button number it shows
##                         up as can differ between phones; see "Side button")
##   phone tilt         -> the phone's motion sensor (gravity direction)
##
## THIS HAS NOT BEEN TRIED ON A PHONE YET. Turn on "Show raw readings" the
## first time: it puts the pen's and the phone's raw numbers on screen, so we
## can check each one does what it should and fix any that don't.
## ---------------------------------------------------------------------------

## The PenControls to feed. Set by the scene.
var pen
## The on-screen area the pen is used in (the input panel). Its center is the
## middle of the slide/hover pad. Set by the scene.
var pad: Control
## True while the side button is held (pass it to the breath weapon). The
## button can only be read while the tip is off the screen.
var side_button_held := false
## Set false to stop reading the pen (for example while the layout is being
## edited, so dragging the pad around doesn't fly him). Turning it off lifts
## the pen.
var enabled := true:
	set(v):
		enabled = v
		if not v:
			_lift()

@export_group("S Pen")
## How far the real pen can lean before it counts as fully tilted, in degrees
## from straight up. (Godot reports pen tilt as -1 to 1, meaning -90 to 90.)
@export_range(10.0, 90.0, 1.0) var pen_full_tilt_degrees: float = 60.0
## Which mouse-button number the side button arrives as (2 = right button,
## 3 = middle button). Check "Show raw readings" and press the side button to
## see which number this phone uses.
@export_range(1, 9, 1) var side_button: int = 2
## Flip the pen's forward/back tilt if it comes out backwards on this phone.
@export var flip_pen_tilt_forward_back: bool = false
## Flip the pen's left/right tilt if it comes out backwards on this phone.
@export var flip_pen_tilt_left_right: bool = false

## Only a touch that STARTS on the pen pad counts as the pen. A touch that
## starts anywhere else (the game view, a button) is left alone. Once on the
## pad, sliding off its edge just holds the slide at the edge.
@export var touch_only_on_pad: bool = true
## On a PC (no touch screen), holding the left mouse button on the pad stands
## in for the pen touching, at this pressure (0.001 = gliding, 0.01 = the lazy
## flap, 1 = full). Only for checking the layout on the PC; the PC keyboard
## controls are in the Pose Test scene.
@export_range(0.0, 1.0, 0.001) var pc_mouse_pressure: float = 0.001

@export_group("Phone tilt")
## How far the phone must tip from where it was held at the start (or at the
## last re-center) to count as fully tilted, in degrees.
@export_range(5.0, 90.0, 1.0) var phone_full_tilt_degrees: float = 30.0
## Flip either phone-tilt direction if it comes out backwards.
@export var flip_phone_forward_back: bool = false
@export var flip_phone_left_right: bool = false

@export_group("Debug")
## Shows the raw pen and phone readings on screen.
@export var show_raw_readings: bool = true

var _touching := false
var _touch_index := -1
var _neutral_gravity := Vector3.ZERO
var _label: Label
var _last_event := ""


func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(10, 60)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)
	recenter_phone()


## Takes the way the phone is held right now as "level" for the phone tilt.
func recenter_phone() -> void:
	_neutral_gravity = Input.get_gravity().normalized()


func _input(event: InputEvent) -> void:
	if pen == null or not enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed and not _touching and _on_pad(event.position):
			_touching = true
			_touch_index = event.index
			pen.pen_touching = true
			pen.pen_pressure = maxf(pen.pen_pressure, 0.001)
			_set_slide(event.position)
		elif not event.pressed and event.index == _touch_index:
			_lift()
		_last_event = "touch %s index %d at %s" % ["down" if event.pressed else "up", event.index, event.position]
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			pen.pen_pressure = clampf(event.pressure, 0.0, 1.0)
			_set_tilt(event.tilt)
			_set_slide(event.position)
		_last_event = "drag index %d pressure %.3f tilt %s" % [event.index, event.pressure, event.tilt]
	elif event is InputEventMouseMotion:
		# With the tip off the screen this is the pen hovering above it.
		# (On a PC, dragging with the left button held is the stand-in pen
		# touching and sliding.)
		if _touching and not DisplayServer.is_touchscreen_available():
			_set_slide(event.position)
		elif not _touching:
			_set_tilt(event.tilt)
			_set_slide(event.position)
		_last_event = "hover/motion at %s tilt %s pressure %.3f buttons %d" % [event.position, event.tilt, event.pressure, event.button_mask]
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not DisplayServer.is_touchscreen_available():
		# PC stand-in: the left mouse button on the pad is the pen touching.
		if event.pressed and not _touching and _on_pad(event.position):
			_touching = true
			_touch_index = 0
			pen.pen_touching = true
			pen.pen_pressure = pc_mouse_pressure
			_set_slide(event.position)
		elif not event.pressed and _touching:
			_lift()
		_last_event = "mouse (PC stand-in) %s at %s" % ["down" if event.pressed else "up", event.position]
	elif event is InputEventMouseButton:
		if event.button_index == side_button:
			side_button_held = event.pressed and not _touching
		_last_event = "mouse button %d %s" % [event.button_index, "down" if event.pressed else "up"]


## True if a screen point is on the pen pad (always true when Touch Only On
## Pad is off, or there's no pad).
func _on_pad(screen_pos: Vector2) -> bool:
	return not touch_only_on_pad or pad == null or pad.get_global_rect().has_point(screen_pos)


## The pen leaves the screen.
func _lift() -> void:
	_touching = false
	_touch_index = -1
	if pen != null:
		pen.pen_touching = false
		pen.pen_pressure = 0.0


func _process(_delta: float) -> void:
	if pen == null:
		return
	if _touching:
		side_button_held = false   # the button can't be read with the tip down
	_read_phone_tilt()
	_label.visible = show_raw_readings
	if show_raw_readings:
		_label.text = "PEN (raw): %s\npen state: %s pressure %.3f tilt (%.2f, %.2f) slide (%.2f, %.2f) side button %s\nphone gravity %s -> phone tilt (%.2f, %.2f)" % [
			_last_event, "TOUCHING" if pen.pen_touching else "hovering", pen.pen_pressure,
			pen.pen_tilt.x, pen.pen_tilt.y, pen.pen_slide.x, pen.pen_slide.y,
			"HELD" if side_button_held else "-", Input.get_gravity(), pen.phone_tilt.x, pen.phone_tilt.y]


## Pen tilt from Godot's -1..1 (+y = toward you) into PenControls' -1..1
## (+y = forward, away from you), scaled so the full tilt angle reads as 1.
func _set_tilt(t: Vector2) -> void:
	var full := pen_full_tilt_degrees / 90.0
	var x := t.x / full * (-1.0 if flip_pen_tilt_left_right else 1.0)
	var y := -t.y / full * (-1.0 if flip_pen_tilt_forward_back else 1.0)
	pen.pen_tilt = Vector2(clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0))


## Where the tip is over the pad, from its center: -1 to 1 each way
## (+y = toward the top of the screen).
func _set_slide(screen_pos: Vector2) -> void:
	if pad == null:
		return
	var r := pad.get_global_rect()
	var v := (screen_pos - r.get_center()) / (r.size * 0.5)
	pen.pen_slide = Vector2(clampf(v.x, -1.0, 1.0), clampf(-v.y, -1.0, 1.0))


## The phone's tilt from where it was held at the start (or last re-center).
func _read_phone_tilt() -> void:
	var g := Input.get_gravity()
	if g.length() < 0.1:
		return   # no motion sensor (a PC)
	if _neutral_gravity.length() < 0.1:
		recenter_phone()
	g = g.normalized()
	var full := deg_to_rad(phone_full_tilt_degrees)
	# Left/right: gravity moving along the phone's width; forward/back: along
	# its height (relative to how it was held at the start).
	var x := (asin(clampf(g.x, -1.0, 1.0)) - asin(clampf(_neutral_gravity.x, -1.0, 1.0))) / full
	var y := (asin(clampf(g.y, -1.0, 1.0)) - asin(clampf(_neutral_gravity.y, -1.0, 1.0))) / full
	x *= -1.0 if flip_phone_left_right else 1.0
	y *= -1.0 if flip_phone_forward_back else 1.0
	pen.phone_tilt = Vector2(clampf(x, -1.0, 1.0), clampf(y, -1.0, 1.0))
