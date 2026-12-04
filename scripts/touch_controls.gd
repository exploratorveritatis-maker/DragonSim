extends Control
## Touch Controls (floating sticks, after "Red Wyvern Flight")
## ---------------------------------------------------------------------------
## On-screen controls for flying without the S Pen, laid out like the Red
## Wyvern Flight prototype: two FLOATING thumb sticks. Put a thumb down
## anywhere on the left half of the screen and the left stick appears right
## there, centered under it; the same for the right half. Let go and it's
## gone. (Faint rings in the bottom corners show where thumbs usually go.)
##
## The sticks don't fly the dragon themselves. Each frame they write the same
## "pen state" the S Pen writes (touching, pressure, tilt, slide) into
## PenControls, so the physics, the wings and Hold steering work exactly as
## they do with the pen; the sticks are just a different way of asking.
##
## IN THE AIR
##   LEFT stick  up / down  = nose up / nose down (the pen's forward/back
##                            tilt). "Invert Pitch" swaps it.
##               sideways   = bank and turn that way (the pen's sideways tilt;
##                            Hold steering - centered, he holds his course).
##   RIGHT stick up         = throttle: wingbeat effort, from the lazy hold
##                            flap (just past center) to full (all the way up).
##               down       = brake: both wings flare. The wingbeat stays at
##                            the hold flap (Brake Pressure), so braking
##                            doesn't climb, and held until he's stopped he
##                            hangs at that height, bobbing with each beat.
##               sideways   = a gentle yaw that way: his tail swings like a
##                            rudder (Tail Rudder Power in flight.gd), costing
##                            almost no speed.
##               down + sideways = a sharper turn on purpose: braking while
##                            yawing also flares that side's wing, and its drag
##                            swings him round faster while he slows.
##   The brake doesn't lift his nose: it stays where the left stick puts it.
##   BOTH sticks hard the same way sideways (left = roll, right = yaw) = a
##               BARREL ROLL: one full roll that way. Let both come back
##               toward center before the next one.
##   BREATH button = hold to inhale, let go to breathe (quick tap = fireball).
##
## ON THE GROUND
##   RIGHT stick up = run, down = stop, sideways = turn (the pen's slide on
##               the ground, with the claw turn when stopping and turning).
##   LEFT stick  pulled up = beat the wings to take off (past the flight's
##               Takeoff Pressure - 0.6 = 60% of the way up - he launches).
## ---------------------------------------------------------------------------

## Sent when the breath button is dragged in the layout editor.
signal moved

## The PenControls these drive, and the flight (to measure his rolls).
## Set by the scene.
var pen
var flight
## True while the breath button is held (the scene passes it to the breath).
var breath_held := false
## Controls on the screen that the sticks must leave alone (e.g. the LAYOUT
## button): a thumb landing on one of these doesn't start a stick.
var keep_clear: Array = []
## True while the layout is being edited: the breath button can be dragged.
var editing := false:
	set(v):
		editing = v
		_left.let_go()
		_right.let_go()
		if _breath != null:
			_breath.editing = v
		queue_redraw()

@export_group("Floating sticks")
## How far a thumb moves from where it landed to push a stick all the way
## (layout pixels, on a screen 648 tall in the mobile scene). Smaller = more
## sensitive, less thumb travel.
@export_range(30.0, 250.0, 1.0) var stick_reach: float = 90.0
## How much of each stick's middle does nothing, as a share of its reach,
## so a resting thumb doesn't move anything. (0.12 in the Red Wyvern.)
@export_range(0.0, 0.5, 0.01) var center_dead_zone: float = 0.12
## Push the left stick up to dive instead of climb (flight-sim style).
@export var invert_pitch: bool = false
## Draw the faint thumb rings in the bottom corners while no thumb is down.
@export var show_thumb_hints: bool = true

