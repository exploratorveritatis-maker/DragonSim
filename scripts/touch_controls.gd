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
##   RIGHT stick up         = accelerator: speeds him up, quicker the
##                            further you push. Let go and he keeps the speed
##                            he's at, flapping just hard enough to hold it.
##               down       = brake: both wings flare and he slows. Let go and
##                            he keeps the speed he's slowed to. Braked to a
##                            stop he hovers in place; holding the brake there
##                            drops him, and letting go catches him (see
##                            Hover).
##               sideways   = a gentle yaw that way: his tail swings like a
##                            rudder (Tail Rudder Power in flight.gd), costing
##                            almost no speed.
##               down + sideways = a sharper turn on purpose: braking while
##                            yawing also flares that side's wing, and its drag
##                            swings him round faster while he slows.
##   The brake doesn't lift his nose: it stays where the left stick puts it.
##   Speeds here are his speed through the AIR (wind_field.gd): in a wind he
##               keeps his airspeed, and hovering he's carried along with
##               the wind unless you fly against it.
##   Let go of everything and he keeps his speed, his nose angle and his
##               course, wings level.
##   Nose steeply down, he tucks his wings for the dive by himself and stops
##               flapping (see Dive tuck); nose back up, they open again.
##   BOTH sticks hard the same way sideways (left = roll, right = yaw) = a
##               CORKSCREW that way (see Flight's Corkscrew group). Let both
##               come back toward center before the next one.
##   BREATH button (above the right stick) = tap for a fireball; hold to
##               breathe flame for as long as you hold it (up to his lungs'
##               worth). Works whatever he's doing.
##   GLIDE button (above the left stick) = hold to stop flapping and glide.
##               Otherwise he always flaps - faster the faster he flies.
##   Holding a button and dragging from it works a stick at the same time:
##               the glide button the LEFT stick, the breath button the
##               RIGHT stick (if that stick isn't already in use).
##
## ON THE GROUND
##   RIGHT stick up = run, down = stop, sideways = turn (the pen's slide on
##               the ground, with the claw turn when stopping and turning).
##   LEFT stick  pulled up = beat the wings to take off (past the flight's
##               Takeoff Pressure - 0.6 = 60% of the way up - he launches).
## ---------------------------------------------------------------------------

## Sent when the breath or glide button is dragged in the layout editor.
signal moved

## The PenControls these drive, and the flight (to measure his rolls).
## Set by the scene.
var pen
var flight
## True while the breath button is held (the scene passes it to the breath).
var breath_held := false
## True while the glide button is held: he stops flapping and glides.
var glide_held := false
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
		if _glide != null:
			_glide.editing = v
		queue_redraw()

@export_group("Floating sticks")
## How far a thumb moves from where it landed to push a stick all the way
## (layout pixels, on a screen 648 tall in the mobile scene). Smaller = more
## sensitive, less thumb travel; larger = finer control, since each pixel
## of thumb movement does less. (Was 90; raised to 150 for finer steering.
## The ring drawn under your thumb grows with it. The Center Dead Zone below
## is a share of this, so it grows too.)
@export_range(30.0, 250.0, 1.0) var stick_reach: float = 150.0
## How much of each stick's middle does nothing, as a share of its reach,
## so a resting thumb doesn't move anything. (0.12 in the Red Wyvern.)
@export_range(0.0, 0.5, 0.01) var center_dead_zone: float = 0.12
## On: the sticks' corners count as full both ways. A thumb can only reach
## so far from where it landed (a circle), so pushed fully right and then
## pulled back, it ends up on the diagonal - which read as only about 70%
## right and 70% back. On Tilt steering that quietly took bank away as you
## pulled, and with less bank, more of the pull went into climbing instead
## of turning. On, that diagonal is 100% right and 100% back. Off: the
## circle, as before.
@export var full_corners := true
## On: push the left stick up to dive, pull it down to climb (flight-sim
## style). Off: up climbs. (On by default.)
@export var invert_pitch: bool = true
## Draw the faint thumb rings in the bottom corners while no thumb is down.
@export var show_thumb_hints: bool = true

