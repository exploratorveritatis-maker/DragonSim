class_name PenControls
extends Node
## Pen Controls
## ---------------------------------------------------------------------------
## Turns what the S Pen is doing into what the dragon does. The rules:
##
##   Pen TILT     controls the dragon's TILT (his whole body angle).
##   Pen SLIDE    controls the wings' TUCK and FLARE.
##   Pen PRESSURE controls the wingbeat EFFORT.
##   Pen HOVER    (tip above the screen, not touching) is CAMERA ONLY: where
##                the tip hovers over the pad turns his HEAD (forward = head
##                tilts forward/down, back = head tilts back/up, left and right
##                turn it), and the camera rides on a spring arm from the top of
##                his head (see head_camera.gd), so the head moves the camera.
##                Nothing else moves: he glides with his wings in the glide pose
##                and keeps his current body angle.
##
## The pen's state is written into the four "pen state" variables below by
## whatever is reading the pen: the mouse fields in the Pose Test for now, and
## the real S Pen on the phone later. This script does not care which.
##
## In flight, the tilt steers him with Hold steering (flight.gd): back /
## forward turns his path up / down, sideways turns him left / right, and
## centered he holds the direction he's pointing. The wings only flare or tuck
## when the slide moves. On the pose bench (no flight), the tilt just turns
## the whole model so the angles can be seen.
## ---------------------------------------------------------------------------

## The rig this drives. Set by whoever creates this node.
var rig: DragonRig
## True while flight physics (flight.gd) is flying the dragon. Then the pen
## only works the wings: pen tilt sets how hard the wings twist and sweep
## (pitch_work, roll_work), the slide sets tuck, flare and one-wing folds
## (fold_roll), and flight.gd works out how the air turns and moves him.
## While false (the pose bench, no physics), pen tilt instead swings him
## toward an angle so the poses can be looked at.
var flight_active := false
## How hard the wings are working to pitch him, -1 (nose down) to 1 (nose up).
var pitch_work: float:
	get:
		return _wing_pitch_work
## How hard the wings are working to roll him, -1 (left) to 1 (right).
var roll_work: float:
	get:
		return _wing_lean_work
## One wing folded by the side slide: + = right wing (rolls right), - = left.
var fold_roll: float:
	get:
		return _fold_side
## (Pose bench only) the angle the wings have swung him to, in degrees.
var body_pitch: float:
	get:
		return _pitch
var body_lean: float:
	get:
		return _lean

# --- Pen state (written by the pen reader) -----------------------------------

## Set by the touch sticks (never by the pen): while true, braking (both
## wings flared) doesn't swing his nose up into the brake pose, and Hold
## steering keeps holding the nose where the left stick puts it. (With the
## pen, the brake rears him back, as designed.)
var brake_keeps_nose := false
## The tail swung like a rudder, -1 (to swing him left) to 1 (right). Set by
## the touch sticks' right stick sideways, for a gentle yaw that costs almost
## no speed. The pen doesn't use it (always 0).
var tail_yaw := 0.0
## (Set by the touch sticks' direct layouts.) Direct Steer: the stick's pitch
## and roll go straight to his wings (Direct Pitch, Direct Roll, -1..1: + =
## nose up, roll right) instead of Hold steering. Direct Wings: each wing's
## shape is set directly (Direct Wing L / R: -1 flared .. 0 open .. 1 tucked)
## instead of from the slide.
var direct_steer := false
var direct_pitch := 0.0
var direct_roll := 0.0
## (Touch sticks, direct layouts:) how much banking swings him round with
## his turn, for the layout in use (0 to 1); -1 = use Flight's Direct Turn
## With Bank.
var direct_turn_share := -1.0
## (Touch sticks, Tilt steering, snappy:) the roll and pitch speeds asked
## for, radians per second about his own body (+ = roll right, nose up).
## Flight gets him to them almost at once (Rate Response S) instead of
## building them up through his wings.
var rate_steer := false
var roll_rate_target := 0.0
var pitch_rate_target := 0.0
var yaw_rate_target := 0.0
var direct_wings := false
var direct_wing_l := 0.0
var direct_wing_r := 0.0
## (Touch sticks, Wings and tail: how far the tail stick turns his head, degrees.)
var direct_head_yaw := 0.0
## Set by the touch sticks during a barrel roll (and the levelling out after
## it): while true, the tail turns him around the horizon (the world's up)
## instead of around his own body, so holding it over keeps turning him the
## same way even while he's upside down - a turning barrel roll.
var tail_turns_level := false
## Set by the touch sticks once he's braked to a stop in the air: he hangs
## from his wings in the hover stroke (as when the pen is lifted), so he holds
## his place instead of flying off along his nose. The pen doesn't use it.
var hover_hold := false
## Set by the touch sticks while he's dropping from a hover (brake held at a
## stop): he stops flapping altogether and falls, instead of his wings
## beating to slow him. The pen doesn't use it.
var hover_drop := false
## Set by the touch sticks while he's letting himself down from a hover
## (brake pulled part way at a stop): the sinking speed to settle at, in feet
## per second, in place of Flight's Hover Sink Speed Fps. -1 = use Flight's.
## The pen doesn't use it.
var hover_sink_fps := -1.0
## Set by the touch sticks while the glide button is held: he stops flapping
## even when he's too slow to glide (normally he keeps beating then, rather
## than dropping). Slow, he sinks and drops his nose to gain speed - your
## choice. The pen doesn't use it.
var glide_hold := false
## Set by the touch sticks: how fast his wings beat, as a pressure on the
## pen's scale (-1 = just from the pressure, as with the pen). Flying fast,
## the sticks have him beat faster to match his speed, while pen_pressure
## still sets how hard each beat pushes (Flight uses pen_pressure for that
## while this is set). Shown on the rig as the beat.
var beat_rate_pressure := -1.0
## Set by the touch sticks while they're in use: when the sticks are let go
## (like lifting the pen), he levels his wings but keeps his nose angle,
## instead of bringing his nose back to the horizon too. The pen doesn't use
## it (lifting the pen still levels him fully).
var keep_pitch_when_lifted := false

