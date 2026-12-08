extends Node
## Flight
## ---------------------------------------------------------------------------
## Flies the dragon through the world. The pen works his wings (PenControls
## turns pen tilt into wing twist and sweep, and the slide into tuck, flare
## and one-wing folds); this script works out what the air does to those wings
## and to him, and moves and turns him. Nothing sets his angle directly: he
## rotates because his wings push him round, freely, all the way round if the
## forces keep going (loops, rolls, spins).
##
## What pushes on him every frame:
##   GRAVITY  - pulls him down.
##   WIND     - all the air's forces on him (lift, drag, his wingbeats' grip
##              on the air) work from the air moving past him, and the air
##              itself moves (wind_field.gd): it carries him along, a
##              headwind slows him over the ground, and gusts bump him.
##   LIFT     - his wings push him "up" from his own point of view, more the
##              faster he goes and the more his nose is above his direction of
##              travel ("angle of attack"). Too steep an angle stalls the wings
##              and the lift falls away. Tucked wings give less lift; flared
##              wings give more.
##   DRAG     - the air slows him. Tucked wings cut drag (diving is fast);
##              flared wings are an air brake.
##   THRUST   - flapping pushes him forward. The lazy flap is enough to hold
##              his gliding speed; the fast beat drives him to top speed.
##   BEAT LIFT - too slow for the air to hold him up, his wingbeats do it.
##              Each downstroke pushes, the upstroke doesn't, so hanging in
##              the air he bounces. The push points out of his back (tip
##              forward to move, lean back to brake). 0.01 pressure holds his
##              height, less sinks slowly, more climbs: Flying Idle. There's
##              no separate hover mode - the same forces work at every speed.
##
## HOW THE CODE IS LAID OUT: _process runs one frame as a list of steps, each
## its own function further down - read the body, hanging (hover), wing
## shape, air forces, wingbeat, steering, turning forces, body poses
## (standing / hanging), spin, move, ground. Settings come first, then the
## state the HUD reads, then the steps in that order, then helpers.
##
## STEERING is Hold steering (the only mode): see _steer_hold.
##
## TURNING FORCES (all grow with airspeed, so fast flight is sharp and slow
## flight is mushy; while hovering, the wingbeats give him some control):
##   pitch - twisting and sweeping both wings (pen tilt back/forward) pitches
##           him nose up/down. Hold it and he keeps going: a loop.
##   roll  - twisting the wings opposite ways (pen tilt left/right) rolls him,
##           and so does folding one wing (slide to the side). Hold it and he
##           keeps rolling: a barrel roll.
##   yaw   - flaring one wing more than the other drags that side back and
##           yaws him round (at low speed, a spin).
##   His body also settles naturally: his nose swings toward the way he's
##   moving (like a weathervane), and the air damps any spinning.
## Leaning tilts his lift sideways, which curves his path into a turn.
##
## Units: feet, seconds and miles per hour in the settings; Godot's world is
## in meters, so positions are converted when he is placed.
## ---------------------------------------------------------------------------

const FT := 0.3048   # meters per foot
const MPH := 1.46667 # feet per second per mile per hour
const G := 32.174    # gravity, feet per second squared

## The rig to fly, and the PenControls that steers it. Set by the scene.
var rig: DragonRig
var pen

## Off = flight is frozen in place (the pose test bench). On = flying.
var flying := true

@export_group("Air")
## The speed at which he glides with his wings open and his nose a few degrees
## above his path, in miles per hour. Lift is scaled so that at this speed he
## is held up. Slower than this and he sinks; faster and he rises.
@export_range(15.0, 120.0, 1.0) var glide_speed_mph: float = 50.0
## How far he glides forward for each foot of height he loses, wings open and
## not flapping. Higher = a better glider (less drag).
@export_range(3.0, 30.0, 0.5) var glide_ratio: float = 10.0
## He holds his own wings at whatever angle keeps him level, the way a bird
## does without thinking: with the pen's tilt centered he flies level at any
## speed he can reach (and glides down gently when he's too slow to stay up).
## Tilting the pen back or forward adds to that, to climb or descend.
## 1 = full self-levelling; 0 = none (his body angle alone decides, like a
## glider with no pilot), in between = partly.
@export_range(0.0, 1.0, 0.05) var self_levelling: float = 1.0
## While flapping with the pen's tilt centered, how firmly he works his way
## back to level flight if he's sinking or rising (per second). 0 = he keeps
## whatever climb or sink he has (only his weight is balanced). Gliding (no
## flapping) isn't affected: he glides down as the air allows.
@export_range(0.0, 3.0, 0.05) var level_flight_hold: float = 0.6
## Steepest angle (degrees) between his nose and his path before the wings
## stall. Past this the lift falls away and he mushes or drops.
@export_range(8.0, 45.0, 1.0) var stall_angle: float = 22.0
## On: past the Stall Angle he turns and tilts his wings to keep meeting the
## air at that angle, as a bird does, so his lift holds at its most instead
## of falling away - no stall. (The air striking his spread wings flat-on,
## falling or rising, still acts like a parachute.) Off: the lift falls away
## past the stall angle, as before.
@export var wings_keep_lift := true

@export_group("Wing shape")
## Share of his lift left with the wings fully tucked (0 to 1).
@export_range(0.0, 1.0, 0.05) var tucked_lift: float = 0.2
## Share of his drag left with the wings fully tucked. Low = dives get fast.
@export_range(0.05, 1.0, 0.05) var tucked_drag: float = 0.15
## Lift with the wings fully flared, compared with open wings.
@export_range(0.5, 3.0, 0.05) var flared_lift: float = 1.3
## Drag with the wings fully flared, compared with open wings (the air brake).
@export_range(1.0, 20.0, 0.5) var flared_drag: float = 7.0

@export_group("Flapping thrust")
## How much the lazy flap pushes, compared with what holds his gliding speed
## in level flight. 1 = the lazy flap just keeps him gliding without losing
## height or speed; below 1 he slowly sinks even while flapping.
@export_range(0.0, 3.0, 0.05) var lazy_flap_push: float = 1.0
## Extra push from his wingbeats (with pressure), so he speeds up sooner. It
## works the same in any direction - level, climbing or diving - and fades
## away as he nears top speed (so top speed doesn't change). 0 = none; 1 =
## his beats push twice as hard at low speed.
@export_range(0.0, 5.0, 0.1) var acceleration_boost: float = 1.5
## Braking beat: with his wings flared back (slide back), his wingbeats push
## against his forward motion instead of driving him on, the way a bird beats
## forward to stop. 1 = a fully flared beat pushes back as hard as an open beat
## would push forward; 0 = the beat keeps driving him forward even while
## braking (he never fully stops). Raise it to stop sooner.
@export_range(0.0, 3.0, 0.05) var braking_beat: float = 1.0
## His level-flight speed at full pressure (the fast beat), in mph.
@export_range(30.0, 250.0, 1.0) var top_speed_mph: float = 110.0

## How much of his weight flapping carries when he's flying slowly (below
## gliding speed), at the slowest. 1 = flapping fully holds him up as he slows
## toward a hover; 0 = slow flight stalls unless he's going fast enough.
@export_range(0.0, 1.5, 0.05) var slow_flight_support: float = 1.0
## POWERED TURNS: flying slowly, his beat pushes the way his wings face -
## through his back, so banked, part of each downstroke pushes him into the
## turn, the way a bird beats harder round a tight corner. (Without it the
## beat only held him up, and slow turns were wide: about 300 ft across at
## 25 mph.) How much of that sideways push he gets (1 = all the bank gives) ...
@export_range(0.0, 2.0, 0.05) var turn_beat: float = 1.0
## ... and the most of it, for each bit of weight the beat is holding up (a
## bank's slope: 1 = what a 45 degree bank gives, 2 = about 63 degrees). It
## keeps a steep bank from flinging him sideways.
@export_range(0.0, 4.0, 0.1) var turn_beat_most: float = 2.0

@export_group("Hover (Flying Idle and climb)")
## HOW THE HOVER WORKS NOW (physically): there is no separate hover "mode".
## Each downstroke of his wings is a push; the upstroke pushes almost nothing.
## So hanging in the air he drops a little as his wings come up and pulls
## himself back up with each flap - he bounces. The push points the way his
## wings point (straight up when he's level, up-and-back when he leans back in
## the brake pose, up-and-forward when he tips forward), so tipping is how he
## moves and leaning back is how he stops.
## The push at each pressure is worked out from the air: it is just strong
## enough that, once the air's resistance builds up, he settles at the speeds
## below. Nothing steers him to those speeds - they are where the forces even
## out, so he speeds up into them and bounces around them.
##
## Rising speed (feet per second) his full-pressure beat can hold straight up.
## (0.01 = holds his height; in between rises evenly with pressure.)
## Physics note: the push needed is his weight PLUS the air's resistance at
## that speed. At 80 ft/s with Spread Wing Fall Speed 25, his beat averages
## about 14 times his weight (measured), and with that much push bouncing on
## and off he actually settles nearer 65-70 ft/s, lurching hard each flap. A
## real large flyer can manage maybe 1.5 to 2 times its weight - a climb of
## roughly 15 to 20 ft/s here. Lower this for a more believable climb.
@export_range(1.0, 200.0, 1.0) var hover_climb_speed_fps: float = 80.0
## How the climb builds with pressure in a hover. 1 = evenly (half pressure,
## half the climb); 2 = gently at first, faster as you press harder (half
## pressure gives a quarter of the climb); higher = gentler still at first.
@export_range(1.0, 4.0, 0.1) var hover_climb_curve: float = 1.0
## Touching with less than 0.01 pressure while he's too slow to glide, he
## still beats, but only just short of his weight, so he lets himself down
## slowly: this is the sinking speed (feet per second) it settles at.
## (Lifting the pen off the screen leaves him beating at 0.01: holding.)
@export_range(0.0, 30.0, 0.5) var hover_sink_speed_fps: float = 5.0
## How fast he'd fall with his wings spread flat and NOT beating, in feet per
## second (the wings act like a parachute when air hits their flat faces -
## falling, rising, or braking with them flared). Lower = bigger, draggier
## wings: hovering is steadier and climbing needs a stronger beat. This is
## also what the climb and sink speeds above are worked out against.
@export_range(5.0, 120.0, 1.0) var spread_wing_fall_speed_fps: float = 25.0
## How much of the push comes in the downstroke. 1 = all of it (the upstroke
## pushes nothing: he drops as his wings come up and bounces back up with the
## flap - what a big flyer really does). 0 = a smooth, steady push with no
## bounce. In between = a gentler bounce. (The average push is the same.)
@export_range(0.0, 1.0, 0.05) var beat_bounce: float = 1.0
## Below this speed (mph) his body starts to hang from his wingbeats: the pen
## tilt tips him forward/back and leans him (leaning turns him on the spot)
## instead of flying him, and his wings take the hover pose. Fully hanging at
## half this speed. (This is only how he holds his body - the forces don't
## switch, so nothing stalls or catches him at this speed.)
@export_range(4.0, 40.0, 1.0) var hang_speed_mph: float = 15.0
## Below this speed (mph) he's too slow to glide - his wings can't hold his
## weight from the airflow (with the default wings that starts at about 27
## mph) - so he beats his wings even with pressure under 0.01 (just short of
## his weight - a slow descent) rather than dropping. Above it, under 0.01 is
## a glide as usual.
@export_range(5.0, 50.0, 1.0) var slow_beat_speed_mph: float = 28.0
## Braking (slide back): as he slows, he eases out of the brake pose (both his
## lean back and his braking stroke) over this last bit of speed, in mph, so
## his speed comes smoothly down to 0 instead of stopping with a jolt or being
## pushed backwards. If he drifts backwards he tips a little forward to stop.
@export_range(1.0, 40.0, 1.0) var brake_settle_speed_mph: float = 10.0
## How fast leaning turns him on the spot while hovering, degrees per second
## (at a 45 degree lean).
@export_range(5.0, 180.0, 5.0) var hover_turn_rate: float = 60.0
## How fast the tail (touch sticks: right stick sideways) turns him on the
## spot while hovering, degrees per second with the stick pushed all the way.
## (In flight the tail works through the air - Tail Rudder Power - but
## hanging in a hover there's no airflow for it, so this turns him instead.)
@export_range(5.0, 180.0, 5.0) var hover_yaw_rate: float = 60.0
## How quickly his body settles into and out of hanging (hover pose).
@export_range(0.2, 10.0, 0.1) var hover_blend_speed: float = 2.0

@export_group("Turning forces")
## How hard full pen tilt back/forward pitches him, at gliding speed.
@export_range(0.0, 20.0, 0.1) var pitch_power: float = 6.0
## Snappy steering (Tilt steering): how quickly his roll and pitch reach the
## speed the stick asks for, in seconds (about two thirds of the way there
## in this time). 0.05 = a near-instant snap; higher = a heavier feel.
@export_range(0.01, 0.5, 0.01) var rate_response_s: float = 0.05
## In a steep climb or dive (his path steeper than this, in degrees), the
## steering stops holding his nose back from stalling - it fades out over the
## next 20 degrees. Slow and nearly vertical, that guard kept you from pushing
## his nose over the top (he hung there looking up until he ran out of
## speed). 90 = the guard always works, as before.
@export_range(20.0, 90.0, 1.0) var stall_guard_off_steeper_than: float = 45.0
## How hard full pen tilt left/right rolls him, at gliding speed.
@export_range(0.0, 30.0, 0.1) var roll_power: float = 7.0
## How hard folding one wing fully (full side slide) rolls him, at gliding speed.
## This sets how quick a barrel roll is, for the pen and the touch sticks
## alike. Measured at about 49 mph with the touch sticks' roll: 12 = about 3 s
## all the way round; 24 = 1.9 s; 36 = 1.45 s; 44 = 1.25 s (the Red Wyvern's is
## about 1.1 s); 52 = 1.1 s, but he swings 15 degrees past upright before
## settling. Higher = quicker rolls, and a half-folded wing rolls him harder
## too.
@export_range(0.0, 60.0, 0.1) var fold_roll_power: float = 44.0
## How hard flaring one wing more than the other yaws him round.
@export_range(0.0, 20.0, 0.1) var flare_spin_power: float = 8.0
## How hard his tail, swung to one side like a rudder, yaws him round, at
## gliding speed (the touch sticks' right stick sideways; the pen doesn't use
## the tail). It's a gentle turn that costs almost no speed; braking at the
## same time also flares that wing for a sharper, slower turn. Higher = a
## quicker tail turn.
@export_range(0.0, 20.0, 0.1) var tail_rudder_power: float = 2.0
## During a touch-stick barrel roll, the tail turns him around the horizon
## (so it keeps turning him the same way even upside down), this many times as
## hard as Tail Rudder Power. 1 = the same gentle turn as flying straight;
## higher = a roll that sweeps round further while the right stick is held.
## 0 = the tail does nothing during a roll.
@export_range(0.0, 10.0, 0.1) var roll_tail_turn: float = 3.0
## How hard flaring both wings (sliding back) swings his body nose-up, to
## brake and settle into a hover. (Not with the touch sticks, where the
## brake keeps his nose where the left stick puts it.)
@export_range(0.0, 20.0, 0.1) var flare_nose_up: float = 3.0
## How strongly his nose swings back toward the way he's moving, up and down.
## Higher = a steadier flier that needs more pen to pull a tight loop.
@export_range(0.0, 40.0, 0.5) var pitch_steadiness: float = 12.0
## How hard the air shoves him back in line when he's moving sideways
## (skidding), per second at gliding speed. Higher = his path follows his body
## round quickly after a pivot; 0 = he skids on in the old direction.
@export_range(0.0, 10.0, 0.1) var side_grip: float = 1.5
## How much speed swinging his path round costs, as a share of the sideways
## speed turned. 0 = no loss (his speed is all carried into the new
## direction); 1 = the sideways speed is simply lost.
@export_range(0.0, 1.0, 0.05) var turn_speed_loss: float = 0.25
## How strongly his nose swings toward the way he's moving, side to side.
@export_range(0.0, 40.0, 0.5) var yaw_steadiness: float = 5.0
## How much he rolls back toward level by himself when the pen is centered
## (birds' wings are set at a slight V that does this). 0 = he stays at
## whatever lean he's in until you roll him back.
@export_range(0.0, 10.0, 0.1) var roll_steadiness: float = 0.3
## How hard sliding backwards (tail first, after running out of speed going
## straight up) topples him over nose-first.
@export_range(0.0, 20.0, 0.5) var tail_slide_topple: float = 4.0
## How strongly he levels himself (upright, nose to the horizon) while the
## pen is lifted off the screen. 0 = he keeps whatever angle he's in.
@export_range(0.0, 20.0, 0.5) var level_reset_strength: float = 4.0
## Flapping slowly (below gliding speed, where the air is too weak to steady
## him), his wingbeats hold him upright and nose-level, like a bird beating
## its way through a slow turn. Fades out as he speeds up and the air takes
## over. Your tilt still overpowers it. 0 = off (slow and flapping, he keeps
## whatever bank and nose angle he has, and tends to sink into a dive).
@export_range(0.0, 20.0, 0.5) var slow_flight_upright: float = 4.0
## Extra steadying while he levels himself with the pen lifted: it slows his
## swing so he settles onto level instead of swinging past it. Raise it if he
## overshoots level; lower it for a livelier recovery.
@export_range(0.0, 20.0, 0.5) var level_reset_damping: float = 4.0
## How much the air still swings his nose toward his path while he levels
## himself with the pen lifted (1 = fully, as when flying; 0 = not at all, he
## just levels). When he's slow, his path points down, so a full pull drops
## his nose well past level before he comes back.
@export_range(0.0, 1.0, 0.05) var level_reset_air_pull: float = 0.2
## How much the air slows his spinning, in every direction. Higher = turns
## stop crisply when the pen centers; lower = he keeps rotating longer.
@export_range(0.0, 20.0, 0.1) var spin_damping: float = 3.0
## How much turning control his wingbeats give him when he's too slow for the
## air to do it (hovering, or just after a stall), compared with gliding speed.
@export_range(0.0, 2.0, 0.05) var flapping_control: float = 0.6
## The least turning control he ever has, compared with gliding speed (1 =
## as much as gliding). He works his own wings, tail and body with his
## muscles, so however slow or steep he gets, your pitch, roll and yaw still
## work at least this well. 0 = control falls away when he's slow, as before.
@export_range(0.0, 2.0, 0.05) var least_control: float = 1.0
## The most the speed can multiply the turning forces (so very fast flight
## doesn't become impossible to control).
@export_range(1.0, 10.0, 0.5) var max_speed_effect: float = 3.0
## Braking (slide pulled fully back) he leans back to this nose-up angle, in
## degrees, so his beat pushes against his motion. As he comes to a stop he
## eases back toward level (see Brake Settle Speed), because leaning back at a
## standstill would push him backwards. Pen tilt leans him away from it.
## (Pen only: with the touch sticks he keeps his nose angle into the hover,
## so your aim doesn't jump; this is the most nose-up he'll keep there.)
@export_range(0.0, 80.0, 1.0) var hover_angle: float = 40.0
## His body angle while idle-hovering: slide centered, or pen lifted off the
## screen (degrees nose-up; 0 = level). Sliding back part way puts him part
## way between this and the brake angle above.
@export_range(-10.0, 60.0, 1.0) var idle_hover_angle: float = 0.0
## How far the pen's tilt tilts him away from that hover angle (forward/back)
## and leans him (left/right) while hovering, in degrees at full tilt.
@export_range(0.0, 80.0, 1.0) var hover_tilt_range: float = 30.0
## How far tilting the pen forward tips him forward from where he's hanging
## in the hover, in degrees at full tilt (from the 40 degree brake pose, 50
## takes him to 10 degrees nose-down). As he tips forward, his beat turns from
## pushing straight up to pushing along his nose, so his climb turns into
## forward flight the way he's pointing.
@export_range(0.0, 90.0, 1.0) var hover_tip_forward_range: float = 50.0
## The furthest nose-down that tilting forward in a hover can tip him, in
## degrees (so from a level idle hover a full forward tilt is a dive of this
## much, not the whole tip-forward range).
@export_range(0.0, 80.0, 1.0) var hover_max_nose_down: float = 30.0
## How firmly he hangs at that angle while hovering.
@export_range(0.0, 20.0, 0.5) var hover_steadiness: float = 8.0