@export_group("Stick layout")
## Which stick layout flies him (switch it in the game too: LAYOUT, then the
## "Sticks:" button):
##   TILT STEERING - the sticks move HIM, relative to himself. LEFT stick:
##     up and down pitch his nose along his own wings' line, whatever his
##     roll (banked, pulling back tightens the turn); sideways is the tail
##     (yaw). RIGHT stick: sideways rolls him (around his own body, for as
##     long as you push; he stops short of his back - Flight's Max Lean
##     Deg - unless you corkscrew); up is the accelerator, down the brake.
##     He turns because he's banked. Let go of the roll with the left
##     stick centred too and his wings level (Tilt Level When Released);
##     still pulling, he keeps his roll. His nose stays where it is. Both
##     sticks hard the same way sideways: a corkscrew. (Tilt Steers Directly off: the old way, where the left
##     stick picked a direction and the game flew him there.)
##   WINGS AND TAIL - the right stick is his WINGS: up tucks both
##     (narrower, faster, sinks), down flares both (the brake); sideways
##     rolls him, and down to a side flares just that wing (a pivot, a
##     hairpin). The left stick is his TAIL and HEAD: up and down tips his
##     nose (the tail as an elevator), sideways swings him (the tail as a
##     rudder) and turns his head that way. Let go of the roll and he
##     levels himself (Level When Released). Both sticks hard the same way
##     sideways: a corkscrew.
##   ONE STICK PER WING - the left stick is his left wing, the right stick
##     his right wing. Up and down angles that wing (more or less lift: both
##     together pitch him, opposite ways roll him); in toward the middle
##     tucks it, out to the side flares it. Hold only one stick and it moves
##     BOTH wings together (Linked Wings), so climbs, dives, tucks and the
##     brake are one thumb; put the second thumb down to split them.
## In the two new layouts there's no accelerator: he flaps on his own to
## Base Speed Mph and holds it; tucking and diving go faster, flaring slows
## him, and the wind and currents carry him past it. (The Glide button still
## stops his flapping.)
@export_enum("Tilt steering", "Wings and tail", "One stick per wing") var stick_layout: int = 0
## Tilt steering: on, the left stick moves the dragon himself (see Stick
## Layout). Off: the old way - it picked a direction against the horizon
## and the game flew him there (pulling back always meant "climb", however
## he was banked).
@export var tilt_steers_directly := true
## Tilt steering: how fast the left stick rolls him, pushed fully to the
## side (1 = his wings' hardest roll). Lower = gentler, easier to stop where
## you want.
@export_range(0.05, 1.0, 0.05) var tilt_roll_strength: float = 1.0
## Tilt steering: how the roll builds as you push sideways: 1 = evenly;
## higher = more of the stick's travel is spent on slow rolling (fine
## control), with the fast roll near the edge.
@export_range(1.0, 4.0, 0.1) var tilt_roll_curve: float = 1.2
## Tilt steering: let go of the roll (right stick sideways) with the left
## stick centred too, and he rolls himself back to wings-level. While
## you're still pulling or pushing the left stick, he keeps his roll, so
## you can roll in and then pull through the turn. Off: he always stays at
## whatever roll he's at.
@export var tilt_level_when_released := true
## Tilt steering: how hard he rolls himself back to level when you let go
## (1 = his wings' hardest roll). Lower = a gentler return.
@export_range(0.1, 1.0, 0.05) var tilt_level_strength: float = 1.0
## Tilt steering, SNAPPY (on): the left stick sets how fast he rolls and
## pitches directly, and he's at that speed almost at once (Flight's Rate
## Response S) - no build-up, no drift when you stop. Off: the stick works
## his wings and the speed builds up through them (Tilt Roll Strength,
## Tilt Level Strength).
@export var tilt_snappy := true
## Snappy: roll speed with the stick fully to the side (degrees per
## second). 270 = from level to his 85 degree stop in about a third of a
## second.
@export_range(30.0, 720.0, 10.0) var tilt_roll_rate_dps: float = 270.0
## Snappy: pitch speed with the stick fully up or down (degrees per second).
@export_range(30.0, 360.0, 10.0) var tilt_pitch_rate_dps: float = 150.0
## Snappy: how fast he rolls back to level when you let go - each second,
## this many times his lean (capped at the full roll speed). 8 = from 85
## degrees to level in about half a second.
@export_range(1.0, 30.0, 0.5) var tilt_level_rate: float = 8.0
## Snappy: how fast the tail (left stick sideways) swings him round, fully
## pushed (degrees per second).
@export_range(10.0, 360.0, 5.0) var tilt_tail_rate_dps: float = 60.0
## Tilt steering: how much banking turns him (his body swings round with the
## turn his tilted lift makes). 1 = fully, like a bird; 0 = banking alone
## doesn't swing him round.
@export_range(0.0, 1.0, 0.05) var tilt_turn_with_bank: float = 1.0
## The speed he flaps to on his own in the two new layouts (mph).
@export_range(10.0, 110.0, 1.0) var base_speed_mph: float = 50.0
## One stick per wing: hold only one stick and it moves both wings.
@export var linked_wings: bool = true
## How fast the sticks roll him, in the two new layouts: 1 = the wings'
## full roll (about 85 degrees in a second and a half); lower = slower, so
## you can stop at any lean you like.
@export_range(0.05, 1.0, 0.05) var roll_sensitivity: float = 0.35
## How the roll builds as you push: 1 = evenly; higher = more of the stick's
## travel is spent on gentle rolling (fine control), with the fast roll only
## near the edge. (At 2: half way out rolls at a quarter of the full rate.)
@export_range(1.0, 4.0, 0.1) var roll_curve: float = 2.0
## Wings and tail: with the roll let go (right stick centred sideways), he
## rolls himself back to wings-level ...
@export var level_when_released: bool = true
## ... this firmly (1 = as hard as a full roll; lower = he drifts back more
## gently). (How far ahead he judges it, and how far off level counts as
## "full", are the Level Out settings.)
@export_range(0.05, 1.0, 0.05) var level_strength: float = 0.5
## Wings and tail: how much the wing on the side you roll toward also folds
## (0 = it doesn't; 1 = fully at full push - a much faster, harder roll).
@export_range(0.0, 1.0, 0.05) var roll_fold_share: float = 0.2
## Wings and tail: how far the left stick's rudder turns his head, in degrees.
@export_range(0.0, 90.0, 1.0) var tail_head_turn_deg: float = 35.0

## The layouts' names, for the in-game button.
const LAYOUT_NAMES := ["Tilt steering", "Wings and tail", "One stick per wing"]

@export_group("Accelerator and brake (right stick)")
## The right stick is an accelerator, not a throttle: pushing it up speeds him
## up (harder the further you push), and letting go keeps whatever speed he's
## at - he flaps just enough to hold it. Pulling it down brakes, and letting
## go of the brake keeps the speed he's slowed to. (Diving still speeds him up
## and climbing still slows him: holding a speed only works his wings, it
## never brakes him for you.)
##
## The wingbeat a small push gives (the pen's pressure scale): the push runs
## from this to his hardest beat (1) at full push. The further you push, the
## harder he beats and the quicker he speeds up. (0.4 and up, his beats come
## without pauses between them, so the push is felt at once.)
@export_range(0.01, 1.0, 0.01) var accelerate_min_pressure: float = 0.4
## Holding a speed, he beats as hard as level flight at that speed needs
## (worked out from his flight settings), plus this much extra for each mph
## he's off it (the pen's pressure scale, 0 to 1). Higher = holds it more
## tightly; too high and his flapping surges. (Each wingbeat surges him a
## little anyway - a few mph at a slow beat - so his speed is judged
## averaged over about a second.)
@export_range(0.0, 0.5, 0.005) var cruise_gain: float = 0.05
## Climbing or diving gently, level flight's effort isn't quite right, so he
## slowly adjusts it while he's close to the kept speed (per second, per mph
## off). Higher = settles sooner; too high and his speed swings around.
@export_range(0.0, 0.2, 0.002) var cruise_settle: float = 0.01
## ... and only while he's within this many mph of the kept speed.
@export_range(0.5, 20.0, 0.5) var cruise_settle_within_mph: float = 3.0
## Holding a speed, he eases off his beat while he's speeding up, and works
## harder while he's slowing down, before he's even off the kept speed (the
## pen's pressure scale, per mph-per-second). This stops his speed swinging
## past the kept speed and back. Higher = steadier; too high and he's slow to
## get back to it.
@export_range(0.0, 0.3, 0.005) var cruise_damping: float = 0.1
## How quickly the speed he's judged by catches up with his real speed (per
## second). Lower = judged over longer (smooths out each wingbeat's surge,
## but reacts later).
@export_range(0.2, 10.0, 0.1) var cruise_smoothing: float = 5.0
## The wingbeat pressure while braking (right stick down). 0.01 = the hold
## flap: he doesn't climb while braking, and once stopped he hangs at that
## height. Lower = he sinks slowly once stopped; higher = he climbs.
@export_range(0.0, 0.1, 0.001) var brake_pressure: float = 0.01