## Is the pen touching the screen? (False = hovering above it.)
var pen_touching := false
## Pen pressure, 0 to 1, while touching. The S Pen reports as little as 0.001.
var pen_pressure := 0.0
## Where the tip is over the control pad, from its center: x = -1 (left) to
## 1 (right), y = -1 (back, toward you) to 1 (forward, away from you).
## While touching this is the slide (wings); while hovering it turns the head.
var pen_slide := Vector2.ZERO
## How the PHONE itself is tilted (from its motion sensor), -1 to 1 on each
## axis: x = tipped right (+) / left (-), y = top tipped away (+) / toward
## you (-). 0, 0 = held at its normal angle. While flying, this turns his head
## (and so the camera and his aim). Written by the phone reader, or by the
## stand-in field in the Pose Test.
var phone_tilt := Vector2.ZERO
## Which way the pen leans away from straight up: x = -1 (fully left) to
## 1 (fully right), y = -1 (fully back) to 1 (fully forward). 0, 0 = vertical.
var pen_tilt := Vector2.ZERO

# --- Settings ----------------------------------------------------------------

@export_group("Slide (wings)")
## Size of the dead zone in the middle of the pad, as a share of the distance
## to the edge. Inside it the wings stay in the glide pose, so a resting pen
## doesn't move them by accident.
@export_range(0.0, 0.5, 0.01) var slide_dead_zone: float = 0.1
## Sliding forward tucks both wings; sliding back flares both wings. This is
## how far along the pad (from the dead zone to the edge) reaches full tuck or
## full flare. 1 = the very edge; lower = full tuck/flare is reached sooner.
@export_range(0.2, 1.0, 0.05) var slide_full_reach: float = 1.0
## Sliding to one side rolls him the way birds do, by folding one wing and
## reaching the other one out: sliding right folds the right wing more and
## extends the left wing toward fully open (and the opposite for left). The
## reaching wing first unfolds from any tuck, then extends; it never flares.
## In the back half of the pad (braking), sliding to a side instead keeps that
## side's wing flared and opens the other, to pivot that way.
## This is how strongly the side-to-side position does that. 0 = no roll.
@export_range(0.0, 2.0, 0.05) var slide_side_strength: float = 1.0

@export_group("Steering")
@export_group("Phone tilt (head while flying)")
## How far his head turns left/right with the phone fully tipped, in degrees.
@export_range(0.0, 120.0, 1.0) var phone_head_max_turn: float = 60.0
## How far his head tips down (phone top tipped away) and up (toward you).
@export_range(0.0, 90.0, 1.0) var phone_head_max_down: float = 45.0
@export_range(0.0, 90.0, 1.0) var phone_head_max_up: float = 45.0
## Dead zone around the phone's normal angle, so ordinary hand wobble
## doesn't swing his head.
@export_range(0.0, 0.5, 0.01) var phone_dead_zone: float = 0.08