@export_group("Throttle and brake (right stick)")
## The wingbeat pressure just past the right stick's center (the pen's
## pressure scale: 0.01 = the lazy flap that holds height in a hover, 1 =
## full). The throttle runs from this at a small push to 1 at full up.
@export_range(0.0, 1.0, 0.001) var throttle_min_pressure: float = 0.01
## The wingbeat pressure while braking (right stick down). 0.01 = the hold
## flap: he doesn't climb while braking, and once stopped he hangs at that
## height. Lower = he sinks slowly once stopped; higher = he climbs.
@export_range(0.0, 0.1, 0.001) var brake_pressure: float = 0.01

@export_group("Barrel roll (both sticks)")
## How far both sticks must be pushed sideways (the same way) to start a
## barrel roll (0 to 1). (0.6 in the Red Wyvern.)
@export_range(0.3, 1.0, 0.05) var barrel_roll_from: float = 0.6
## Both sticks must come back inside this before another barrel roll can
## start (0.4 in the Red Wyvern).
@export_range(0.1, 0.9, 0.05) var barrel_roll_rearm: float = 0.4
## He keeps turning for a moment after the wing unfolds, so the wing unfolds
## early: when he's this many seconds of turning (at the speed he's rolling
## right then) from being all the way round. Because it's measured in time, a
## faster roll unfolds further from the end, so he comes out upright at any
## Fold Roll Power. Comes out still leaning the way he rolled (stops short):
## lower it; comes out leaning the other way (rolls past): raise it.
@export_range(0.0, 0.6, 0.01) var roll_coast_seconds: float = 0.2
## After a roll he levels his wings himself, like the pen being lifted but
## quicker: banking back against whatever lean he comes out with, for up to
## Level Out Seconds or until he's within 3 degrees of upright. Moving the
## left stick sideways takes over straight away. 0 = no levelling out.
@export_range(0.0, 3.0, 0.1) var level_out_seconds: float = 1.5
## How far off upright he must be for full opposite bank while levelling out
## (degrees). Lower = snaps upright harder (and can wobble past); higher =
## eases upright more gently.
@export_range(5.0, 90.0, 1.0) var level_out_full_bank_degrees: float = 25.0
## While levelling out, how far ahead (seconds) he judges where his lean is
## heading, so he eases off before he gets upright instead of swinging past.
## Wobbles past upright: raise it; levels out sluggishly: lower it.
@export_range(0.0, 0.5, 0.01) var level_out_lookahead: float = 0.15
## Safety: a roll that hasn't finished after this many seconds stops anyway.
@export_range(0.5, 10.0, 0.1) var roll_give_up_seconds: float = 4.0

@export_group("Breath button")
## Size of the breath button (layout pixels).
@export_range(40.0, 250.0, 2.0) var breath_button_size: float = 110.0

var _left := _Stick.new()
var _right := _Stick.new()
var _breath: _BreathButton
## Where the breath button sits, as a share of the screen (top-left corner).
## Negative = not moved yet: the default spot, above the right thumb.
var breath_spot := Vector2(-1.0, -1.0)

# The barrel roll in progress.
var _roll_dir := 0              # -1 = rolling left, 1 = right, 0 = not rolling
var _roll_done := 0.0           # degrees rolled so far
var _roll_time := 0.0           # seconds since it started
var _roll_armed := true         # sticks have come back since the last one
var _prev_right := Vector3.ZERO # his right-hand direction last frame (to measure the roll)
var _roll_rate := 0.0           # how fast he's rolling, in the roll's direction (degrees per second)
var _level_left := 0.0          # seconds of levelling out left after a roll
var _prev_lean := 0.0           # his lean last frame (to see where it's heading)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breath = _BreathButton.new()
	add_child(_breath)
	_breath.moved.connect(func():
		breath_spot = _breath.position / get_viewport_rect().size
		moved.emit())
	place_controls()
	resized.connect(place_controls)