@export_group("Hover (braked to a stop)")
## Braking (right stick down) slows him to a stop. Once he's slower than this
## (mph, through the air), he hovers - even with the brake still held, so
## holding it carries straight on into letting himself down:
##   - brake let go: he holds his place by flapping;
##   - brake held: he lets himself down, faster the further you pull (see
##     Hover Sink Slowest Fps and Hover Sink Fastest Fps). Pulled far enough
##     that he'd come down faster than Hover Drop From Fps, he stops flapping,
##     sweeps his wings back and drops instead;
##   - letting go of the brake: he stops where he is and holds that height.
##     (From a fast drop, hard flapping stops it first - harder the faster
##     he's falling.)
## Pushing the right stick up (the accelerator) flies him off again.
## (Was 1; at 1 he took about 8 seconds of crawling to get under it, so
## holding the brake seemed to do nothing.)
@export_range(0.2, 10.0, 0.1) var hover_stop_mph: float = 5.0
## Letting himself down with the brake pulled just past its dead zone: how
## fast he sinks (feet per second). Flight's Soft Landing Fps (12) is the
## fastest that still lands softly.
@export_range(0.5, 30.0, 0.5) var hover_sink_slowest_fps: float = 3.0
## ... and with the brake pulled all the way (feet per second).
@export_range(1.0, 80.0, 0.5) var hover_sink_fastest_fps: float = 30.0
## How the sinking speed builds as you pull. 1 = evenly; higher = more of the
## pull is spent on gentle speeds (finer control for landing), with the fast
## drop only near the end. (At 1.5: a third of the pull sinks about 8 ft/s,
## two thirds about 17, all the way 30.)
@export_range(1.0, 4.0, 0.1) var hover_sink_curve: float = 1.5
## Asked to come down faster than this (feet per second), he stops flapping
## and drops (wings swept back, see Hover Drop Tuck) rather than letting
## himself down by flapping. (Without flapping he falls at about 23 ft/s.)
@export_range(5.0, 80.0, 0.5) var hover_drop_from_fps: float = 22.0
## Letting go of the brake (or the accelerator) while he's slower than this
## (mph, across the ground; keep it under Hover Leave Mph) also settles him
## into the hover, stopping what's left of his drift, rather than keeping
## that crawl of a speed.
@export_range(0.0, 30.0, 0.5) var hover_settle_mph: float = 8.0
## Moving faster than this across the ground (mph) - tipped forward with the
## left stick, say - he's flying again rather than hovering.
@export_range(2.0, 30.0, 0.5) var hover_leave_mph: float = 12.0
## (Letting go of the brake from a fast drop:) the hard flapping that stops
## the drop ends once he's sinking slower than
## this (feet per second). Lower = he catches himself more completely (and
## may bob up a little); higher = he settles out of the last of the drop more
## gently.
@export_range(0.0, 5.0, 0.1) var hover_catch_until_fps: float = 0.5
## How hard he flaps to stop a slow drop (the pen's pressure, 0.01 to 1). He
## flaps harder the faster he's falling, up to his hardest (1) at Hover Catch
## Hardest Fps. Higher = stops the drop sooner but shoots back up further
## before settling.
@export_range(0.02, 1.0, 0.01) var hover_catch_pressure: float = 0.15
## Falling this fast (feet per second) or faster, he catches himself with his
## hardest flapping.
@export_range(5.0, 100.0, 1.0) var hover_catch_hardest_fps: float = 40.0
## Dropping (brake held at a stop), how far his wings fold back (0 = open,
## 1 = fully tucked). More = he drops faster (less air on his wings).
@export_range(0.0, 1.0, 0.05) var hover_drop_tuck: float = 0.5
## Letting go of the brake only counts once it's been let go this long
## (seconds), so a thumb wobbling on the stick doesn't stop the drop.
@export_range(0.0, 0.5, 0.01) var hover_release_seconds: float = 0.15
## Holding his place, his wings stay in the hover stroke (swept back, like the
## brake, 0 to 1), which also stops him drifting across the ground. 0 = his
## normal wing shape (he drifts more). (While you use the left stick to tip
## him around in the hover, his wings go back to normal so he can move.)
@export_range(0.0, 1.0, 0.05) var hover_hold_sweep: float = 1.0
## Holding his place, he works back to the height he stopped at: how fast,
## per second, for each foot he's off it (he climbs or sinks at up to
## Hover Hold Max Fps to get back). Higher = holds his height more tightly.
@export_range(0.0, 5.0, 0.1) var hover_hold_gain: float = 1.5
## The fastest he climbs back up to the height he's holding (feet per
## second). (Sinking back down, he sinks at Flight's Hover Sink Speed Fps.)
@export_range(0.5, 20.0, 0.5) var hover_hold_max_fps: float = 4.0

@export_group("Corkscrew (both sticks)")
## Both sticks pushed hard the same way sideways start a corkscrew: a roll that
## spirals him round to a new heading that way (the pull is automatic). The
## corkscrew itself - its speed, how sharply it turns, the forces - is set on
## the Flight node (Corkscrew group); these are just the sticks' part.
##
## How far both sticks must be pushed sideways (the same way) to start a
## corkscrew (0 to 1). (0.6 in the Red Wyvern.)
@export_range(0.3, 1.0, 0.05) var barrel_roll_from: float = 0.6
## Both sticks must come back inside this before another corkscrew can
## start (0.4 in the Red Wyvern).
@export_range(0.1, 0.9, 0.05) var barrel_roll_rearm: float = 0.4
## On the Wings and tail layout, a hard turn (rudder and roll pushed the same
## way) is the same move as the corkscrew's both-sticks-hard, so with this on
## a hard turn starts a corkscrew and flies him through it on its own for
## about a second (your sticks are ignored until it ends). Off (the default):
## Wings and tail never starts a corkscrew; the sticks are always yours.
## (Tilt steering keeps its corkscrew either way.)
@export var corkscrew_on_wings_and_tail := false
## How far his wings tuck while he spins through the corkscrew, after the
## stroke (0 = open, 1 = fully tucked). Fully tucked, his body is a dart
## that can push into the turn whichever way up he is, with little drag.
## Less tuck = a stronger arching push but more drag. (Keep it near 1: the
## dart push assumes his wings are mostly tucked; open wings could really
## only push through his belly.)
@export_range(0.0, 1.0, 0.05) var corkscrew_tuck: float = 1.0
## After a corkscrew he levels his wings himself, like the pen being lifted but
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

@export_group("Dive tuck")
## Nose down steeply, he tucks his wings by himself for the dive (less drag,
## so he dives faster) and stops flapping; as his nose comes back up, they
## open again. Steeper than this many degrees nose-down, he starts to tuck.
@export_range(0.0, 80.0, 1.0) var dive_tuck_from_deg: float = 20.0
## At this many degrees nose-down and steeper, he's tucked as far as Dive
## Tuck Amount.
@export_range(1.0, 80.0, 1.0) var dive_tuck_full_deg: float = 45.0
## How far his wings fold in a full dive (0 = not at all, 1 = fully tucked).
@export_range(0.0, 1.0, 0.05) var dive_tuck_amount: float = 1.0
## Tucked more than this (0 to 1), he stops flapping altogether.
@export_range(0.0, 1.0, 0.05) var dive_stop_flapping_at: float = 0.5

@export_group("Wingbeat speed")
## Flying fast, his wings beat faster to match his speed, instead of gliding
## along. (How hard each beat pushes still comes from the accelerator and the
## kept speed - at speed he beats fast but light, the way a bird does - so
## this changes how he looks, not how fast he goes.) Below this speed (mph)
## his beat is just what the accelerator asks for.
@export_range(0.0, 150.0, 1.0) var beat_rate_from_mph: float = 40.0
## At this speed (mph) and faster, his wings beat at their fastest.
@export_range(10.0, 200.0, 1.0) var beat_rate_full_mph: float = 100.0
## His beat at Beat Rate From Mph (the pen's pressure scale). 0.4 and up, his
## beats come without pauses between them.
@export_range(0.01, 1.0, 0.01) var beat_rate_min_pressure: float = 0.4