@export_group("Hover (head and camera)")
## How far the head turns left or right with the hover spot at the side edge
## of the pad, in degrees. (The rig's own "Look Max Yaw" still limits it.)
@export_range(0.0, 120.0, 1.0) var hover_head_max_turn: float = 90.0
## How far the head tilts down (hover spot at the forward edge) and up (hover
## spot at the back edge), in degrees.
@export_range(0.0, 90.0, 1.0) var hover_head_max_down: float = 60.0
@export_range(0.0, 90.0, 1.0) var hover_head_max_up: float = 60.0
## Size of the dead zone in the middle of the pad while hovering, so a pen
## resting over the center keeps his head facing straight ahead.
@export_range(0.0, 0.5, 0.01) var hover_dead_zone: float = 0.1

@export_group("Tilt (dragon angle)")
## How far the pen can lean before it counts as fully tilted, in degrees from
## straight up. The edge of the Tilt field in the Pose Test means this much.
@export_range(10.0, 90.0, 1.0) var pen_max_tilt_degrees: float = 60.0
## How far the dragon pitches nose-up when the pen is fully tilted back.
@export_range(0.0, 90.0, 1.0) var dragon_max_nose_up: float = 50.0
## How far the dragon pitches nose-down when the pen is fully tilted forward.
@export_range(0.0, 90.0, 1.0) var dragon_max_nose_down: float = 50.0
## How far the dragon leans (banks) when the pen is fully tilted to one side.
@export_range(0.0, 90.0, 1.0) var dragon_max_lean: float = 45.0
## Rolling by folding one wing (sliding to the side): the side with the
## folded wing loses lift and drops, so he rolls toward it. At a full side
## slide he rolls this much farther than the pen's tilt asks for, in degrees.
@export_range(0.0, 120.0, 1.0) var fold_roll_extra_lean: float = 60.0
## How fast folding one wing rolls him, in degrees per second at a full side slide.
@export_range(0.0, 360.0, 5.0) var fold_roll_rate: float = 120.0
## Size of the dead bands along the tilt's two lines (straight forward/back
## and straight left/right), as a share of full tilt: inside the band along the
## forward/back line, left/right does nothing, and the other way round.
@export_range(0.0, 0.5, 0.01) var tilt_dead_zone: float = 0.03
## Size of the round dead zone at the very center of the tilt (a pen held
## roughly upright), as a share of full tilt. Inside it, neither direction
## does anything; outside it, the bands above still apply.
@export_range(0.0, 0.5, 0.01) var tilt_center_dead_zone: float = 0.06

@export_group("Tilt (wings lead, body follows)")
## (While flying, only the twist, sweep and Wing React Speed settings here are
## used; the body turning is flight.gd's "Turning forces". The rest are for
## the pose bench, where there's no physics.)
## WINGS FIRST: the pen's tilt sets the angle he should reach. The wings react
## first, twisting and sweeping to start the move, and his body turns because
## of them. The wings work hardest while he still has far to go, and ease back
## to neutral as he arrives (the way a bird, or a plane's ailerons, work).
## Easing the pen back makes the wings work the other way to bring him back.
##
##   nose up   = both wings twist leading-edge up and sweep forward
##   nose down = both wings twist leading-edge down and sweep back
##   lean      = the wings twist opposite ways: the wing on the rising side
##               leading-edge up, the wing on the dropping side down
##
## How far the wings twist and sweep when working fully, in degrees.
## 0 turns that part off (and then that part of the move can't happen).
@export_range(0.0, 45.0, 0.5) var twist_for_pitch: float = 12.0
@export_range(0.0, 45.0, 0.5) var sweep_for_pitch: float = 10.0
@export_range(0.0, 45.0, 0.5) var twist_for_lean: float = 15.0
## How far (degrees) he must still have to go before the wings work fully.
## Closer than this, they ease off in proportion. Lower = the wings stay fully
## twisted until he's nearly there, then let go late (sharper arrival, can
## overshoot); higher = they relax early (softer, slower arrival).
@export_range(2.0, 60.0, 1.0) var wings_full_at_degrees: float = 20.0
## How quickly the wings react to the pen. Higher = they snap into place.
## Keep this well above the body turn speeds so the wings visibly move first.
@export_range(1.0, 40.0, 0.5) var wing_react_speed: float = 12.0
## How fast his body pitches with the wings working fully, in degrees per second.
@export_range(5.0, 360.0, 5.0) var body_pitch_rate: float = 60.0
## How fast his body leans with the wings working fully, in degrees per second.
@export_range(5.0, 360.0, 5.0) var body_lean_rate: float = 90.0