@export_group("Corkscrew (touch sticks)")
## The corkscrew (the touch sticks start it: both sticks hard the same way).
## All of it is real forces; no part of the turn is faked:
##   1. One hard down-and-back stroke of his outside wing, timed for when his
##      belly faces into the turn (he's banked that way): it rolls him, drives
##      him forward, and pushes him into the turn.
##   2. Both wings tucked, he spins quickly. Tucked, his body works like a
##      dart: whichever way up he is, he angles his nose a little toward the
##      turn (arching into it), and the air pushes him that way - all the way
##      round, even upside down. It's a weaker push than open wings make
##      (about a fifth: see Tucked Lift), and it costs a little speed, never
##      adds any.
##   3. He catches the spin, comes out the right way up, and opens his wings.
## With nothing holding him up while he's tucked, he drops a little.
##
## How long one full turn of the spin takes, in seconds. Lower = a quicker
## spin (the Red Wyvern's is 1.1 s).
@export_range(0.4, 3.0, 0.05) var corkscrew_seconds: float = 1.1
## How firmly he holds that spin speed, and catches the spin at the end so he
## comes out the right way up. Higher = crisper; too high can look jerky.
@export_range(1.0, 40.0, 0.5) var corkscrew_roll_grip: float = 12.0
## How hard he arches into the turn while tucked, as a share of the most his
## tucked body can push before the air stops following it (its stall).
## 1 = as hard as he can (sharpest turn, a little more speed lost);
## 0 = he doesn't arch at all, and flies straight on after the stroke.
@export_range(0.0, 1.0, 0.05) var corkscrew_arch: float = 1.0
## How much of that arching push he aims up (to hold his height) instead of
## into the turn. 0 = all into the turn (sharpest, drops the most);
## 1 = all up (he barely drops, but only the stroke turns him).
@export_range(0.0, 1.0, 0.05) var corkscrew_arch_up: float = 0.0
## The outside wing's stroke: how long it lasts (seconds).
@export_range(0.0, 1.0, 0.05) var corkscrew_push_seconds: float = 0.3
## The stroke's push through his belly (into the turn, when he's banked that
## way), in "his weight"s. Higher = a sharper kink into the turn at the start.
@export_range(0.0, 6.0, 0.1) var corkscrew_push_g: float = 2.0
## The stroke's push forward, in "his weight"s. Higher = more speed gained.
@export_range(0.0, 2.0, 0.05) var corkscrew_push_thrust_g: float = 0.5
## How quickly his nose swings to point along his path while he corkscrews
## (per second, for each radian it's off). Higher = his nose stays right on his
## path; lower = it lags, and he skids a little when he comes out.
@export_range(1.0, 30.0, 0.5) var corkscrew_nose_lead: float = 8.0
## Safety: a corkscrew that hasn't finished after this many seconds stops.
@export_range(1.0, 10.0, 0.5) var corkscrew_give_up_seconds: float = 4.0
## On: when the corkscrew is over, he keeps the nose angle he has right then
## (only his wings come level). Off: he goes back to the climb angle he was
## holding before the corkscrew.
@export var corkscrew_keeps_nose := true

## Set by the controls each frame: true while the corkscrew's input is still
## held, so he keeps spinning; let go, and he finishes the turn he's in and
## comes out the right way up.
var corkscrew_keep_going := false

@export_group("Steering")
## Hold steering: the pen's tilt turns the direction he holds (back / forward
## = up / down, sideways = left / right, banking into it); centered, he holds
## it. How fast a full tilt back or forward turns his path up or down, in
## degrees per second.
@export_range(10.0, 360.0, 5.0) var hold_pitch_rate: float = 90.0
## How fast a full tilt sideways turns him, in degrees per second (he banks
## into the turn by itself: more for sharper turns and at higher speed).
@export_range(10.0, 360.0, 5.0) var hold_turn_rate: float = 60.0
## The steepest he'll bank into a turn on his own, in degrees. Banking is
## what turns him (his tilted lift swings his path round), so this sets his
## sharpest turn: a full sideways tilt asks for Hold Turn Rate, and at speed
## that takes a steep bank (60 degrees a second at 100 mph needs about 78).
## Lower = gentler, flatter turns at speed.
@export_range(10.0, 85.0, 1.0) var hold_max_bank: float = 80.0
## The steepest his nose may point up or down, in degrees, flying (not on his
## feet). He can't go past it - no loops, no flipping over the top or under -
## and the same limit holds his lean (Max Lean Deg below): he only goes
## upside down in a corkscrew.
@export_range(30.0, 89.0, 1.0) var max_nose_deg: float = 80.0
## The furthest he may lean (bank) either way, in degrees, except in a
## corkscrew. Keep it a little above Hold Max Bank (the steepest bank Hold
## steering asks for), or it gets in the way of his sharpest turns. (And
## whatever his nose and lean, his back never tips below the horizon -
## that's on his back - except in a corkscrew.)
@export_range(30.0, 89.0, 1.0) var max_lean_deg: float = 85.0
## How hard he's pushed back once past Max Nose Deg or Max Lean Deg (per
## second squared, per radian over). Higher = a firmer wall; too high can
## look like a bounce.
@export_range(1.0, 100.0, 1.0) var attitude_wall_strength: float = 30.0
## How quickly a swing toward either limit is stopped as he nears it (per
## second). Higher = he stops dead at the limit; lower = he drifts past a
## little before coming back.
@export_range(1.0, 40.0, 0.5) var attitude_wall_damping: float = 10.0
## Nose steeper than this (degrees up or down), with no bank asked for, he's
## held wings-level more and more firmly up to Max Nose Deg (near vertical,
## nothing else keeps him from slowly rolling onto his side).
@export_range(20.0, 89.0, 1.0) var steep_level_from_deg: float = 55.0
## How hard he's turned back wings-level when steep (per second squared, per
## unit his wing is tipped). Higher = holds them level more firmly.
@export_range(0.0, 100.0, 1.0) var steep_level_strength: float = 25.0
## How quickly any roll is stopped when steep (per second). Higher = steadier.
@export_range(0.0, 40.0, 0.5) var steep_level_damping: float = 8.0
## How far the direction you're turning him toward may run ahead of where he
## actually points, in degrees, while you tilt. (If he can't keep up - too
## slow, stalling - it waits for him instead of running away.)
@export_range(5.0, 90.0, 1.0) var hold_max_lead: float = 30.0
## How his wings fly his body onto the held direction (they use the same
## wing forces as everything else, so it's still limited by his speed and
## wing shape):
## How far off his wanted bank he has to be before his wings roll him as hard
## as they can, in degrees. Lower = snappier rolls (too low and he wobbles).
@export_range(2.0, 60.0, 1.0) var steer_roll_full_at: float = 20.0
## How far off the held direction his nose has to be before his wings pitch
## him as hard as they can, in degrees. Lower = snappier.
@export_range(2.0, 60.0, 1.0) var steer_pitch_full_at: float = 15.0
## Eases the wings off as he swings onto the held direction, so he settles on
## it instead of overshooting. Raise it if he overshoots; lower for snappier.
@export_range(0.0, 2.0, 0.05) var steer_settle: float = 0.4
## While braking (both wings flared) the steering gives way this much, so the
## brake can still rear him back (with the pen; the touch sticks keep the
## nose, see Brake Keeps Nose in pen_controls.gd). When you let the brake go he swings back to
## the held direction. 0 = steering always wins; 1 = brake always wins.
@export_range(0.0, 1.0, 0.05) var steer_brake_give: float = 0.8
## How fully his body turns with the turn his bank makes (1 = a cleanly
## coordinated turn; lower = he skids and turns slower than the bank says).
@export_range(0.0, 1.5, 0.05) var steer_coordination: float = 1.0

## The steadying tail, for the touch sticks' direct layouts (Wings and
## tail, One stick per wing): how hard his tail keeps his body lined up with
## his path, on top of the air's own pull (Yaw Steadiness). 0 = none (he can
## skid and slew); 1 = as much again; higher = tighter. Turn it down as
## you get better.
@export_range(0.0, 3.0, 0.05) var steadying_tail: float = 1.0
## In the direct stick layouts: how much his tail swings him round with his
## bank (a "coordinated" turn). 0 = not at all - rolling onto his side keeps
## him on his line, so he can thread a gap; turning is up to you (the
## rudder, the pivot, or banking and pulling). 1 = fully: banking turns him
## by itself, as Tilt steering does.
@export_range(0.0, 1.0, 0.05) var direct_turn_with_bank: float = 0.0

@export_group("Ground and start")
## Height of the ground, in feet, where there's no terrain (and everywhere
## when no terrain is hooked up).
@export var ground_height_ft: float = 0.0
## How far the bottom of his foot (pad or claw tips) is below his lowest
## foot joint, in feet. This is where the physics puts the ground contact.
## Raise it if his feet sink into the ground; lower it if they float.
## (0.25 ft = 3 inches.)
@export_range(0.0, 2.0, 0.05) var foot_sole_ft: float = 0.25
## Coming down faster than this (feet per second) counts as a hard landing
## (shown on the readout; later, a stumble or crash).
@export_range(5.0, 150.0, 1.0) var hard_landing_fps: float = 30.0
## Coming down no faster than this (feet per second) is a soft landing.
## Between this and Hard Landing Fps is a rough (but safe) landing.
@export_range(1.0, 60.0, 0.5) var soft_landing_fps: float = 12.0
## His top running speed, in mph. Touching down faster than this is a hard
## landing (he can't run it out); at or below it he lands on his feet and
## runs it out.
@export_range(5.0, 80.0, 1.0) var max_run_mph: float = 30.0
## How quickly he slows down while running it out, in mph per second.
@export_range(1.0, 60.0, 0.5) var run_out_slowing_mph_s: float = 8.0
## How quickly he skids to a stop when he's on the ground faster than his top
## running speed (a skid, not a run).
@export_range(0.0, 5.0, 0.1) var ground_friction: float = 1.5
## On the ground, sliding sideways turns him, in degrees per second at full
## slide.
@export_range(0.0, 360.0, 5.0) var ground_turn_rate: float = 120.0
## Whip turn: running, slide back (braking) and to one side, and he digs his
## claws in on that side and whips round. The claws take over the brake: the
## further to the side, the sharper the turn and the less he slows - fully to
## the side he keeps all his speed and whips round it (a hairpin); straight
## back is a plain stop. His turn rate at full slide back and full side, in
## degrees per second (the further back, the more it's a whip and the less a
## plain turn at Ground Turn Rate).
@export_range(0.0, 1080.0, 10.0) var ground_whip_turn_rate: float = 360.0
## How hard his claws grip in a whip turn: how quickly his running direction
## swings round to his new facing, per second. Higher = he comes out of the
## turn running the new way; lower = he skids on sideways for a moment. (A
## plain run turn uses 6.)
@export_range(1.0, 60.0, 1.0) var ground_whip_grip: float = 15.0
## The whip needs speed to dig in: full at this running speed (mph) and
## above, less below it, so standing still he just turns at Ground Turn Rate.
@export_range(1.0, 30.0, 1.0) var ground_whip_full_mph: float = 10.0
## Running: on the ground the slide runs him (the wings aren't flying him,
## so the slide is free): forward = run, faster the further you slide (full
## slide = Max Run Mph); sideways = turn; back = stop quicker. The tilt turns
## his head to look around. How quickly he speeds up, in mph per second.
@export_range(1.0, 60.0, 0.5) var run_speed_up_mph_s: float = 12.0
## Sliding back on the ground stops him this quickly, in mph per second.
@export_range(1.0, 80.0, 0.5) var run_stop_mph_s: float = 20.0
## Take-off pressure: on the ground, pressing at least this hard springs him
## up into the air. Anything lighter and he stays on his feet, however rough
## the ground. (After landing, the pressure has to drop below this once
## before he can take off again, so landing with it held doesn't bounce him.)
@export_range(0.01, 1.0, 0.01) var takeoff_pressure: float = 0.6
## Take-off: his legs spring him up at this speed (feet per second) while his
## wings take over. Running, he launches forward with his running speed (and
## any turn); standing still, he goes up.
@export_range(0.0, 60.0, 1.0) var takeoff_leap_fps: float = 15.0
## On his feet, gravity holds him down: unless you press to take off, his feet
## follow the ground over every bump, crest, rise and dip - running over a
## ridge doesn't throw him into the air. The only thing that drops him off his
## feet is a real cliff: ground falling away steeper than Steepest Run Slope.
@export_range(30.0, 89.0, 1.0) var steepest_run_slope_deg: float = 60.0
## Over a real cliff (see above), a drop of more than this (feet) and he falls
## limp (ragdoll), and has to be got back up (press, once he's lying still).
## A smaller step down off a ledge he just steps down.
@export_range(0.5, 20.0, 0.25) var ground_snap_ft: float = 4.0
## His body lies along the slope he stands on, the way an animal's does:
## the line from his hind feet up to his hands (he walks on his wing-hands)
## tips him nose-up going uphill and nose-down going downhill, and the ground
## being higher on one side than the other leans him over. The slope is
## measured from the ground under where his hands and feet stand (the four
## settings below), so a bump smaller than his stance doesn't jolt him.
## How much his body tips forward / back with the slope: 1 = fully along it,
## 0 = he stays level (his uphill hands then sink in and his downhill hands
## float).
@export_range(0.0, 1.0, 0.05) var slope_pitch_follow: float = 1.0
## How much his body leans with the slope across him: 1 = fully, 0 = level.
@export_range(0.0, 1.0, 0.05) var slope_lean_follow: float = 1.0
## Where his hands stand, in feet ahead of his body's center (measured
## standing: about 4 ft; running they swing between about 1 and 8).
@export_range(0.5, 20.0, 0.25) var slope_hands_ahead_ft: float = 4.0
## Where his hind feet stand, in feet behind his body's center (measured
## standing: about 1.5 ft).
@export_range(0.0, 20.0, 0.25) var slope_feet_behind_ft: float = 1.5
## How far out to each side his hands stand, in feet (measured standing:
## about 4 ft). The lean is measured across this.
@export_range(0.5, 20.0, 0.25) var slope_stance_half_width_ft: float = 4.0

@export_group("Hitting things (body parts)")
## He doesn't bump into things as one ball: markers ride on his bones - his
## snout and skull (head), each wing's wrist (hand), each wingtip, and each
## foot - and each one can clip the land, a spire, a cliff, an island or an
## arch on its own. What happens depends on which part hit and how hard it
## was moving straight into the surface (feet per second; a glancing scrape
## has little of that even at full speed):
##   - Every hit pushes the part back out and stops some of his motion into
##     the surface (Stop below) - a heavy part (head) stops all of it, a
##     light one (wingtip) only a little: the rest twists his whole body
##     round the hit (Hit Twist) and scrapes speed off along the surface.
##   - The part flinches: a wing is knocked back toward folded (which also
##     changes its lift, so he rolls), the head snaps away (see the rig's
##     Knocks settings).
##   - Into the surface faster than that part's Crash Fps: he crashes and
##     falls limp.
## (Feet touching ground they can stand on is landing, handled by the
## Ground settings; on his feet, nothing touching the ground under him
## counts.)
## Hit the rock as it's DRAWN: each marker is checked against the land's and
## obstacles' collision meshes (the same triangles you see), so if the
## drawn rock doesn't touch him, he isn't hit. (Off: checked against the
## land's height and the obstacles' shapes, as before - close, but the rock
## you see can differ from them by a few feet.)
@export var hit_the_drawn_rock := true
## Put each marker ON his drawn skin: instead of a ball round a bone, it's
## the few points of his mesh at that part that stick out furthest (the tip
## of his snout, his wingtips, his toe tips ...), moved with his bones the
## way his skin is. So the rock only hits him where it touches him as drawn.
## (Off: balls round the bones, the sizes below.)
@export var fit_markers_to_mesh := true
## Put on his skin, each marker is a few points of his drawn mesh with just
## this much thickness (feet): the rock has to touch his drawn skin.
@export_range(0.05, 3.0, 0.05) var skin_hit_radius_ft: float = 0.25
## How big each marker is, in feet (its radius): head, hand, foot, wingtip.
@export_range(0.25, 10.0, 0.25) var head_hit_radius_ft: float = 2.0
@export_range(0.25, 10.0, 0.25) var hand_hit_radius_ft: float = 0.5
@export_range(0.25, 10.0, 0.25) var foot_hit_radius_ft: float = 1.25
@export_range(0.25, 10.0, 0.25) var wingtip_hit_radius_ft: float = 1.0
## How fast straight into a surface each part can hit without crashing
## (feet per second; 30 fps is about 20 mph). The head is the most fragile;
## a wingtip mostly folds out of the way.
@export_range(5.0, 300.0, 1.0) var head_crash_fps: float = 30.0
@export_range(5.0, 300.0, 1.0) var hand_crash_fps: float = 45.0
@export_range(5.0, 300.0, 1.0) var foot_crash_fps: float = 50.0
@export_range(5.0, 300.0, 1.0) var wingtip_crash_fps: float = 70.0
## STOP: how much of his motion into the surface a hit by each part stops
## (1 = all of it, as if his whole body hit; 0.15 = a wingtip only slows
## him a little, and mostly twists him and bends back itself).
@export_range(0.0, 1.0, 0.05) var head_hit_stop: float = 1.0
@export_range(0.0, 1.0, 0.05) var hand_hit_stop: float = 0.35
@export_range(0.0, 1.0, 0.05) var foot_hit_stop: float = 0.6
@export_range(0.0, 1.0, 0.05) var wingtip_hit_stop: float = 0.15
## How hard a hit off his middle twists his whole body (turning speed, in
## radians per second, for each foot of reach times each foot per second
## into the surface). With 0.004, a wingtip 20 ft out hitting at 30 fps
## spins him at about 2.4 radians (140 degrees) per second.
@export_range(0.0, 0.05, 0.0005) var hit_twist: float = 0.004
## How much speed along the surface a hit scrapes off, for each foot per
## second into it (1 = as much as the hit's force; the surface grabs).
@export_range(0.0, 3.0, 0.05) var hit_scrape: float = 0.5

