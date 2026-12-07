extends Node3D
class_name DragonRig
## DragonRig
## ---------------------------------------------------------------------------
## This node loads the dragon model and poses its skeleton every frame by
## blending the single-frame poses we made in Blender (wing tucks, flares,
## flap strokes, spear and brake body shapes, breath poses).
##
## Nothing here plays the original "flying" clip. Instead, every frame we:
##   1. Start every controlled bone at its rest (default) rotation.
##   2. Blend each wing between its poses using that wing's pad value and
##      the pen pressure (for flapping).
##   3. Blend the spine, tail, legs and neck between the spear and brake
##      shapes, which are worked out automatically from the wings.
##   4. Blend in the breath poses (inhale, exhale, jaw) from DragonBreath.
##   5. Turn the neck and head toward the look direction (the hover camera).
##
## The game (or the test panel) only needs to set the CONTROL values below.
##
## IMPORTANT: the pose names in POSE_NAMES must match the animation names
## inside res://models/dragon_mount.glb exactly. If you re-export the dragon
## from Blender with renamed actions, update the names here too.
## ---------------------------------------------------------------------------

# ---------------------------------------------------------------------------
# CONTROL VALUES: set these every frame from the controls.
# ---------------------------------------------------------------------------

## Left wing state: -1 = fully flared (air brake), 0 = glide (flat),
## 1 = full tuck (the folded pose that used to be called the 90% tuck).
var wing_left: float = 0.0
## Right wing state, same scale as wing_left.
var wing_right: float = 0.0
## Pen pressure from 0 (none) to 1 (full). Open and flared wings flap with it.
var flap_pressure: float = 0.0
## On the ground: 0 = flying (all the flight poses above), 1 = on his feet
## (the whole body plays the idle or running animation instead). Set by the
## flight physics; the rig eases between them.
var ground_amount: float = 0.0
## On the ground: how fast he's moving over it, in mph. Picks idle (standing)
## or running, and sets how fast the running animation plays.
var ground_speed_mph: float = 0.0
## Reaching for the ground: 0 = legs as they are, 1 = legs stretched out in
## the brake pose's legs-forward landing reach. Set by the flight physics as
## he comes down close to the ground.
var landing_reach: float = 0.0
## How far each wing reaches out to its fully open pose, 0 to 1. This is the
## outer wing in a one-wing roll: as one wing folds, the other extends.
var wing_extend_left: float = 0.0
var wing_extend_right: float = 0.0
## Wing twist, in degrees. Positive = leading edge up (supinated, more lift);
## negative = leading edge down (pronated, less lift). Twisting both the same
## way angles his flight up or down; twisting them opposite ways rolls him.
var wing_twist_left: float = 0.0
var wing_twist_right: float = 0.0
## Wing sweep, in degrees. Positive = wing swung forward (nose pitches up);
## negative = swung back (nose pitches down, and faster).
var wing_sweep_left: float = 0.0
var wing_sweep_right: float = 0.0
## Where the hover camera wants him to look, in degrees.
## Yaw: positive = toward his left side. Pitch: positive = up.
var look_yaw_target: float = 0.0
var look_pitch_target: float = 0.0

# These four are written by DragonBreath every frame (0 to 1 each).
var breath_inhale_weight: float = 0.0
var breath_exhale_weight: float = 0.0
var jaw_open_weight: float = 0.0
var is_breathing_fire: bool = false

# ---------------------------------------------------------------------------
# TUNING: adjust these in the Inspector, or live with the in-game panel.
# ---------------------------------------------------------------------------

@export_group("Skin")
## The dragon's look. The model's own material didn't survive the export from
## Blender, so the rig builds it here from the four original textures in
## models/textures/ (colour, shine, bumps, crease shadows) using the shader in
## scripts/dragon_skin.gdshader. These change it live.
## Colour multiplier for the whole skin. White = the texture's own colours.
@export var skin_tint: Color = Color.WHITE:
	set(v):
		skin_tint = v
		_update_skin()
## See-through edges: parts of the colour texture less opaque than this are not
## drawn. Lower = more of the soft edges show; higher = edges cut in tighter.
@export_range(0.0, 1.0, 0.01) var skin_alpha_cutoff: float = 0.5:
	set(v):
		skin_alpha_cutoff = v
		_update_skin()
## How strongly light glints off the skin. 0 = no shine, 1 = as textured.
@export_range(0.0, 2.0, 0.05) var skin_shine: float = 1.0:
	set(v):
		skin_shine = v
		_update_skin()
## Makes the whole skin rougher (+, more matte) or smoother (-, glossier).
@export_range(-1.0, 1.0, 0.05) var skin_roughness_shift: float = 0.0:
	set(v):
		skin_roughness_shift = v
		_update_skin()
## How deep the surface bumps (scales, wrinkles) look. 0 = flat.
@export_range(0.0, 3.0, 0.05) var skin_bumps: float = 1.0:
	set(v):
		skin_bumps = v
		_update_skin()
## How dark the shadows in creases are. 0 = none, 1 = as textured.
@export_range(0.0, 1.0, 0.05) var skin_crease_shadows: float = 1.0:
	set(v):
		skin_crease_shadows = v
		_update_skin()

@export_group("Wings")
## Where the wingbeat starts to fade as the wing tucks (0 to 1 of the tuck).
## From here to "Flap fade end" the beat shrinks, and it stops at the end value.
## 0 = the beat starts shrinking the moment the fold starts (keeps the beating
## wings from meeting over his back as they fold). Raising it keeps a full beat
## longer while folding, but the wings may hit each other.
@export_range(0.0, 1.0, 0.05) var flap_fade_start: float = 0.0
## Where the wingbeat has fully stopped as the wing tucks.
@export_range(0.0, 1.0, 0.05) var flap_fade_end: float = 1.0
## How evenly the tuck closes the wing as the pad value rises (0 to 1).
## A straight blend between the glide and tuck poses barely narrows the wing at
## first and then closes it all at the end, because the joints swing in arcs.
## 1 = the wing's reach shrinks evenly all the way (measured from the poses);
## 0 = the plain straight blend (closes late).
@export_range(0.0, 1.0, 0.05) var tuck_evenness: float = 1.0
## (The tuck runs straight from the glide pose to the folded "tuck90" pose,
## which is now the full tuck. The old 95% and hugging tuck poses are still
## in the model file but are no longer used: they rolled the outer wing
## instead of folding it.)
## How quickly each wing follows its pad value. Higher = snappier.
## Around 8 feels responsive; 3 feels heavy and slow.
@export_range(1.0, 30.0, 0.5) var wing_follow_speed: float = 10.0

@export_group("Flapping")
## Pen pressure works as a throttle in bands (all pressures are 0 to 1):
##   below "Flap start pressure"   = gliding; the pen still steers the wings.
##   at "Flap start pressure"      = the original flying animation: one strong
##                                   downstroke, then a lazy recovery and pause.
##   up to "Pause gone pressure"   = the downstroke keeps its speed and force,
##                                   but the lazy recovery and pause get shorter,
##                                   so the beats come closer together.
##   up to full pressure           = the whole beat speeds up toward
##                                   "Flap rate hard". (Later this band will also
##                                   blend into the fast-flight wingbeat.)
## Pressure below this is not throttle: he glides. The pen can register as
## little as 0.001, so 0.01 leaves a band of gentle contact for steering.
@export_range(0.0, 0.3, 0.001) var flap_start_pressure: float = 0.01
## Flap speed (wingbeats per second) at the flap start pressure.
## 0.3 is the original flying animation's own speed; 0.1 is a third of that.
@export_range(0.05, 3.0, 0.01) var flap_rate_light: float = 0.1
## Pressure at which the lazy recovery and pause are fully squeezed out.
@export_range(0.02, 1.0, 0.01) var pause_gone_pressure: float = 0.4
## How much faster the recovery and pause play at the pause gone pressure.
## 1 = no change; 3 = the recovery takes a third of its original time.
## (The downstroke itself is not sped up in this band.)
@export_range(1.0, 8.0, 0.1) var recovery_speedup: float = 3.0
## How fast the wings must be moving down to count fully as downstroke (which
## keeps its original speed while the recovery is squeezed).
## Lower = more of the downstroke keeps its original speed, with a sharper
## change of pace into the recovery; higher = only the fastest part of the
## downstroke is protected, with a softer change of pace.
@export_range(0.05, 1.0, 0.05) var downstroke_sensitivity: float = 0.25
## Flap speed (wingbeats per second, a whole beat) at full pressure.
@export_range(0.1, 3.0, 0.05) var flap_rate_hard: float = 1.0
## Loaded beat: when his wings are holding up his weight (hovering, or flying
## too slowly for the air to hold him), he has to beat faster than his lazy
## gliding flap - a 10-second beat couldn't keep 2000 lb in the air. This is
## the slowest whole beat (wingbeats per second) he'll use when the beat is
## carrying all his weight; carrying part of it, part way. Lower = a slower,
## deeper bounce (he drops further between flaps); higher = quicker, smaller
## bounces. (Never slows a beat that's already faster.)
@export_range(0.2, 3.0, 0.05) var loaded_beat_rate: float = 1.0
## How quickly flapping starts and settles back to the glide when the pen
## touches down or lifts. Higher = more sudden.
@export_range(0.5, 20.0, 0.5) var flap_engage_speed: float = 4.0
## How far a flared wing travels during a braking stroke (0 to 1).
@export_range(0.0, 1.0, 0.05) var brake_stroke_depth: float = 1.0
## Flex in braking strokes: how far the outer wing trails behind the shoulder,
## as a share of a stroke. 0 = stiff board; around 0.12 = the tips whip through
## after the arm; higher = very floppy.
@export_range(0.0, 0.4, 0.01) var brake_flex: float = 0.4
## How firmly braking strokes reach their open and closed poses. Higher =
## reaches them fully but turns around sharply; lower = softer, rounder strokes.
@export_range(1.0, 12.0, 0.5) var brake_stroke_sharpness: float = 1.5