# --- Internals ---------------------------------------------------------------

var _base_transform: Transform3D  # the dragon's untilted placement
var _pivot := Vector3.ZERO        # point he turns around (his hips), in world space
var _pitch := 0.0                 # current smoothed nose-up angle, degrees
var _fold_side := 0.0             # side slide: + = right wing folded (rolls right), - = left
var _wing_pitch_work := 0.0       # how hard the wings are pitching him, -1 (down) to 1 (up)
var _wing_lean_work := 0.0        # how hard the wings are leaning him, -1 (left) to 1 (right)
## Written by flight.gd while Hold steering is flying him: how hard it's
## working the wings (-1..1, same meaning as pitch_work and roll_work), so the
## wings are seen twisting the way the body is being turned.
var steer_pitch_work := 0.0
var steer_lean_work := 0.0
var steering_now := false
## Set by flight.gd: true while he's on his feet. Then the slide runs and
## turns him (flight.gd reads it) instead of working the wings, and the tilt
## turns his head. After a take-off the slide stays off the wings until it
## has been let back to the middle once (so running forward into a launch
## doesn't leave his wings tucked).
var on_ground := false
var _slide_held_off := false
var _lean := 0.0                  # current smoothed lean angle, degrees (+ = to his right)
var _ready_to_tilt := false
var _fwd0 := Vector3.FORWARD      # his forward direction before any tilt
var _up0 := Vector3.UP            # his up direction before any tilt


## Call once after the rig has measured itself (one frame after it is added).
func begin() -> void:
	_base_transform = rig.global_transform
	_fwd0 = rig.get_forward_world().normalized()
	_up0 = rig.get_up_world().normalized()
	var hips := rig.find_bone_prefix("hips")
	if hips >= 0:
		_pivot = rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(hips).origin
	else:
		_pivot = rig.global_position
	_ready_to_tilt = true


func _process(delta: float) -> void:
	if rig == null:
		return
	_drive_wings()
	_drive_pressure()
	if pen_touching:
		_drive_tilt(delta, true)
		_drive_head_from_phone()
	else:
		_drive_head()
		_drive_tilt(delta, false)  # hovering: wings relax, he keeps his angle


## Pen SLIDE -> wing tuck and flare. The rig's wing values run from
## -1 (full flare) through 0 (glide) to 1 (full tuck).
func _drive_wings() -> void:
	if on_ground:
		_slide_held_off = true
	elif _slide_held_off and slide_run_amount() == 0.0 and slide_turn_amount() == 0.0:
		_slide_held_off = false
	if direct_wings and pen_touching and not on_ground:
		# (Touch sticks, one stick per wing: each wing's shape set directly.)
		rig.wing_left = direct_wing_l
		rig.wing_right = direct_wing_r
		rig.wing_extend_left = 0.0
		rig.wing_extend_right = 0.0
		_fold_side = clampf((direct_wing_r - direct_wing_l) * 0.5, -1.0, 1.0)
		return
	if not pen_touching or _slide_held_off:
		# The slide only exists while the tip is on the pad; hovering = glide wings.
		rig.wing_left = 0.0
		rig.wing_right = 0.0
		rig.wing_extend_left = 0.0
		rig.wing_extend_right = 0.0
		_fold_side = 0.0
		return
	var fore_back := _past_dead_zone(pen_slide.y, slide_dead_zone, slide_full_reach)
	var side := _past_dead_zone(pen_slide.x, slide_dead_zone, slide_full_reach) * slide_side_strength
	# Forward (+) tucks both wings, back (-) flares both.
	# Sliding right (+): the right wing is the inside wing and folds more; the
	# left wing is the outside wing and reaches out. Sliding left is the mirror.
	var inner := clampf(fore_back + absf(side), -1.0, 1.0)
	var outer := fore_back
	var reach := absf(side)
	if fore_back < 0.0:
		# Braking (sliding back) to one side: the inside wing stays flared as
		# a pivot and the outside wing comes back toward open, so the drag on
		# the flared side swings him round that way (a hairpin).
		inner = fore_back
		outer = clampf(fore_back + absf(side), -1.0, 0.0)
		reach = 0.0
	elif outer > 0.0:
		# A tucked outer wing unfolds first, using up part of the reach.
		var unfold := minf(outer, reach)
		outer -= unfold
		reach -= unfold
	_fold_side = clampf(side, -1.0, 1.0)
	if side >= 0.0:
		rig.wing_right = inner
		rig.wing_left = outer
		rig.wing_extend_left = clampf(reach, 0.0, 1.0)
		rig.wing_extend_right = 0.0
	else:
		rig.wing_left = inner
		rig.wing_right = outer
		rig.wing_extend_right = clampf(reach, 0.0, 1.0)
		rig.wing_extend_left = 0.0