@export_group("Breath and glide buttons")
## Size of the breath and glide buttons (layout pixels).
@export_range(40.0, 250.0, 2.0) var breath_button_size: float = 110.0
## Where the glide and breath buttons start (and go back to on Reset): how far
## in from the screen's side edges (layout pixels). Further in leaves room to
## drag out from them toward the edge, to work the sticks.
@export_range(0.0, 300.0, 2.0) var button_side_gap: float = 90.0

# The accelerator: the speed he's keeping (mph), and the steady wingbeat
# effort that holds it (found as he flies).
var _cruise_mph := -1.0         # -1 = not set yet (taken from his speed)
var _cruise_trim := 0.0         # the slow adjustment to level flight's effort (see Cruise Settle)
var _accel_was := 0             # last frame: 1 = accelerating, -1 = braking, 0 = neither
var _mph_avg := -1.0            # his speed, averaged over about a second (mph)
var _left := _Stick.new()
var _right := _Stick.new()
var _breath: _BreathButton
var _glide: _BreathButton
## How far in from each screen edge the controls stay (layout pixels; set by
## the scene: x = left, y = top, z = right, w = bottom).
var insets := Vector4(16.0, 16.0, 16.0, 16.0)
## Where the glide button sits, as a share of the screen (top-left corner).
## Negative = not moved yet: the default spot, above the left thumb.
var glide_spot := Vector2(-1.0, -1.0)
## Where the breath button sits, as a share of the screen (top-left corner).
## Negative = not moved yet: the default spot, above the right thumb.
var breath_spot := Vector2(-1.0, -1.0)

# The corkscrew in progress (Flight flies it; these follow it).
var _roll_dir := 0              # -1 = corkscrewing left, 1 = right, 0 = not
var _roll_done := 0.0           # degrees rolled so far
var _roll_armed := true         # sticks have come back since the last one
# The hover (braked to a stop).
var _hovering := false          # stopped in the air: holding his place (or sinking, braking)
var _hover_catch := false       # flapping hard to stop a drop
var _hover_height := 0.0        # the height he's holding (feet)
var _hover_sinking := false     # the brake was held at a stop (he was dropping)
var _brake_off := 0.0           # seconds since the brake was let go
var _since_catch := 99.0        # seconds since he stopped a drop
var _sink_pull := 0.0           # how far the brake was pulled, letting himself down (0..1)
var _hover_dropping := false    # letting himself down so fast he's stopped flapping (a drop)
var _rise_avg := 0.0            # his rising speed, smoothed over his wingbeats (feet/s)
var _level_left := 0.0          # seconds of levelling out left after a roll
var _level_firm := false        # levelling after a corkscrew: the stick can't stop it until he's level
var _level_firm_time := 0.0     # seconds spent on that firm levelling
var _left_side_locked := false  # after a corkscrew: the roll stick's sideways is ignored until it comes back toward the middle


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_breath = _BreathButton.new()
	add_child(_breath)
	_breath.moved.connect(func():
		breath_spot = _breath.position / get_viewport_rect().size
		moved.emit())
	_glide = _BreathButton.new()
	_glide.label = "Glide"
	_glide.lit = Color(0.45, 0.75, 1.0, 0.85)
	add_child(_glide)
	_glide.moved.connect(func():
		glide_spot = _glide.position / get_viewport_rect().size
		moved.emit())
	place_controls()
	resized.connect(place_controls)


## Puts the breath button in its saved spot, or above the right thumb; and
## the glide button in its saved spot, or above the left thumb.
func place_controls() -> void:
	if _breath == null or _glide == null:
		return
	var screen := get_viewport_rect().size
	_breath.size = Vector2(breath_button_size, breath_button_size)
	if breath_spot.x < 0.0:
		_breath.position = Vector2(screen.x - insets.z - breath_button_size - button_side_gap, screen.y - insets.w - breath_button_size - 214.0)
	else:
		_breath.position = breath_spot * screen
	_breath.keep_on_screen()
	_glide.size = Vector2(breath_button_size, breath_button_size)
	if glide_spot.x < 0.0:
		_glide.position = Vector2(insets.x + button_side_gap, screen.y - insets.w - breath_button_size - 214.0)
	else:
		_glide.position = glide_spot * screen
	_glide.keep_on_screen()


