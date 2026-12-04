extends Control
## Touch Controls (twin sticks)
## ---------------------------------------------------------------------------
## On-screen controls for flying without the S Pen: two thumb sticks. They
## don't fly the dragon themselves; each frame they write the same "pen state"
## the S Pen writes (touching, pressure, tilt, slide) into PenControls, so the
## physics, the wings and Hold steering all work exactly as they do with the
## pen. Both sticks spring back to center when let go.
##
## LEFT STICK  - speed and steering
##   forward  = throttle: wingbeat effort, from the lazy hold flap (just past
##              center) up to full (all the way forward).
##   back     = brakes: both wings flare. The wings keep a hold-height flap
##              (Brake Pressure) while braking, so braking never climbs; held
##              until he's stopped, he hangs in place, bouncing with each
##              wingbeat. (The flight's own hover rules do that part.)
##   sideways = tilt steering: the pen's sideways tilt (Hold steering turns
##              him that way, and centered he holds his direction).
##
## RIGHT STICK - diving, climbing and rolling
##   forward  = dive (the pen tilted forward). Past "Dive Tuck From", both
##              wings also tuck in, more the farther forward.
##   back     = climb (the pen tilted back).
##   sideways = roll that way, by folding that side's wing (the pen's side
##              slide). A quick flick does one full roll as a dodge; holding
##              it keeps rolling. Either way, once the stick is let go he
##              finishes the roll he's in, so he always comes out upright.
##
## ON THE GROUND the left stick runs him the way the pen's slide does
## (forward = run, back = stop, sideways = turn, back + sideways = the claw
## turn), and pulling the right stick back is the wingbeat for a takeoff
## (past the flight's Takeoff Pressure, 0.6 = 60% of the way back, he
## launches).
##
## LAYOUT: left stick bottom-left, right stick bottom-right. In the mobile
## scene's LAYOUT editor they can be dragged anywhere (see "editing").
## ---------------------------------------------------------------------------

## Sent when a stick is dragged to a new spot in the layout editor.
signal moved

## The PenControls these drive, and the flight (to measure his rolls).
## Set by the scene.
var pen
var flight
## (There's no breath button in the twin-stick layout; kept so the scenes
## that read it still work.)
var breath_held := false
## True while the layout is being edited: the sticks can then be dragged to
## new spots instead of being used.
var editing := false:
	set(v):
		editing = v
		if _left != null:
			_left.editing = v
			_right.editing = v

@export_group("Twin sticks: layout")
## Size of each stick's circle (layout pixels, on a screen 648 tall in the
## mobile scene).
@export_range(80.0, 500.0, 5.0) var stick_size: float = 200.0
## Gap between each stick and the screen's side and bottom edges.
@export_range(0.0, 600.0, 5.0) var side_margin: float = 40.0
@export_range(0.0, 400.0, 5.0) var bottom_margin: float = 30.0
## How much of each stick's middle does nothing, as a share of its reach, so
## a resting thumb doesn't move anything.
@export_range(0.0, 0.5, 0.01) var center_dead_zone: float = 0.08

@export_group("Left stick: throttle, brake, steering")
## The wingbeat pressure just past the stick's center (the pen's pressure
## scale: 0.01 = the lazy flap that holds height in a hover, 1 = full). The
## throttle runs from this at a small push to 1 at full forward.
@export_range(0.0, 1.0, 0.001) var throttle_min_pressure: float = 0.01
## The wingbeat pressure while braking (stick back). 0.01 = the hold flap: he
## doesn't climb while braking, and once stopped he hangs at that height.
## Lower = he sinks slowly once stopped; higher = he climbs.
@export_range(0.0, 0.1, 0.001) var brake_pressure: float = 0.01

@export_group("Right stick: dive, climb, roll")
## How far forward the right stick has to go before the wings start tucking
## for the dive (0 to 1 of the stick's reach). They tuck fully at full forward.
## Lower = he tucks into steeper dives sooner.
@export_range(0.2, 1.0, 0.01) var dive_tuck_from: float = 0.7
## How far sideways the right stick has to go to start a roll (0 to 1).
@export_range(0.2, 0.95, 0.05) var roll_from: float = 0.5
## When a roll is finishing (stick let go), the wing unfolds this many degrees
## before he's all the way round, because he keeps turning a little after.
## If he stops short of upright, lower this; if he rolls past, raise it.
@export_range(0.0, 120.0, 1.0) var roll_finish_early_degrees: float = 30.0
## Safety: a roll that hasn't finished after this many seconds (stick let go)
## stops anyway.
@export_range(0.5, 10.0, 0.1) var roll_give_up_seconds: float = 3.0