## Puts the breath button in its saved spot, or above the right thumb.
func place_controls() -> void:
	if _breath == null:
		return
	var screen := get_viewport_rect().size
	_breath.size = Vector2(breath_button_size, breath_button_size)
	if breath_spot.x < 0.0:
		_breath.position = Vector2(screen.x - breath_button_size - 46.0, screen.y - breath_button_size - 230.0)
	else:
		_breath.position = breath_spot * screen
	_breath.keep_on_screen()


## Back to the default spot (the layout editor's Reset).
func reset_spots() -> void:
	breath_spot = Vector2(-1.0, -1.0)
	place_controls()


func _input(event: InputEvent) -> void:
	if not visible or editing:
		return
	var p := _read(event)
	if p.is_empty():
		return
	var finger: int = p[0]
	var pos: Vector2 = p[1]
	var down: bool = p[2]
	var is_press: bool = p[3]
	if is_press and down:
		# A thumb landing: start the stick for that half of the screen, unless
		# it landed on a button.
		if _breath.get_global_rect().has_point(pos) or _on_kept_clear(pos):
			return
		var s := _left if pos.x < get_viewport_rect().size.x * 0.5 else _right
		if s.finger == -99:
			s.start(finger, pos)
			queue_redraw()
	elif is_press:
		for s in [_left, _right]:
			if s.finger == finger:
				s.let_go()
				queue_redraw()
	else:
		for s in [_left, _right]:
			if s.finger == finger:
				s.move_to(pos, stick_reach)
				queue_redraw()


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
	if event is InputEventMouseMotion and (_left.finger == -2 or _right.finger == -2):
		return [-2, event.position, true, false]
	return []


func _on_kept_clear(pos: Vector2) -> bool:
	for c in keep_clear:
		if c != null and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false


func _process(delta: float) -> void:
	if pen != null and (not visible or editing):
		# Not in use: hand the tail and the brake's nose back to the pen.
		pen.tail_yaw = 0.0
		pen.brake_keeps_nose = false
		pen.tail_turns_level = false
	if not visible or pen == null or editing:
		breath_held = false
		return
	pen.brake_keeps_nose = true
	breath_held = _breath.held
	var l := _left.output(center_dead_zone)
	var r := _right.output(center_dead_zone)
	var nose_up := l.y * (-1.0 if invert_pitch else 1.0)
	var tilt := Vector2.ZERO
	var slide := Vector2.ZERO
	var pressure := 0.0
	var yaw := 0.0
	if pen.on_ground:
		# On his feet: the right stick runs and turns him (the pen's slide),
		# and pulling the left stick up beats the wings to take off.
		_roll_dir = 0
		_level_left = 0.0
		slide = r
		pressure = maxf(nose_up, 0.0)
		tilt = Vector2(0.0, -nose_up)
	else:
		# Left stick: nose up/down and bank (the pen's tilt: + y = nose down).
		tilt = Vector2(l.x, -nose_up)
		# Right stick up = throttle, down = brake.
		if r.y > 0.0:
			pressure = lerpf(throttle_min_pressure, 1.0, r.y)
		var brake := maxf(-r.y, 0.0)
		if brake > 0.0:
			pressure = brake_pressure
		# Right stick sideways = a gentle yaw, by the tail. Braking at the
		# same time also flares that side's wing (the pen's back-and-to-the-
		# side slide: the inside wing flares, the other opens toward glide),
		# a sharper turn that costs speed.
		yaw = r.x
		if brake > 0.0:
			slide = Vector2(r.x, -brake)
		# Barrel roll: both sticks hard the same way. While it runs, that
		# side's wing folds (the pen's side slide) and he banks hard that way.
		var roll_side := _barrel_roll(l.x, r.x, delta)
		if roll_side != 0:
			slide = Vector2(float(roll_side), 0.0)
			tilt.x = float(roll_side)
		elif _level_left > 0.0:
			tilt.x = _level_out(l.x, delta)
	var active: bool = _left.finger != -99 or _right.finger != -99 or _roll_dir != 0 or _level_left > 0.0
	pen.pen_touching = active
	pen.pen_pressure = pressure if active else 0.0
	pen.pen_tilt = tilt
	pen.pen_slide = slide if active else Vector2.ZERO
	pen.tail_yaw = yaw
	# During a roll (and levelling out after it), the tail turns him around
	# the horizon, so holding it over makes a turning barrel roll.
	pen.tail_turns_level = _roll_dir != 0 or _level_left > 0.0