## Back to the default spot (the layout editor's Reset).
func reset_spots() -> void:
	breath_spot = Vector2(-1.0, -1.0)
	glide_spot = Vector2(-1.0, -1.0)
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
		# A thumb landing: start the stick for that half of the screen. On the
		# glide button it starts the LEFT stick, and on the breath button the
		# RIGHT stick, right there under the thumb (the button is held as
		# well): hold the button and drag to steer with that stick. (A thumb
		# that stays put doesn't move the stick - see Center Dead Zone.) On
		# any other button, nothing.
		var s: _Stick = null
		if _glide.get_global_rect().has_point(pos):
			s = _left
		elif _breath.get_global_rect().has_point(pos):
			s = _right
		elif _on_kept_clear(pos):
			return
		else:
			s = _left if pos.x < get_viewport_rect().size.x * 0.5 else _right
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
		# Not in use: hand the tail, the brake's nose and the hover back to
		# the pen.
		pen.tail_yaw = 0.0
		pen.brake_keeps_nose = false
		pen.hover_hold = false
		pen.hover_drop = false
		pen.hover_sink_fps = -1.0
		pen.glide_hold = false
		pen.keep_pitch_when_lifted = false
		pen.tail_turns_level = false
	if not visible or pen == null or editing:
		breath_held = false
		glide_held = false
		pen.beat_rate_pressure = -1.0
		return
	pen.brake_keeps_nose = true
	# Let go of the sticks, he levels his wings but keeps his nose angle.
	pen.keep_pitch_when_lifted = true
	breath_held = _breath.held
	glide_held = _glide.held
	var beat_rate := -1.0
	var l := _left.output(center_dead_zone, full_corners)
	var r := _right.output(center_dead_zone, full_corners)
	var nose_up := l.y * (-1.0 if invert_pitch else 1.0)
	var tilt := Vector2.ZERO
	var slide := Vector2.ZERO
	var pressure := 0.0
	var yaw := 0.0
	if pen.on_ground:
		pen.direct_steer = false
		pen.rate_steer = false
		pen.direct_wings = false
		pen.direct_head_yaw = 0.0
		# On his feet: the right stick runs and turns him (the pen's slide),
		# and the left stick's climb (pulled back - down, with Invert Pitch on)
		# beats the wings to take off.
		_roll_dir = 0
		_level_left = 0.0
		_hovering = false
		_hover_catch = false
		_hover_sinking = false
		_cruise_mph = -1.0
		_mph_avg = -1.0
		slide = r
		pressure = maxf(nose_up, 0.0)
		tilt = Vector2(0.0, -nose_up)
	elif stick_layout != 0:
		# The two direct layouts (see Stick Layout).
		var out := _direct_layout(l, r, nose_up, delta)
		pressure = out.x
		beat_rate = out.y
		yaw = pen.tail_yaw
	else:
		pen.direct_steer = false
		pen.direct_wings = false
		pen.direct_head_yaw = 0.0
		pen.direct_turn_share = -1.0
		pen.rate_steer = false
		# Left stick: nose up/down and bank (the pen's tilt: + y = nose down).
		tilt = Vector2(l.x, -nose_up)
		# Right stick up = accelerator, down = brake; centered = keep speed.
		var brake := maxf(-r.y, 0.0)
		pressure = _accelerator(r.y, delta)
		# The glide button: no flapping at all while it's held (his kept speed
		# follows him, so letting go keeps the speed he's glided to).
		if glide_held and _roll_dir == 0:
			pressure = 0.0
			_cruise_mph = flight.air_velocity.length() / 1.46667 if flight != null else _cruise_mph
		elif flight != null:
			# Flying fast, his wings beat faster to match (see Wingbeat speed).
			var mph: float = flight.air_velocity.length() / 1.46667
			if mph > beat_rate_from_mph:
				var f := clampf((mph - beat_rate_from_mph) / maxf(beat_rate_full_mph - beat_rate_from_mph, 1.0), 0.0, 1.0)
				beat_rate = lerpf(beat_rate_min_pressure, 1.0, f)
		if brake > 0.0:
			pressure = brake_pressure
		# The hover: braked to a stop, he hovers until you throttle. Holding
		# his place (brake let go), his wings stay in the hover stroke unless
		# you're tipping him around with the left stick. (Not while the glide
		# button is held: gliding slowly, he doesn't settle into a hover but
		# keeps not flapping - he sinks, and drops his nose to gain speed.)
		if glide_held and _roll_dir == 0 and brake == 0.0:
			_hovering = false
			_hover_catch = false
			_hover_sinking = false
		else:
			pressure = _hover(brake, r.y, pressure)
		if _hovering and _hover_sinking and _hover_dropping:
			# Dropping: wings folded back.
			slide = Vector2(0.0, hover_drop_tuck)
		elif _hovering and _hover_sinking:
			# Letting himself down: the hover stroke, as when holding his place.
			slide = Vector2(0.0, -hover_hold_sweep)
		elif _hovering and brake == 0.0 and l.length() < 0.1:
			slide = Vector2(0.0, -hover_hold_sweep)
		# Right stick sideways = a gentle yaw, by the tail. Braking at the
		# same time also flares that side's wing (the pen's back-and-to-the-
		# side slide: the inside wing flares, the other opens toward glide),
		# a sharper turn that costs speed.
		# (Snappy direct Tilt steering: the tail is on the LEFT stick's
		# sideways, the roll on the right's - see Stick Layout.)
		var tail_x := l.x if tilt_steers_directly else r.x
		yaw = tail_x
		if brake > 0.0:
			# (The back part is moved past the pen's own slide dead zone, so
			# any brake at all reads as braking there too. Before, a little
			# pull back with the stick hard to the side fell inside that dead
			# zone: the pen saw only the sideways part, which FOLDS the
			# inside wing - and he rolled onto his side, about 85 degrees.)
			var back: float = pen.slide_dead_zone + brake * (pen.slide_full_reach - pen.slide_dead_zone)
			slide = Vector2(tail_x, -back)
		elif not _hovering and flight != null:
			# Nose down steeply: tuck for the dive (see Dive tuck). Past Dive
			# Stop Flapping At he stops beating, and the speed he keeps follows
			# him, so pulling out keeps the speed the dive gave him.
			var steep := clampf((-flight.pitch_deg - dive_tuck_from_deg) / maxf(dive_tuck_full_deg - dive_tuck_from_deg, 1.0), 0.0, 1.0)
			var tuck := steep * dive_tuck_amount
			if tuck > 0.0:
				slide = Vector2(0.0, tuck)
				if tuck > dive_stop_flapping_at:
					pressure = 0.0
					beat_rate = -1.0
					_cruise_mph = flight.air_velocity.length() / 1.46667
		# Corkscrew: both sticks hard the same way. While it runs, his wings
		# tuck part way and his outside wing reaches out (the pen's slide,
		# forward and to the side); Flight flies the spiral itself.
		var roll_side := _corkscrew(l.x, r.x)
		if roll_side != 0:
			# His wings (the pen's slide): for the stroke, the outside wing
			# reaches out and the inside wing folds (slide to the side); then
			# both tuck (slide forward); catching the spin at the end, they
			# open back out even.
			if flight.corkscrew_catching:
				slide = Vector2.ZERO
			elif flight.corkscrew_stroke_due:
				slide = Vector2(float(roll_side), 0.0)
			else:
				slide = Vector2(0.0, corkscrew_tuck)
			tilt = Vector2.ZERO
		elif _level_left > 0.0:
			tilt.x = _level_out(l.x, delta)
		# After a corkscrew, the roll stick still pushed over (the right
		# stick; the left in the old way) doesn't roll him straight back
		# onto his side: its sideways part is ignored until you bring it
		# back under Barrel Roll Rearm (then it's yours).
		var roll_x := r.x if tilt_steers_directly else l.x
		if _left_side_locked and roll_side == 0:
			if absf(roll_x) < barrel_roll_rearm:
				_left_side_locked = false
			elif not (_level_left > 0.0):
				tilt.x = 0.0
		if tilt_steers_directly:
			# DIRECT: the sticks move him, relative to himself, not toward
			# a target. Pitch: his wings pitch him along his own wings'
			# line, as hard as the stick is pulled. Roll: his wings roll him
			# around his own body while the stick is pushed sideways (the
			# Max Lean wall in flight.gd stops him short of his back);
			# let go, and he levels (or just stops rolling - see Tilt Level
			# When Released). (Right after a corkscrew, and while the left
			# stick is locked out, he levels.)
			pen.direct_steer = true
			pen.direct_wings = false
			pen.direct_head_yaw = 0.0
			pen.direct_turn_share = tilt_turn_with_bank
			var roll_stick := 0.0 if (_left_side_locked or _level_firm) else r.x
			var ahead: float = flight.lean_deg + rad_to_deg(flight.spin.z) * level_out_lookahead
			var roll_cmd := 0.0
			if absf(roll_stick) > 0.0:
				# Pushed: roll him that way, around his own body.
				roll_cmd = signf(roll_stick) * pow(absf(roll_stick), tilt_roll_curve) * tilt_roll_strength
			elif (tilt_level_when_released and absf(l.y) < 0.01) or _level_firm:
				# Roll let go, left stick centred too: roll back to wings-level
				# (judged a moment ahead). (Still pulling or pushing, he
				# keeps his roll - so you can roll in, then pull straight
				# back through the turn.)
				roll_cmd = clampf(-ahead / level_out_full_bank_degrees, -1.0, 1.0) * tilt_level_strength
			else:
				# Let go, staying put: just stop the roll.
				roll_cmd = clampf(-rad_to_deg(flight.spin.z - flight._turn_ref.z) * level_out_lookahead / level_out_full_bank_degrees, -1.0, 1.0)
			if absf(flight.lean_deg) < 3.0 and absf(flight.spin.z) < 0.35:
				_level_firm = false
			pen.direct_pitch = 0.0 if roll_side != 0 else clampf(nose_up, -1.0, 1.0)
			pen.direct_roll = 0.0 if roll_side != 0 else clampf(roll_cmd, -1.0, 1.0)
			pen.rate_steer = tilt_snappy and roll_side == 0
			if pen.rate_steer:
				# SNAPPY: the speeds to roll and pitch at (Flight gets him
				# there almost at once).
				var lean: float = flight.lean_deg
				# (With his nose near straight up or down, "lean" against
				# the horizon stops meaning anything, so the levelling and
				# the lean stop fade out there - over the last 20 degrees
				# before his Max Nose.)
				var lean_counts := clampf((flight.max_nose_deg - absf(flight.pitch_deg)) / 20.0, 0.0, 1.0)
				var roll_dps := 0.0
				if absf(roll_stick) > 0.0:
					roll_dps = signf(roll_stick) * pow(absf(roll_stick), tilt_roll_curve) * tilt_roll_rate_dps
				elif (tilt_level_when_released and absf(l.y) < 0.01) or _level_firm:
					roll_dps = clampf(-lean * tilt_level_rate, -tilt_roll_rate_dps, tilt_roll_rate_dps) * lean_counts
				# (His Max Lean stop: rolling further over slows to nothing
				# over its last 15 degrees, so he can't go onto his back.)
				var max_lean: float = flight.max_lean_deg
				if roll_dps * lean > 0.0:
					roll_dps *= lerpf(1.0, clampf((max_lean - absf(lean)) / 15.0, 0.0, 1.0), lean_counts)
				# (Pulling hard in a bank tips him further over on its own;
				# within 5 degrees of the stop, or past it, he's rolled
				# firmly back so he stays short of it.)
				if absf(lean) > max_lean - 5.0 and lean_counts > 0.0:
					var back := -(absf(lean) - (max_lean - 5.0)) * 30.0
					roll_dps = maxf(minf(roll_dps * signf(lean), back), -tilt_roll_rate_dps) * signf(lean)
				var pitch_dps := clampf(nose_up, -1.0, 1.0) * tilt_pitch_rate_dps
				# (His Max Nose stop: near wings-level, pitching further
				# toward straight up or down slows to nothing over its last
				# 15 degrees - no loops. Banked, the pull is a turn, so it
				# isn't held back.)
				var nose: float = flight.pitch_deg
				var max_nose: float = flight.max_nose_deg
				var level_share := clampf(cos(deg_to_rad(lean)), 0.0, 1.0)
				if pitch_dps * nose > 0.0:
					pitch_dps *= lerpf(1.0, clampf((max_nose - absf(nose)) / 15.0, 0.0, 1.0), level_share)
				pen.roll_rate_target = deg_to_rad(roll_dps)
				pen.pitch_rate_target = deg_to_rad(pitch_dps)
				# (+ tail_yaw swings him right; his yaw spin + turns him left.)
				pen.yaw_rate_target = -deg_to_rad(l.x * tilt_tail_rate_dps)
			tilt = Vector2.ZERO
		else:
			pen.direct_turn_share = -1.0
			pen.rate_steer = false
	var active: bool = _left.finger != -99 or _right.finger != -99 or _roll_dir != 0 or _level_left > 0.0 or _hovering or (not pen.on_ground and _cruise_mph >= 0.0)
	pen.pen_touching = active
	pen.pen_pressure = pressure if active else 0.0
	pen.pen_tilt = tilt
	if not (stick_layout != 0 and not pen.on_ground):
		pen.pen_slide = slide if active else Vector2.ZERO
	pen.tail_yaw = yaw
	pen.hover_hold = _hovering and not pen.on_ground
	pen.hover_drop = _hovering and _hover_sinking and _hover_dropping and not pen.on_ground
	if not (_hovering and _hover_sinking and not _hover_dropping):
		pen.hover_sink_fps = -1.0
	pen.glide_hold = glide_held and _roll_dir == 0 and not pen.on_ground
	# (Only while flying: braking, hovering and on the ground, his beat is
	# just the pressure.)
	pen.beat_rate_pressure = beat_rate if (not pen.on_ground and not _hovering and r.y >= 0.0) else -1.0
	# During a roll (and levelling out after it), the tail turns him around
	# the horizon, so holding it over makes a turning barrel roll.
	pen.tail_turns_level = _roll_dir != 0 or _level_left > 0.0