@export_group("Fast flight beat")
## Above "Pause gone pressure", the beat blends from the original lazy flap
## into a fast-flight beat, reaching it fully at full pressure. The fast beat
## is built on the original wingbeat, changed the way fast-flying birds beat:
##   - the downstroke sweeps slightly forward and twists leading-edge down,
##     throwing air backward (thrust),
##   - the upstroke folds the wing in and sweeps it back, to cut drag,
##   - the body stays long and straight and the neck reaches forward.
## How much the wing folds in on the upstroke (0 = not at all, 1 = full tuck).
@export_range(0.0, 1.0, 0.05) var fast_upstroke_fold: float = 0.45
## How far the wing swings back on the upstroke, in degrees.
@export_range(0.0, 45.0, 0.5) var fast_upstroke_sweep: float = 18.0
## How far the wing swings forward on the downstroke, in degrees.
@export_range(0.0, 45.0, 0.5) var fast_downstroke_sweep: float = 8.0
## How far the wing twists leading-edge down on the downstroke, in degrees.
@export_range(0.0, 45.0, 0.5) var fast_downstroke_twist: float = 8.0
## How straight the body and tail stay while beating fast (0 = as relaxed as
## the lazy flap, 1 = fully straight like a spear).
@export_range(0.0, 1.0, 0.05) var fast_body_stretch: float = 0.8
## How far the neck reaches forward while beating fast (0 = not at all,
## 1 = the full spear neck used for diving).
@export_range(0.0, 1.0, 0.05) var fast_neck_stretch: float = 0.6
## How softly the fast beat changes between its downstroke shape and its
## upstroke shape. Higher = it switches quicker (crisper, but can snap);
## lower = it eases over more of the beat (smoother, but less distinct).
@export_range(1.0, 40.0, 0.5) var fast_shape_smoothing: float = 10.0
## Keeps the wings from meeting over his back at the top of the fast beat:
## the upstroke's sweep-back and fold ease off as the wing nears the top.
## 0 = no easing (wings can overlap at the top); 1 = no sweep-back or fold
## at the very top.
@export_range(0.0, 1.0, 0.05) var fast_top_clearance: float = 0.8
## The closest either wing may come to the middle line of his back during the
## fast beat, in feet (so the wings stay at least twice this far apart). If
## they'd come closer, the fast beat's upstroke fold and sweep ease off until
## they don't. 0 turns this check off.
@export_range(0.0, 6.0, 0.25) var fast_wing_margin_ft: float = 1.0
## How quickly the eased-off fold and sweep come back once there's room again,
## as a share per second. Keep it low: then it settles at the most the wings
## have room for, instead of easing off and back every single beat (which
## shows as a small wobble).
@export_range(0.1, 5.0, 0.1) var fast_clearance_recovery: float = 0.1
## How quickly the fast beat blends in and out as pressure changes.
@export_range(0.5, 20.0, 0.5) var fast_blend_speed: float = 3.0

@export_group("Flap source")
## The original flying animation doesn't beat both wings exactly alike (the
## right wing's joints differ from a mirror of the left by about 13 degrees on
## average), so one wing flaps a little higher. This picks what both wings use:
## 0 = the animation as it is (uneven), 1 = both copy the left wing,
## 2 = both copy the right wing, 3 = both use the average of the two (even).
@export_range(0, 3, 1) var wing_symmetry: int = 3
## The animation the wingbeat is taken from, and which part of it is one
## complete wingbeat (seconds). In the original clip one wingbeat runs from
## frame 0 to frame 80 at 24 frames per second = 3.333 seconds.
## IMPORTANT: change these only if you replace the flying animation.
@export var flap_clip_name: String = "flying_skeletal.3"
@export_range(0.0, 20.0, 0.001) var flap_clip_start: float = 0.0
@export_range(0.1, 20.0, 0.001) var flap_clip_length: float = 3.333

@export_group("On the ground")
## The animations for standing and running (they come with the model, like
## the flying animation). IMPORTANT: change these only if you replace them.
@export var idle_clip_name: String = "idle_skeletal.3"
@export var run_clip_name: String = "running_skeletal.3"
## The running animation's speed, in mph, when played at normal speed. It
## plays faster or slower to match how fast he's really running, so his feet
## don't slide: if they slide backwards, raise this; forwards, lower it.
@export_range(2.0, 60.0, 0.5) var run_clip_mph: float = 15.0
## Speeds (mph) between which he goes from standing (idle) to fully running.
@export_range(0.0, 20.0, 0.5) var run_starts_mph: float = 1.0
@export_range(0.5, 30.0, 0.5) var run_full_mph: float = 5.0
## The running animation never plays slower than this share of its normal
## speed (so a slow jog still looks like steps, not slow motion).
@export_range(0.1, 1.0, 0.05) var run_slowest_rate: float = 0.5
## How quickly he blends between flying and standing / running, per second.
@export_range(0.5, 20.0, 0.5) var ground_blend_speed: float = 5.0

@export_group("Ragdoll (falling limp)")
## How far each ragdoll joint can bend, in degrees (bigger = floppier).
@export_range(5.0, 90.0, 1.0) var ragdoll_joint_bend: float = 35.0
## How far each ragdoll joint can twist, in degrees.
@export_range(0.0, 90.0, 1.0) var ragdoll_joint_twist: float = 20.0
## His whole weight, in pounds (spread over the ragdoll's pieces by size).
@export_range(100.0, 20000.0, 50.0) var ragdoll_weight_lb: float = 2000.0
## How much the air and ground slow the ragdoll's pieces (higher = settles
## sooner, less bouncy).
@export_range(0.0, 5.0, 0.05) var ragdoll_damping: float = 0.4
## Getting up: seconds to blend from the limp pose back to standing.
@export_range(0.1, 3.0, 0.05) var righting_time: float = 1.0

@export_group("Body")
## How strongly the body takes the braking shape at full flare.
@export_range(0.0, 1.0, 0.05) var brake_body_strength: float = 1.0
## How much flapping relaxes the straight spear shape of the spine and tail.
## 0 = he stays spear-straight while flapping; 1 = fully relaxed at full strokes.
@export_range(0.0, 1.0, 0.05) var flap_relaxes_spear: float = 0.6
## How much of the flying animation's body motion (back, tail, legs and neck
## rippling with each wingbeat) shows in the relaxed body while flapping.
## 0 = body holds still while the wings beat; 1 = the full original motion.
@export_range(0.0, 1.0, 0.05) var flap_body_motion: float = 1.0

@export_group("Head bob while flapping")
## The effort of each wingbeat moves his head: as the wings are pulled up, the
## neck bends down and carries the head low, and on the downstroke the neck
## lifts it again. This is driven directly by how high the wings are, so it
## stays in step with them. The bend happens in the neck; the head itself keeps
## looking where he is looking (see "Head follows bob" below).
## How far the neck dips at the top of the wingbeat, in degrees of total bend
## added up along the whole neck.
@export_range(0.0, 45.0, 0.5) var head_bob_degrees: float = 17.0
## Timing of the neck behind the wings, as a share of one wingbeat.
## 0 = exactly with the wings; around 0.05 = the neck follows a moment later,
## as if carried by the effort; negative = the neck leads the wings.
@export_range(-0.25, 0.25, 0.01) var head_bob_lag: float = 0.17
## Smoothness of the bob. Higher = rounder, softer bob with no snaps.
@export_range(0, 12, 1) var head_bob_smoothing: int = 5
## Where along the neck the bob bends, separately from looking around.
## 1 = evenly along the neck; above 1 = mostly at the base near the shoulders
## (the whole neck swings down like a lever); below 1 = mostly up near the head
## (a short nod just behind the skull).
@export_range(0.2, 4.0, 0.05) var bob_neck_base_emphasis: float = 2.0
## How much the head itself tips with the bob (0 to 1).
## 0 = the head stays level and keeps looking straight where he is looking,
## while the neck carries it up and down; 1 = the head nods along with the neck.
## (This only works while "Head aim strength" under Looking is above 0.)
@export_range(0.0, 1.0, 0.05) var head_follows_bob: float = 0.0
## Which way the bob goes.
## Off = "effort": the neck dips as the wings rise and lifts as they come down.
## On = "momentum": the neck lifts as the wings rise and dips on the downstroke,
## as if the downstroke shoves the body up and the heavy head lags behind.
## The lag above still applies either way.
@export var head_bob_reversed: bool = false
## If on, the neck also copies the flying animation's own neck motion
## (which has its own, separate timing). Off = only the head bob above.
@export var neck_uses_flying_animation: bool = false
## How strongly a one-wing flare swings the tail to the side.
@export_range(0.0, 1.0, 0.05) var tail_swing_strength: float = 1.0
## If on, the tail swings toward the flared wing's side; if off, away from it.
@export var tail_swings_toward_flare: bool = true
## How quickly the body shapes follow the wings. Higher = snappier.
@export_range(1.0, 30.0, 0.5) var body_follow_speed: float = 5.0