@export_group("Boosts (for the boost speed lines)")
## Two kinds of free speed are tracked, so the speed lines can show them:
##   - DIVE BOOST: airspeed he gained while descending (gravity's gift), less
##     what he's spent since climbing. It fades away over Dive Boost Fade
##     Seconds once he stops adding to it.
##   - WIND BOOST: airspeed the air itself handed him - a gust hitting him
##     head-on, or flying from calm air into a faster wind (the swoop of
##     dynamic soaring). It fades over Wind Boost Fade Seconds.
## Neither changes how he flies; they're measurements of what the physics
## already did.
## How long the dive boost takes to fade away once he stops gaining it
## (seconds, to about a third).
@export_range(0.2, 20.0, 0.1) var dive_boost_fade_seconds: float = 3.0
## Descending or climbing counts once his path through the air points at
## least this far down or up (degrees).
@export_range(0.0, 30.0, 0.5) var dive_boost_from_deg: float = 5.0
## How long the wind boost takes to fade away (seconds, to about a third).
@export_range(0.1, 20.0, 0.1) var wind_boost_fade_seconds: float = 1.5

@export_group("Landing")
## Ground effect: within this height of the ground (feet; about his
## wingspan), his wings get extra lift and less drag, the cushion of air that
## lets birds float the last few feet and flare to a soft landing.
@export_range(0.0, 150.0, 1.0) var ground_effect_height_ft: float = 40.0
## How much extra lift at the ground (0.5 = half again as much), fading out
## to none at Ground Effect Height.
@export_range(0.0, 2.0, 0.05) var ground_effect_lift: float = 0.5
## How much of the wings' lift-making drag disappears at the ground (0.5 =
## half of it), fading out to none at Ground Effect Height.
@export_range(0.0, 1.0, 0.05) var ground_effect_drag: float = 0.5
## How much more his wingbeat lifts at the ground (0.4 = 40% more for the
## same effort), fading out to none at Ground Effect Height. So hovering or
## braking just above the ground or a ledge takes less work (his wings beat
## lazier to hold the same height).
@export_range(0.0, 2.0, 0.05) var ground_effect_beat: float = 0.4
## Letting himself down from a hover (flapping just short of his weight),
## the cushion slows his sinking instead of lifting his beat - otherwise it
## would hold him up off the ground and he could never come down gently.
## This is how much slower he sinks right at the ground (0.5 = half as
## fast), fading out to no change at Ground Effect Height. (Without any
## flapping, dropping, the cushion only works through his wings' lift.)
@export_range(0.0, 0.9, 0.05) var ground_effect_sink_cushion: float = 0.5
## Near the ground the cushion of air also evens out his wingbeat's bounce
## (he drops less between flaps), so a slow letdown touches down at about
## the speed he's sinking rather than at the bottom of a bounce. This is how
## much of the bounce is smoothed away right at the ground (1 = all of it),
## fading to none at Ground Effect Height. (See Beat Bounce.)
@export_range(0.0, 1.0, 0.05) var ground_effect_steadies_beat: float = 0.8
## Beside a wall or cliff face (within Ground Effect Height of it), how much
## of the ground's effect he gets (0.5 = half as much as right above the
## ground).
@export_range(0.0, 1.0, 0.05) var wall_effect: float = 0.5
## Coming down, his legs start reaching forward for the ground below this
## height (feet), fully reached at touchdown.
@export_range(0.0, 100.0, 1.0) var landing_reach_ft: float = 25.0
## The landing flare: gliding (pressure below 0.01) within Landing Flare
## Height of the ground, the direction he holds can't climb above this angle
## (degrees), however far you tilt, so a flare can't balloon him up into a
## stall. (It fades out over the same height again above that.) With pressure
## on (wing effort), tilting back near the ground works as usual, so you can
## climb away instead of landing.
@export_range(0.0, 45.0, 1.0) var landing_flare_deg: float = 10.0
@export_range(0.0, 100.0, 1.0) var landing_flare_height_ft: float = 25.0
## Where he starts (and restarts with Backspace): height in feet above the
## ground under him, and speed in mph.
@export_range(10.0, 3000.0, 10.0) var start_height_ft: float = 1500.0
@export_range(0.0, 200.0, 1.0) var start_speed_mph: float = 50.0

# =============================================================================
# STATE
# =============================================================================

# --- Read by the HUD, the camera and the tests ---------------------------------
var velocity := Vector3.ZERO      # feet per second, world directions
var position_ft := Vector3.ZERO   # the physics point (his body's center), in feet
var attitude := Basis.IDENTITY    # how he's turned, relative to his start
var spin := Vector3.ZERO          # turning speed, radians/s: x = pitch (+ nose up), y = yaw (+ left), z = roll (+ right)
var pitch_deg := 0.0              # nose above (+) or below (-) the horizon
var nose_dir := Vector3.BACK      # the way his nose points, world directions (unit length)
var heading_deg := 0.0            # compass heading, 0 = the way he started, clockwise
var lean_deg := 0.0               # lean to his right (+) or left (-), 180 = upside down
var total_pitch_turn := 0.0       # how far he has pitched in all, degrees (for the tests)
var total_roll_turn := 0.0        # how far he has rolled in all, degrees
var angle_of_attack := 0.0        # degrees, nose above (+) or below (-) his path
var speed_change_mph_s := 0.0     # how fast he's speeding up (+) or slowing (-), mph per second
## How far into his hanging (hover) pose his body is: 0 = flying, 1 = hanging
## from his wingbeats. Eased in and out (see Hover Blend Speed); the forces
## use _hang, which follows his speed at once.
var hang_pose := 0.0
## The wind (wind_field.gd), if any. Set by the scene.
var wind_field = null
## The wind where he is this frame (feet per second; zero on the ground).
var wind_ft := Vector3.ZERO
## His speed and direction through the air (feet per second): his velocity
## over the ground, less the wind. His wings, his airspeed and the touch
## sticks' kept speed all go by this.
var air_velocity: Vector3:
	get:
		return velocity - wind_ft
## Free speed he has right now (mph; see the Boosts settings): from diving,
## and from the wind (gusts and the swoop).
var dive_boost_mph := 0.0
var wind_boost_mph := 0.0
var _wind_before := Vector3.ZERO   # the wind where he was last frame (feet/s)
var _wind_before_ok := false
var _air_speed_start := 0.0        # his airspeed at the start of this frame (feet/s)
## The corkscrew in progress: -1 = spiralling left, 1 = right, 0 = none.
var corkscrew_side := 0
var corkscrew_rolled_deg := 0.0   # how far round the corkscrew he has rolled
var corkscrew_time := 0.0         # seconds since the corkscrew began
## The force on him through his belly ("his weight"s, the G his rider feels
## pressing into the saddle; negative = lifted out of it), this frame.
var belly_g := 0.0
## The whole force he feels (every push on him except gravity), in "his
## weight"s, whichever way it points.
var felt_g := 0.0
## True while the corkscrew's outside-wing stroke still has time to come.
var corkscrew_stroke_due: bool:
	get:
		return corkscrew_side != 0 and _cork_push_left > 0.0 and _cork_into_this_turn() < 180.0
var _cork_stopping := false       # catching the spin, to come out upright
## True while he's catching the corkscrew's spin at the end (his wings come
## back to even then).
var corkscrew_catching: bool:
	get:
		return corkscrew_side != 0 and _cork_stopping
var _kept_pitch_deg := 0.0       # the nose angle to keep while the touch sticks are let go
var _kept_pitch_set := false
var _cork_start_climb := 0.0      # the climb angle he held when it began (radians)
var _cork_push_left := 0.0        # seconds of the outside wing's opening push still to come
var _cork_target_deg := 360.0     # the full turn he'll come out at (360, 720, ... as he keeps going)
var _cork_turn_time := 0.0        # seconds into the current turn
## How high the physics point is above the ground when his lowest foot is
## touching it, in feet. Not a setting: it's measured from his actual pose
## every frame (see _place), because standing crouches lower than running,
## his stride lifts and drops him, and his legs reach down for a landing.
## 7 ft is only a starting guess until the first measurement.
var hips_above_ground_ft := 7.0
var height_above_ground_ft := 0.0 # feet from his feet to the ground (0 = standing on it)
var ground_effect := 0.0           # how much of the ground's (and walls') cushion he has now, 0..1
var wall_distance_ft := INF        # how far the nearest wall or cliff face beside him is (feet; INF = none near)
var on_ground := false
var ground_here_ft := 0.0         # height of the ground right under him, feet
var last_touchdown_fps := 0.0     # how fast he was coming down when he last hit the ground, feet per second
var last_touchdown_mph := 0.0     # how fast he was moving along the ground at that touchdown
var last_landing := ""            # "soft", "rough" or "hard" (see the Ground settings)
var touchdown_age := 99.0         # seconds since that touchdown
## True while he's lying limp (ragdoll) after a fall; press to get up.
var fallen := false
## The terrain (world_terrain.gd), if there is one: the ground's height and
## slope come from it. Set by the scene; left empty, the ground is flat at
## Ground Height.
var terrain = null

# --- Placement -----------------------------------------------------------------
var _base_transform: Transform3D  # his placement before any flying
var _pivot0 := Vector3.ZERO       # his hips at the start, meters
var _fwd_flat := Vector3.FORWARD  # his forward direction, level, at the start
var _ready_to_fly := false

# --- Ground --------------------------------------------------------------------
var _air_time := 0.0              # seconds since he was last on the ground
var _ground_face := 0.0           # which way he faces on the ground (radians from the start direction)
var _ground_tilt := 0.0           # on the ground: the slide, forward (-, run) / back (+, stop), -1..1
var _takeoff_ready := false       # on the ground with pressure released, so pressing can launch him
var _since_launch := 99.0         # seconds since his last take-off leap
var _whip := 0.0                  # how much of a whip turn he's doing (0..1, see Ground Whip Turn Rate)
var _claw := 0.0                  # how hard his claws are dug in on the turning side (0..1): that share of the brake turns him instead

# --- Hanging from his wings (the hover) ------------------------------------------
# How slow he is for his wingbeats (0..1): how much of the climb or sink the
# pressure asks for his beat has to make itself (see _update_hanging).
var _slow_beat := 0.0
# How much he's hanging from his wingbeats this frame (0 = flying on the air,
# 1 = fully hanging): slow AND holding the hover stroke. Used by the forces.
var _hang := 0.0
# How far the slide is pulled back (0..1), and how far BOTH wings are flared
# back by it (a real brake - a pivot flares only one).
var _slide_brake := 0.0
var _brake_asked := 0.0
# How much of the brake pose he's still using (1 = all of it; it eases to 0 as
# he comes to a stop, and goes a little negative - tipping forward - if he's
# drifting backwards). See Brake Settle Speed.
var _brake_settle := 0.0
# The body angle (degrees) he hangs at this frame: between the idle angle
# (slide centered or pen lifted) and the brake angle (slide back); and the most
# nose-down a full forward tilt tips him.
var _hang_base_deg := 0.0
var _hang_lowest_deg := 0.0
# With the touch sticks: the nose angle (degrees) he had when he settled into
# the hover, which he keeps while hanging instead of rearing to the brake
# angle (so the crosshair stays where you were aiming). It follows his nose
# while he's flying and freezes the moment he starts to hang.
var _hang_keep_deg := 0.0
var _hang_heading := 0.0          # which way he faces while hanging, radians about "up"
var _was_hanging := false

# --- Hold steering (see _steer_hold) -----------------------------------------------
# The direction he's holding (or being turned toward), and its "right" (which
# way is level for his wings).
var _hold_d := Vector3.ZERO
var _hold_r := Vector3.ZERO
var _hold_active := false
# Whether the pen was tilted last frame; whether the current (or just
# released) tilt had any forward/back in it; and the held climb angle when it
# began (radians).
var _hold_was_tilting := false
var _tilt_had_pitch := false
var _tilt_start_pitch := 0.0
# The held climb angle (degrees) when he slowed into a hover, so he goes back
# to it when he flies on. (Forgotten if you lift the pen or land.)
var _hold_memory_deg := 0.0
var _hold_memory := false
# The body turn rate (pitch, yaw) his bank calls for in a coordinated turn.
var _turn_ref := Vector3.ZERO

# The hover's bounce: in the self-test his up-and-down speed swings about 70%
# as much as a free fall through each pause in the beat would give (the air
# cushions each drop, and the downstroke builds up gradually). Used to size
# the hover's beat for the climb and sink speeds (see _wingbeat).
const BOUNCE_SWING := 0.7


# =============================================================================
# START
# =============================================================================

## Call once after the rig has measured itself (the same time as PenControls.begin()).
func begin() -> void:
	# (Run after the rig and the pen each frame, so the feet are measured in
	# the pose he's actually showing this frame.)
	process_priority = 10
	_base_transform = rig.global_transform
	var hips := rig.find_bone_prefix("hips")
	_pivot0 = rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(hips).origin if hips >= 0 else rig.global_position
	var f := rig.get_forward_world()
	_fwd_flat = Vector3(f.x, 0.0, f.z).normalized()
	_ready_to_fly = true
	restart()


## Puts him back at the start height and speed, level, facing the start way.
## The wingbeat effort (0 = the lazy flap, 1 = his hardest) that would just
## hold this speed (mph) in level flight with his wings open: his beat's push
## worked out the same way _wingbeat does, set equal to the air's drag at that
## speed. 0 or less means even the lazy flap would speed him up (he can glide
## to hold it); over 1 means he can't hold it level. (The touch sticks'
## accelerator uses this to know how hard to beat to keep a speed.)
func level_effort_for(mph: float) -> float:
	var v := maxf(mph * MPH, 1.0)
	var vg := glide_speed_mph * MPH
	var vt := top_speed_mph * MPH
	var drag_k := (G / glide_ratio) / (vg * vg)
	var cl := (vg / v) * (vg / v)
	var drag := drag_k * v * v * (0.6 + 0.4 * cl * cl)
	var lazy_push := lazy_flap_push * G / glide_ratio
	var cl_top := (vg / vt) * (vg / vt)
	var full_push := drag_k * vt * vt * (0.6 + 0.4 * cl_top * cl_top)
	var below_top := clampf(1.0 - (v / vt) * (v / vt), 0.0, 1.0)
	var per_effort := (full_push - lazy_push) + full_push * acceleration_boost * below_top
	return (drag - lazy_push) / maxf(per_effort, 0.001)


## Starts a corkscrew to the right (side 1) or left (-1), if he's flying.
func start_corkscrew(side: int) -> void:
	if not flying or on_ground or fallen or side == 0 or corkscrew_side != 0:
		return
	corkscrew_side = 1 if side > 0 else -1
	# The climb angle he was holding, to pick back up afterwards.
	var was: Vector3 = _hold_d if _hold_active else velocity.normalized()
	_cork_start_climb = asin(clampf(was.y, -1.0, 1.0))
	corkscrew_rolled_deg = 0.0
	corkscrew_time = 0.0
	_cork_stopping = false
	_cork_push_left = corkscrew_push_seconds
	_cork_target_deg = 360.0
	_cork_turn_time = 0.0


func restart() -> void:
	fall_cause = ""
	dive_boost_mph = 0.0
	wind_boost_mph = 0.0
	_wind_before_ok = false
	if fallen:
		fallen = false
		rig.stop_ragdoll()
	# He starts in the air: not standing on anything, holding no direction yet.
	corkscrew_side = 0
	_kept_pitch_deg = 0.0
	_kept_pitch_set = false
	_hold_memory = false
	_hold_active = false
	on_ground = false
	_air_time = 1.0
	_since_launch = 99.0
	position_ft = _pivot0 / FT
	position_ft.y = _ground_ft(position_ft) + start_height_ft
	attitude = Basis.IDENTITY
	spin = Vector3.ZERO
	total_pitch_turn = 0.0
	total_roll_turn = 0.0
	velocity = _fwd_flat * start_speed_mph * MPH
	hang_pose = 0.0
	_place()


# =============================================================================
# ONE FRAME
# =============================================================================

## This frame's working values, passed from step to step.
class Frame:
	var delta := 0.0
	var right0 := Vector3.ZERO      # his start direction's "right", level
	var body_fwd := Vector3.ZERO
	var body_up := Vector3.ZERO
	var body_right := Vector3.ZERO
	var speed := 0.0
	var wing_air := 0.0             # air flowing along his wings (not through their faces)
	var flat_speed := 0.0           # speed across the ground
	var tuck := 0.0                 # wing shape: 0..1 tucked
	var flare := 0.0                # wing shape: 0..1 flared
	var both_flared := 0.0          # how far BOTH wings are flared (a real brake)
	var lift_shape := 1.0
	var drag_shape := 1.0
	var vg := 0.0                   # gliding speed, feet per second
	var drag_k := 0.0
	var acc := Vector3.ZERO         # every push on him this frame, feet/s/s
	var want_g := 1.0               # upward push he's after, in "his weight"s (self-levelling)
	var lift_up := 0.0              # how much his wings' lift is pushing up, feet/s/s
	var sideslip := 0.0
	var stroke := 0.0               # how much his wings are beating (0..1)
	var air := 0.0                  # how strong the air is on his wings (1 = gliding speed)
	var control := 0.0              # how much his wings can turn him
	var holding := false            # Hold steering is flying him this frame
	var levelling := 0.0            # 1 = pen lifted, he's levelling himself
	var speed_before := 0.0