## Pen PRESSURE -> wingbeat effort. The rig itself decides what each pressure
## means (glide below the flap start pressure, then the throttle bands).
func _drive_pressure() -> void:
	rig.flap_pressure = pen_pressure if pen_touching else 0.0
	if pen_touching and beat_rate_pressure >= 0.0:
		rig.flap_pressure = maxf(rig.flap_pressure, beat_rate_pressure)


## Pen TILT -> the dragon's body angle. Turns the whole model about his hips.
## "use_pen" false = the pen is hovering, so tilt is ignored: the wings relax
## to neutral and he keeps whatever angle he has.
func _drive_tilt(delta: float, use_pen: bool) -> void:
	if not _ready_to_tilt:
		return
	var want_pitch_work := 0.0
	var want_lean_work := 0.0
	if flight_active:
		# Flying: the pen's tilt is how hard the wings work, straight. The air
		# (flight.gd) does the turning.
		if use_pen and direct_steer:
			# (Touch sticks, direct layouts: straight from the sticks.)
			want_pitch_work = direct_pitch
			want_lean_work = direct_roll
		elif use_pen and steering_now:
			# Hold steering is flying him: flight.gd works out what the wings do.
			want_pitch_work = steer_pitch_work
			want_lean_work = steer_lean_work
		elif use_pen:
			var t := _tilt_after_dead_zones()
			want_pitch_work = -t.y
			want_lean_work = t.x
		var kf := 1.0 - exp(-wing_react_speed * delta)
		_wing_pitch_work = lerpf(_wing_pitch_work, want_pitch_work, kf)
		_wing_lean_work = lerpf(_wing_lean_work, want_lean_work, kf)
		_apply_tilt()
		return
	if use_pen:
		var t2 := _tilt_after_dead_zones()
		var fb := t2.y
		var lr := t2.x
		# The angle the pen asks for. Pen back (y below 0) = nose up.
		var want_pitch := -fb * (dragon_max_nose_up if fb < 0.0 else dragon_max_nose_down)
		# Folding one wing rolls him farther toward the folded side.
		var want_lean := lr * dragon_max_lean + _fold_side * fold_roll_extra_lean
		# The wings work in proportion to how far he still has to go.
		want_pitch_work = clampf((want_pitch - _pitch) / wings_full_at_degrees, -1.0, 1.0)
		want_lean_work = clampf((want_lean - _lean) / wings_full_at_degrees, -1.0, 1.0)
	# 1) The wings react first...
	var k := 1.0 - exp(-wing_react_speed * delta)
	_wing_pitch_work = lerpf(_wing_pitch_work, want_pitch_work, k)
	_wing_lean_work = lerpf(_wing_lean_work, want_lean_work, k)
	# 2) ...and the body turns because of them. A part of the wings that is
	# turned off (0 degrees of twist or sweep) can't turn the body either.
	var pitch_power := 1.0 if (twist_for_pitch > 0.0 or sweep_for_pitch > 0.0) else 0.0
	var lean_power := 1.0 if twist_for_lean > 0.0 else 0.0
	_pitch += _wing_pitch_work * body_pitch_rate * pitch_power * delta
	_lean += _wing_lean_work * body_lean_rate * lean_power * delta
	# The folded wing's lost lift rolls him directly, on top of the twisting.
	if use_pen and absf(_fold_side) > 0.0:
		var fold_target := clampf(pen_tilt.x, -1.0, 1.0) * dragon_max_lean + _fold_side * fold_roll_extra_lean
		_lean = move_toward(_lean, fold_target, absf(_fold_side) * fold_roll_rate * delta)
	_pitch = clampf(_pitch, -dragon_max_nose_down, dragon_max_nose_up)
	var lean_limit := dragon_max_lean + fold_roll_extra_lean
	_lean = clampf(_lean, -lean_limit, lean_limit)
	_apply_tilt()