@export_group("Looking")
## Furthest he can look to either side, in degrees (never straight back).
@export_range(0.0, 120.0, 1.0) var look_max_yaw: float = 90.0
## Furthest he can look up / down, in degrees.
@export_range(0.0, 90.0, 1.0) var look_max_up: float = 70.0
@export_range(0.0, 90.0, 1.0) var look_max_down: float = 70.0
## How fast the head turns toward the look direction (degrees per second).
@export_range(10.0, 720.0, 5.0) var look_speed: float = 240.0
## Look speed multiplier while breathing fire (below 1 = heavier sweeps).
@export_range(0.1, 1.0, 0.05) var look_speed_while_breathing: float = 0.6
## Look range multiplier while breathing fire (below 1 = narrower sweeps).
@export_range(0.1, 1.0, 0.05) var look_range_while_breathing: float = 1.0
## Share of the turn taken by the base of the neck versus near the head.
## 1 = even along the neck; above 1 = long swinging neck; below 1 = quick head glance.
@export_range(0.2, 4.0, 0.05) var neck_base_emphasis: float = 1.3
## How strictly the head itself points along the look direction (0 to 1).
## 1 keeps fire exactly on target even when a pose tips the head.
@export_range(0.0, 1.0, 0.05) var head_aim_strength: float = 1.0

# ---------------------------------------------------------------------------
# INTERNALS: no need to edit below unless changing how the blending works.
# ---------------------------------------------------------------------------

## Must match the action names exported from Blender.
const POSE_NAMES := [
	"wing_L_glide", "wing_L_open", "wing_L_tuck90", "wing_L_tuck95", "wing_L_tuckfull", "wing_L_flared",
	"wing_L_flap_up", "wing_L_flap_down", "wing_L_flap_recover", "wing_L_brake_open", "wing_L_brake_closed",
	"wing_R_glide", "wing_R_open", "wing_R_tuck90", "wing_R_tuck95", "wing_R_tuckfull", "wing_R_flared",
	"wing_R_flap_up", "wing_R_flap_down", "wing_R_flap_recover", "wing_R_brake_open", "wing_R_brake_closed",
	"spine_spear", "spine_brake", "tail_spear", "tail_brake", "tail_swing_L", "tail_swing_R",
	"legs_brake", "neck_spear", "neck_brake", "breath_inhale", "breath_exhale", "jaw_open",
]

@export_group("Knocks (body parts hitting things)")
## When a wingtip or a wing's wrist ("hand") clips something, that wing is
## knocked back toward folded, then opens again. When the head hits, it
## snaps away from what it hit. (The flight sets these; see its "Hitting
## things" settings.) How long a full knock takes to wear off (seconds) ...
@export_range(0.05, 3.0, 0.05) var knock_recover_seconds: float = 0.6
## ... and how far a full knock snaps the head, in degrees.
@export_range(0.0, 90.0, 1.0) var head_knock_deg: float = 35.0

const MODEL_PATH := "res://models/dragon_mount.glb"

var skeleton: Skeleton3D
var poses := {}            # pose name -> { bone index: Quaternion }
var rest_rot := {}         # bone index -> rest Quaternion
var group_bones := {}      # group name -> Array of bone indices

# Smoothed values (what the dragon is actually showing right now).
var _wing_l := 0.0
var _wing_r := 0.0
var _ext_l := 0.0         # smoothed wing_extend_left
var _skin: ShaderMaterial  # the skin material built from the original textures
var _tuck_reach: PackedFloat32Array = []  # left wing's reach at each step of the plain tuck blend
var _ext_r := 0.0         # smoothed wing_extend_right
var _shoulder := {}       # "L"/"R" -> the bone at the root of the arm (twist and sweep turn here)
var _phase := 0.0
var _stroke := 0.0        # 0 = gliding, 1 = flapping fully (eases in and out)
var _clip: Animation      # the original flying animation (wingbeat source)
var _clip_tracks := {}    # bone index -> rotation track in the flying animation
var _wing_depth := {}     # bone index -> 0 at the shoulder ... 1 at the wingtip (for flex)
var _wing_height: PackedFloat32Array = []  # wing height through one wingbeat, -1 (down) to 1 (up)
var _wing_fall_max := 0.0       # fastest the wings fall in the original flap (per sample step)
var _downstroke_share := 0.5    # share of the original beat that counts as downstroke
## How much of his weight his wingbeat is carrying right now, 0..1 (set by the
## flight each frame; 0 = the air holds him, 1 = the beat holds all of him).
## Used to speed up the beat when it's doing the lifting (Loaded Beat Rate).
var beat_load := 0.0
# The current beat's timing, worked out each frame: how long one whole beat
# takes (seconds) and what share of that time is downstroke.
var _beat_seconds := 1.0
var _beat_down_share := 0.5
# How much faster than normal the loaded beat is running (1 = normal).
var _beat_speedup := 1.0
var _brake := 0.0
var _spear := 0.0
var _ground := 0.0        # smoothed ground_amount
var _run := 0.0           # smoothed: 0 = standing idle, 1 = running
var _reach := 0.0         # smoothed landing_reach
var _idle_clip: Animation
var _idle_tracks := {}    # bone index -> rotation track in the idle animation
var _run_clip: Animation
var _run_tracks := {}     # bone index -> rotation track in the running animation
var _idle_t := 0.0        # where we are in the idle animation, seconds
# Ragdoll (see "Ragdoll" below): the physics pieces, while he's limp.
var ragdolling := false
var _rd_bodies := []      # [{bone, body, rel (Basis), off (Vector3)}], parents before children
var _rd_joints := []
var _rd_still := 0.0      # seconds the pieces have been (nearly) still
var _righting := 0.0      # 1 -> 0 while blending from the limp pose back to standing
var _rd_pose := {}        # bone -> pose rotation when he started getting up
var _run_t := 0.0         # where we are in the running animation, seconds
var _fast := 0.0          # how far into the fast-flight beat, 0 to 1 (smoothed)
var _mirror_bone := {}    # wing bone -> its twin on the other wing
var _clear_scale := 1.0   # how much of the fast upstroke fold/sweep the wings have room for
var _mid_bone := -1       # a spine bone on the middle line of his back
var _fast_down := 0.5     # fast beat: 1 = downstroke shape, 0 = upstroke shape (smoothed)
var _dive := 0.0
var _swing := 0.0
var _look_yaw := 0.0
var _look_pitch := 0.0
# Knocks (see knock()): how far each wing is knocked toward folded (0..1),
# and how far the head is snapped (degrees: x = toward his left, y = up).
var _knock_l := 0.0
var _knock_r := 0.0
var _knock_head := Vector2.ZERO

# Body directions in skeleton space, measured from the rest pose.
var _fwd := Vector3.FORWARD
var _up := Vector3.UP
var _neck_bones: Array = []
var _head := -1
var _snout_local := Vector3.FORWARD
var _mouth_bone := -1


func _ready() -> void:
	var model: Node3D = load(MODEL_PATH).instantiate()
	add_child(model)
	skeleton = model.find_children("*", "Skeleton3D", true, false)[0]
	_build_skin(model)
	# The imported AnimationPlayer must not fight our posing.
	for ap in model.find_children("*", "AnimationPlayer", true, false):
		ap.stop()
		ap.active = false
		_read_poses(ap)
		if _idle_clip == null:
			_idle_clip = _find_clip(ap, idle_clip_name)
		if _run_clip == null:
			_run_clip = _find_clip(ap, run_clip_name)
		if ap.has_animation(flap_clip_name):
			_clip = ap.get_animation(flap_clip_name)
		else:
			# Godot may tidy the name on import (for example, the dot in
			# "flying_skeletal.3"), so also accept a name that starts the same way.
			var stem := flap_clip_name.get_slice(".", 0)
			for a in ap.get_animation_list():
				if str(a).begins_with(stem):
					_clip = ap.get_animation(a)
					break
	if _clip != null:
		for t in _clip.get_track_count():
			if _clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				var idx := skeleton.find_bone(str(_clip.track_get_path(t).get_concatenated_subnames()))
				if idx >= 0:
					_clip_tracks[idx] = t
	else:
		push_warning("DragonRig: flying animation '%s' not found; open wings won't flap." % flap_clip_name)
	_idle_tracks = _clip_track_map(_idle_clip)
	_run_tracks = _clip_track_map(_run_clip)
	if _idle_clip == null or _run_clip == null:
		push_warning("DragonRig: idle or running animation not found; he won't animate on the ground.")
	for i in skeleton.get_bone_count():
		rest_rot[i] = skeleton.get_bone_rest(i).basis.get_rotation_quaternion()
	_build_groups()
	_measure_body()
	_measure_wing_depth()
	_find_shoulders()
	_pair_wing_bones()
	# The wings' common parent bone sits on his back's middle line.
	_mid_bone = skeleton.get_bone_parent(group_bones["wing_L"][0])
	_measure_tuck_curve()
	_measure_wingbeat_height()
	# One summary line in the Output panel, handy for spotting a bad re-export.
	var counts := []
	for g in group_bones.keys():
		counts.append("%s %d" % [g, group_bones[g].size()])
	print("DragonRig: %d of %d poses loaded; bones per group: %s; forward %s, up %s, neck joints %d; wingbeat from '%s' (%d bone tracks)" % [poses.size(), POSE_NAMES.size(), ", ".join(counts), _fwd, _up, _neck_bones.size(), _clip.resource_name if _clip else "none", _clip_tracks.size()])


## Finds an animation by name. (Godot may tidy the name on import, for
## example the dot in "idle_skeletal.3", so a name that starts the same way
## also counts.)
func _find_clip(ap: AnimationPlayer, clip_name: String) -> Animation:
	if ap.has_animation(clip_name):
		return ap.get_animation(clip_name)
	var stem := clip_name.get_slice(".", 0)
	for a in ap.get_animation_list():
		if str(a).begins_with(stem):
			return ap.get_animation(a)
	return null


## bone index -> rotation track, for one animation.
func _clip_track_map(clip: Animation) -> Dictionary:
	var out := {}
	if clip == null:
		return out
	for t in clip.get_track_count():
		if clip.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var idx := skeleton.find_bone(str(clip.track_get_path(t).get_concatenated_subnames()))
			if idx >= 0:
				out[idx] = t
	return out