## The two direct layouts, flying (see Stick Layout). Sets the pen's wing and
## steering controls straight from the sticks; returns [the wingbeat
## pressure, the beat rate pressure] - his own flapping to hold Base Speed
## Mph, or the brake and the hover when his wings are flared.
func _direct_layout(l: Vector2, r: Vector2, nose_up: float, delta: float) -> Vector2:
	pen.direct_steer = true
	pen.rate_steer = false
	var pitch := 0.0
	var roll := 0.0
	pen.tail_yaw = 0.0
	if stick_layout == 1:
		# WINGS AND TAIL. Left stick = his tail and head: up and down tips
		# his nose (the tail as an elevator), sideways swings him (the tail
		# as a rudder) and turns his head that way.
		pen.direct_wings = false
		pitch = nose_up
		pen.tail_yaw = l.x
		pen.direct_head_yaw = -l.x * tail_head_turn_deg
		# Right stick = his wings: up tucks both, down flares both (the
		# brake). Sideways rolls him: the wings twist against each other
		# (gentled by Roll Sensitivity and Roll Curve) and the wing on that
		# side folds a little near full push (Roll Fold Share). Down and to
		# a side flares that wing instead - a pivot, for hairpins.
		var braking := r.y < -0.1
		pen.pen_slide = Vector2(r.x if braking else r.x * roll_fold_share, r.y)
		roll = 0.0 if braking else _roll_shape(r.x)
		if level_when_released and absf(r.x) < 0.01:
			# Roll let go: he rolls himself back to wings-level (judged a
			# moment ahead, so he doesn't swing past it - see Level Out).
			var ahead: float = flight.lean_deg + rad_to_deg(flight.spin.z) * level_out_lookahead
			roll = clampf(-ahead / level_out_full_bank_degrees, -1.0, 1.0) * level_strength
	else:
		# ONE STICK PER WING. Each stick: up/down angles that wing (its lift:
		# nose_up's sign, so Invert Pitch works the same way), in tucks,
		# out flares.
		pen.direct_wings = true
		pen.direct_head_yaw = 0.0
		var lift_l := l.y * (-1.0 if invert_pitch else 1.0)
		var lift_r := r.y * (-1.0 if invert_pitch else 1.0)
		var shape_l := l.x          # left stick right (in) = tuck, left (out) = flare
		var shape_r := -r.x         # right stick left (in) = tuck, right (out) = flare
		var held_l := _left.finger != -99
		var held_r := _right.finger != -99
		if linked_wings and held_l != held_r:
			# Only one thumb down: that stick moves both wings together.
			if held_l:
				lift_r = lift_l
				shape_r = shape_l
			else:
				lift_l = lift_r
				shape_l = shape_r
		pen.direct_wing_l = clampf(shape_l, -1.0, 1.0)
		pen.direct_wing_r = clampf(shape_r, -1.0, 1.0)
		pitch = (lift_l + lift_r) * 0.5
		# (More lift on the left wing rolls him right - gentled by Roll
		# Sensitivity and Roll Curve. A tucked wing rolls him too, so that
		# side's shape is gentled the same way, unless both wings match.)
		roll = _roll_shape((lift_l - lift_r) * 0.5)
		var even := (shape_l + shape_r) * 0.5
		var apart := (shape_r - shape_l) * 0.5
		apart = _roll_shape(apart) if absf(apart) > 0.0 else 0.0
		shape_l = even - apart
		shape_r = even + apart
		pen.direct_wing_l = clampf(shape_l, -1.0, 1.0)
		pen.direct_wing_r = clampf(shape_r, -1.0, 1.0)
	pen.direct_pitch = clampf(pitch, -1.0, 1.0)
	pen.direct_roll = clampf(roll, -1.0, 1.0)
	# His own flapping holds Base Speed Mph; flared wings brake him, and
	# braked to a stop he hovers (the same hover as before).
	var wl: float = pen.direct_wing_l if stick_layout == 2 else flight.rig.wing_left
	var wr: float = pen.direct_wing_r if stick_layout == 2 else flight.rig.wing_right
	var brake := clampf(-(wl + wr) * 0.5, 0.0, 1.0)
	_cruise_mph = base_speed_mph
	_accel_was = 0
	var pressure := _accelerator(0.0, delta)
	var beat_rate := -1.0
	var mph: float = flight.air_velocity.length() / 1.46667
	if mph > beat_rate_from_mph:
		var f := clampf((mph - beat_rate_from_mph) / maxf(beat_rate_full_mph - beat_rate_from_mph, 1.0), 0.0, 1.0)
		beat_rate = lerpf(beat_rate_min_pressure, 1.0, f)
	if glide_held:
		pressure = 0.0
	elif brake > 0.05:
		pressure = brake_pressure
	pressure = _hover(brake if brake > 0.05 else 0.0, 0.0, pressure)
	if stick_layout == 1:
		# (Wings and tail: both sticks hard the same way starts a corkscrew
		# only with Corkscrew On Wings And Tail on - otherwise a hard turn
		# would take the sticks away from you mid-turn.)
		var side := _corkscrew(l.x, r.x) if corkscrew_on_wings_and_tail else _corkscrew(0.0, 0.0)
		if side != 0:
			# (Its wings, as always: the outside wing's stroke, then both
			# tucked, then open to catch the spin.)
			pen.direct_pitch = 0.0
			if flight.corkscrew_catching:
				pen.pen_slide = Vector2.ZERO
			elif flight.corkscrew_stroke_due:
				pen.pen_slide = Vector2(float(side), 0.0)
			else:
				pen.pen_slide = Vector2(0.0, corkscrew_tuck)
	return Vector2(pressure, beat_rate)