## Shows the wings working (twist and sweep) and places the whole model at
## the current pitch and lean, turning about his hips.
func _apply_tilt() -> void:
	if not _ready_to_tilt:
		return
	# How hard the wings are working: nose-up (+1) / nose-down (-1) and
	# lean right (+1) / lean left (-1).
	var p := _wing_pitch_work
	var l := _wing_lean_work
	var pitch_twist := p * twist_for_pitch
	var lean_twist := l * twist_for_lean
	# Leaning right = the left wing rises (twists up), the right wing drops.
	rig.wing_twist_left = pitch_twist + lean_twist
	rig.wing_twist_right = pitch_twist - lean_twist
	rig.wing_sweep_left = p * sweep_for_pitch
	rig.wing_sweep_right = p * sweep_for_pitch
	# With flight physics running, the Flight node places the dragon in the
	# world using body_pitch and body_lean, so stop here.
	if flight_active:
		return
	# His forward and right directions in the world, from the untilted pose
	# (measured once in begin(), so the tilt never feeds back on itself).
	var fwd := _fwd0
	var right := _fwd0.cross(_up0).normalized()
	# Nose up = turn about his right-hand axis; lean right = turn about his forward axis.
	var turn := Basis(fwd, deg_to_rad(_lean)) * Basis(right, deg_to_rad(_pitch))
	var t := _base_transform
	t.basis = turn * _base_transform.basis
	t.origin = _pivot + turn * (_base_transform.origin - _pivot)
	rig.global_transform = t


## PHONE TILT -> head, while the pen is on the screen (flying). With the
## phone at its normal angle he looks where he's flying.
func _drive_head_from_phone() -> void:
	var x := _past_dead_zone(phone_tilt.x, phone_dead_zone, 1.0)
	var y := _past_dead_zone(phone_tilt.y, phone_dead_zone, 1.0)
	rig.look_yaw_target = -x * phone_head_max_turn + direct_head_yaw
	rig.look_pitch_target = -y * (phone_head_max_down if y > 0.0 else phone_head_max_up)



## On the ground: how far the slide is pushed forward (+, run) or back (-,
## stop), -1..1, with its dead zone taken out.
func slide_run_amount() -> float:
	return _past_dead_zone(pen_slide.y, slide_dead_zone, slide_full_reach) if pen_touching else 0.0


## On the ground: how far the slide is pushed right (+) or left (-), -1..1.
func slide_turn_amount() -> float:
	return _past_dead_zone(pen_slide.x, slide_dead_zone, slide_full_reach) if pen_touching else 0.0


## The pen's raw tilt as wing work (pitch: + nose up; roll: + right), without
## any steering - used in the hover and on the ground, where the tilt still
## tilts him directly.
func raw_tilt_work() -> Vector2:
	var t := _tilt_after_dead_zones()
	return Vector2(-t.y, t.x)


## HOVER -> head. The hover spot sets where the head points: centered =
## straight ahead, and the farther out, the farther it turns. The head camera
## follows the head on its own.
func _drive_head() -> void:
	var x := _past_dead_zone(pen_slide.x, hover_dead_zone, 1.0)
	var y := _past_dead_zone(pen_slide.y, hover_dead_zone, 1.0)
	# The rig's look yaw is positive toward his left; hovering right turns right.
	rig.look_yaw_target = -x * hover_head_max_turn
	rig.look_pitch_target = -y * (hover_head_max_down if y > 0.0 else hover_head_max_up)


## The pen's tilt with its dead zones taken out: nothing inside the round
## center zone, then each direction's own band along the two lines.
func _tilt_after_dead_zones() -> Vector2:
	if pen_tilt.length() <= tilt_center_dead_zone:
		return Vector2.ZERO
	return Vector2(_past_dead_zone(pen_tilt.x, tilt_dead_zone, 1.0), _past_dead_zone(pen_tilt.y, tilt_dead_zone, 1.0))


## Takes a value from -1 to 1 and removes the dead zone in the middle, so the
## result is 0 inside the dead zone and grows to ±1 at "full_at" of the way out.
func _past_dead_zone(v: float, dead: float, full_at: float) -> float:
	var a := absf(v)
	if a <= dead:
		return 0.0
	var span := maxf(full_at - dead, 0.001)
	return signf(v) * clampf((a - dead) / span, 0.0, 1.0)