## Reads frame 0 of each pose animation into a bone -> rotation table.
func _read_poses(ap: AnimationPlayer) -> void:
	for pose_name in POSE_NAMES:
		if not ap.has_animation(pose_name):
			push_warning("DragonRig: pose '%s' is missing from the model." % pose_name)
			continue
		var anim: Animation = ap.get_animation(pose_name)
		var table := {}
		for t in anim.get_track_count():
			if anim.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			var bone_name := str(anim.track_get_path(t).get_concatenated_subnames())
			var idx := skeleton.find_bone(bone_name)
			if idx >= 0 and anim.track_get_key_count(t) > 0:
				table[idx] = anim.track_get_key_value(t, 0)
		poses[pose_name] = table


## Sorts the skeleton's bones into body groups by name and family tree.
## (Godot's importer stores every bone in every pose, so the poses themselves
## can't tell us which bones belong to which part.)
func _build_groups() -> void:
	group_bones["wing_L"] = _family(find_bone_prefix("l_clavicle"))
	group_bones["wing_R"] = _family(find_bone_prefix("r_clavicle"))
	group_bones["spine"] = _numbered("spine_%02d", 1, 8) + [find_bone_prefix("hips")]
	group_bones["tail"] = _numbered("tail_%02d", 1, 30)
	group_bones["legs"] = _family(find_bone_prefix("l_hipClav")) + _family(find_bone_prefix("r_hipClav"))
	group_bones["neck"] = _numbered("neck_%02d", 1, 11) + [find_bone_prefix("head")]
	group_bones["jaw"] = [find_bone_prefix("jaw_01")]


## Works out how high the wings are at each moment of the flying animation's
## wingbeat (64 samples), smoothed, from -1 (lowest) to 1 (highest).
## This drives the head bob, so the head moves in step with the wings.
func _measure_wingbeat_height() -> void:
	const N := 64
	_wing_height.resize(N)
	if _clip == null:
		return
	var arm := find_bone_prefix("l_forearm")  # the upper arm bone of the left wing
	var chain: Array = []
	var b := arm
	while b >= 0:
		chain.push_front(b)
		b = skeleton.get_bone_parent(b)
	var raw := []
	for i in N:
		var t := flap_clip_start + float(i) / N * flap_clip_length
		var g := Transform3D.IDENTITY
		for c in chain:
			var r: Quaternion = rest_rot[c]
			if group_bones["wing_L"].has(c) and _clip_tracks.has(c):
				r = _clip.rotation_track_interpolate(_clip_tracks[c], t)
			g = g * Transform3D(Basis(r), skeleton.get_bone_rest(c).origin)
		raw.append((g.basis * Vector3.UP).dot(_up))
	var lo: float = raw.min()
	var hi: float = raw.max()
	for i in N:
		_wing_height[i] = lerpf(-1.0, 1.0, (raw[i] - lo) / maxf(hi - lo, 0.0001))
	# How fast the wings ever fall, and what share of the beat is downstroke.
	_wing_fall_max = 0.0
	for i in N:
		_wing_fall_max = maxf(_wing_fall_max, _wing_height[posmod(i - 1, N)] - _wing_height[(i + 1) % N])
	var down_total := 0.0
	for i in N:
		down_total += _downstroke_amount(float(i) / N)
	_downstroke_share = clampf(down_total / N, 0.05, 0.95)


## The wing height at a point in the wingbeat, smoothed by averaging nearby samples.
func _wing_height_at(ph: float) -> float:
	var n := _wing_height.size()
	if n == 0:
		return 0.0
	var x := fposmod(ph, 1.0) * n
	var total := 0.0
	var count := 0
	for k in range(-head_bob_smoothing, head_bob_smoothing + 1):
		var j := int(floorf(x)) + k
		var f := x - floorf(x)
		total += lerpf(_wing_height[posmod(j, n)], _wing_height[posmod(j + 1, n)], f)
		count += 1
	return total / count


## How far out along the wing each wing bone sits (0 at the shoulder, 1 at the
## farthest wingtip), measured by distance in the rest pose. Used for flex.
func _measure_wing_depth() -> void:
	for side in ["wing_L", "wing_R"]:
		var bones: Array = group_bones[side]
		var root: Vector3 = skeleton.get_bone_global_rest(bones[0]).origin
		var far := 0.001
		for b in bones:
			far = maxf(far, skeleton.get_bone_global_rest(b).origin.distance_to(root))
		for b in bones:
			_wing_depth[b] = skeleton.get_bone_global_rest(b).origin.distance_to(root) / far


## Measures how far the left wing reaches out at each step of the plain
## glide-to-tuck blend, so the tuck can be remapped to close evenly.
## (Both wings are mirror images, so the left wing's curve serves both.)
func _measure_tuck_curve() -> void:
	const N := 40
	_tuck_reach.resize(N + 1)
	var bones: Array = group_bones["wing_L"]
	if not poses.has("wing_L_glide") or not poses.has("wing_L_tuck90"):
		return
	var left_axis := _up.cross(_fwd).normalized()
	var root_origin: Vector3 = skeleton.get_bone_global_rest(bones[0]).origin
	for i in N + 1:
		var t := float(i) / N
		var g := {}
		var reach := -1e9
		for b in bones:  # parents come before children in this list
			var parent := skeleton.get_bone_parent(b)
			var pg: Transform3D = g[parent] if g.has(parent) else skeleton.get_bone_global_rest(parent)
			var qa: Quaternion = poses["wing_L_glide"].get(b, rest_rot[b])
			var qb: Quaternion = poses["wing_L_tuck90"].get(b, rest_rot[b])
			g[b] = pg * Transform3D(Basis(qa.slerp(qb, t)), skeleton.get_bone_rest(b).origin)
			reach = maxf(reach, (g[b].origin - root_origin).dot(left_axis))
		_tuck_reach[i] = reach


## The blend amount that makes the wing's reach shrink evenly: for a pad value
## u (0 to 1), finds the blend at which the reach has dropped by that share.
## The measured reach can grow a little early in the blend before it shrinks,
## so the search uses the smallest reach seen so far at each step. That keeps
## the answer moving steadily from 0 instead of jumping ahead.
func _even_tuck(u: float) -> float:
	var n := _tuck_reach.size() - 1
	if n < 1 or u <= 0.0:
		return 0.0 if u <= 0.0 else u
	if u >= 1.0:
		return 1.0
	var r0: float = _tuck_reach[0]
	var r1: float = _tuck_reach[n]
	if absf(r0 - r1) < 1e-6:
		return u
	var want := lerpf(r0, r1, u)
	var lowest := r0
	for i in n:
		var a := lowest
		var b := minf(lowest, float(_tuck_reach[i + 1]))
		if b <= want:
			var f := 1.0 if absf(a - b) < 1e-6 else (a - want) / (a - b)
			return (float(i) + clampf(f, 0.0, 1.0)) / n
		lowest = b
	return 1.0


## Builds the skin material from the original textures and puts it on every
## mesh of the model. If a texture is missing (for example, Godot hasn't
## imported it yet), the model keeps the material it came with.
const SKIN_TEXTURES := {
	"color_tex": "res://models/textures/dragon_color.png",
	"shine_tex": "res://models/textures/dragon_shine.png",
	"normal_tex": "res://models/textures/dragon_normal.png",
	"occlusion_tex": "res://models/textures/dragon_occlusion.png",
}

func _build_skin(model: Node) -> void:
	var mat := ShaderMaterial.new()
	mat.shader = load("res://scripts/dragon_skin.gdshader")
	for param in SKIN_TEXTURES:
		var path: String = SKIN_TEXTURES[param]
		if not ResourceLoader.exists(path):
			push_warning("DragonRig: skin texture %s not found (click the Godot editor so it imports the textures); keeping the model's own material." % path)
			return
		mat.set_shader_parameter(param, load(path))
	_skin = mat
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat
	_update_skin()


## Copies the Skin settings into the material.
func _update_skin() -> void:
	if _skin == null:
		return
	_skin.set_shader_parameter("color_tint", Vector3(skin_tint.r, skin_tint.g, skin_tint.b))
	_skin.set_shader_parameter("alpha_cutoff", skin_alpha_cutoff)
	_skin.set_shader_parameter("shine_strength", skin_shine)
	_skin.set_shader_parameter("roughness_shift", skin_roughness_shift)
	_skin.set_shader_parameter("normal_strength", skin_bumps)
	_skin.set_shader_parameter("occlusion_strength", skin_crease_shadows)


## A bone plus every bone below it in the skeleton.
func _family(root: int) -> Array:
	var out := [root]
	var i := 0
	while i < out.size():
		for c in skeleton.get_bone_children(out[i]):
			out.append(c)
		i += 1
	return out


## Bones named like spine_01, spine_02, ... (each with its Blender number suffix).
func _numbered(pattern: String, first: int, last: int) -> Array:
	var out := []
	for n in range(first, last + 1):
		var b := find_bone_prefix(pattern % n + ".")
		if b < 0:
			b = find_bone_prefix(pattern % n)
		if b >= 0:
			out.append(b)
	return out


## Finds a bone whose name starts with the given text (names carry Blender number suffixes).
func find_bone_prefix(prefix: String) -> int:
	for i in skeleton.get_bone_count():
		if skeleton.get_bone_name(i).begins_with(prefix):
			return i
	return -1


## Finds the bone at the root of each arm ("l_shoulder" / "r_shoulder", not
## the "shoulderTwist" helper bones), where wing twist and sweep are applied.
func _find_shoulders() -> void:
	for side in ["L", "R"]:
		var want := ("l" if side == "L" else "r") + "_shoulder"
		for i in skeleton.get_bone_count():
			var n := skeleton.get_bone_name(i)
			if n.begins_with(want) and not n.contains("Twist"):
				_shoulder[side] = i
				break