var _left: _Stick
var _right: _Stick
## Where each stick sits, as a share of the screen (top-left corner of its
## box). Negative = not moved yet: use its corner.
var left_spot := Vector2(-1.0, -1.0)
var right_spot := Vector2(-1.0, -1.0)

# The roll in progress (right stick sideways).
var _roll_dir := 0              # -1 = rolling left, 1 = right, 0 = not rolling
var _roll_done := 0.0           # degrees rolled so far in this roll
var _roll_stick_held := false   # the stick is still past Roll From
var _roll_target := 0.0         # degrees to reach once the stick is let go
var _roll_time := 0.0           # seconds since the stick was let go
var _prev_right := Vector3.ZERO # his right-hand direction last frame (to measure the roll)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left = _Stick.new()
	_left.title = "SPEED / STEER"
	add_child(_left)
	_right = _Stick.new()
	_right.title = "DIVE / CLIMB / ROLL"
	add_child(_right)
	_left.moved.connect(_remember_spots)
	_right.moved.connect(_remember_spots)
	place_sticks()
	resized.connect(place_sticks)


## Puts each stick in its saved spot, or its corner.
func place_sticks() -> void:
	if _left == null:
		return
	var screen := get_viewport_rect().size
	for s in [_left, _right]:
		s.size = Vector2(stick_size, stick_size)
	if left_spot.x < 0.0:
		_left.position = Vector2(side_margin, screen.y - bottom_margin - stick_size)
	else:
		_left.position = left_spot * screen
	if right_spot.x < 0.0:
		_right.position = Vector2(screen.x - side_margin - stick_size, screen.y - bottom_margin - stick_size)
	else:
		_right.position = right_spot * screen
	_left.keep_on_screen()
	_right.keep_on_screen()


## Back to the corners (the layout editor's Reset).
func reset_spots() -> void:
	left_spot = Vector2(-1.0, -1.0)
	right_spot = Vector2(-1.0, -1.0)
	place_sticks()


func _remember_spots() -> void:
	var screen := get_viewport_rect().size
	left_spot = _left.position / screen
	right_spot = _right.position / screen
	moved.emit()


func _process(delta: float) -> void:
	if not visible or pen == null or editing:
		breath_held = false
		return
	_left.dead = center_dead_zone
	_right.dead = center_dead_zone
	var l: Vector2 = _left.output()
	var r: Vector2 = _right.output()
	var tilt := Vector2.ZERO
	var slide := Vector2.ZERO
	var pressure := 0.0
	if pen.on_ground:
		# On his feet: the left stick runs him (the pen's slide), and pulling
		# the right stick back beats the wings for a takeoff.
		_stop_roll()
		slide = l
		pressure = maxf(-r.y, 0.0)
		tilt = Vector2(l.x, 0.0)
	else:
		# Left stick: forward = throttle, back = brake (hold-height flap),
		# sideways = tilt steering.
		if l.y > 0.0:
			pressure = lerpf(throttle_min_pressure, 1.0, l.y)
		elif l.y < 0.0:
			pressure = brake_pressure
			slide.y = l.y
		# Right stick: forward = dive (tucking past Dive Tuck From),
		# back = climb.
		tilt = Vector2(l.x, r.y)
		if r.y > dive_tuck_from and slide.y == 0.0:
			slide.y = (r.y - dive_tuck_from) / maxf(1.0 - dive_tuck_from, 0.001)
		# Right stick sideways = roll.
		slide.x = _roll(r.x, delta)
	var active: bool = _left.held or _right.held or _roll_dir != 0
	pen.pen_touching = active
	pen.pen_pressure = pressure if active else 0.0
	pen.pen_tilt = tilt
	pen.pen_slide = slide if active else Vector2.ZERO


## The roll: works out which way to fold a wing this frame (-1, 0 or 1).
## Past Roll From it rolls that way; let go, it keeps going until the roll
## it's in comes round to upright (a quick flick = one full roll, a dodge).
func _roll(stick_x: float, delta: float) -> float:
	_measure_roll()
	if absf(stick_x) >= roll_from:
		var dir := 1 if stick_x > 0.0 else -1
		if dir != _roll_dir:
			_roll_dir = dir
			_roll_done = 0.0
		_roll_stick_held = true
		_roll_time = 0.0
	elif _roll_stick_held:
		# Just let go: finish to the next whole turn (at least one full roll).
		_roll_stick_held = false
		_roll_target = ceilf((_roll_done + 1.0) / 360.0) * 360.0
		_roll_time = 0.0
	if _roll_dir != 0 and not _roll_stick_held:
		_roll_time += delta
		if _roll_done >= _roll_target - roll_finish_early_degrees or _roll_time > roll_give_up_seconds:
			_roll_dir = 0
	return float(_roll_dir)