## The barrel roll: starts when both sticks are pushed hard the same way
## sideways, then keeps the wing folded until he's come all the way round.
## Returns which way to roll this frame (-1, 0 or 1).
func _barrel_roll(lx: float, rx: float, delta: float) -> int:
	_measure_roll()
	if _roll_dir == 0 and _roll_armed and absf(lx) >= barrel_roll_from and absf(rx) >= barrel_roll_from and signf(lx) == signf(rx):
		_roll_dir = 1 if lx > 0.0 else -1
		_roll_done = 0.0
		_roll_time = 0.0
		_roll_armed = false
	if absf(lx) < barrel_roll_rearm or absf(rx) < barrel_roll_rearm:
		_roll_armed = true
	if _roll_dir != 0:
		_roll_time += delta
		# Unfold once the turning he'll keep after letting go (his roll speed
		# times Roll Coast Seconds) would carry him the rest of the way round.
		var coast := maxf(_roll_rate, 0.0) * roll_coast_seconds
		if _roll_done + coast >= 360.0 or _roll_time > roll_give_up_seconds:
			_roll_dir = 0
			_level_left = level_out_seconds
			_prev_lean = flight.lean_deg if flight != null else 0.0
	return _roll_dir


## Levelling out after a roll: banks him back against his lean (judged a
## moment ahead, so he doesn't swing past upright). Returns the bank to use
## (-1 to 1, + = bank right). Ends early when he's upright and steady, or the
## moment the left stick is moved sideways (it's yours again).
func _level_out(lx: float, delta: float) -> float:
	if flight == null or absf(lx) > 0.2:
		_level_left = 0.0
		return lx
	var lean: float = flight.lean_deg
	var heading := wrapf(lean - _prev_lean, -180.0, 180.0) / maxf(delta, 0.001)
	_prev_lean = lean
	_level_left -= delta
	var ahead := lean + heading * level_out_lookahead
	if absf(lean) < 3.0 and absf(heading) < 20.0:
		_level_left = 0.0
	return clampf(-ahead / level_out_full_bank_degrees, -1.0, 1.0)


## Adds up how far he has rolled (in the roll's direction) since last frame,
## from how his right-hand side turned around his nose.
func _measure_roll() -> void:
	if flight == null:
		return
	var fwd: Vector3 = (flight.attitude * flight._fwd_flat).normalized()
	var right: Vector3 = (flight.attitude * flight._fwd_flat.cross(Vector3.UP)).normalized()
	if _roll_dir != 0 and _prev_right != Vector3.ZERO:
		# Turning about his nose so his right side goes down = rolling right (+).
		var step := rad_to_deg(_prev_right.signed_angle_to(right, fwd)) * float(_roll_dir)
		_roll_done += step
		var dt := get_process_delta_time()
		if dt > 0.0:
			_roll_rate = step / dt
	else:
		_roll_rate = 0.0
	_prev_right = right