## Works out which way is forward and up for this skeleton, and the neck order.
func _measure_body() -> void:
	var head := find_bone_prefix("head")
	var hips := find_bone_prefix("hips")
	var lsh := find_bone_prefix("l_shoulder")
	var rsh := find_bone_prefix("r_shoulder")
	_fwd = (skeleton.get_bone_global_rest(head).origin - skeleton.get_bone_global_rest(hips).origin).normalized()
	var left := (skeleton.get_bone_global_rest(lsh).origin - skeleton.get_bone_global_rest(rsh).origin).normalized()
	_up = _fwd.cross(left).normalized()
	_fwd = left.cross(_up).normalized()  # make forward exactly level with the body
	_head = head
	_neck_bones.clear()
	for i in range(1, 12):
		var b := find_bone_prefix("neck_%02d" % i)
		if b >= 0:
			_neck_bones.append(b)
	# The snout direction in the head's own space: from the head joint to between the nostrils.
	var nose := (skeleton.get_bone_global_rest(find_bone_prefix("l_nose")).origin + skeleton.get_bone_global_rest(find_bone_prefix("r_nose")).origin) * 0.5
	var head_rest := skeleton.get_bone_global_rest(head)
	_snout_local = (head_rest.basis.inverse() * (nose - head_rest.origin)).normalized()
	_mouth_bone = find_bone_prefix("fireBreath")


func _process(delta: float) -> void:
	if skeleton == null:
		return
	if ragdolling:
		_ragdoll_write(delta)
		_apply_look_none()
		return
	_update_smoothing(delta)
	# Body first (the wings hang from it).
	var body := {}
	_pose_body(body)
	for b in body.keys():
		skeleton.set_bone_pose_rotation(b, body[b])
	# Then the wings. During the fast beat, check that the wings stay clear of
	# each other over his back; if they don't, ease off the fast beat's
	# upstroke fold and sweep a step at a time until they do. (It eases back
	# up slowly afterwards; see "Fast wing margin ft".)
	for attempt in 12:
		var rot := {}
		_pose_wing(rot, "L", _wing_l, _ext_l)
		_pose_wing(rot, "R", _wing_r, _ext_r)
		for b in rot.keys():
			skeleton.set_bone_pose_rotation(b, rot[b])
		_apply_wing_steering()
		if _fast < 0.001 or _clear_scale <= 0.0 or fast_wing_margin_ft <= 0.0 or _wing_gap_ft() >= fast_wing_margin_ft:
			break
		_clear_scale = maxf(0.0, _clear_scale - 0.05)
	# (Which bones the flying pose set this frame - the rest are put back to
	# their rest pose before the standing/running clips blend in.)
	var posed := body.duplicate()
	for side in ["L", "R"]:
		for b in group_bones.get("wing_" + side, []):
			posed[b] = true
	_apply_ground(posed)
	_apply_righting(delta)
	_apply_look()


## A body part hit something (called by the flight). kind: "wingtip",
## "hand" (a wing's wrist), "head" or "foot"; side: "L" or "R" (wings and
## feet); amount: 0..1, how hard (1 = as hard as can be shrugged off);
## away: the world direction the hit pushed it (away from what it hit).
## A wing is knocked back toward folded; the head snaps away. (Feet show
## nothing of their own: the jolt to his whole body is the flight's.)
func knock(kind: String, side: String, amount: float, away: Vector3) -> void:
	amount = clampf(amount, 0.0, 1.0)
	match kind:
		"wingtip", "hand":
			if side == "L":
				_knock_l = maxf(_knock_l, amount)
			else:
				_knock_r = maxf(_knock_r, amount)
		"head":
			if skeleton == null:
				return
			# (The push in his own directions: sideways turns the head, up
			# or down tips it.)
			var local := (skeleton.global_transform.basis.inverse() * away).normalized()
			var left := _up.cross(_fwd).normalized()
			var snap := Vector2(local.dot(left), local.dot(_up)) * head_knock_deg * amount
			if snap.length() > _knock_head.length():
				_knock_head = snap


## How close the nearest part of either wing (shoulder area skipped) is to the
## middle line of his back, in feet. The wings would meet at 0.
func _wing_gap_ft() -> float:
	var xf := skeleton.global_transform
	var left_axis := (xf.basis * _up.cross(_fwd)).normalized()
	var mid := xf * skeleton.get_bone_global_pose(_mid_bone).origin if _mid_bone >= 0 else xf.origin
	var gap := 1e9
	for side in ["wing_L", "wing_R"]:
		var outward := left_axis if side == "wing_L" else -left_axis
		for b in group_bones[side]:
			if _wing_depth.get(b, 0.0) < 0.25:
				continue
			var p := xf * skeleton.get_bone_global_pose(b).origin
			gap = minf(gap, (p - mid).dot(outward) / 0.3048)
	return gap


func _update_smoothing(delta: float) -> void:
	var kw := 1.0 - exp(-wing_follow_speed * delta)
	# (A knocked wing is pushed toward folded - and not reaching out - by how
	# hard it was knocked, wearing off over Knock Recover Seconds.)
	var wear := delta / maxf(knock_recover_seconds, 0.01)
	_knock_l = move_toward(_knock_l, 0.0, wear)
	_knock_r = move_toward(_knock_r, 0.0, wear)
	_knock_head = _knock_head.move_toward(Vector2.ZERO, head_knock_deg * wear)
	_wing_l = lerpf(_wing_l, lerpf(clampf(wing_left, -1.0, 1.0), 1.0, _knock_l), kw)
	_wing_r = lerpf(_wing_r, lerpf(clampf(wing_right, -1.0, 1.0), 1.0, _knock_r), kw)
	_ext_l = lerpf(_ext_l, clampf(wing_extend_left, 0.0, 1.0) * (1.0 - _knock_l), kw)
	_ext_r = lerpf(_ext_r, clampf(wing_extend_right, 0.0, 1.0) * (1.0 - _knock_r), kw)
	# Flapping: pressure at or above the flap start pressure gives full strokes.
	var touching := flap_pressure >= flap_start_pressure and flap_pressure > 0.0
	var ke := 1.0 - exp(-flap_engage_speed * delta)
	_stroke = lerpf(_stroke, 1.0 if touching else 0.0, ke)
	# One stroke clock for both wings. It keeps running briefly while the wings
	# settle, so a stroke never freezes halfway.
	_work_out_beat_timing()
	if _stroke > 0.01:
		_phase = fposmod(_phase + delta * _beat_speed(flap_pressure, _phase) * _beat_speedup, 1.0)
	# Fast-flight beat: blends in over the top pressure band, while flapping.
	var band4 := clampf((flap_pressure - pause_gone_pressure) / maxf(1.0 - pause_gone_pressure, 0.001), 0.0, 1.0)
	_fast = lerpf(_fast, band4 * _stroke, 1.0 - exp(-fast_blend_speed * delta))
	_clear_scale = move_toward(_clear_scale, 1.0, fast_clearance_recovery * delta)
	# Which half of the beat the wing is in, eased so the fast beat's shape
	# changes smoothly instead of switching in one frame.
	var n_h := _wing_height.size()
	var down_target := 0.5
	if n_h > 0 and _wing_fall_max > 0.0:
		var e := 1.0 / n_h
		var fall := _wing_height_raw_at(_phase - e) - _wing_height_raw_at(_phase + e)
		down_target = smoothstep(-0.5, 0.5, fall / _wing_fall_max)
	_fast_down = lerpf(_fast_down, down_target, 1.0 - exp(-fast_shape_smoothing * delta))
	# On the ground: blend toward standing / running, and run the clocks.
	var kg := 1.0 - exp(-ground_blend_speed * delta)
	_ground = lerpf(_ground, clampf(ground_amount, 0.0, 1.0), kg)
	_run = lerpf(_run, smoothstep(run_starts_mph, maxf(run_full_mph, run_starts_mph + 0.1), ground_speed_mph), kg)
	_reach = lerpf(_reach, clampf(landing_reach, 0.0, 1.0), kg)
	if _idle_clip:
		_idle_t = fposmod(_idle_t + delta, _idle_clip.length)
	if _run_clip:
		var rate := maxf(ground_speed_mph / maxf(run_clip_mph, 0.1), run_slowest_rate)
		_run_t = fposmod(_run_t + delta * rate, _run_clip.length)
	var kb := 1.0 - exp(-body_follow_speed * delta)
	var flare_l := clampf(-_wing_l, 0.0, 1.0)
	var flare_r := clampf(-_wing_r, 0.0, 1.0)
	var stroke := _stroke
	_brake = lerpf(_brake, maxf(flare_l, flare_r) * brake_body_strength, kb)
	_dive = lerpf(_dive, minf(clampf(_wing_l, 0.0, 1.0), clampf(_wing_r, 0.0, 1.0)), kb)
	_spear = lerpf(_spear, (1.0 - _brake) * (1.0 - flap_relaxes_spear * stroke * (1.0 - fast_body_stretch * _fast)), kb)
	var swing := (flare_l - flare_r) * tail_swing_strength * (1.0 if tail_swings_toward_flare else -1.0)
	_swing = lerpf(_swing, swing, kb)
	# Look: limits and speed change while breathing fire.
	var range_mult := look_range_while_breathing if is_breathing_fire else 1.0
	var yaw_t := clampf(look_yaw_target, -look_max_yaw * range_mult, look_max_yaw * range_mult)
	var pitch_t := clampf(look_pitch_target, -look_max_down * range_mult, look_max_up * range_mult)
	var step := look_speed * (look_speed_while_breathing if is_breathing_fire else 1.0) * delta
	_look_yaw = move_toward(_look_yaw, yaw_t, step)
	_look_pitch = move_toward(_look_pitch, pitch_t, step)