## Adds up how far he has rolled (in the roll's direction) since last frame,
## from how his right-hand side turned around his nose.
func _measure_roll() -> void:
	if flight == null:
		return
	var fwd: Vector3 = (flight.attitude * flight._fwd_flat).normalized()
	var right: Vector3 = (flight.attitude * flight._fwd_flat.cross(Vector3.UP)).normalized()
	if _roll_dir != 0 and _prev_right != Vector3.ZERO:
		# Turning about his nose so his right side goes down = rolling right (+).
		_roll_done += rad_to_deg(_prev_right.signed_angle_to(right, fwd)) * float(_roll_dir)
	_prev_right = right


func _stop_roll() -> void:
	_roll_dir = 0
	_roll_stick_held = false
	_roll_done = 0.0


# ---------------------------------------------------------------------------
# A thumb stick: follows its own finger (or the mouse on a PC), springs back
# to center when let go. In the layout editor it's dragged instead.
# ---------------------------------------------------------------------------
class _Stick extends Control:
	signal moved
	var title := ""
	var dead := 0.0
	var value := Vector2.ZERO   # -1..1; y + = forward (up the screen)
	var held := false
	var editing := false:
		set(v):
			editing = v
			_finger = -99
			held = false
			value = Vector2.ZERO
			queue_redraw()
	var _finger := -99
	var _drag_from := Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## The stick's value with the middle dead zone taken out (still -1..1).
	func output() -> Vector2:
		var m := value.length()
		if m <= dead:
			return Vector2.ZERO
		return value / m * ((m - dead) / maxf(1.0 - dead, 0.001))

	func _input(event: InputEvent) -> void:
		var p := _read(event)
		if p.is_empty():
			return
		var idx: int = p[0]
		var pos: Vector2 = p[1]
		var down: bool = p[2]
		var is_press: bool = p[3]
		if _finger == -99:
			if is_press and down and get_global_rect().has_point(pos):
				_finger = idx
				_drag_from = pos
				if not editing:
					held = true
					_set_from(pos)
		elif idx == _finger:
			if is_press and not down:
				_finger = -99
				held = false
				value = Vector2.ZERO   # let go: back to center
				queue_redraw()
			elif editing:
				position += pos - _drag_from
				_drag_from = pos
				keep_on_screen()
				moved.emit()
				queue_redraw()
			else:
				_set_from(pos)

	## Which finger (or the mouse, as -2) an event belongs to, and where:
	## [finger, position, is it down, is this a press/release event].
	func _read(event: InputEvent) -> Array:
		if event is InputEventScreenTouch:
			return [event.index, event.position, event.pressed, true]
		if event is InputEventScreenDrag:
			return [event.index, event.position, true, false]
		# Phones also send pretend mouse copies of finger touches; skip them.
		if DisplayServer.is_touchscreen_available():
			return []
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			return [-2, event.position, event.pressed, true]
		if event is InputEventMouseMotion and _finger == -2:
			return [-2, event.position, true, false]
		return []

	func _set_from(pos: Vector2) -> void:
		var r := get_global_rect()
		var v := (pos - r.get_center()) / (r.size * 0.5)
		v.y = -v.y
		if v.length() > 1.0:
			v = v.normalized()
		value = v
		queue_redraw()

	func keep_on_screen() -> void:
		var screen := get_viewport_rect().size
		position.x = clampf(position.x, 0.0, maxf(screen.x - size.x, 0.0))
		position.y = clampf(position.y, 0.0, maxf(screen.y - size.y, 0.0))

	func _draw() -> void:
		var c := size * 0.5
		var font := get_theme_default_font()
		var edge := Color(1.0, 0.85, 0.2, 0.95) if editing else Color(1, 1, 1, 0.5)
		draw_circle(c, size.x * 0.5, Color(0.1, 0.1, 0.12, 0.45))
		draw_arc(c, size.x * 0.5, 0.0, TAU, 48, edge, 4.0 if editing else 2.0)
		draw_arc(c, size.x * 0.5 * dead, 0.0, TAU, 24, Color(1, 1, 1, 0.2), 1.0)
		if editing:
			draw_string(font, Vector2(0, c.y), "Drag to move", HORIZONTAL_ALIGNMENT_CENTER, size.x, 18, edge)
			return
		var knob := c + Vector2(value.x, -value.y) * size * 0.5
		draw_circle(knob, size.x * 0.16, Color(1.0, 0.55, 0.2, 0.9 if held else 0.5))
		draw_string(font, Vector2(0, -6), title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 13, Color(1, 1, 1, 0.8))