## A roll input (-1..1) gentled by Roll Sensitivity and Roll Curve.
func _roll_shape(v: float) -> float:
	return signf(v) * pow(absf(v), roll_curve) * roll_sensitivity


## The accelerator (right stick up), and keeping speed when it's centered.
## Returns the wingbeat pressure (the pen's scale: under 0.01 = gliding, no
## flapping; 1 = his hardest). Braking is handled by the caller; this keeps
## track of the speed to hold after it.
func _accelerator(push: float, delta: float) -> float:
	if flight == null:
		return 0.0
	var now_mph: float = flight.air_velocity.length() / 1.46667
	# (Each wingbeat surges him, so his speed is averaged over about a second.)
	_mph_avg = now_mph if _mph_avg < 0.0 else lerpf(_mph_avg, now_mph, 1.0 - exp(-cruise_smoothing * delta))
	var mph := _mph_avg
	var now := 1 if push > 0.0 else (-1 if push < 0.0 else 0)
	# Taking off, or letting go of the accelerator or the brake: keep the
	# speed he's at right now.
	if _cruise_mph < 0.0 or (now == 0 and _accel_was != 0):
		_cruise_mph = now_mph
		_mph_avg = now_mph
	_accel_was = now
	if now < 0:
		# Braking: the speed to keep follows him down.
		_cruise_mph = now_mph
		return 0.0
	if now > 0:
		# Accelerating: the further you push, the harder he beats.
		_cruise_mph = now_mph
		return lerpf(accelerate_min_pressure, 1.0, push)
	# Beat just hard enough to hold the speed being kept: level flight's
	# effort for that speed, plus extra for how far off he is, plus a slow
	# adjustment while he's close to it. (Faster than it in a dive, he beats
	# as lightly as he can - this never brakes.)
	var off: float = _cruise_mph - mph
	if absf(off) < cruise_settle_within_mph:
		_cruise_trim = clampf(_cruise_trim + off * cruise_settle * delta, -0.3, 0.5)
	var effort: float = clampf(flight.level_effort_for(_cruise_mph) + _cruise_trim + off * cruise_gain - flight.speed_change_mph_s * cruise_damping, 0.0, 1.0)
	var start: float = flight.rig.flap_start_pressure
	# He never stops flapping by himself (that's the glide button): faster
	# than the kept speed - in a dive, say - he keeps his lightest beat going.
	return start + (1.0 - start) * effort


