extends Node
## Pen Reader (the real S Pen, on the phone)
## ---------------------------------------------------------------------------
## Reads the actual S Pen and the phone's own tilt, and writes them into
## PenControls - the same values the Pose Test's mouse fields write on the PC.
## Nothing else in the game needs to know whether it's the real pen or not.
##
## What it reads (Godot reports the S Pen as a MOUSE on Android - first
## tried on the phone Dec 1, 2026, where the tip did NOT arrive as screen
## touches):
##   tip on the screen  -> the left mouse button held down; each move carries
##                         pressure (0 to 1) and tilt (-1 to 1 each way)
##   tip hovering       -> mouse moves with no button held, with tilt
##   side button        -> another mouse button (which number can differ
##                         between phones; see "Side button")
##   phone tilt         -> the phone's motion sensor (gravity direction)
## Screen touches (fingers, or a pen on a phone that does report it that
## way) are read too, the same way.
##
## "Show raw readings" puts the pen's and the phone's raw numbers on screen,
## so we can check each one does what it should and fix any that don't.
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
## 3 = middle button). Check "Show raw readings" and press the side button
## while hovering: the "last button" line shows which number this phone uses.
## 0 = any button other than the tip counts as the side button (the default,
## since phones differ).
@export_range(0, 9, 1) var side_button: int = 0
## Flip the pen's forward/back tilt if it comes out backwards on this phone.
@export var flip_pen_tilt_forward_back: bool = false
## Flip the pen's left/right tilt if it comes out backwards on this phone.
@export var flip_pen_tilt_left_right: bool = false

## Only a touch that STARTS on the pen pad counts as the pen. A touch that
## starts anywhere else (the game view, a button) is left alone. Once on the
## pad, sliding off its edge just holds the slide at the edge.
@export var touch_only_on_pad: bool = true
## The pressure used when the tip is down but nothing reports a pressure (a
## PC mouse standing in for the pen: holding the left button on the pad is the
## tip touching). 0.001 = gliding, 0.01 = the lazy flap, 1 = full. Only for
## checking the layout on the PC; the PC keyboard controls are in the Pose
## Test scene.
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
# The side button, as each way of reporting it last said (a press/release
# event, and the button mask on the moves). Held if either says held. Kept
# apart so a hovering move that doesn't list the button can't cancel a
# press that came as its own event.
var _side_by_event := false
var _side_by_mask := false
var _mask_seen := -1           # the last button list seen (for the readout)
var _last_button := "none yet"   # the last pen button event (kept on screen; moves don't overwrite it)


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
		_last_button = "screen touch %s index %d (device %d)" % ["down" if event.pressed else "up", event.index, event.device]
	elif event is InputEventScreenDrag:
		if event.index == _touch_index:
			pen.pen_pressure = clampf(event.pressure, 0.0, 1.0)
			_set_tilt(event.tilt)
			_set_slide(event.position)
		_last_event = "drag index %d pressure %.3f tilt %s" % [event.index, event.pressure, event.tilt]
	elif event is InputEventMouseMotion or event is InputEventMouseButton:
		_pen_as_mouse(event)
	elif event is InputEventKey:
		# Key presses, shown on the readout: from Android 14, a stylus button
		# can also arrive as a key press. Checking whether this phone's side
		# button does. (Read only, nothing acts on it yet.)
		_last_button = "key %s: keycode %d, physical %d, label %d, \"%s\" (device %d)" % ["down" if event.pressed else "up", event.keycode, event.physical_keycode, event.key_label, event.as_text(), event.device]
	else:
		# Anything else (shown on the readout, in case the side button turns
		# up as some other kind of event on a phone).
		_last_button = "other event: %s (device %d)" % [event.as_text(), event.device]