## How fast the wingbeat clock runs (share of a beat per second) at this
## pressure and this point in the beat. See the "Flapping" settings above.
func _beat_speed(pressure: float, ph: float) -> float:
	var t := flap_start_pressure
	var band3 := clampf((pressure - t) / maxf(pause_gone_pressure - t, 0.001), 0.0, 1.0)
	var band4 := clampf((pressure - pause_gone_pressure) / maxf(1.0 - pause_gone_pressure, 0.001), 0.0, 1.0)
	band3 = band3 * band3 * (3.0 - 2.0 * band3)  # ease in and out
	# Band 3: the recovery and pause play faster; the downstroke does not.
	var rec_mult := lerpf(1.0, recovery_speedup, band3)
	# Band 4: the whole beat speeds up. The base speed at full pressure is
	# worked out so one complete beat takes exactly 1 / flap_rate_hard seconds.
	var base_full := flap_rate_hard * (_downstroke_share + (1.0 - _downstroke_share) / recovery_speedup)
	var base := lerpf(flap_rate_light, maxf(base_full, flap_rate_light), band4)
	# How much this point of the beat is downstroke (1) or recovery/pause (0).
	var down := _downstroke_amount(ph)
	return base * lerpf(rec_mult, 1.0, down)


## Works out how long one whole beat takes at the current pressure, what share
## of that time is downstroke, and how much the loaded beat speeds it up.
## (Steps through the beat in 96 pieces, timing each at its own speed.)
func _work_out_beat_timing() -> void:
	var n := 96
	var total := 0.0
	var down_time := 0.0
	for i in n:
		var ph := (i + 0.5) / n
		var dt := (1.0 / n) / maxf(_beat_speed(flap_pressure, ph), 0.001)
		total += dt
		down_time += _downstroke_amount(ph) * dt
	_beat_down_share = clampf(down_time / maxf(total, 0.001), 0.05, 1.0)
	# Speed the beat up (never slow it) toward the loaded beat rate, as far as
	# his wings are carrying his weight.
	var needed := maxf(total * loaded_beat_rate, 1.0)
	_beat_speedup = lerpf(1.0, needed, clampf(beat_load, 0.0, 1.0))
	_beat_seconds = total / _beat_speedup


## The wingbeat's push right now compared with its average over a whole beat.
## The push comes in the downstroke, so this is high (around 2 to 3) while the
## wings sweep down and 0 while they come back up or pause; averaged over a
## beat it is exactly 1. The flight multiplies the beat's force by it, so the
## average force stays the same while he bounces.
func beat_pulse() -> float:
	return _downstroke_amount(_phase) / _beat_down_share


## 1 where the wings are clearly moving down in the original flap, 0 where
## they are rising or pausing, blended smoothly in between.
func _downstroke_amount(ph: float) -> float:
	var n := _wing_height.size()
	if n == 0 or _wing_fall_max <= 0.0:
		return 1.0
	var e := 1.0 / n
	var fall := _wing_height_raw_at(ph - e) - _wing_height_raw_at(ph + e)
	return smoothstep(0.0, downstroke_sensitivity * _wing_fall_max, fall)


## The wing height at a point in the beat, without the head-bob smoothing.
func _wing_height_raw_at(ph: float) -> float:
	var n := _wing_height.size()
	var x := fposmod(ph, 1.0) * n
	var j := int(floorf(x))
	return lerpf(_wing_height[posmod(j, n)], _wing_height[posmod(j + 1, n)], x - floorf(x))


## Writes one wing's bone rotations into `rot`.
func _pose_wing(rot: Dictionary, side: String, v: float, extend: float) -> void:
	var p := "wing_%s_" % side
	var tuck := clampf(v, 0.0, 1.0)
	var flare := clampf(-v, 0.0, 1.0)
	var bones: Array = group_bones["wing_" + side]
	# 1) The open shape: glide, or flared for braking.
	var base: Dictionary = _mix(bones, poses[p + "glide"], poses[p + "flared"], flare)
	# Reaching out (the outer wing of a one-wing roll): blend toward fully open.
	# A wing that is partly tucked can still reach out as it unfolds.
	if extend > 0.001:
		base = _mix(bones, base, poses[p + "open"], extend * (1.0 - tuck))
	# 2) The wingbeat on that open shape: the original wingbeat for open wings,
	# braking strokes for flared ones. The beat keeps going while the wing
	# folds, and only fades out near the full tuck (see "Flap fade" settings).
	var fade := 1.0 - smoothstep(flap_fade_start, maxf(flap_fade_end, flap_fade_start + 0.01), tuck)
	var stroke_amount := _stroke * fade
	if stroke_amount > 0.001:
		var normal := _clip_wingbeat(bones, _phase, side)
		var brake_stroke := _brake_wingbeat(bones, p, _phase)
		var target := _mix(bones, normal, brake_stroke, flare)
		base = _mix(bones, base, target, stroke_amount)
	# 3) The fold, laid on top of whatever the wing is doing: each bone gets the
	# same turn that takes it from the glide pose to the tucked pose. So a
	# half-tucked wing that is still beating beats half-folded.
	# The fast beat adds its own fold on the upstroke (fading as he tucks).
	var fold_amount := tuck
	if _fast > 0.001 and stroke_amount > 0.001:
		var up := (1.0 - _fast_down) * _fast_top_ease()
		fold_amount = clampf(tuck + _fast * fast_upstroke_fold * up * stroke_amount * (1.0 - tuck), 0.0, 1.0)
	if fold_amount > 0.0005:
		# Remapped so the wing's reach shrinks evenly as the value rises.
		var blend := lerpf(fold_amount, _even_tuck(fold_amount), tuck_evenness)
		for b in bones:
			var qg: Quaternion = poses[p + "glide"].get(b, rest_rot[b])
			var qt: Quaternion = poses[p + "tuck90"].get(b, rest_rot[b])
			var fold := Quaternion.IDENTITY.slerp((qg.inverse() * qt).normalized(), blend)
			base[b] = (base[b] * fold).normalized()
	for b in bones:
		rot[b] = base[b]


## The original flying animation's wingbeat at a point in the stroke (0 to 1).
## Read straight from the clip, so every joint keeps its own natural timing
## and the wing bends and follows through instead of moving as one board.
## "side" is "L" or "R" for a wing (so Wing Symmetry can apply), or "" for
## the body.
func _clip_wingbeat(bones: Array, ph: float, side: String = "") -> Dictionary:
	var out := {}
	var t := flap_clip_start + ph * flap_clip_length
	for b in bones:
		var own := _clip_rot(b, t)
		if side == "" or wing_symmetry == 0 or not _mirror_bone.has(b):
			out[b] = own
			continue
		var other: int = _mirror_bone[b]
		var mirrored := _mirror_move(other, b, _clip_rot(other, t))
		var use_own := (wing_symmetry == 1 and side == "L") or (wing_symmetry == 2 and side == "R")
		if use_own:
			out[b] = own
		elif wing_symmetry == 3:
			out[b] = own.slerp(mirrored, 0.5)
		else:
			out[b] = mirrored
	return out


## On the ground: blends every bone from its flying pose toward the idle
## (standing) or running animation. (The head can still look around after.)
##
## "posed" lists the bones the flying pose set this frame. Every other bone
## (the root, pelvis, and so on - bones flying never moves) starts from its
## rest pose each frame. (Before, those bones kept the last standing/running
## frame after take-off, because nothing else ever set them back: the pelvis
## stayed tipped and his whole body flew tilted until the game restarted.)
func _apply_ground(posed: Dictionary) -> void:
	var clips := _idle_clip != null or _run_clip != null
	for b in skeleton.get_bone_count():
		var base: Quaternion = skeleton.get_bone_pose_rotation(b) if posed.has(b) else rest_rot[b]
		if _ground < 0.001 or not clips:
			if not posed.has(b):
				skeleton.set_bone_pose_rotation(b, base)
			continue
		var stand: Quaternion = _idle_clip.rotation_track_interpolate(_idle_tracks[b], _idle_t) if (_idle_clip and _idle_tracks.has(b)) else rest_rot[b]
		var run: Quaternion = _run_clip.rotation_track_interpolate(_run_tracks[b], _run_t) if (_run_clip and _run_tracks.has(b)) else rest_rot[b]
		var on_feet := stand.slerp(run, _run)
		skeleton.set_bone_pose_rotation(b, base.slerp(on_feet, _ground).normalized())


# ---------------------------------------------------------------------------
# RAGDOLL
# ---------------------------------------------------------------------------
# When he falls limp (running off a cliff), his body is handed to the physics
# engine: about twenty capsules (trunk, neck, head, tail, legs, wing arms),
# each tied to its neighbour by a bendy joint. Every frame the skeleton copies
# how the capsules lie. The capsules are separate, unscaled bodies in the
# world (the model itself is imported at 0.15 scale, which the physics engine
# doesn't handle well), and they only collide with the world (layer 1), never
# with each other.
#
# Each piece: [bone it moves, bone where it ends, radius in meters, parent piece].
# IMPORTANT: these names must match the skeleton's bones (without the ".N"
# number Blender adds). Change them only if the model's bones change.
const RAGDOLL_PIECES := [
	["pelvis", "spine_03", 0.5, ""],
	["spine_03", "spine_06", 0.5, "pelvis"],
	["spine_06", "neck_02", 0.45, "spine_03"],
	["neck_02", "neck_06", 0.22, "spine_06"],
	["neck_06", "neck_10", 0.2, "neck_02"],
	["neck_10", "head", 0.2, "neck_06"],
	["head", "jaw_02", 0.25, "neck_10"],
	["tail_01", "tail_05", 0.3, "pelvis"],
	["tail_05", "tail_10", 0.22, "tail_01"],
	["tail_10", "tail_15", 0.17, "tail_05"],
	["tail_15", "tail_21", 0.12, "tail_10"],
	["tail_21", "tail_27", 0.09, "tail_15"],
	["tail_27", "tail_30", 0.07, "tail_21"],
	["l_hip", "l_knee", 0.15, "pelvis"],
	["l_knee", "l_ankle", 0.12, "l_hip"],
	["l_ankle", "l_ball", 0.1, "l_knee"],
	["r_hip", "r_knee", 0.15, "pelvis"],
	["r_knee", "r_ankle", 0.12, "r_hip"],
	["r_ankle", "r_ball", 0.1, "r_knee"],
	["l_shoulder", "l_forearm", 0.15, "spine_06"],
	["l_forearm", "l_hand", 0.12, "l_shoulder"],
	["r_shoulder", "r_forearm", 0.15, "spine_06"],
	["r_forearm", "r_hand", 0.12, "r_shoulder"],
]