var _f := Frame.new()


func _process(delta: float) -> void:
	if not _ready_to_fly or rig == null or pen == null:
		return
	pen.flight_active = flying
	if not flying:
		return
	delta = minf(delta, 0.05)  # a long hitch shouldn't fling him
	hit_age += delta
	if fallen:
		_while_fallen()
		return
	var f := _f
	f.delta = delta
	# The wind: through this frame, "velocity" is his speed through the AIR
	# (his speed over the ground, less the wind where he is), since that's
	# what his wings feel; it goes back to over-the-ground in _move, where the
	# wind carries him. (On his feet, the wind doesn't push him. Just off the
	# ground it eases in over half a second, so a takeoff isn't a jolt.)
	wind_ft = Vector3.ZERO
	if wind_field != null and not on_ground:
		wind_ft = wind_field.wind_at(position_ft) * clampf(_air_time / 0.5, 0.0, 1.0)
	velocity -= wind_ft
	_wind_boost(delta)
	_air_speed_start = velocity.length()
	_read_body(f)
	_update_hanging(f)
	_read_wing_shape(f)
	_corkscrew_update(f)
	_air_forces(f)
	_wingbeat(f)
	var cmd := _steering(f)
	var turn := _turning_forces(f, cmd)
	turn = _body_poses(f, cmd, turn)
	_spin_and_turn(f, turn)
	# The force he feels through his belly: every push on him except gravity.
	belly_g = (f.acc + Vector3(0.0, G, 0.0)).dot(f.body_up) / G
	felt_g = (f.acc + Vector3(0.0, G, 0.0)).length() / G
	if not _move(f):
		return   # (he fell off a cliff: he's limp now)
	_ground(f)
	pen.on_ground = on_ground
	# The rig shows him standing / running while he's on his feet.
	rig.ground_amount = 1.0 if on_ground else 0.0
	rig.ground_speed_mph = Vector3(velocity.x, 0.0, velocity.z).length() / MPH if on_ground else 0.0
	speed_change_mph_s = lerpf(speed_change_mph_s, ((velocity - wind_ft).length() - f.speed_before) / delta / MPH, 1.0 - exp(-4.0 * delta))
	_dive_boost(delta)
	_place()


## The wind boost (see the Boosts settings): how much airspeed the change in
## the wind around him gave him since last frame. The air hitting him harder
## from ahead - a gust front, or climbing out of calm air into a faster
## wind - adds to it; the air dropping away behind takes from it.
func _wind_boost(delta: float) -> void:
	var fade := exp(-delta / maxf(wind_boost_fade_seconds, 0.05))
	if on_ground or _air_time < 0.6 or not _wind_before_ok or velocity.length() < 1.0:
		wind_boost_mph *= fade
	else:
		# (The wind changing by "dw" changes his speed through the air by -dw;
		# the part along his way through the air is what speeds him up.)
		var gain := -(wind_ft - _wind_before).dot(velocity.normalized())
		wind_boost_mph = maxf(wind_boost_mph * fade + gain / MPH, 0.0)
	_wind_before = wind_ft
	_wind_before_ok = not on_ground


## The dive boost (see the Boosts settings): airspeed gained this frame
## while descending adds to it; airspeed lost while climbing spends it.
func _dive_boost(delta: float) -> void:
	var fade := exp(-delta / maxf(dive_boost_fade_seconds, 0.05))
	var air := velocity - wind_ft
	var change := air.length() - _air_speed_start
	var slope := sin(deg_to_rad(dive_boost_from_deg))
	var way := air.normalized().y if air.length() > 1.0 else 0.0
	var add := 0.0
	if not on_ground:
		if way < -slope and change > 0.0:
			add = change
		elif way > slope and change < 0.0:
			add = change
	dive_boost_mph = clampf(dive_boost_mph * fade + add / MPH, 0.0, air.length() / MPH)


## Step 1: his body's directions in the world, his angles and speeds.
func _read_body(f: Frame) -> void:
	f.right0 = _fwd_flat.cross(Vector3.UP).normalized()
	f.body_fwd = (attitude * _fwd_flat).normalized()
	f.body_up = (attitude * Vector3.UP).normalized()
	f.body_right = (attitude * f.right0).normalized()
	pitch_deg = rad_to_deg(asin(clampf(f.body_fwd.y, -1.0, 1.0)))
	nose_dir = f.body_fwd
	lean_deg = rad_to_deg(atan2(-f.body_right.y, f.body_up.y))
	if Vector2(f.body_fwd.x, f.body_fwd.z).length() > 0.05:
		heading_deg = fposmod(-rad_to_deg(_fwd_flat.signed_angle_to(Vector3(f.body_fwd.x, 0.0, f.body_fwd.z).normalized(), Vector3.UP)), 360.0)
	f.speed = velocity.length()
	# The air flowing along his wings (front to back and sideways - not
	# through their flat faces). This is what lets his wings lift him the
	# ordinary way. Rising or sinking straight up and down with his body
	# level, it's 0 however fast he goes: then only his wingbeats can hold
	# him up.
	f.wing_air = (velocity - f.body_up * velocity.dot(f.body_up)).length()
	f.flat_speed = Vector2(velocity.x, velocity.z).length()


## Step 2: hanging from his wings (the hover). Works out how slow he is for his
## wingbeats, whether he's hanging (slow AND holding the hover stroke), and
## the body angle he hangs at. The forces never switch: the same wingbeat push
## (see _wingbeat) works at every speed.
func _update_hanging(f: Frame) -> void:
	# How far the slide is pulled back (both wings flared = a brake; a pivot
	# flares only one) - what YOU are asking for.
	var flared_now := clampf(-(rig.wing_left + rig.wing_right) * 0.5, 0.0, 1.0)
	_slide_brake = flared_now if pen.pen_touching else 0.0
	_brake_asked = clampf(-maxf(rig.wing_left, rig.wing_right), 0.0, 1.0) if pen.pen_touching else 0.0
	# Braking eases off over the last of his speed (Brake Settle Speed): his
	# lean back shrinks as he slows, to nothing at a standstill, and if he's
	# drifting backwards he tips a little forward instead, so he comes to rest
	# rather than being pushed back by his own leaning beat.
	var face_flat := Vector3(f.body_fwd.x, 0.0, f.body_fwd.z)
	face_flat = face_flat.normalized() if face_flat.length() > 0.05 else Vector3(velocity.x, 0.0, velocity.z).normalized()
	var fwd_speed := Vector3(velocity.x, 0.0, velocity.z).dot(face_flat)
	_brake_settle = clampf(fwd_speed / (brake_settle_speed_mph * MPH), -0.5, 1.0)
	# How far back he leans when hanging: level (the idle angle) with the slide
	# centered or the pen lifted, back toward the brake angle as you slide back.
	_hang_base_deg = lerpf(idle_hover_angle, hover_angle, _slide_brake * _brake_settle)
	# The touch sticks: the brake never rears his nose, not even as he settles
	# into the hover. He hangs at the nose angle he had when he got there
	# (kept between the most nose-down a hover allows and the brake angle, so
	# a steep nose doesn't hang him at a silly angle), and the left stick
	# tilts him from there. He angles his wingbeat to push straight up at
	# that kept angle (see "Which way the lifting push points" in the
	# wingbeat step), so he hovers in place with his nose still aimed.
	if pen.brake_keeps_nose:
		if hang_pose <= 0.0:
			_hang_keep_deg = clampf(rad_to_deg(asin(clampf(f.body_fwd.y, -1.0, 1.0))), -hover_max_nose_down, hover_angle)
		_hang_base_deg = _hang_keep_deg
	_hang_lowest_deg = minf(maxf(_hang_base_deg - hover_tip_forward_range, -hover_max_nose_down), _hang_base_deg)
	# How slow he is, for his wingbeats (0 = flying fast enough for the air,
	# 1 = slow: below half Hang Speed). Moving slowly across the ground - so
	# rising or sinking straight up or down counts as slow however fast it
	# goes - unless he's flying along his nose with it pointed steeply up or
	# down (a steep climb or dive in flight), upside down, or being pulled
	# round in a loop or flip (then he goes over the top instead).
	var upside_down := f.body_up.y < -0.2
	var pulling := absf(spin.x) > 0.6
	var hang_air := f.flat_speed
	if f.speed > 0.5 and absf(f.body_fwd.y) > 0.7 and absf(velocity.dot(f.body_fwd)) > 0.7 * f.speed:
		hang_air = f.speed
	_slow_beat = clampf(2.0 * (1.0 - hang_air / (hang_speed_mph * MPH)), 0.0, 1.0)
	if upside_down or pulling:
		_slow_beat = 0.0
	# He HANGS from his wings only when he's slow AND holding the hover
	# stroke: the slide back (the brake pose), or the pen lifted (let go, he
	# idles in place). With the pen down and the slide centered his wings are
	# in their normal shape, so even slow he's flying: his beat drives him
	# along his nose and Hold steering holds his angle.
	# (The touch sticks hover him with his wings in the hover stroke too,
	# once he's stopped: see pen.hover_hold.)
	var hover_stroke: float = 1.0 if (not pen.pen_touching or pen.hover_hold) else _slide_brake
	_hang = _slow_beat * hover_stroke
	# (His body eases into and out of the hanging pose; the forces use _hang
	# directly, so they never lag behind his speed.)
	hang_pose = move_toward(hang_pose, _hang, hover_blend_speed * f.delta)
	# Too slow to glide (below Slow Beat Speed) and off the ground, he keeps
	# beating even with pressure under 0.01 or the pen lifted - just short of
	# his weight, or holding, as _wingbeat works out - instead of dropping.
	# (Not while he's dropping on purpose - see pen.hover_drop - or while the
	# glide button is held: see pen.glide_hold.)
	if not on_ground and hang_air < slow_beat_speed_mph * MPH and not pen.hover_drop and not pen.glide_hold:
		rig.flap_pressure = maxf(rig.flap_pressure, rig.flap_start_pressure)


## Step 3: his wing shape, from what the rig is actually showing.
func _read_wing_shape(f: Frame) -> void:
	var w := (rig._wing_l + rig._wing_r) * 0.5   # -1 flared .. 0 open .. 1 tucked
	f.tuck = clampf(w, 0.0, 1.0)
	f.flare = clampf(-w, 0.0, 1.0)
	# How far BOTH wings are flared (the less-flared one): a real brake. A
	# pivot flares only the inner wing, so this stays low and the pivot keeps
	# its forward drive instead of acting like a brake.
	f.both_flared = clampf(-maxf(rig._wing_l, rig._wing_r), 0.0, 1.0)
	f.lift_shape = lerpf(lerpf(1.0, tucked_lift, f.tuck), flared_lift, f.flare)
	f.drag_shape = lerpf(lerpf(1.0, tucked_drag, f.tuck), flared_drag, f.flare)


## Step 4: what the air does - gravity, lift, drag and the wings' parachute -
## plus ground effect and his legs reaching for the ground.
func _air_forces(f: Frame) -> void:
	var speed := f.speed
	var body_up := f.body_up
	f.vg = glide_speed_mph * MPH
	var vg := f.vg
	var lift_k := G / (vg * vg)                     # lift at glide speed, 6 deg = his weight
	f.drag_k = (G / glide_ratio) / (vg * vg)        # drag at glide speed = weight / glide ratio
	f.acc = Vector3(0.0, -G, 0.0)
	# Ground effect: 0 high up, rising to 1 at the ground (see Landing).
	height_above_ground_ft = maxf(position_ft.y - ground_here_ft - hips_above_ground_ft, 0.0)
	var ge := 0.0
	wall_distance_ft = INF
	if ground_effect_height_ft > 0.0 and not on_ground:
		ge = clampf(1.0 - height_above_ground_ft / ground_effect_height_ft, 0.0, 1.0)
		ge *= ge
		# Walls and cliff faces beside him: rock rising above his middle
		# within Ground Effect Height, looked for in 8 directions at two
		# distances. The nearer, the stronger (Wall Effect times the ground's).
		if wall_effect > 0.0 and terrain != null and terrain.has_terrain():
			var ge_reach := ground_effect_height_ft
			for k in 8:
				var a := k * PI / 4.0
				for d: float in [ge_reach * 0.4, ge_reach]:
					var p := position_ft + Vector3(cos(a), 0.0, sin(a)) * d
					var rock: float = terrain.height_ft_quick(p.x, p.z)
					if rock > position_ft.y:
						wall_distance_ft = minf(wall_distance_ft, d)
						break
			if wall_distance_ft < INF:
				var gw := clampf(1.0 - wall_distance_ft / ge_reach, 0.0, 1.0)
				ge = maxf(ge, gw * gw * wall_effect + 0.25 * wall_effect)
	ground_effect = ge
	# Coming down near the ground, his legs reach for it.
	var reach := 0.0
	if landing_reach_ft > 0.0 and not on_ground and velocity.y < 0.0:
		reach = clampf(1.0 - height_above_ground_ft / landing_reach_ft, 0.0, 1.0)
	rig.landing_reach = reach
	f.want_g = 1.0
	f.lift_up = 0.0
	angle_of_attack = 0.0
	f.sideslip = 0.0
	if speed <= 0.5:
		return
	var vdir := velocity / speed
	angle_of_attack = rad_to_deg(atan2(-velocity.dot(body_up), velocity.dot(f.body_fwd)))
	f.sideslip = atan2(velocity.dot(f.body_right), velocity.dot(f.body_fwd))
	# Self-levelling: the wing angle that would hold him level at this speed
	# and lean, added to his body's angle (never more than the gliding angle,
	# so when he's too slow he glides down instead). It only helps while he's
	# the right way up.
	var lean_cos := cos(deg_to_rad(lean_deg))
	var trim_deg := 0.0
	if lean_cos > 0.0:
		var lc := maxf(lean_cos, 0.3)
		# (Folded wings lift less, so they need more angle for the same lift.)
		# While he's flapping with the pen's tilt centered, he also works his
		# way back to level flight: sinking, his wings take a bigger bite to
		# pull him up; rising, a smaller one. (Gliding, he just glides down as
		# the air allows.)
		var beating: float = rig._stroke * (1.0 - f.tuck * f.tuck) * (1.0 - absf(pen.pitch_work))
		f.want_g = clampf(1.0 - velocity.y * level_flight_hold * beating / G, 0.3, 2.5)
		var trim_cl := minf(f.want_g * ((vg / speed) * (vg / speed)) / (lc * maxf(f.lift_shape, 0.05)), (1.0 + 1.5 * beating) / lc)
		trim_deg = minf(trim_cl * 6.0, stall_angle * 0.9) * self_levelling * (1.0 - hang_pose) * clampf(lean_cos * 2.0, 0.0, 1.0)
	var cl := _lift_coefficient(angle_of_attack + trim_deg)
	var lift_dir := body_up - vdir * body_up.dot(vdir)
	if lift_dir.length() > 0.001:
		lift_dir = lift_dir.normalized()
		# Past the stall the wing stops working like a wing and starts working
		# like a flat board: the air just shoves it along its own face
		# direction (straight out of his back or belly), not sideways across
		# his path. So the lift turns toward his body's "up" as the air comes
		# at the wings more squarely. (Without this, rising or sinking straight
		# up and down, a little drift got pushed into a bigger drift.)
		var plate := _plate_amount(velocity, body_up)
		if plate > 0.0:
			lift_dir = lift_dir.lerp(body_up, plate).normalized()
		var lift_acc := lift_dir * lift_k * speed * speed * cl * f.lift_shape * (1.0 + ground_effect_lift * ge)
		if corkscrew_side != 0:
			# Corkscrewing, tucked: his body is a dart. He angles his nose
			# toward the turn (and up, by Corkscrew Arch Up) whichever way up he
			# is, and the air pushes him that way, square to his path, as hard
			# as his tucked body can before it stalls (times Corkscrew Arch).
			# (cl becomes the angle that push takes, for the drag below.)
			var air_k := lift_k * speed * speed * maxf(f.lift_shape, 0.05)
			var aim := _cork_into_turn(vdir) * (1.0 - corkscrew_arch_up) + Vector3.UP * corkscrew_arch_up
			aim -= vdir * aim.dot(vdir)
			var push := _lift_coefficient(stall_angle) * air_k * corkscrew_arch
			lift_acc = Vector3.ZERO
			if aim.length() > 0.001:
				lift_acc = aim.normalized() * push
			cl = push / air_k
			# The stroke of his outside wing: through his belly and forward.
			# He times it for when his belly faces into the turn (he's banked
			# that way), in the first half of the spin; it lasts Corkscrew
			# Push Seconds in all.
			if stroking_now(vdir, body_up):
				_cork_push_left -= f.delta
				f.acc += (body_up * corkscrew_push_g + f.body_fwd * corkscrew_push_thrust_g) * G
		f.acc += lift_acc
		f.lift_up = lift_acc.y
	var drag := f.drag_k * speed * speed * f.drag_shape * (0.6 + 0.4 * cl * cl * (1.0 - ground_effect_drag * ge))
	f.acc -= vdir * drag
	# Parachute: air striking the flat faces of his spread wings (falling or
	# rising through it, or braking with his wings flared well across his
	# path). Past the stall angle the wings stop slicing through the air and
	# start pushing it, building to the full parachute when the air hits them
	# square on (see Spread Wing Fall Speed).
	f.acc += _chute(velocity, body_up, f.lift_shape)