func _draw() -> void:
	var screen := get_viewport_rect().size
	var reach := stick_reach
	var hints := [Vector2(30.0 + reach, screen.y - 46.0 - reach), Vector2(screen.x - 30.0 - reach, screen.y - 46.0 - reach)]
	for i in 2:
		var s: _Stick = [_left, _right][i]
		if s.finger != -99:
			draw_circle(s.origin, reach, Color(0.12, 0.05, 0.06, 0.45))
			draw_arc(s.origin, reach, 0.0, TAU, 48, Color(1.0, 0.63, 0.43, 0.5), 2.0)
			draw_circle(s.origin + Vector2(s.value.x, -s.value.y) * reach * 0.6, reach * 0.37, Color(1.0, 0.48, 0.27, 0.9))
		elif show_thumb_hints and not editing:
			draw_circle(hints[i], reach, Color(0.12, 0.05, 0.06, 0.2))
			draw_arc(hints[i], reach, 0.0, TAU, 48, Color(1.0, 0.63, 0.43, 0.25), 1.5)


# ---------------------------------------------------------------------------
# A floating stick: appears where its thumb lands, follows it, and is gone
# when the thumb lifts.
# ---------------------------------------------------------------------------
class _Stick:
	var finger := -99           # which finger (-2 = the mouse), -99 = none
	var origin := Vector2.ZERO  # where the thumb landed (the stick's center)
	var value := Vector2.ZERO   # -1..1; y + = up the screen

	func start(f: int, pos: Vector2) -> void:
		finger = f
		origin = pos
		value = Vector2.ZERO

	func move_to(pos: Vector2, reach: float) -> void:
		var v := (pos - origin) / reach
		v.y = -v.y
		if v.length() > 1.0:
			v = v.normalized()
		value = v

	func let_go() -> void:
		finger = -99
		value = Vector2.ZERO

	## The value with the middle dead zone taken out (still -1..1 each way),
	## each direction on its own, the same way the Red Wyvern does it.
	func output(dead: float) -> Vector2:
		return Vector2(_dz(value.x, dead), _dz(value.y, dead))

	func _dz(v: float, dead: float) -> float:
		if absf(v) < dead:
			return 0.0
		return (v - signf(v) * dead) / maxf(1.0 - dead, 0.001)


# ---------------------------------------------------------------------------
# The breath button: held while a finger is on it. Dragged in the layout
# editor.
# ---------------------------------------------------------------------------
class _BreathButton extends Control:
	signal moved
	var held := false
	var editing := false:
		set(v):
			editing = v
			held = false
			_finger = -99
			queue_redraw()
	var _finger := -99
	var _drag_from := Vector2.ZERO

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _input(event: InputEvent) -> void:
		if not is_visible_in_tree():
			return
		var p: Array = []
		if event is InputEventScreenTouch:
			p = [event.index, event.position, event.pressed, true]
		elif event is InputEventScreenDrag:
			p = [event.index, event.position, true, false]
		elif not DisplayServer.is_touchscreen_available():
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
				p = [-2, event.position, event.pressed, true]
			elif event is InputEventMouseMotion and _finger == -2:
				p = [-2, event.position, true, false]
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
				held = not editing
				queue_redraw()
		elif idx == _finger:
			if is_press and not down:
				_finger = -99
				held = false
				queue_redraw()
			elif editing:
				position += pos - _drag_from
				_drag_from = pos
				keep_on_screen()
				moved.emit()

	func keep_on_screen() -> void:
		var screen := get_viewport_rect().size
		position.x = clampf(position.x, 0.0, maxf(screen.x - size.x, 0.0))
		position.y = clampf(position.y, 0.0, maxf(screen.y - size.y, 0.0))

	func _draw() -> void:
		var c := size * 0.5
		var font := get_theme_default_font()
		var edge := Color(1.0, 0.85, 0.2, 0.95) if editing else Color(1.0, 0.48, 0.27, 0.9)
		draw_circle(c, size.x * 0.5, Color(1.0, 0.48, 0.27, 0.85) if held else Color(0.12, 0.05, 0.06, 0.5))
		draw_arc(c, size.x * 0.5, 0.0, TAU, 40, edge, 4.0 if editing else 2.0)
		draw_string(font, Vector2(0, c.y + 7), "Drag" if editing else "Breath", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(1, 0.92, 0.87))