## A bone by its plain name ("l_hip" matches "l_hip.160" but not "l_hipClav").
func _bone_named(stem: String) -> int:
	for i in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(i)
		if n == stem or (n.begins_with(stem) and n.length() > stem.length() and n.substr(stem.length(), 1) in [".", "_"] and n.substr(stem.length() + 1).is_valid_int()):
			return i
	return -1


## A bone's place in the world (rotation without the model's scale).
func _bone_world(b: int) -> Transform3D:
	var t := skeleton.global_transform * skeleton.get_bone_global_pose(b)
	return Transform3D(t.basis.orthonormalized(), t.origin)


## Goes limp: builds the physics pieces where his bones are now, all moving
## at "velocity" (meters per second), and hands his body over to them.
func start_ragdoll(velocity: Vector3) -> void:
	if ragdolling:
		return
	ragdolling = true
	_rd_still = 0.0
	var by_name := {}
	var total_vol := 0.0
	var pieces := []
	for pc in RAGDOLL_PIECES:
		var b := _bone_named(pc[0])
		var e := _bone_named(pc[1])
		if b < 0 or e < 0:
			continue
		var a := _bone_world(b).origin
		var z := _bone_world(e).origin
		var length := maxf(a.distance_to(z), 0.05)
		var r: float = pc[2]
		total_vol += r * r * length
		pieces.append([pc, b, a, z, length])
	var kg := ragdoll_weight_lb * 0.4536
	for item in pieces:
		var pc: Array = item[0]
		var b: int = item[1]
		var a: Vector3 = item[2]
		var z: Vector3 = item[3]
		var length: float = item[4]
		var r: float = pc[2]
		var body := RigidBody3D.new()
		body.collision_layer = 2
		body.collision_mask = 1
		body.mass = maxf(kg * (r * r * length) / maxf(total_vol, 0.0001), 1.0)
		body.linear_damp = ragdoll_damping
		body.angular_damp = ragdoll_damping * 2.0
		var shape := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = r
		cap.height = maxf(length + 2.0 * r, 2.0 * r + 0.01)
		shape.shape = cap
		body.add_child(shape)
		# The body lies along the bone: its Y axis from bone start to end.
		var dir := (z - a).normalized()
		var side := dir.cross(Vector3.UP)
		if side.length() < 0.01:
			side = dir.cross(Vector3.RIGHT)
		var basis_b := Basis(side.normalized(), dir, side.cross(dir).normalized()).orthonormalized()
		get_tree().current_scene.add_child(body)
		body.global_transform = Transform3D(basis_b, (a + z) * 0.5)
		body.linear_velocity = velocity
		var bw := _bone_world(b)
		_rd_bodies.append({"bone": b, "body": body, "rel": basis_b.inverse() * bw.basis, "off": body.global_transform.affine_inverse() * bw.origin})
		by_name[pc[0]] = body
		if pc[3] != "" and by_name.has(pc[3]):
			var j := ConeTwistJoint3D.new()
			get_tree().current_scene.add_child(j)
			j.global_transform = Transform3D(basis_b, a)
			j.set_param(ConeTwistJoint3D.PARAM_SWING_SPAN, deg_to_rad(ragdoll_joint_bend))
			j.set_param(ConeTwistJoint3D.PARAM_TWIST_SPAN, deg_to_rad(ragdoll_joint_twist))
			j.node_a = j.get_path_to(by_name[pc[3]])
			j.node_b = j.get_path_to(body)
			_rd_joints.append(j)


## True once the ragdoll has lain (nearly) still for a moment.
func ragdoll_settled() -> bool:
	return ragdolling and _rd_still > 0.75


## Where his hips are in the world while limp (for getting him up there).
func ragdoll_hips_world() -> Vector3:
	var h := _bone_named("hips")
	return _bone_world(h if h >= 0 else 0).origin


## Which way his body is lying (flat, in the world) while limp.
func ragdoll_facing_world() -> Vector3:
	var a := _bone_world(_bone_named("pelvis")).origin
	var b := _bone_world(_bone_named("spine_06")).origin
	var f := Vector3(b.x - a.x, 0.0, b.z - a.z)
	return f.normalized() if f.length() > 0.01 else get_forward_world()


## Gets up: removes the physics pieces and blends from the limp pose back to
## his normal (standing) pose over Righting Time. Call after moving the rig
## to where he lies.
func stop_ragdoll() -> void:
	if not ragdolling:
		return
	_rd_pose = {}
	for b in skeleton.get_bone_count():
		_rd_pose[b] = skeleton.get_bone_pose_rotation(b)
	for j in _rd_joints:
		j.queue_free()
	for d in _rd_bodies:
		d["body"].queue_free()
	_rd_joints = []
	_rd_bodies = []
	ragdolling = false
	# The pelvis was moved by the ragdoll; put it back where the rig keeps it.
	var pelvis := _bone_named("pelvis")
	if pelvis >= 0:
		skeleton.set_bone_pose_position(pelvis, skeleton.get_bone_rest(pelvis).origin)
	_righting = 1.0


## While limp: copies how each physics piece lies onto its bone.
func _ragdoll_write(delta: float) -> void:
	var moving := 0.0
	for i in _rd_bodies.size():
		var d: Dictionary = _rd_bodies[i]
		var body: RigidBody3D = d["body"]
		var b: int = d["bone"]
		moving = maxf(moving, body.linear_velocity.length())
		var want_world: Basis = body.global_transform.basis.orthonormalized() * d["rel"]
		var skel_rot := skeleton.global_transform.basis.orthonormalized()
		var want_skel: Basis = skel_rot.inverse() * want_world
		var parent := skeleton.get_bone_parent(b)
		var parent_rot := skeleton.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
		skeleton.set_bone_pose_rotation(b, (parent_rot.inverse() * want_skel).get_rotation_quaternion())
		# The first piece (the pelvis) also carries his whole body along.
		if i == 0:
			var world_pos: Vector3 = body.global_transform * d["off"]
			var skel_pos := skeleton.global_transform.affine_inverse() * world_pos
			var ppose := skeleton.get_bone_global_pose(parent) if parent >= 0 else Transform3D.IDENTITY
			skeleton.set_bone_pose_position(b, ppose.affine_inverse() * skel_pos)
	_rd_still = _rd_still + delta if moving < 0.4 else 0.0


## Getting up: eases from the limp pose into whatever he's doing now.
func _apply_righting(delta: float) -> void:
	if _righting <= 0.0:
		return
	_righting = maxf(_righting - delta / maxf(righting_time, 0.05), 0.0)
	var w := smoothstep(0.0, 1.0, _righting)
	for b in _rd_pose.keys():
		var now := skeleton.get_bone_pose_rotation(b)
		skeleton.set_bone_pose_rotation(b, now.slerp(_rd_pose[b], w).normalized())


## (While limp the head doesn't look anywhere on purpose.)
func _apply_look_none() -> void:
	pass


## One bone's rotation in the flying animation at time t (seconds).
func _clip_rot(b: int, t: float) -> Quaternion:
	if _clip_tracks.has(b):
		return _clip.rotation_track_interpolate(_clip_tracks[b], t)
	return rest_rot[b]


## Takes bone "from"'s rotation and gives the mirror-image rotation for its
## twin "to" on the other wing. (Checked against the model's poses: the left
## and right wings match this way to within about 3/4 of a degree.)
func _mirror_move(from: int, to: int, q: Quaternion) -> Quaternion:
	var d: Quaternion = rest_rot[from].inverse() * q
	return (rest_rot[to] * Quaternion(-d.x, -d.y, d.z, d.w)).normalized()


## Pairs every left-wing bone with its right-wing twin by name
## (for example "l_fingerD_04.89" with "r_fingerD_04.130").
func _pair_wing_bones() -> void:
	var right_by_name := {}
	for br in group_bones["wing_R"]:
		right_by_name[skeleton.get_bone_name(br).get_slice(".", 0)] = br
	for bl in group_bones["wing_L"]:
		var want := "r_" + skeleton.get_bone_name(bl).substr(2).get_slice(".", 0)
		if right_by_name.has(want):
			_mirror_bone[bl] = right_by_name[want]
			_mirror_bone[right_by_name[want]] = bl


## Braking stroke: open (raised and back) to closed (forward and cupped) and back.
## Bones farther out along the wing run a little behind the shoulder, so the
## wing flexes and the tips whip through at the end of each stroke.
func _brake_wingbeat(bones: Array, p: String, ph: float) -> Dictionary:
	var out := {}
	var open_pose: Dictionary = poses[p + "brake_open"]
	var closed_pose: Dictionary = poses[p + "brake_closed"]
	for b in bones:
		var lagged := ph - brake_flex * float(_wing_depth.get(b, 0.0))
		# A smooth wave from 0 (open) to 1 (closed) and back, rounded by the sharpness.
		var w_open := exp(brake_stroke_sharpness * (cos(TAU * lagged) - 1.0))
		var w_closed := exp(brake_stroke_sharpness * (cos(TAU * (lagged - 0.5)) - 1.0))
		var d := w_closed / (w_open + w_closed) * brake_stroke_depth
		var qa: Quaternion = open_pose.get(b, rest_rot[b])
		var qb: Quaternion = closed_pose.get(b, rest_rot[b])
		out[b] = qa.slerp(qb, d)
	return out