## Step 5: his wingbeat - forward thrust, the braking beat, and the lift his
## beat makes when he's too slow for the air to hold him up (the hover).
func _wingbeat(f: Frame) -> void:
	# A partly folded wing still beats well (fast flyers flap with their wings
	# half folded); the push only falls away as he nears a full tuck.
	f.stroke = rig._stroke * (1.0 - f.tuck * f.tuck)
	var stroke := f.stroke
	# The beat's push comes in its downstroke: "pulse" is the push right now
	# compared with its average over a whole beat (2 to 3 times the average as
	# the wings sweep down, nothing as they come back up). Beat Bounce blends
	# it toward a steady push.
	var pulse: float = lerpf(1.0, rig.beat_pulse(), beat_bounce * (1.0 - ground_effect_steadies_beat * ground_effect))
	var carry_share := 0.0   # how much of his weight the beat is holding up (0..1)
	if stroke > 0.001:
		var vg := f.vg
		# (How hard each beat pushes: the pressure, as the rig beats it - or,
		# when the touch sticks set his beat rate separately to match his
		# speed, the pressure they ask for; see pen.beat_rate_pressure.)
		var effort := _effort(pen.pen_pressure if pen.beat_rate_pressure >= 0.0 else rig.flap_pressure)
		# Forward flight: thrust along his body.
		var lazy_push := lazy_flap_push * G / glide_ratio
		var vt := top_speed_mph * MPH
		# Enough push to hold top speed in level flight (where his wings need
		# far less angle than when gliding, so they make less drag).
		var cl_top := (vg / vt) * (vg / vt)
		var full_push := f.drag_k * vt * vt * (0.6 + 0.4 * cl_top * cl_top)
		var push := lerpf(lazy_push, full_push, effort)
		# Acceleration Boost: extra push, fading as he nears top speed.
		if acceleration_boost > 0.0:
			var below_top := clampf(1.0 - (f.speed / vt) * (f.speed / vt), 0.0, 1.0)
			push += full_push * acceleration_boost * effort * below_top
		# Both wings flared back (braking), the beat stops driving him forward.
		# Hanging from his wings (slow), the beat lifts him instead (below).
		f.acc += f.body_fwd * push * stroke * pulse * (1.0 - _brake_asked) * (1.0 - _hang)
		# Braking: the flared beat pushes against the way he's moving. As he
		# slows it eases off (Brake Settle Speed), so his speed comes down
		# smoothly to 0; it never pushes him backwards.
		var flat_v := Vector3(velocity.x, 0.0, velocity.z)
		if flat_v.length() > 0.1:
			var brake_push := maxf(push, lazy_push * 2.0) * braking_beat * _brake_asked * stroke * pulse * clampf(_brake_settle, 0.0, 1.0)
			f.acc -= flat_v.normalized() * brake_push
		# Lifting: below gliding speed his wings can't hold him up from the
		# airflow alone, but beating makes its own lift (that's what lets him
		# hover at all). The slower he goes, the more of his weight the beat
		# carries, so he can fly slowly - after a hairpin, braking, hanging in
		# a hover - without stalling. Gliding (no beat) gets none of this.
		var slow := clampf(1.0 - (f.wing_air / vg) * (f.wing_air / vg), 0.0, 1.0)
		var hold_g := lerpf(f.want_g, 1.0, slow)
		var missing := maxf(hold_g * G - f.lift_up, 0.0)
		var carry := minf(missing, G * slow * slow_flight_support)
		carry_share = carry / G
		# When slow, the pressure sets how hard each downstroke pulls beyond
		# holding him up, worked out from the air he'd push against at the
		# speed it should settle at:
		#   - touching with less than 0.01: just short of his weight, so he
		#     sinks, settling at Hover Sink Speed;
		#   - 0.01 (or the pen lifted): exactly his weight - he holds height;
		#   - more: his weight plus the air's resistance at the climb speed
		#     for that pressure, so he rises, settling at that speed.
		# (Bouncing, he's never moving at a steady speed: between flaps he
		# drops and with each flap he's yanked up, and the air resists the fast
		# parts far more than the slow ones. So the air is reckoned over a
		# whole bounce - see BOUNCE_SWING.)
		# (Near the ground the bounce is smaller - see Ground Effect Steadies
		# Beat.)
		var swing: float = BOUNCE_SWING * 0.5 * G * (1.0 - rig._beat_down_share) * rig._beat_seconds * beat_bounce * (1.0 - ground_effect_steadies_beat * ground_effect)
		var extra := 0.0
		var sinking: bool = pen.pen_touching and pen.pen_pressure < rig.flap_start_pressure
		if sinking:
			# (The touch sticks can ask for a different sinking speed: see
			# pen.hover_sink_fps.)
			var sink_fps: float = pen.hover_sink_fps if pen.hover_sink_fps >= 0.0 else hover_sink_speed_fps
			sink_fps *= 1.0 - ground_effect_sink_cushion * ground_effect
			extra = _vertical_air(-sink_fps, swing, f.body_up, f.body_fwd, f.drag_k, f.drag_shape, f.lift_shape)
		elif effort > 0.0:
			var climb := pow(effort, hover_climb_curve) * hover_climb_speed_fps
			extra = _vertical_air(climb, swing, f.body_up, f.body_fwd, f.drag_k, f.drag_shape, f.lift_shape)
		# (Near the ground or a wall, the same beat lifts more: see Ground
		# Effect Beat.)
		# (Letting himself down, the cushion slows the sink instead - see
		# Ground Effect Sink Cushion.)
		var beat_boost: float = 1.0 if sinking else 1.0 + ground_effect_beat * ground_effect
		var up_push := maxf(carry + extra * _slow_beat, 0.0) * beat_boost
		# Which way the lifting push points:
		#   - the hover stroke (hanging): the way his wings point, his body's
		#     "up" - straight up when he's level, up-and-back leaning back
		#     (braking), up-and-forward tipped forward (moving off);
		#   - his normal stroke (flying): he angles each stroke to lift
		#     straight up, and his nose does the driving (the thrust above).
		# It's sized so its upward part is what's needed; tipped over past 30
		# degrees from upright it fades, and upside down it's gone.
		#   - with the touch sticks, hanging at the nose angle he kept (see
		#     _hang_keep_deg), he angles his stroke to push straight up at that
		#     angle, so he stays in place with his nose (and your aim) up or
		#     down; tilting from there with the left stick tilts the push.
		var upright := clampf(f.body_up.y * 2.0, 0.0, 1.0)
		var stroke_up := f.body_up
		if pen.brake_keeps_nose and _hang_keep_deg != 0.0:
			# Turn his "up" back by the kept angle, around his right side. (The
			# sign makes the turn lower his nose, whichever way "right" points.)
			var nose_up_sign := signf(f.body_right.cross(f.body_fwd).dot(f.body_up))
			stroke_up = f.body_up.rotated(f.body_right, -nose_up_sign * deg_to_rad(_hang_keep_deg))
		var fly_way := Vector3.UP
		if turn_beat > 0.0 and f.body_up.y > 0.05:
			# (Flying banked: his stroke pushes the way his back faces, so
			# its sideways part swings him round the turn - see Turn Beat.)
			var side := Vector3(f.body_up.x, 0.0, f.body_up.z) / f.body_up.y * turn_beat
			if side.length() > turn_beat_most:
				side = side.normalized() * turn_beat_most
			fly_way += side
		var lift_way := fly_way.lerp(stroke_up / maxf(stroke_up.y, 0.5), _hang)
		f.acc += lift_way * up_push * upright * stroke * pulse
	# (Tells the rig how much his wings are carrying, so it beats faster when
	# the beat is doing the lifting - see the rig's Loaded Beat Rate.)
	rig.beat_load = carry_share * stroke


## Step 6: steering. Works out how hard his wings should pitch (x) and roll
## (y): from Hold steering while it's flying him, otherwise straight from the
## pen's tilt (hanging in a hover, or the pen lifted).
func _steering(f: Frame) -> Vector2:
	f.air = minf((f.speed / f.vg) * (f.speed / f.vg), max_speed_effect)
	# Control: the air, plus what his wingbeats give him when he's slow.
	f.control = maxf(f.air + f.stroke * flapping_control, least_control)
	var cmd := Vector2(pen.pitch_work, pen.roll_work)   # -1..1: nose down/up, left/right
	# Hold steering flies him while the pen is down and he's flying (not on
	# his feet, not hanging in a hover). (Uses how much he's hanging right now,
	# not the eased body pose, so steering lets go the moment he's slow enough
	# to hang.)
	f.holding = pen.pen_touching and _hang < 0.5 and not on_ground and corkscrew_side == 0 and not pen.direct_steer
	# The moment the controls are let go, the nose angle to keep (touch
	# sticks: see pen.keep_pitch_when_lifted): where his nose is, if you were
	# last moving it up or down; otherwise the climb angle Hold steering was
	# holding (so letting go after a turn or a corkscrew keeps the climb you
	# had, rather than wherever his nose had swung to).
	if pen.pen_touching:
		_kept_pitch_set = false
	elif not _kept_pitch_set:
		_kept_pitch_set = true
		_kept_pitch_deg = pitch_deg if (_tilt_had_pitch or not _hold_active) else rad_to_deg(asin(clampf(_hold_d.y, -1.0, 1.0)))
		_kept_pitch_deg = clampf(_kept_pitch_deg, -max_nose_deg, max_nose_deg)
	if corkscrew_side != 0:
		# The corkscrew flies his wings (see _turning_forces). Afterwards,
		# Hold steering picks up his old climb angle (see _corkscrew_update).
		pen.steering_now = false
		_turn_ref = Vector3.ZERO
		return Vector2.ZERO
	if not f.holding:
		if _hold_active and pen.pen_touching and not on_ground and _hang >= 0.5:
			# (Slowed into a hover: remember the angle he was holding.)
			_hold_memory_deg = rad_to_deg(asin(clampf(_hold_d.y, -1.0, 1.0)))
			_hold_memory = true
		if not pen.pen_touching or on_ground:
			_hold_memory = false
		_hold_active = false
	pen.steering_now = f.holding
	# The turn his bank asks for. Banked, his tilted lift swings his path
	# round at (gravity x tan(bank) / speed); a coordinated body turns with
	# it. While steering, the air's steadying works relative to that turn
	# instead of fighting it.
	_turn_ref = Vector3.ZERO
	# (The direct stick layouts only if Direct Turn With Bank is above 0: by
	# default banking there does NOT turn him by itself, so he can roll onto
	# his side to thread a gap without swinging off his line. Turning is the
	# rudder, the pivot, or banking and pulling.)
	var bank_turns: float = pen.direct_turn_share if pen.direct_turn_share >= 0.0 else direct_turn_with_bank
	var coord := steer_coordination if f.holding else (bank_turns * steer_coordination if pen.direct_steer and not on_ground and _hang < 0.5 else 0.0)
	# (Direct steering: with his nose near straight up or down, "lean"
	# against the horizon stops meaning anything, and turning him by it
	# spun him round onto his back. It fades out over the last 20 degrees
	# before Max Nose Deg.)
	if pen.direct_steer and not f.holding:
		coord *= clampf((max_nose_deg - absf(pitch_deg)) / 20.0, 0.0, 1.0)
	if coord > 0.0 and absf(lean_deg) < 80.0:
		var omega := clampf(G * tan(deg_to_rad(lean_deg)) / maxf(f.speed, 15.0), -2.0, 2.0) * coord
		var spin_world := Vector3.UP * -omega
		_turn_ref = Vector3(spin_world.dot(f.body_right), spin_world.dot(f.body_up), 0.0)
		if not f.holding:
			# (Direct steering: the whole turn about straight up, its part
			# along his body included. Leaving that part out, with his nose
			# up in a banked turn, the air held his roll still while the
			# rest of the turn swung him - which tipped him further over
			# with nothing asking for it, and stopped him rolling back
			# level when you let go.)
			_turn_ref.z = spin_world.dot(f.body_fwd)
	if f.holding:
		var fold_cmd := clampf(rig._wing_r, 0.0, 1.0) - clampf(rig._wing_l, 0.0, 1.0)
		cmd = _steer_hold(f.body_right, f.body_fwd, fold_cmd, f.both_flared, f.delta, f.speed)
		pen.steer_pitch_work = cmd.x
		pen.steer_lean_work = cmd.y
	return cmd


## Step 7: the turning forces on him from his wings and the air.
func _turning_forces(f: Frame, cmd: Vector2) -> Vector3:
	var air := f.air
	var control := f.control
	var flare := f.flare
	var pitch_cmd := cmd.x
	var roll_cmd := cmd.y
	# One wing folded more than the other: + = the right wing is more folded.
	var fold_cmd := clampf(rig._wing_r, 0.0, 1.0) - clampf(rig._wing_l, 0.0, 1.0)
	var flare_diff := clampf(-rig._wing_r, 0.0, 1.0) - clampf(-rig._wing_l, 0.0, 1.0)
	var turn := Vector3.ZERO
	# Pitch: the wings, the nose swinging toward his path, and air damping.
	turn.x = pitch_power * pitch_cmd * control
	# Flaring both wings (the brake pose) swings his body nose-up, and he
	# stops pointing his nose along his path so he can brake with it. (It
	# eases off as he reaches his brake angle, so he settles instead of
	# flipping over backwards; and the brake angle itself eases down as he
	# comes to a stop - see Brake Settle Speed.)
	var brake_deg := hover_angle * clampf(_brake_settle, 0.0, 1.0)
	var nose_follows_brake := 0.0 if pen.brake_keeps_nose else 1.0
	turn.x += flare_nose_up * flare * control * clampf((brake_deg - pitch_deg) / maxf(hover_angle, 1.0), -1.0, 1.0) * nose_follows_brake
	# A weathervane: strongest when his nose is across the airflow, and if
	# he's sliding backwards tail-first he flips over rather than balancing.
	# (Pen lifted and levelling himself: the air's pull is eased off - see
	# Level Reset Air Pull.)
	f.levelling = 1.0 if (not pen.pen_touching and level_reset_strength > 0.0 and hang_pose < 0.5 and not on_ground) else 0.0
	turn.x -= pitch_steadiness * (1.0 - 0.8 * flare) * sin(deg_to_rad(angle_of_attack)) * air * (1.0 - hang_pose) * lerpf(1.0, level_reset_air_pull, f.levelling)
	# Sliding backwards (tail first), his tail and wings catch the air and
	# topple him nose-first, even when he's perfectly vertical (where the
	# weathervane above can balance out to nothing).
	var backwards := clampf(-velocity.dot(f.body_fwd) / f.vg, 0.0, 1.0)
	turn.x -= tail_slide_topple * backwards * (1.0 - hang_pose)
	# Roll: the twisting wings, a folded wing, and a slight return to level.
	turn.z = (roll_power * roll_cmd + fold_roll_power * fold_cmd) * control
	turn.z -= roll_steadiness * sin(deg_to_rad(lean_deg)) * air * (1.0 - hang_pose)
	if corkscrew_side != 0:
		# Corkscrewing: his wings hold the spin at one turn per Corkscrew
		# Seconds, then catch it so he comes out the right way up. (The air
		# slows any spin - see _spin_and_turn - so they also make up for that.)
		var damp := spin_damping * (1.0 + sqrt(air))
		var want := 0.0 if _cork_stopping else TAU / corkscrew_seconds * float(corkscrew_side)
		turn.z = want * damp + (want - spin.z) * corkscrew_roll_grip
	# Yaw: the nose swinging toward his path (sideways), and a flared wing.
	# (A flared pivot wing also loosens the weathervane, so he can swing round.)
	turn.y = -yaw_steadiness * (1.0 - 0.7 * absf(flare_diff)) * sin(f.sideslip) * air * (1.0 - hang_pose) - flare_spin_power * flare_diff * control
	# The tail as a rudder (touch sticks): + tail_yaw swings him right.
	# Normally it swings him around his own body. During a barrel roll it
	# swings him around the world's up instead (split into the part his body
	# can yaw and the part it must pitch, for how he's turned right then), so
	# the turn keeps going the same way all the way round the roll.
	var tail_turn := Vector3.ZERO
	if pen.tail_turns_level:
		var spin_world: Vector3 = Vector3.UP * (-tail_rudder_power * roll_tail_turn * pen.tail_yaw * control)
		tail_turn = Vector3(spin_world.dot(f.body_right), spin_world.dot(f.body_up), 0.0)
	else:
		tail_turn.y = -tail_rudder_power * pen.tail_yaw * control
	turn += tail_turn
	# The steadying tail (the touch sticks' direct layouts): his tail keeps
	# his body lined up with where he's going, so he doesn't skid or slew
	# round - your thumbs still do all the turning (see Steadying Tail).
	if pen.direct_steer and steadying_tail > 0.0:
		turn.y -= steadying_tail * yaw_steadiness * sin(f.sideslip) * air * (1.0 - hang_pose)
	# Pen lifted off the screen (hovering the pen): his wings go neutral and he
	# levels himself - upright, nose to the horizon - like a bird recovering
	# when the controls are let go. Touch the pen again to take over.
	# (The touch sticks keep his nose angle instead - see
	# pen.keep_pitch_when_lifted: he only levels his wings.)
	if f.levelling > 0.0:
		var face := _fwd_flat.signed_angle_to(Vector3(f.body_fwd.x, 0.0, f.body_fwd.z).normalized(), Vector3.UP) if Vector2(f.body_fwd.x, f.body_fwd.z).length() > 0.05 else 0.0
		var level := Basis(Vector3.UP, face)
		if pen.keep_pitch_when_lifted:
			# Wings level, nose kept at the angle it had when the sticks were
			# let go (see _steering): tip the level pose up or down by it,
			# about his level right-hand side.
			var r := (level * _fwd_flat).cross(Vector3.UP).normalized()
			level = Basis(r, deg_to_rad(_kept_pitch_deg)) * level
		turn += _turn_toward(level, f.body_right, f.body_up, f.body_fwd) * level_reset_strength * maxf(control, 0.5)
	# Slow and flapping: the beat holds him upright and nose-level (see Slow
	# Flight Upright). It only steadies what you aren't steering (tilting
	# forward or back switches off the nose-level part, tilting sideways the
	# upright part), and only while he's the right way up, so slow loops and
	# rolls still go all the way round. (Not in Hold steering: there,
	# centered means hold the angle he's at.)
	var slow_beat := f.stroke * (1.0 - minf(air, 1.0)) * maxf(cos(deg_to_rad(lean_deg)), 0.0) * (0.0 if f.holding or corkscrew_side != 0 else 1.0)
	turn.z -= slow_flight_upright * sin(deg_to_rad(lean_deg)) * slow_beat * (1.0 - absf(roll_cmd))
	turn.x -= slow_flight_upright * sin(deg_to_rad(pitch_deg)) * slow_beat * (1.0 - absf(pitch_cmd)) * (0.0 if pen.keep_pitch_when_lifted else 1.0)
	# The air's turning forces fade out as he settles into a hover, and on his
	# feet.
	if corkscrew_side != 0 and f.speed > 1.0:
		# Corkscrewing, his nose leads along his path (a dart points where it
		# flies), so he comes out facing the way he's going instead of
		# skidding back toward where his nose had lagged. The swing toward
		# his path replaces the air's own nose swinging; the tail (above) still
		# adds its turn.
		var vdir := velocity / f.speed
		var swing := f.body_fwd.cross(vdir) * corkscrew_nose_lead
		var damp := spin_damping * (1.0 + sqrt(air))
		var want := Vector2(swing.dot(f.body_right), swing.dot(f.body_up))
		turn.x = want.x * damp + (want.x - spin.x) * corkscrew_roll_grip + tail_turn.x
		turn.y = want.y * damp + (want.y - spin.y) * corkscrew_roll_grip + tail_turn.y
	# Nose steeply up or down (near Max Nose Deg), "lean" stops meaning much -
	# a little twist about his nose barely tips his wings - so nothing was
	# holding his wings level and he slowly rolled onto his side. While
	# you're not asking for a bank (no sideways tilt), keep his wings level
	# directly: turn him about his nose until his right-hand side is level.
	if corkscrew_side == 0 and not on_ground and f.holding and absf(pen.raw_tilt_work().y) < 0.05:
		var steep := clampf((absf(pitch_deg) - steep_level_from_deg) / maxf(max_nose_deg - steep_level_from_deg, 1.0), 0.0, 1.0)
		if steep > 0.0:
			turn.z += (steep_level_strength * f.body_right.y - steep_level_damping * spin.z) * steep
	if corkscrew_side == 0 and not on_ground:
		turn = _attitude_walls(f, turn)
	var grounded := 1.0 if on_ground else 0.0
	return turn * (1.0 - hang_pose) * (1.0 - grounded)