## The S Pen as Godot reports it on Android: NOT as screen touches, but as
## mouse events. The tip on the screen is the left mouse button held down
## (and each move carries the pen's pressure and tilt); the tip just above
## the screen is the mouse moving with no button held (hovering, with tilt);
## the side button is another mouse button. On a PC, the real mouse works
## the same way as a stand-in. (A finger's touch also makes a copy of itself
## as a pretend mouse event; those copies are skipped, because fingers are
## read as screen touches above.)
func _pen_as_mouse(event: InputEvent) -> void:
	# Readout: every change in the pen's button list, from any source (even
	# the ones skipped just below), so we can see how this phone sends buttons.
	if event.button_mask != _mask_seen:
		_mask_seen = event.button_mask
		_last_button = "buttons now %d (%s, device %d)" % [event.button_mask, "move" if event is InputEventMouseMotion else "button %d %s" % [event.button_index, "down" if event.pressed else "up"], event.device]
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		# Skip a finger's pretend copies (the left button and moves)... but
		# not other buttons: on this phone the S Pen's side button arrives
		# marked the same way (device -1), and it's the only way it comes.
		if not (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_LEFT):
			return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			# Tip down on the pad: touching. Tip up: lifted.
			if event.pressed and not _touching and _on_pad(event.position):
				_touching = true
				_touch_index = -2   # (-2 = the pen as a mouse, not a screen touch)
				_side_by_event = false
				_side_by_mask = false
				pen.pen_touching = true
				# (A button event carries no pressure; the next move reports
				# the real one, a frame later.)
				pen.pen_pressure = pc_mouse_pressure
				_set_slide(event.position)
			elif not event.pressed and _touching and _touch_index == -2:
				_lift()
		elif _is_side_button(event.button_index):
			_side_by_event = event.pressed
		_last_event = "pen button %d %s at %s" % [event.button_index, "down" if event.pressed else "up", event.position]
		_last_button = "button %d %s (button mask %d, device %d)" % [event.button_index, "down" if event.pressed else "up", event.button_mask, event.device]
		return
	# Moving: touching if the tip is down (left button held) and it went down
	# on the pad; hovering if no button is held. (Tip down off the pad is
	# ignored: that touch isn't the pen.)
	var tip_down: bool = (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
	if tip_down and _touching and _touch_index == -2:
		pen.pen_pressure = _pressure_of(event.pressure)
		_set_tilt(event.tilt)
		_set_slide(event.position)
	elif not tip_down and not _touching:
		_set_tilt(event.tilt)
		_set_slide(event.position)
		# (Some phones only show the side button in the moves' button mask,
		# with no separate press event; this catches it there too.)
		_side_by_mask = _side_button_in_mask(event.button_mask)
	_last_event = "pen %s at %s tilt %s pressure %.3f buttons %d" % ["TOUCHING" if tip_down else "hover", event.position, event.tilt, event.pressure, event.button_mask]


## True if this mouse-button number is the side button (see Side Button).
func _is_side_button(index: int) -> bool:
	if side_button == 0:
		return index != MOUSE_BUTTON_LEFT and index != MOUSE_BUTTON_WHEEL_UP and index != MOUSE_BUTTON_WHEEL_DOWN and index != MOUSE_BUTTON_WHEEL_LEFT and index != MOUSE_BUTTON_WHEEL_RIGHT
	return index == side_button


## True if a move's button mask shows the side button held.
func _side_button_in_mask(mask: int) -> bool:
	if side_button == 0:
		return (mask & ~MOUSE_BUTTON_MASK_LEFT) != 0
	return (mask & (1 << (side_button - 1))) != 0


## The pressure to use for the pen tip: what the pen reports, or, when
## nothing reports any (a PC mouse), Pc Mouse Pressure.
func _pressure_of(reported: float) -> float:
	if reported > 0.0:
		return clampf(reported, 0.0, 1.0)
	return pc_mouse_pressure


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
	# Held if either way of reporting it says held, and never with the tip
	# down (the button can't be read then).
	side_button_held = (_side_by_event or _side_by_mask) and not _touching
	_read_phone_tilt()
	_label.visible = show_raw_readings
	if show_raw_readings:
		_label.text = "PEN (raw): %s\nlast button: %s\npen state: %s pressure %.3f tilt (%.2f, %.2f) slide (%.2f, %.2f) side button %s\nphone gravity %s -> phone tilt (%.2f, %.2f)" % [
			_last_event, _last_button, "TOUCHING" if pen.pen_touching else "hovering", pen.pen_pressure,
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