## Spine, tail, legs, neck and jaw.
func _pose_body(rot: Dictionary) -> void:
	# The "relaxed" body: his rest shape when gliding, and while flapping the
	# flying animation's own body motion (the back, tail, legs and neck rippling
	# with each wingbeat), in step with the wings.
	var relaxed := rest_rot
	var body_flap := _stroke * flap_body_motion
	if body_flap > 0.001:
		var all_body: Array = group_bones["spine"] + group_bones["tail"] + group_bones["legs"]
		if neck_uses_flying_animation:
			all_body += group_bones["neck"]
		relaxed = rest_rot.duplicate()
		var moving := _mix(all_body, rest_rot, _clip_wingbeat(all_body, _phase), body_flap)
		for b in moving.keys():
			relaxed[b] = moving[b]
	var spine := _mix(group_bones["spine"], relaxed, poses["spine_spear"], _spear)
	spine = _mix(group_bones["spine"], spine, poses["spine_brake"], _brake)
	var tail := _mix(group_bones["tail"], relaxed, poses["tail_spear"], _spear)
	tail = _mix(group_bones["tail"], tail, poses["tail_brake"], _brake)
	if _swing > 0.0:
		tail = _mix(group_bones["tail"], tail, poses["tail_swing_L"], _swing)
	elif _swing < 0.0:
		tail = _mix(group_bones["tail"], tail, poses["tail_swing_R"], -_swing)
	# (Coming in to land, the legs reach forward in the brake pose's landing
	# reach even without braking.)
	var legs := _mix(group_bones["legs"], relaxed, poses["legs_brake"], maxf(_brake, _reach))
	# Neck priority, lowest to highest: spear (diving), brake, then breath.
	var neck := _mix(group_bones["neck"], relaxed, poses["neck_spear"], maxf(_dive, _fast * fast_neck_stretch))
	neck = _mix(group_bones["neck"], neck, poses["neck_brake"], _brake)
	neck = _mix(group_bones["neck"], neck, poses["breath_inhale"], breath_inhale_weight)
	neck = _mix(group_bones["neck"], neck, poses["breath_exhale"], breath_exhale_weight)
	var jaw := _mix(group_bones["jaw"], rest_rot, poses["jaw_open"], jaw_open_weight)
	for d in [spine, tail, legs, neck, jaw]:
		for b in d.keys():
			rot[b] = d[b]


## Blends two pose tables bone by bone. Bones a pose doesn't include use their rest rotation.
func _mix(bones: Array, a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	t = clampf(t, 0.0, 1.0)
	for i in bones:
		var qa: Quaternion = a.get(i, rest_rot[i])
		var qb: Quaternion = b.get(i, rest_rot[i])
		out[i] = qa.slerp(qb, t)
	return out


## How much of the fast beat's upstroke sweep-back and fold to keep right now:
## 1 low in the beat, easing toward (1 - fast_top_clearance) at the very top,
## and scaled down further if the wings need more room (see _process).
func _fast_top_ease() -> float:
	var height := _wing_height_at(_phase)   # -1 at the bottom, 1 at the top
	return (1.0 - fast_top_clearance * smoothstep(0.2, 1.0, height)) * _clear_scale


## Twist and sweep: turns each whole wing at the shoulder, after the poses are
## set. Twist turns the wing about its own span (shoulder to tip); sweep swings
## it forward or back about his up direction. Both fade out as the wing tucks,
## since a folded wing has nothing to steer with.
func _apply_wing_steering() -> void:
	var left_axis := _up.cross(_fwd).normalized()   # points out his left side
	for side in ["L", "R"]:
		var b: int = _shoulder.get(side, -1)
		if b < 0:
			continue
		var tuck := clampf(_wing_l if side == "L" else _wing_r, 0.0, 1.0)
		var fade := 1.0 - tuck
		var twist: float = wing_twist_left if side == "L" else wing_twist_right
		var sweep: float = wing_sweep_left if side == "L" else wing_sweep_right
		# Fast-flight beat: forward and leading-edge-down on the downstroke,
		# swept back on the upstroke.
		if _fast > 0.001:
			var down := _fast_down
			sweep += _fast * _stroke * lerpf(-fast_upstroke_sweep * _fast_top_ease(), fast_downstroke_sweep, down)
			twist -= _fast * _stroke * fast_downstroke_twist * down
		twist *= fade
		sweep *= fade
		if absf(twist) < 0.01 and absf(sweep) < 0.01:
			continue
		# Leading edge up = turning about his left-pointing axis by a negative
		# angle (the same for both wings, since both leading edges face forward).
		var q_twist := Quaternion(left_axis, -deg_to_rad(twist))
		# Forward sweep: the left wing turns one way about "up", the right the other.
		var q_sweep := Quaternion(_up, deg_to_rad(sweep) * (-1.0 if side == "L" else 1.0))
		_rotate_bone_in_skeleton_space(b, q_sweep * q_twist)


## Turns the neck toward the look direction, spread over every neck joint,
## then points the head itself straight along it.
func _apply_look() -> void:
	if _neck_bones.is_empty():
		return
	var yaw := deg_to_rad(_look_yaw + _knock_head.x)
	var pitch := deg_to_rad(_look_pitch + _knock_head.y)
	# Head bob: wings up = neck bends down, in step with the wingbeat. It fades
	# out as flapping stops (_stroke goes to 0). This is kept separate from the
	# look pitch so it can bend a different part of the neck and so the head
	# can ignore it.
	var bob := deg_to_rad(-head_bob_degrees * _wing_height_at(_phase - head_bob_lag) * _stroke)
	if head_bob_reversed:
		bob = -bob
	var pitch_axis := _fwd.cross(_up).normalized()
	# Each neck joint's share of the look turn and of the bob. Joint 0 is the
	# base of the neck; the last joint is just behind the head. An emphasis
	# above 1 gives the base joints a bigger share.
	var look_shares := _neck_shares(neck_base_emphasis)
	var bob_shares := _neck_shares(bob_neck_base_emphasis)
	for i in _neck_bones.size():
		var b: int = _neck_bones[i]
		var joint_pitch: float = pitch * look_shares[i] + bob * bob_shares[i]
		var q_world := Quaternion(_up, yaw * look_shares[i]) * Quaternion(pitch_axis, joint_pitch)
		_rotate_bone_in_skeleton_space(b, q_world)
	# Head: aim the snout along the look direction. The bob is left out of this
	# aim (unless "Head follows bob" is raised), so the neck carries the head
	# down and up while the head keeps looking straight ahead.
	if head_aim_strength > 0.0 and _head >= 0:
		var aim_pitch := pitch + bob * head_follows_bob
		var want := (Quaternion(_up, yaw) * Quaternion(pitch_axis, aim_pitch)) * _fwd
		var g := skeleton.get_bone_global_pose(_head)
		var have := (g.basis * _snout_local).normalized()
		var fix := Quaternion(have, want.normalized())
		fix = Quaternion.IDENTITY.slerp(fix, head_aim_strength)
		_rotate_bone_in_skeleton_space(_head, fix)


## Splits a turn among the neck joints. Returns one share per joint, adding up
## to 1. With emphasis 1 every joint gets the same share; with emphasis above 1
## the base of the neck gets more, fading toward the head.
func _neck_shares(emphasis: float) -> Array:
	var n := _neck_bones.size()
	var weights: Array = []
	var total := 0.0
	for i in n:
		var t := float(i) / maxf(1.0, float(n - 1))
		var w := lerpf(emphasis, 1.0, t)
		weights.append(w)
		total += w
	for i in n:
		weights[i] = weights[i] / total
	return weights


## Applies a rotation given in skeleton space to a bone, about its own joint.
func _rotate_bone_in_skeleton_space(b: int, q_world: Quaternion) -> void:
	var parent := skeleton.get_bone_parent(b)
	var parent_rot := Quaternion.IDENTITY
	if parent >= 0:
		parent_rot = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var local := skeleton.get_bone_pose_rotation(b)
	var new_local := parent_rot.inverse() * q_world * parent_rot * local
	skeleton.set_bone_pose_rotation(b, new_local.normalized())


## Where the fire comes from and which way it goes, in world space.
func get_mouth_transform() -> Transform3D:
	var origin_local := skeleton.get_bone_global_pose(_mouth_bone).origin if _mouth_bone >= 0 else skeleton.get_bone_global_pose(_head).origin
	var g := skeleton.get_bone_global_pose(_head)
	var dir_local := (g.basis * _snout_local).normalized()
	var origin := skeleton.global_transform * origin_local
	var dir := (skeleton.global_transform.basis * dir_local).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), origin)


## Where the head is and which way it looks, in world space (for the head
## camera). The basis's -Z axis points along the snout; its Y axis is the
## dragon's up direction kept level with the snout.
func get_head_transform() -> Transform3D:
	var g := skeleton.get_bone_global_pose(_head)
	var origin := skeleton.global_transform * g.origin
	var dir := (skeleton.global_transform.basis * (g.basis * _snout_local)).normalized()
	var up := get_up_world()
	if absf(dir.dot(up)) > 0.98:
		up = get_forward_world()
	return Transform3D(Basis.looking_at(dir, up), origin)


## The dragon's forward direction in world space (for the camera).
func get_forward_world() -> Vector3:
	return (skeleton.global_transform.basis * _fwd).normalized()


func get_up_world() -> Vector3:
	return (skeleton.global_transform.basis * _up).normalized()