## Step 8: the two poses his body holds itself in, instead of the air:
## standing on his feet, and hanging from his wings in a hover.
func _body_poses(f: Frame, cmd: Vector2, turn: Vector3) -> Vector3:
	if not on_ground:
		_whip = 0.0
		_claw = 0.0
	if on_ground:
		# On his feet: sliding sideways turns him (right = clockwise), and the
		# slide forward / back runs and stops him (see _ground). His body lies
		# along the slope under him (see _stand_on_slope).
		# Sliding back as well (braking) while running digs his claws in on
		# that side and whips him round, much faster (see Ground Whip Turn
		# Rate) - more the further back, and the faster he's running.
		var slide_turn: float = pen.slide_turn_amount()
		var dig_speed := clampf(f.flat_speed / (ground_whip_full_mph * MPH), 0.0, 1.0)
		_whip = maxf(-pen.slide_run_amount(), 0.0) * dig_speed
		# How hard the claws are dug in on the turning side: the further to
		# the side, the more of the brake goes into turning him instead of
		# stopping him (fully to the side, none of it stops him - a hairpin).
		_claw = absf(slide_turn) * dig_speed if _whip > 0.0 else 0.0
		var face_rate := deg_to_rad(lerpf(ground_turn_rate, ground_whip_turn_rate, _whip)) * slide_turn
		_ground_face -= face_rate * f.delta
		# (In a whip, his body is carried round with his feet - the spin
		# damping works relative to their turn rate, the way it does in a
		# banked turn - so even a fast whip doesn't leave his body lagging
		# behind the way he's facing. Only in a whip, scaled by how much of a
		# whip it is: a plain run turn (no brake) keeps its own softer
		# follow, exactly as it was before the whip was added.)
		_turn_ref = Vector3(0.0, -face_rate * _whip, 0.0)
		_hang_heading = _ground_face
		_ground_tilt = -pen.slide_run_amount()
		var stand := _stand_on_slope(f)
		turn += _turn_toward(stand, f.body_right, f.body_up, f.body_fwd) * hover_steadiness
	elif hang_pose > 0.0:
		# Hanging: he hangs from his beating wings at his hanging angle. The
		# pen tilts him within that (back = more nose-up; forward tips him
		# toward his most nose-down, however level he already is, so a level
		# idle hover doesn't pitch him into a steep dive; sideways = a lean),
		# and leaning turns him on the spot.
		if not _was_hanging:
			_hang_heading = _fwd_flat.signed_angle_to(Vector3(f.body_fwd.x, 0.0, f.body_fwd.z).normalized(), Vector3.UP) if Vector2(f.body_fwd.x, f.body_fwd.z).length() > 0.05 else _hang_heading
		var want_deg := _hang_base_deg + cmd.x * hover_tilt_range
		if cmd.x < 0.0:
			want_deg = lerpf(_hang_base_deg, _hang_lowest_deg, -cmd.x)
		var want_pitch := deg_to_rad(clampf(want_deg, -60.0, 85.0))
		var want_lean := deg_to_rad(cmd.y * hover_tilt_range)
		_hang_heading -= deg_to_rad(hover_turn_rate) * (rad_to_deg(want_lean) / 45.0) * hang_pose * f.delta
		# The tail (touch sticks' right stick sideways) turns him on the spot
		# too, without leaning him (see Hover Yaw Rate).
		_hang_heading -= deg_to_rad(hover_yaw_rate) * pen.tail_yaw * hang_pose * f.delta
		var target := Basis(Vector3.UP, _hang_heading) * Basis(_fwd_flat, want_lean) * Basis(f.right0, want_pitch)
		turn += _turn_toward(target, f.body_right, f.body_up, f.body_fwd) * hover_steadiness * hang_pose
	_was_hanging = hang_pose > 0.0
	return turn


## How he stands on the ground under him: facing his ground heading, his body
## tipped and leaned along the slope beneath his hands and feet (see Slope
## Pitch Follow and the settings after it).
func _stand_on_slope(f: Frame) -> Basis:
	var face := Basis(Vector3.UP, _ground_face)
	var ahead := face * _fwd_flat
	var side := face * f.right0
	# The ground under his hands and under his hind feet, and on each side.
	var reach := slope_hands_ahead_ft + slope_feet_behind_ft
	var under_hands := _ground_ft(position_ft + ahead * slope_hands_ahead_ft)
	var under_feet := _ground_ft(position_ft - ahead * slope_feet_behind_ft)
	var right_side := _ground_ft(position_ft + side * slope_stance_half_width_ft)
	var left_side := _ground_ft(position_ft - side * slope_stance_half_width_ft)
	# How steep the ground is along him (rise per foot, + = uphill ahead) and
	# across him (+ = the right side higher), each scaled by its follow
	# setting (as an angle: half the follow = half the slope angle).
	var along := tan(atan((under_hands - under_feet) / reach) * slope_pitch_follow)
	var across := tan(atan((right_side - left_side) / (slope_stance_half_width_ft * 2.0)) * slope_lean_follow)
	# The ground's surface those slopes make: its "up" (straight out of the
	# ground), his forward along it (still facing his heading, tipped up or
	# down by the slope ahead), and his right along it. (Built from the
	# surface itself rather than as a tip then a lean, so on ground sloping
	# both ways at once he still lies flat on it.)
	var up := (Vector3.UP - ahead * along - side * across).normalized()
	var fwd := (ahead + Vector3.UP * along).normalized()
	var right := fwd.cross(up).normalized()
	# The turn that carries his standing-straight directions (right, up,
	# forward) onto those.
	var from := Basis(f.right0, Vector3.UP, _fwd_flat)
	return Basis(right, up, fwd) * from.inverse()


## Step 9: the air (and his own body) slows any spinning; then he turns.
func _spin_and_turn(f: Frame, turn: Vector3) -> void:
	var grounded := 1.0 if on_ground else 0.0
	var damp := spin_damping * (1.0 + sqrt(f.air)) + 3.0 * maxf(hang_pose, grounded)
	turn -= (spin - _turn_ref) * damp
	# (Levelling with the pen lifted: extra steadying on the nose's up-down
	# swing only, so he doesn't swing past level; rolling upright isn't slowed.)
	turn.x -= spin.x * level_reset_damping * f.levelling
	spin += turn * f.delta
	# Snappy steering (Tilt steering): his roll and pitch go to the speeds
	# the stick asks for almost at once - within Rate Response S - rather
	# than building up through his wings. (On top of the turn his bank is
	# already making, so a held bank still turns. Not in a corkscrew, on
	# the ground, or hanging in a hover.)
	if pen.direct_steer and pen.rate_steer and corkscrew_side == 0 and not on_ground and _hang < 0.5:
		var k := 1.0 - exp(-f.delta / maxf(rate_response_s, 0.005))
		spin.x = lerpf(spin.x, pen.pitch_rate_target + _turn_ref.x, k)
		spin.z = lerpf(spin.z, pen.roll_rate_target + _turn_ref.z, k)
		# (His yaw too, so the whole turn his bank makes is about straight
		# up - with only its roll and pitch parts snapped and the yaw part
		# lagging, the mismatch tipped him further over by itself while he
		# pulled. Plus the tail's own yaw, from the right stick.)
		spin.y = lerpf(spin.y, _turn_ref.y + pen.yaw_rate_target, k)
	# Turn his body by the spin, about his own axes.
	attitude = (Basis(f.body_right, spin.x * f.delta) * Basis(f.body_fwd, spin.z * f.delta) * Basis(f.body_up, spin.y * f.delta) * attitude).orthonormalized()
	total_pitch_turn += rad_to_deg(spin.x * f.delta)
	total_roll_turn += rad_to_deg(spin.z * f.delta)


## Step 10: moves him by every push on him, then finds the ground under him.
## Returns false if he ran off a real cliff (he's limp now).
func _move(f: Frame) -> bool:
	var delta := f.delta
	f.speed_before = velocity.length()
	velocity += f.acc * delta
	# Side grip: moving sideways through the air, his body, tail and wings
	# shove against it, which swings his path round to where he's facing (like
	# a boat's keel). It turns his momentum rather than stopping it, so after
	# a pivot or skid he carries on the way he's facing with most of his speed.
	# Flared wings grip harder.
	var spd := velocity.length()
	if spd > 1.0:
		var side_speed := velocity.dot(f.body_right)
		var take := side_speed * (1.0 - exp(-side_grip * (spd / f.vg) * (1.0 + f.flare) * delta))
		velocity -= f.body_right * take
		var kept := spd - absf(take) * turn_speed_loss
		velocity = velocity.normalized() * maxf(kept, 0.0)
	# Back to his speed over the ground: the air he's in is moving.
	velocity += wind_ft
	position_ft += velocity * delta
	# His body parts hitting things (see the "Hitting things" settings): each
	# pushes back out, slows and twists him; hitting hard is a crash.
	if not _hit_parts(f):
		return false
	# The ground (the terrain's surface under him, or flat ground).
	var ground_before := ground_here_ft   # (the ground under him last frame)
	ground_here_ft = _ground_ft(position_ft)
	var floor_y := ground_here_ft + hips_above_ground_ft
	var was_on_ground := on_ground
	on_ground = position_ft.y <= floor_y
	# On his feet, gravity holds him down: unless he has just taken off, his
	# feet follow the ground wherever it goes - except off a real cliff
	# (ground falling away steeper than Steepest Run Slope, and further than
	# Ground Snap Ft), where he falls limp.
	_since_launch += delta
	if not on_ground and was_on_ground and _since_launch > 0.5:
		var moved := Vector2(velocity.x, velocity.z).length() * delta
		var drop := ground_before - ground_here_ft
		var cliff := drop > moved * tan(deg_to_rad(steepest_run_slope_deg)) + 0.05
		if cliff and position_ft.y - floor_y >= ground_snap_ft:
			fall_cause = "ran off a ledge"
			_fall()
			return false
		on_ground = true
	# Landing: how hard he came down (only a real arrival counts: skipping
	# along a slope for a moment doesn't overwrite how hard he actually hit).
	touchdown_age += delta
	if on_ground and not was_on_ground:
		_touch_down()
	_air_time = 0.0 if on_ground else _air_time + delta
	return true


## The markers on his bones (see the "Hitting things" settings), found once
## from the skeleton: [{bone, kind, side}].
var _parts: Array = []
var _placed_at_ft := Vector3.ZERO   # where he was when the model was last placed
var last_hit_part := ""             # the last part that hit something ("L wingtip", "head" ...)
var last_hit_fps := 0.0             # how fast it hit, straight into the surface
var hit_count := 0                  # how many hits so far (for tests and displays)
var hit_age := 99.0                 # seconds since the last hit (for the display)
var fall_cause := ""                # why he last fell (for the display)
var keep_hit_log := false           # (tests) keep every hit in hit_log
var hit_log: Array = []


func _find_parts() -> void:
	_parts.clear()
	var sk: Skeleton3D = rig.skeleton
	var add := func(stem: String, kind: String, side: String) -> void:
		var b: int = rig._bone_named(stem)
		if b >= 0:
			_parts.append({"bone": b, "kind": kind, "side": side})
	# Head: the snout (between the nostrils) and the skull.
	add.call("l_nose", "head", "")
	add.call("head", "head", "")
	for side: String in ["L", "R"]:
		var s: String = side.to_lower()
		add.call(s + "_hand", "hand", side)
		# (A foot's toe tip; the ankle if the model has no toe.)
		if rig._bone_named(s + "_toeB") >= 0:
			add.call(s + "_toeB", "foot", side)
		else:
			add.call(s + "_ankle", "foot", side)
		# The wingtip: the wing's bone furthest from its shoulder in the
		# model's rest pose.
		var root: int = rig._bone_named(s + "_shoulder")
		if root < 0:
			continue
		var from := sk.get_bone_global_rest(root).origin
		var tip := -1
		var far := 0.0
		for b in rig.group_bones.get("wing_" + side, []):
			var d: float = sk.get_bone_global_rest(b).origin.distance_to(from)
			if d > far:
				far = d
				tip = b
		if tip >= 0:
			_parts.append({"bone": tip, "kind": "wingtip", "side": side})
	if fit_markers_to_mesh:
		_pick_skin_points()


## Points on his drawn skin for each marker (see Fit Markers To Mesh): for
## each body part, the few points of his mesh that belong most to that bone
## and stick out furthest from his middle - the tip of his snout, the top
## of his skull, the leading edge at each wrist, each wingtip, each toe tip.
## Each frame they're moved with his bones exactly as his skin is, so the
## markers sit ON his skin, not round a bone inside it. Stored in each part
## as "skin": [[bind matrices..., weights..., the point], ...].
func _pick_skin_points() -> void:
	var sk: Skeleton3D = rig.skeleton
	var middle: Vector3 = sk.get_bone_global_rest(0).origin
	for mi in rig.find_children("*", "MeshInstance3D", true, false):
		var m: MeshInstance3D = mi
		if m.mesh == null or m.skin == null:
			continue
		var skin: Skin = m.skin
		# Which skeleton bone each of the skin's binds moves with.
		var bind_bone := PackedInt32Array()
		for j in skin.get_bind_count():
			var bb := skin.get_bind_bone(j)
			if bb < 0:
				bb = sk.find_bone(skin.get_bind_name(j))
			bind_bone.append(bb)
		for si in m.mesh.get_surface_count():
			var arr: Array = m.mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
			var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
			if bones.is_empty() or verts.is_empty():
				continue
			var per := int(bones.size() / verts.size())
			# (Which parts each skeleton bone is the marker bone of.)
			var part_of := {}
			for pi in _parts.size():
				part_of[int(_parts[pi].bone)] = pi
			for vi in verts.size():
				# The part this point belongs at least half to, if any.
				var pi := -1
				var w_to := 0.0
				for k in per:
					var j := bones[vi * per + k]
					if j < 0 or j >= bind_bone.size():
						continue
					var hit = part_of.get(bind_bone[j], -1)
					if hit >= 0:
						pi = hit
						w_to += weights[vi * per + k]
				if pi < 0 or w_to < 0.5:
					continue
				# (Where it sits in the rest pose, to judge how far out it is.)
				var rest_at := Vector3.ZERO
				var entry := {"v": verts[vi], "binds": PackedInt32Array(), "bw": PackedFloat32Array(), "skin": skin, "bone_of": bind_bone}
				for k in per:
					var j := bones[vi * per + k]
					var w := weights[vi * per + k]
					if w <= 0.0 or j < 0 or j >= bind_bone.size() or bind_bone[j] < 0:
						continue
					rest_at += (sk.get_bone_global_rest(bind_bone[j]) * skin.get_bind_pose(j) * verts[vi]) * w
					entry.binds.append(j)
					entry.bw.append(w)
				entry["out"] = rest_at.distance_to(middle)
				var part: Dictionary = _parts[pi]
				var found: Array = part.get("skin", [])
				found.append(entry)
				# (Keep only the furthest few as we go.)
				if found.size() > SKIN_POINTS * 4:
					found.sort_custom(func(x, y): return x.out > y.out)
					found.resize(SKIN_POINTS)
				part["skin"] = found
	for part in _parts:
		var found: Array = part.get("skin", [])
		found.sort_custom(func(x, y): return x.out > y.out)
		part["skin"] = found.slice(0, SKIN_POINTS)
	var report := ""
	for part in _parts:
		report += "%s %s: %d points, " % [part.side, part.kind, part.get("skin", []).size()]
	print("Flight: body markers on his skin - ", report)


## How many skin points each marker uses (the furthest out).
const SKIN_POINTS := 3


## Where one of those skin points is now (world, feet), moved by his bones
## as his skin is.
func _skin_point(e: Dictionary) -> Vector3:
	var sk: Skeleton3D = rig.skeleton
	var skin: Skin = e.skin
	var bone_of: PackedInt32Array = e.bone_of
	var at := Vector3.ZERO
	var binds: PackedInt32Array = e.binds
	var bw: PackedFloat32Array = e.bw
	for k in binds.size():
		var j := binds[k]
		at += (sk.get_bone_global_pose(bone_of[j]) * skin.get_bind_pose(j) * (e.v as Vector3)) * bw[k]
	return (sk.global_transform * at) / FT