## The hover, once he's braked to a stop in the air. Returns the wingbeat
## pressure to use (the pen's pressure: 0.01 holds his height, under 0.01
## sinks, 1 flaps hard).
func _hover(brake: float, throttle: float, pressure: float) -> float:
	if flight == null:
		return pressure
	# (Stopped means stopped in the air he's in: in a wind, hovering, he's
	# carried along with it. His rising and sinking go by the ground, since
	# it's his height he holds.)
	var v: Vector3 = flight.velocity
	var air: Vector3 = flight.air_velocity
	var across_mph := Vector2(air.x, air.z).length() / 1.46667
	if throttle > 0.1 or _roll_dir != 0 or across_mph > hover_leave_mph:
		# Throttle (or a corkscrew, or moving off faster than Hover Leave
		# Mph): flying again.
		_hovering = false
		_hover_catch = false
		return pressure
	# (His wingbeats bob him up and down every beat, so his rising speed is
	# smoothed over about a fifth of a second before it's used.)
	_rise_avg = lerpf(_rise_avg, v.y, 1.0 - exp(-5.0 * get_process_delta_time()))
	if not _hovering:
		# Into the hover: braked down to a stop, or let go (no brake, no
		# accelerator) while already slow - so a slow crawl isn't kept as his
		# speed.
		var let_go_slow := brake == 0.0 and throttle <= 0.0 and across_mph < hover_settle_mph and _cruise_mph < hover_settle_mph
		if (brake > 0.0 and across_mph < hover_stop_mph) or let_go_slow:
			_hovering = true
			_hover_sinking = false
			_hover_catch = false
			_hover_height = flight.position_ft.y
		else:
			return pressure
	_brake_off = 0.0 if brake > 0.0 else _brake_off + get_process_delta_time()
	if brake > 0.0 or (_hover_sinking and _brake_off < hover_release_seconds):
		# Brake held: he lets himself down, faster the further it's pulled.
		# (A thumb wobbling off the stick for a moment keeps the last pull.)
		if brake > 0.0:
			_sink_pull = brake
		_hover_sinking = true
		_hover_catch = false
		_hover_height = flight.position_ft.y
		var sink_fps := lerpf(hover_sink_slowest_fps, hover_sink_fastest_fps, pow(clampf(_sink_pull, 0.0, 1.0), hover_sink_curve))
		_hover_dropping = sink_fps > hover_drop_from_fps
		# (Pressure under 0.01 is Flight's sink: he beats just short of his
		# weight, settling at this speed. Dropping, he doesn't beat at all.)
		pen.hover_sink_fps = sink_fps
		return 0.0
	# Brake let go: he stops where he is, flapping harder the faster he's
	# coming down until he's stopped, then holds the height he stopped at
	# (without climbing back up to where you let go).
	if _hover_sinking:
		_hover_sinking = false
		_hover_catch = true
		_hover_dropping = false
		_hover_height = flight.position_ft.y
	if _hover_catch:
		if _rise_avg < -hover_catch_until_fps:
			_hover_height = flight.position_ft.y
			return lerpf(hover_catch_pressure, 1.0, clampf(-_rise_avg / hover_catch_hardest_fps, 0.0, 1.0))
		_hover_catch = false
		_hover_height = flight.position_ft.y
		_since_catch = 0.0
	# Holding his place: back toward the height he's holding, ignoring the
	# last foot or so (his wingbeats bob him about that much anyway). (The
	# pen's pressure sets the hover: 0.01 holds, below 0.01 sinks, above
	# climbs at a speed that grows with it - see Flight's Hover Climb Speed
	# Fps.)
	var off: float = _hover_height - flight.position_ft.y
	off = signf(off) * maxf(absf(off) - 1.0, 0.0)
	var want: float = clampf(off * hover_hold_gain, -flight.hover_sink_speed_fps, hover_hold_max_fps)
	if want < -0.3:
		return 0.0
	if want > 0.3:
		var start: float = flight.rig.flap_start_pressure
		return start + (1.0 - start) * clampf(want / maxf(flight.hover_climb_speed_fps, 1.0), 0.0, 1.0)
	return brake_pressure


## The corkscrew: starts one (on Flight) when both sticks are pushed hard the
## same way sideways, and follows it until Flight says it's done; then he
## levels out. Returns which way he's corkscrewing (-1, 0 or 1).
func _corkscrew(lx: float, rx: float) -> int:
	if flight == null:
		return 0
	if _roll_dir == 0 and _roll_armed and absf(lx) >= barrel_roll_from and absf(rx) >= barrel_roll_from and signf(lx) == signf(rx):
		flight.start_corkscrew(1 if lx > 0.0 else -1)
		_roll_armed = false
	if absf(lx) < barrel_roll_rearm or absf(rx) < barrel_roll_rearm:
		_roll_armed = true
	# Still holding both sticks over the same way (at least Barrel Roll Rearm):
	# the corkscrew keeps going, turn after turn.
	flight.corkscrew_keep_going = flight.corkscrew_side != 0 and absf(lx) >= barrel_roll_rearm and absf(rx) >= barrel_roll_rearm and signf(lx) == float(flight.corkscrew_side) and signf(rx) == float(flight.corkscrew_side)
	var was := _roll_dir
	_roll_dir = flight.corkscrew_side
	_roll_done = flight.corkscrew_rolled_deg
	if was != 0 and _roll_dir == 0:
		_level_left = level_out_seconds
		# (After a corkscrew he always finishes levelling his wings, even
		# with the left stick still pushed over - see _level_out.)
		_level_firm = true
		_level_firm_time = 0.0
		_left_side_locked = true
	return _roll_dir


## Levelling out after a roll: banks him back against his lean (judged a
## moment ahead, so he doesn't swing past upright). Returns the bank to use
## (-1 to 1, + = bank right). Ends early when he's upright and steady, or the
## moment the left stick is moved sideways (it's yours again).
func _level_out(lx: float, delta: float) -> float:
	if flight == null or (absf(lx) > 0.2 and not _level_firm):
		_level_left = 0.0
		_level_firm = false
		return lx
	var lean: float = flight.lean_deg
	# Which way, and how fast, his lean is heading (degrees per second): his
	# roll speed (+ = rolling right, leaning further right).
	var heading := rad_to_deg(flight.spin.z)
	_level_left -= delta
	var ahead := lean + heading * level_out_lookahead
	if absf(lean) < 3.0 and absf(heading) < 20.0:
		_level_left = 0.0
		_level_firm = false
	elif _level_firm:
		# (Firm, after a corkscrew: carry on until he's level - for up to
		# three seconds, in case something holds him over.)
		_level_firm_time += delta
		_level_left = maxf(_level_left, delta)
		if _level_firm_time > 3.0:
			_level_firm = false
			_level_left = 0.0
	return clampf(-ahead / level_out_full_bank_degrees, -1.0, 1.0)


func _draw() -> void:
	var screen := get_viewport_rect().size
	var reach := stick_reach
	var hints := [Vector2(insets.x + 14.0 + reach, screen.y - insets.w - 30.0 - reach), Vector2(screen.x - insets.z - 14.0 - reach, screen.y - insets.w - 30.0 - reach)]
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
	func output(dead: float, square := false) -> Vector2:
		var v := value
		if square and v.length() > 0.001:
			# (Circle to square: stretch the value along its own direction so
			# the circle's edge lands on the square's edge - the diagonal at
			# full reach becomes 1, 1.)
			v = (v * (v.length() / maxf(absf(v.x), absf(v.y)))).clamp(Vector2(-1, -1), Vector2(1, 1))
		return Vector2(_dz(v.x, dead), _dz(v.y, dead))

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
	## The word on the button, and its colour while held.
	var label := "Breath"
	var lit := Color(1.0, 0.48, 0.27, 0.85)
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
		if not editing:
			edge = Color(lit.r, lit.g, lit.b, 0.9)
		draw_circle(c, size.x * 0.5, lit if held else Color(0.12, 0.05, 0.06, 0.5))
		draw_arc(c, size.x * 0.5, 0.0, TAU, 40, edge, 4.0 if editing else 2.0)
		draw_string(font, Vector2(0, c.y + 7), "Drag" if editing else label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(1, 0.92, 0.87))