## Each marker against the land (and spires, cliffs) and the sky obstacles:
## pushes the part back out, stops some of his motion into the surface,
## scrapes speed off along it, twists his body round the hit, and knocks
## the part (see the "Hitting things" settings). Returns false if a hit was
## a crash (he falls).
func _hit_parts(f: Frame) -> bool:
	if terrain == null or rig == null or rig.skeleton == null:
		return true
	if _parts.is_empty():
		_find_parts()
	var sk_t: Transform3D = rig.skeleton.global_transform
	# (The model was placed last frame; he's moved since.)
	var shift := position_ft - _placed_at_ft
	var turning := f.body_right * spin.x + f.body_up * spin.y + f.body_fwd * spin.z
	var has_land: bool = terrain.has_terrain()
	var has_field: bool = terrain.has_method("solid_push")
	# Where each marker is; and whether any sky obstacle is near enough to
	# reach at all (one check for his whole body, so the markers usually
	# don't each look through every obstacle).
	var spots: Array[Vector3] = []
	var spot_part: Array[int] = []
	var reach_most := 0.0
	for pi in _parts.size():
		var part: Dictionary = _parts[pi]
		var skin_pts: Array = part.get("skin", []) if fit_markers_to_mesh else []
		if skin_pts.is_empty():
			# (A ball round the bone, Head / Hand / Foot / Wingtip Hit Radius Ft.)
			var at: Vector3 = (sk_t * rig.skeleton.get_bone_global_pose(part.bone).origin) / FT + shift
			spots.append(at)
			spot_part.append(pi)
		else:
			for e in skin_pts:
				spots.append(_skin_point(e) + shift)
				spot_part.append(pi)
	for at in spots:
		reach_most = maxf(reach_most, at.distance_to(position_ft))
	var has_obstacles: bool = "obstacles" in terrain and not terrain.obstacles.is_empty() \
			and terrain.obstacle_push(position_ft, reach_most + 10.0) != Vector3.ZERO
	var shift0 := shift
	# (Density-field land: if his middle is further from all rock than his
	# furthest marker reaches, nothing can be touching.)
	if has_field and terrain.distance_ft(position_ft) > reach_most + 20.0:
		return true
	# (Hitting the drawn rock: Godot's physics, against the collision meshes.)
	var space: PhysicsDirectSpaceState3D = null
	if hit_the_drawn_rock and rig.is_inside_tree():
		space = rig.get_world_3d().direct_space_state
	# Each part counts once a frame: its point that's furthest into the rock.
	var deepest := {}
	for i in spots.size():
		var part0: Dictionary = _parts[spot_part[i]]
		var r0 := skin_hit_radius_ft if (fit_markers_to_mesh and not part0.get("skin", []).is_empty()) else _part_value(part0.kind, head_hit_radius_ft, hand_hit_radius_ft, foot_hit_radius_ft, wingtip_hit_radius_ft)
		var d0 := _spot_push(space, has_field, has_obstacles, has_land, spots[i], r0, part0.kind).length()
		if d0 > 0.0 and d0 > float(deepest.get(spot_part[i], [-1, 0.0])[1]):
			deepest[spot_part[i]] = [i, d0]
	var chosen: Array[int] = []
	for key in deepest:
		chosen.append(int(deepest[key][0]))
	for i in chosen:
		var part: Dictionary = _parts[spot_part[i]]
		var kind: String = part.kind
		# (Plus however far the hits before it have pushed him.)
		var p: Vector3 = spots[i] + (shift - shift0)
		var radius := _part_value(kind, head_hit_radius_ft, hand_hit_radius_ft, foot_hit_radius_ft, wingtip_hit_radius_ft)
		if fit_markers_to_mesh and not part.get("skin", []).is_empty():
			# (On his skin: just a touch of thickness - see Skin Hit Radius Ft.)
			radius = skin_hit_radius_ft
		var push := _spot_push(space, has_field, has_obstacles, has_land, p, radius, kind)
		if push == Vector3.ZERO:
			continue
		var n := push.normalized()
		var stop := _part_value(kind, head_hit_stop, hand_hit_stop, foot_hit_stop, wingtip_hit_stop)
		# The part is pushed back out: his whole body moves with a heavy part;
		# a light one mostly bends back itself (the knock below).
		var moved := push * stop
		position_ft += moved
		shift += moved
		var reach := p - position_ft
		var part_vel := velocity + turning.cross(reach)
		var into := -part_vel.dot(n)
		if into <= 0.0:
			continue
		hit_count += 1
		last_hit_part = (part.side + " " if part.side != "" else "") + kind
		last_hit_fps = into
		hit_age = 0.0
		if keep_hit_log:
			var what := ""
			if not _last_touched.is_empty():
				var obj = instance_from_id(_last_touched.collider_id)
				what = "%s (%s) touched at %s" % [obj.name if obj else "?", obj.get_parent().name if obj and obj.get_parent() else "?", _last_touched.point / FT]
			hit_log.append({"part": last_hit_part, "fps": into, "depth": push.length(), "facing_up": n.y, "at": p, "mph": velocity.length() / MPH, "what": what})
		var crash_at := _part_value(kind, head_crash_fps, hand_crash_fps, foot_crash_fps, wingtip_crash_fps)
		if into > crash_at:
			last_touchdown_fps = into
			last_landing = "crash"
			fall_cause = "%s hit the rock at %d ft/s" % [last_hit_part, int(into)]
			touchdown_age = 0.0
			_fall()
			return false
		# Stops some of his motion into the surface ...
		velocity += n * into * stop
		# ... scrapes speed off along it ...
		var along := part_vel - n * part_vel.dot(n)
		var along_speed := along.length()
		if along_speed > 0.01:
			velocity -= along / along_speed * minf(along_speed, into * hit_scrape)
		# ... and twists him round the hit.
		var twist := reach.cross(n * into) * hit_twist
		spin += Vector3(twist.dot(f.body_right), twist.dot(f.body_up), twist.dot(f.body_fwd))
		# The part itself flinches.
		rig.knock(kind, part.side, into / crash_at, n)
	return true


## How far one marker point (feet) is into the rock: the push (feet) that
## takes it out, or zero. (Ground it can stand on doesn't count for his feet,
## or for any part while he's on his feet.)
func _spot_push(space: PhysicsDirectSpaceState3D, has_field: bool, has_obstacles: bool, has_land: bool, p: Vector3, radius: float, kind: String) -> Vector3:
	var push := Vector3.ZERO
	if space != null:
		push = _drawn_rock_push(space, p, radius)
		if push.normalized().y > 0.7 and (kind == "foot" or on_ground):
			push = Vector3.ZERO
	elif has_field:
		# (Land built from a density field knows exactly how far each
		# point is from its rock - walls, ledges, overhangs and all.)
		push = terrain.solid_push(p, radius)
		if push.normalized().y > 0.7 and (kind == "foot" or on_ground):
			push = Vector3.ZERO
	elif has_obstacles:
		push = terrain.obstacle_push(p, radius)
		# (An island's or arch's top is ground too: see below.)
		if push.normalized().y > 0.7 and (kind == "foot" or on_ground):
			push = Vector3.ZERO
	if has_land and not has_field and space == null:
		var h: float = terrain.height_ft_at(p)
		if p.y < h + radius:
			var ln: Vector3 = terrain.normal_at(p)
			# (Feet on ground they can stand on is landing; on his feet,
			# nothing touching the ground under him counts.)
			if not (ln.y > 0.7 and (kind == "foot" or on_ground)):
				# (How deep, measured square to the surface.)
				var depth := (h + radius - p.y) * maxf(ln.y, 0.05)
				if depth > push.length():
					push = ln * depth
	return push


var _last_touched := {}   # (tests) what the last marker touched
var _hit_ball := SphereShape3D.new()
var _hit_query := PhysicsShapeQueryParameters3D.new()


## If a ball this wide (radius, feet) at this point (feet) overlaps the drawn
## rock - the collision meshes on Godot's physics layer 1 (land, spires,
## islands, arches; not his own ragdoll, which is on layer 2) - the push
## (feet) that takes it out, square to the surface it touches; else zero.
func _drawn_rock_push(space: PhysicsDirectSpaceState3D, p: Vector3, radius: float) -> Vector3:
	_hit_ball.radius = radius * FT
	_hit_query.shape = _hit_ball
	_hit_query.collision_mask = 1
	_hit_query.transform = Transform3D(Basis.IDENTITY, p * FT)
	var info := space.get_rest_info(_hit_query)
	if info.is_empty():
		return Vector3.ZERO
	var n: Vector3 = info.normal
	var touch: Vector3 = info.point / FT
	_last_touched = info
	var depth := radius - (p - touch).dot(n)
	if depth <= 0.0:
		return Vector3.ZERO
	return n * depth


## One of four settings, by body part.
func _part_value(kind: String, head: float, hand: float, foot: float, wingtip: float) -> float:
	match kind:
		"head":
			return head
		"hand":
			return hand
		"foot":
			return foot
	return wingtip


## Just come down onto his feet: how hard he hit, and which way he faces.
func _touch_down() -> void:
	var ground_n := _ground_normal()
	if _air_time > 0.3:
		# How hard he hit: his speed straight into the ground's surface (so
		# flying into a mountainside counts, not just coming down).
		last_touchdown_fps = maxf(-velocity.dot(ground_n), 0.0)
		last_touchdown_mph = (velocity - ground_n * velocity.dot(ground_n)).length() / MPH
		touchdown_age = 0.0
		if last_touchdown_fps > hard_landing_fps or last_touchdown_mph > max_run_mph:
			last_landing = "hard"
		elif last_touchdown_fps > soft_landing_fps:
			last_landing = "rough"
		else:
			last_landing = "soft"
	# (Pressure held as he lands has to be let go once before he can take
	# off again.)
	_takeoff_ready = not (pen.pen_touching and pen.pen_pressure >= takeoff_pressure)
	# He faces where his body faces as he lands (or where he's going, if he's
	# pointing up or down).
	var bf := attitude * _fwd_flat
	var flat_f := Vector3(bf.x, 0.0, bf.z)
	if flat_f.length() < 0.2:
		flat_f = Vector3(velocity.x, 0.0, velocity.z)
	if flat_f.length() > 0.01:
		_ground_face = _fwd_flat.signed_angle_to(flat_f.normalized(), Vector3.UP)


## Step 11: on his feet - held on the ground, running, and taking off.
func _ground(f: Frame) -> void:
	if not on_ground:
		return
	var delta := f.delta
	var ground_n := _ground_normal()
	position_ft.y = ground_here_ft + hips_above_ground_ft
	# The ground stops any motion into it; he can still slide along it.
	var into := velocity.dot(ground_n)
	if into < 0.0 or _since_launch > 0.5:
		# (Into the ground is stopped; and on his feet he isn't lifted off it
		# either, by lift or a rise in the ground - only a take-off.)
		velocity -= ground_n * into
	var flat_v := velocity - ground_n * velocity.dot(ground_n)
	var along := flat_v.length()
	# His feet carry him the way he faces (turning on the ground turns where
	# he runs).
	var facing := Basis(Vector3.UP, _ground_face) * _fwd_flat
	facing = (facing - ground_n * facing.dot(ground_n)).normalized()
	var new_dir := facing
	if along > 0.01:
		var going := flat_v / along
		if going.dot(facing) > -0.9:
			# (Claws dug in for a whip turn grip harder - see Ground Whip Grip.)
			new_dir = going.slerp(facing, 1.0 - exp(-lerpf(6.0, ground_whip_grip, _whip) * delta))
	# How fast he wants to run: slide forward = run (full slide = top speed).
	var want_run := maxf(-_ground_tilt, 0.0) * max_run_mph * MPH if pen.pen_touching else 0.0
	var new_speed := along
	if along > max_run_mph * MPH:
		# Faster than he can run: he skids.
		new_speed = along * exp(-ground_friction * delta)
	elif along < want_run:
		new_speed = minf(along + run_speed_up_mph_s * MPH * delta, want_run)
	else:
		# Slowing: steadily when you let the slide center (running it out),
		# quicker when you slide back.
		# (Braking with his claws dug in for a whip turn, the claws turn his
		# speed instead of stopping it - see _body_poses.)
		var slowing := run_stop_mph_s * (1.0 - _claw) if _ground_tilt > 0.05 else run_out_slowing_mph_s
		new_speed = maxf(along - slowing * MPH * delta, want_run)
	velocity += new_dir * new_speed - flat_v
	# Take-off. Pressure is wing effort: pressing hard enough (Takeoff
	# Pressure) springs him up and his wings take over; lighter, he stays on
	# his feet. (It has to be let go below that once after landing, so landing
	# with it held doesn't bounce him.) Standing still he's slow, so he goes
	# up; running, he flies on.
	var pressing: bool = pen.pen_touching and pen.pen_pressure >= takeoff_pressure
	if not pressing:
		_takeoff_ready = true
	elif _takeoff_ready:
		_takeoff_ready = false
		velocity += ground_n * takeoff_leap_fps
		position_ft += ground_n * 0.5
		_since_launch = 0.0
		on_ground = false
		_air_time = 0.0


# =============================================================================
# FALLING AND GETTING UP
# =============================================================================

## Running off a cliff without taking off: he goes limp (ragdoll) and falls,
## carrying his speed.
func _fall() -> void:
	fallen = true
	on_ground = false
	rig.ground_amount = 0.0
	rig.start_ragdoll(velocity * FT)


## Lying limp: once he's still, pressing (pressure 0.01 or more) gets him up
## where he lies, facing the way his body lies, standing.
func _while_fallen() -> void:
	if not rig.ragdoll_settled():
		return
	if not (pen.pen_touching and pen.pen_pressure >= rig.flap_start_pressure):
		return
	var hips: Vector3 = rig.ragdoll_hips_world() / FT
	var face: Vector3 = rig.ragdoll_facing_world()
	position_ft = Vector3(hips.x, 0.0, hips.z)
	position_ft.y = _ground_ft(position_ft) + hips_above_ground_ft
	_ground_face = _fwd_flat.signed_angle_to(face, Vector3.UP)
	attitude = Basis(Vector3.UP, _ground_face)
	spin = Vector3.ZERO
	velocity = Vector3.ZERO
	hang_pose = 0.0
	on_ground = true
	_air_time = 0.0
	_since_launch = 99.0
	_takeoff_ready = false   # (let go of the pressure before taking off)
	fallen = false
	_place()
	rig.stop_ragdoll()
	rig.ground_amount = 1.0
	rig.ground_speed_mph = 0.0


# =============================================================================
# HOLD STEERING
# =============================================================================

## Hold steering. The pen's tilt turns the direction he holds: back / forward
## turns it up / down, sideways turns it left / right (he banks into the
## turn). Centered, the direction stays put, so he keeps flying the way he's
## pointing - a climb stays a climb. Returns how hard his wings should pitch
## (x) and roll (y) to fly his body along it.
##
## THE RULES for what he holds (see _pick_held_direction):
##   1. Starting to hold (the pen just touched, or he just flew out of a
##      hover or off the ground): the way he's pointing now - except coming
##      out of a hover with the tilt centered, when he goes back to the climb
##      angle he held before he slowed into it.
##   2. Letting go of a tilt that had any forward/back in it: the way he's
##      pointing now (you steered him there).
##   3. Letting go of a sideways-only tilt (a turn): the climb angle he held
##      before the turn, on his new heading. (In a steep turn his nose drifts
##      up or down by itself; that drift isn't something you asked for.)
##   4. With the tilt centered, nothing moves the held direction - not the
##      air shoving his body for a moment (a straight-up launch swings his
##      nose up 30 degrees), nor his own drift. He works back to it.
##   5. Gliding low (pressure under 0.01, near the ground), the held direction
##      can't climb above the landing flare angle.
func _steer_hold(body_right: Vector3, body_fwd: Vector3, fold_cmd: float, both_flared: float, delta: float, speed: float) -> Vector2:
	var t: Vector2 = pen.raw_tilt_work()    # x: + back (up), y: + right
	var tilting := t.length() > 0.0
	_pick_held_direction(tilting, t, body_right, body_fwd)
	# The tail as a rudder (touch sticks' right stick sideways): while it's
	# swinging him round, the held direction swings round with him (same
	# climb angle, his new heading). Otherwise Hold steering would try to
	# turn him back to the old heading - and with his nose up or down, that
	# meant banking, so yawing alone slowly rolled him over.
	if absf(pen.tail_yaw) > 0.01:
		var face := Vector3(body_fwd.x, 0.0, body_fwd.z)
		if face.length() > 0.05:
			var climb := asin(clampf(_hold_d.y, -1.0, 1.0))
			_hold_d = face.normalized() * cos(climb) + Vector3.UP * sin(climb)
			var r0 := _hold_d.cross(Vector3.UP)
			if r0.length() > 0.05:
				r0 = r0.normalized()
				_hold_r = r0 if r0.dot(_hold_r) >= 0.0 else -r0
	# Turn the held direction: up / down about his wings' line, left / right
	# about straight up.
	if t.x != 0.0:
		_hold_d = _hold_d.rotated(_hold_r, deg_to_rad(hold_pitch_rate) * t.x * delta)
	var omega := deg_to_rad(hold_turn_rate) * t.y
	if omega != 0.0:
		_hold_d = _hold_d.rotated(Vector3.UP, -omega * delta)
		_hold_r = _hold_r.rotated(Vector3.UP, -omega * delta)
	_hold_d = _hold_d.normalized()
	# The held direction never points steeper than Max Nose Deg up or down.
	var top_sin := sin(deg_to_rad(max_nose_deg))
	if absf(_hold_d.y) > top_sin:
		var level := Vector3(_hold_d.x, 0.0, _hold_d.z)
		if level.length() < 0.001:
			level = Vector3(body_fwd.x, 0.0, body_fwd.z)
		_hold_d = level.normalized() * cos(deg_to_rad(max_nose_deg)) + Vector3.UP * top_sin * signf(_hold_d.y)
	# Rule 5, the landing flare (see Landing Flare Deg).
	if landing_flare_height_ft > 0.0 and pen.pen_pressure < rig.flap_start_pressure:
		var low := clampf(2.0 - height_above_ground_ft / landing_flare_height_ft, 0.0, 1.0)
		var top := lerpf(90.0, landing_flare_deg, low)
		if rad_to_deg(asin(clampf(_hold_d.y, -1.0, 1.0))) > top:
			var flat := Vector3(_hold_d.x, 0.0, _hold_d.z).normalized()
			if flat.length() > 0.01:
				_hold_d = flat * cos(deg_to_rad(top)) + Vector3.UP * sin(deg_to_rad(top))
	# While you tilt, the direction you're turning him toward can't run more
	# than Hold Max Lead ahead of where he points (rule 4: not while centered).
	var lead := _hold_d.angle_to(body_fwd)
	if tilting and lead > deg_to_rad(hold_max_lead):
		var axis := _hold_d.cross(body_fwd)
		if axis.length() > 0.0001:
			_hold_d = _hold_d.rotated(axis.normalized(), lead - deg_to_rad(hold_max_lead))
	# His wings' line in the held attitude: always level (square to the held
	# direction, across the horizon) - banking is added below. (Just keeping
	# it square to the held direction let it tip over when the held direction
	# was pulled sideways near vertical, and he slowly rolled onto his side.)
	var level_r := _hold_d.cross(Vector3.UP)
	if level_r.length() > 0.05:
		level_r = level_r.normalized()
		_hold_r = level_r if level_r.dot(_hold_r) >= 0.0 else -level_r
	else:
		_hold_r = (_hold_r - _hold_d * _hold_r.dot(_hold_d)).normalized()
	# The attitude to fly: along the held direction, banked into the turn as
	# much as the turn needs (tan(bank) = turn rate x speed / gravity).
	var bank := clampf(atan(omega * speed / G), -deg_to_rad(hold_max_bank), deg_to_rad(hold_max_bank))
	var rb := _hold_r.rotated(_hold_d, bank)
	var ub := rb.cross(_hold_d)
	var right0 := _fwd_flat.cross(Vector3.UP).normalized()
	var target := Basis(rb, ub, -_hold_d) * Basis(right0, Vector3.UP, -_fwd_flat).inverse()
	# How far he is off that attitude, as a turn in the world. His wings roll
	# him by all of it (that's what banks him into the turn). But they pitch
	# him only by the part that ISN'T a turn about straight up: banked into a
	# turn, a pitch pull swings him round but also lifts his nose, so pulling
	# to catch up with the turn's heading made him climb (about 8 degrees at
	# a 66 degree bank, 30 degrees at full tilt). His bank already turns him
	# at the turn's rate, so the pitch only has to hold his climb angle, and
	# steep turns hold their height.
	var w := _turn_world(target.orthonormalized())
	var w_no_heading := w - Vector3.UP * w.dot(Vector3.UP)
	var pitch := clampf(rad_to_deg(w_no_heading.dot(body_right)) / steer_pitch_full_at - (spin.x - _turn_ref.x) * steer_settle, -1.0, 1.0) * (1.0 - steer_brake_give * both_flared * (0.0 if pen.brake_keeps_nose else 1.0))
	var roll := clampf(rad_to_deg(w.dot(body_fwd)) / steer_roll_full_at - spin.z * steer_settle, -1.0, 1.0) * (1.0 - absf(fold_cmd))
	return Vector2(_stall_guard(pitch), roll)


## Rules 1 to 3 above: picks the held direction when holding starts or a tilt
## is let go, and keeps track of the tilt for when it is let go.
func _pick_held_direction(tilting: bool, t: Vector2, body_right: Vector3, body_fwd: Vector3) -> void:
	var starting := not _hold_active
	var was_tilting := _hold_was_tilting and not starting   # (a fresh start has no earlier tilt)
	var let_go := was_tilting and not tilting
	if let_go and not _tilt_had_pitch:
		# Rule 3: a turn let go - the climb angle from before the turn, on his
		# new heading.
		var face := Vector3(body_fwd.x, 0.0, body_fwd.z)
		if face.length() > 0.05:
			_hold_d = face.normalized() * cos(_tilt_start_pitch) + Vector3.UP * sin(_tilt_start_pitch)
			var r0 := _hold_d.cross(Vector3.UP).normalized()
			_hold_r = r0 if r0.dot(body_right) >= 0.0 else -r0
	elif starting or let_go:
		# Rules 1 and 2: the way he's pointing now, wings level (the right way
		# up or upside down, as he is) ...
		_hold_d = body_fwd
		# ... except coming out of a hover with the tilt centered: the climb
		# angle he held before (facing the way he faces now).
		if starting and _hold_memory and not tilting:
			var face2 := Vector3(body_fwd.x, 0.0, body_fwd.z)
			if face2.length() > 0.05:
				var m := deg_to_rad(_hold_memory_deg)
				_hold_d = face2.normalized() * cos(m) + Vector3.UP * sin(m)
		_hold_memory = false
		var r := body_fwd.cross(Vector3.UP)
		if r.length() < 0.2:
			r = body_right - body_fwd * body_right.dot(body_fwd)
		r = r.normalized()
		if r.dot(body_right) < 0.0:
			r = -r
		_hold_r = r
		_hold_active = true
	# Keep track of the tilt: when it begins, the held climb angle then; and
	# whether it has had any forward/back in it.
	if tilting:
		if not was_tilting:
			_tilt_had_pitch = false
			_tilt_start_pitch = asin(clampf(_hold_d.y, -1.0, 1.0))
		if t.x != 0.0:
			_tilt_had_pitch = true
	_hold_was_tilting = tilting


## The corkscrew, each frame: counts how far round he has rolled, decides when
## to catch the spin so he comes out the right way up, and ends it.
func _corkscrew_update(f: Frame) -> void:
	if corkscrew_side == 0:
		return
	if on_ground or _hang >= 0.5:
		corkscrew_side = 0
		return
	corkscrew_time += f.delta
	_cork_turn_time += f.delta
	corkscrew_rolled_deg += rad_to_deg(spin.z * f.delta) * float(corkscrew_side)
	# Catch the spin when, slowing at the rate his wings and the air can, he'd
	# stop right at a full turn. (Caught with a grip of k, plus the air's own
	# slowing d, a spin of w dies away smoothly and carries him w / (k + d)
	# radians further.)
	var w := absf(spin.z)
	var slowing := corkscrew_roll_grip + spin_damping * (1.0 + sqrt(f.air))
	var stop_deg := rad_to_deg(w / maxf(slowing, 0.1))
	# (Input still held: instead of catching it, carry on into another full
	# turn, with another stroke of the outside wing. Let go, and the turn
	# he's in is the last: he comes out at its end, the right way up.)
	if corkscrew_rolled_deg + stop_deg >= _cork_target_deg and corkscrew_keep_going:
		_cork_target_deg += 360.0
		_cork_turn_time = 0.0
		_cork_push_left = corkscrew_push_seconds
	# Let go: catch the spin so it stops right as he comes upright - judged
	# by how far he really has left to roll to the right way up (his lean,
	# the way he's spinning), not by counting turns: the spiral swings his
	# heading round as he rolls, so after a few turns the count drifts from
	# where "upright" really is (by 90 degrees after three).
	var to_upright := wrapf(-lean_deg * float(corkscrew_side), 0.0, 360.0)
	if not _cork_stopping and not corkscrew_keep_going and corkscrew_rolled_deg > 180.0 and to_upright < 180.0 and to_upright <= stop_deg:
		_cork_stopping = true
	# Done once the spin is caught and his wings are back to even (a wing still
	# folded more than the other would start rolling him again).
	var fold := clampf(rig._wing_r, 0.0, 1.0) - clampf(rig._wing_l, 0.0, 1.0)
	if (_cork_stopping and w < 0.3 and absf(fold) < 0.15) or _cork_turn_time > corkscrew_give_up_seconds:
		corkscrew_side = 0
		# Hold steering picks up from here, on his new heading: with Corkscrew
		# Keeps Nose, at the nose angle he has now (only his wings level);
		# otherwise at the climb angle he held before the corkscrew.
		var face := Vector3(f.body_fwd.x, 0.0, f.body_fwd.z)
		var climb := asin(clampf(f.body_fwd.y, -1.0, 1.0)) if corkscrew_keeps_nose else _cork_start_climb
		if face.length() > 0.05:
			_hold_d = face.normalized() * cos(climb) + Vector3.UP * sin(climb)
			var r0 := _hold_d.cross(Vector3.UP).normalized()
			_hold_r = r0 if r0.dot(f.body_right) >= 0.0 else -r0
			_hold_active = true
			_hold_was_tilting = false
			_tilt_had_pitch = false


## True while the corkscrew's outside-wing stroke is pushing: it has some of
## its time left, he's in the first half of the spin, and his belly faces
## into the turn.
func stroking_now(vdir: Vector3, body_up: Vector3) -> bool:
	return corkscrew_side != 0 and _cork_push_left > 0.0 and _cork_into_this_turn() < 180.0 and body_up.dot(_cork_into_turn(vdir)) > 0.5


## How far into the current full turn of the corkscrew he is (degrees).
func _cork_into_this_turn() -> float:
	return corkscrew_rolled_deg - (_cork_target_deg - 360.0)


## Level, sideways, toward the inside of the corkscrew's turn (from his path).
func _cork_into_turn(vdir: Vector3) -> Vector3:
	var flat := Vector3(vdir.x, 0.0, vdir.z)
	if flat.length() < 0.05:
		return Vector3.ZERO
	return flat.normalized().cross(Vector3.UP) * float(corkscrew_side)


## The limits on his nose angle and lean (Max Nose Deg, Max Lean Deg),
## outside a corkscrew. Near a limit, any turning that would carry him further
## is taken away and any swing toward it is stopped; past it, he's pushed back.
## Works on the turn as a rotation in the world, so it holds however he's
## banked.
func _attitude_walls(f: Frame, turn: Vector3) -> Vector3:
	# His spin, and the turn so far, as rotations in the world.
	var w_spin := f.body_right * spin.x + f.body_up * spin.y + f.body_fwd * spin.z
	var w_turn := f.body_right * turn.x + f.body_up * turn.y + f.body_fwd * turn.z
	var walls: Array = []
	# Nose: the axis that swings his nose back toward the horizon.
	var level := Vector3(f.body_fwd.x, 0.0, f.body_fwd.z)
	if level.length() > 0.001:
		var back := f.body_fwd.cross(level.normalized())
		if back.length() > 0.001:
			walls.append([back.normalized(), absf(pitch_deg) - max_nose_deg])
	# Lean: the axis that rolls him back toward upright.
	walls.append([f.body_fwd * -signf(lean_deg), absf(lean_deg) - max_lean_deg])
	# His back below the horizon (on his back): with his nose steep, rolling
	# over the top doesn't show as much lean, so this catches it directly -
	# the axis that turns his back up toward the sky.
	var back_up := f.body_up.cross(Vector3.UP)
	if back_up.length() > 0.001:
		walls.append([back_up.normalized(), 3.0 - rad_to_deg(asin(clampf(f.body_up.y, -1.0, 1.0)))])
	for wall in walls:
		var axis: Vector3 = wall[0]
		var over: float = wall[1]          # degrees past the limit (negative = short of it)
		if over < -5.0:
			continue
		# Within 5 degrees of the limit: fade out turning toward it ...
		var toward := minf(w_turn.dot(axis), 0.0)
		var fade := clampf(-over / 5.0, 0.0, 1.0)
		w_turn -= axis * toward * (1.0 - fade)
		# ... and stop any swing toward it.
		var swing := minf(w_spin.dot(axis), 0.0)
		w_turn -= axis * swing * attitude_wall_damping * (1.0 - fade)
		# Past it: push back.
		if over > 0.0:
			w_turn += axis * deg_to_rad(over) * attitude_wall_strength
	return Vector3(w_turn.dot(f.body_right), w_turn.dot(f.body_up), w_turn.dot(f.body_fwd))


## The steering never pulls his wings past stalling (or pushes them past
## stalling upside-down); it eases off as he nears it. (Except in a steep
## climb or dive - see Stall Guard Off Steeper Than.)
func _stall_guard(pitch: float) -> float:
	# (No stall to guard against while his wings keep their lift.)
	if wings_keep_lift:
		return pitch
	# (Path steeper than Stall Guard Off Steeper Than: the guard fades away.)
	var path_deg := rad_to_deg(asin(clampf(velocity.normalized().y, -1.0, 1.0))) if velocity.length() > 0.5 else 0.0
	var off := clampf((absf(path_deg) - stall_guard_off_steeper_than) / 20.0, 0.0, 1.0)
	if off >= 1.0:
		return pitch
	var guard := stall_angle * 0.85 + 90.0 * off
	if pitch > 0.0:
		return minf(pitch, maxf((guard - angle_of_attack) / 5.0, 0.0))
	elif pitch < 0.0:
		return maxf(pitch, minf((-guard - angle_of_attack) / 5.0, 0.0))
	return pitch


# =============================================================================
# HELPERS
# =============================================================================

## The turn (about his own pitch / yaw / roll axes) that would bring him to
## "target", as an angle in radians per axis.
func _turn_toward(target: Basis, body_right: Vector3, body_up: Vector3, body_fwd: Vector3) -> Vector3:
	var w := _turn_world(target)
	return Vector3(w.dot(body_right), w.dot(body_up), w.dot(body_fwd))


## The same turn as a rotation in the world: its axis, times its angle in
## radians (the short way round).
func _turn_world(target: Basis) -> Vector3:
	var err := (target * attitude.inverse()).orthonormalized().get_rotation_quaternion()
	var ang := err.get_angle()
	if ang < 0.0001:
		return Vector3.ZERO
	var w := err.get_axis() * ang
	if ang > PI:
		w = -err.get_axis() * (TAU - ang)
	return w


## The parachute force on his spread wings (feet/s/s) at this velocity: air
## striking the flat faces of his wings. Nothing while the air slides along
## them (normal flight, below the stall angle); building up as the air comes
## at them more squarely, to full when it hits them straight on. At full, with
## his wings open, falling at Spread Wing Fall Speed it equals his weight.
func _chute(vel: Vector3, body_up: Vector3, wing_shape: float) -> Vector3:
	var spd := vel.length()
	if spd < 0.5:
		return Vector3.ZERO
	var vn := vel.dot(body_up)   # how fast the air hits his wings' faces
	var t := _plate_amount(vel, body_up)
	var k := G / maxf(spread_wing_fall_speed_fps * spread_wing_fall_speed_fps, 1.0)
	return -body_up * signf(vn) * vn * vn * k * t * t * maxf(wing_shape, 0.05)


## How much his wings are acting like a flat board rather than a wing, from
## how squarely the air meets them: 0 up to the stall angle, rising evenly to
## 1 when it hits them straight on (90 degrees).
func _plate_amount(vel: Vector3, body_up: Vector3) -> float:
	var spd := vel.length()
	if spd < 0.5:
		return 0.0
	var across := rad_to_deg(asin(clampf(absf(vel.dot(body_up)) / spd, 0.0, 1.0)))
	return clampf((across - stall_angle) / maxf(90.0 - stall_angle, 1.0), 0.0, 1.0)


## How hard the air pushes back against him, on average, if he's rising (v > 0)
## or sinking (v < 0) straight up or down at an average of v feet per second
## while bouncing up and down by "swing" feet per second either side of that,
## with his body held as it is now (feet/s/s; positive = holding him back
## from rising, negative = from sinking). It's the ordinary drag plus the
## parachute, averaged over the bounce. Used to size the hover's beat so that
## he settles at the climb and sink speeds.
func _vertical_air(v: float, swing: float, body_up: Vector3, body_fwd: Vector3, drag_k: float, drag_shape: float, wing_shape: float) -> float:
	var n := 16
	var total := 0.0
	for i in n:
		var vv := v + swing * sin(TAU * (i + 0.5) / n)
		var vel := Vector3.UP * vv
		var spd := absf(vv)
		if spd < 0.01:
			continue
		var aoa := rad_to_deg(atan2(-vel.dot(body_up), vel.dot(body_fwd)))
		var cl := _lift_coefficient(aoa)
		var drag := drag_k * spd * spd * drag_shape * (0.6 + 0.4 * cl * cl)
		# (The parachute's upward part, against the way he's moving.)
		var chute := absf(_chute(vel, body_up, wing_shape).y)
		total += signf(vv) * (drag + chute)
	return total / n


## How hard he's flapping, 0 (lazy flap) to 1 (full pressure), from the rig's
## pressure bands.
func _effort(pressure: float) -> float:
	var t: float = rig.flap_start_pressure
	if pressure < t:
		return 0.0
	return clampf((pressure - t) / maxf(1.0 - t, 0.001), 0.0, 1.0)


## Lift from the angle between his nose and his path (degrees): 1 at 6 deg,
## rising evenly up to the stall angle; then holding there (Wings Keep Lift
## on), or falling away (to nothing when the air meets his wings square-on,
## at 90 degrees). Negative angles give
## negative lift (pushing him down).
func _lift_coefficient(aoa: float) -> float:
	var a := absf(aoa)
	var cl := a / 6.0
	if a > stall_angle and wings_keep_lift:
		# (He keeps his wings at the stall angle to the air: the most lift.)
		cl = stall_angle / 6.0
	elif a > stall_angle:
		cl = (stall_angle / 6.0) * maxf(0.35, 1.0 - (a - stall_angle) / 30.0)
		# Near 90 degrees the air hits his wings flat on: they don't lift
		# sideways at all then (that's all parachute - see _chute), so the
		# lift fades out over the last 30 degrees either side of square-on.
		cl *= clampf(absf(90.0 - a) / 30.0, 0.0, 1.0)
	return signf(aoa) * cl


## Height of the ground (feet) under a point given in feet.
func _ground_ft(pos_ft: Vector3) -> float:
	if terrain != null and terrain.has_terrain():
		var g: float = terrain.height_ft_at(pos_ft)
		# (Standing on a sky obstacle - an island's top or an arch - counts
		# as ground.)
		if "obstacles" in terrain and not terrain.obstacles.is_empty():
			g = maxf(g, terrain.obstacle_top_ft(pos_ft + Vector3.DOWN * hips_above_ground_ft))
		return g
	return ground_height_ft


## Which way the ground under him faces (straight up with no terrain).
func _ground_normal() -> Vector3:
	return terrain.normal_at(position_ft) if terrain != null else Vector3.UP


## Puts the model where the physics says he is, turned the way he's turned.
## Then it measures where his feet are in this pose, for the physics' ground
## contact (see hips_above_ground_ft).
func _place() -> void:
	var t := _base_transform
	t.basis = attitude * _base_transform.basis
	t.origin = position_ft * FT + attitude * (_base_transform.origin - _pivot0)
	rig.global_transform = t
	# Where his feet are: for each foot joint, how far above the ground under
	# it the bottom of the foot is - allowing for the ground being higher or
	# lower there than under his body (slopes) - and the lowest of them. The
	# physics point is that much above where his feet would touch, so that's
	# the height it's held at on the ground, and what "height above the
	# ground" means in the air (his feet's clearance).
	_placed_at_ft = position_ft
	if rig.skeleton == null or fallen:
		return
	var lowest := 1e9
	var sk_t: Transform3D = rig.skeleton.global_transform
	var ground_mid := _ground_ft(position_ft)
	for b in rig.group_bones.get("legs", []):
		var p_ft: Vector3 = (sk_t * rig.skeleton.get_bone_global_pose(b).origin) / FT
		lowest = minf(lowest, p_ft.y - foot_sole_ft - (_ground_ft(p_ft) - ground_mid))
	if lowest >= 1e8:
		return
	hips_above_ground_ft = position_ft.y - lowest
	# On his feet: put him exactly on them in this frame's pose (his stride
	# lifts and drops his body), so his feet neither sink in nor float.
	if on_ground and absf(lowest - ground_mid) > 0.001:
		position_ft.y -= lowest - ground_mid
		t.origin = position_ft * FT + attitude * (_base_transform.origin - _pivot0)
		rig.global_transform = t
		_placed_at_ft = position_ft
