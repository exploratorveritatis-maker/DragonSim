extends Node
## Wind Field
## ---------------------------------------------------------------------------
## The moving air over the map. Ask it wind_at(a point in feet) and it says
## which way, and how fast, the air is moving there (feet per second). The
## flight works out his wings' forces from the air moving past him, not from
## his speed over the ground, so the wind carries him, a headwind slows him
## over the ground, and gusts bump him about.
##
## The wind has four parts:
##   1. A main wind, the same everywhere, whose direction drifts slowly back
##      and forth (and whose strength rises and falls a little).
##   2. Height: the ground slows the air, so it's calm at the ground and
##      reaches full strength around Full Wind Height.
##   3. The land's shape (Terrain Effects):
##        - Ridge lift and sinking air: a slope facing into the wind pushes
##          the air up it (strongest just above the slope, fading with
##          height); a slope facing away lets it sink down behind.
##        - Canyons and passes: below their rims, the wind is turned to blow
##          along them (the part blowing across is blocked) and speeds up,
##          more in narrow, deep ones.
##        - Rough air: extra gusts in sinking air behind ridges, and where
##          several canyons meet (walls, but more ways out than one canyon).
##   4. Thermals: columns of rising air over sun-warmed ground - strongest
##      over flat, open ground and slopes facing the sun, weak on shaded
##      canyon floors, none over water. Each one builds up, rises for a few
##      minutes, dies away and later comes back; up high it leans downwind
##      (the rising air is carried along as it climbs), and a gentle ring of
##      sinking air surrounds it.
##   5. Water and falling water (where the land has them - see World
##      Terrain's wind_features): over a lake the air sinks gently, a breeze
##      blows off the water onto the shore, and air rises where that breeze
##      meets the land; under a waterfall a column of cold air plunges down
##      and spreads out in a gusty rush at the bottom.
##   6. Gusts: blobs of faster, slower and sideways air, carried along by
##      the main wind and changing as they go, with a little up and down.
##
## The land's shape is read once per patch of ground (about 100 ft square)
## the first time the wind is asked about it, then remembered.
##
## Everything comes from Wind Seed and the wind's clock (time_s), and nothing is
## random, so every player in a multiplayer race who has the same seed and
## clock gets exactly the same wind. (The clock just counts up while the game
## runs; a network game would set it from the shared race clock.)
##
## For a still map (a large cavern, say), set Wind Mph to 0 or turn Enabled
## off. For a harder map, raise Wind Mph and Gust Strength.
## ---------------------------------------------------------------------------

const MPH := 1.46667   # feet per second in one mile per hour

@export_group("Main wind")
## No wind at all when off.
@export var enabled: bool = true
## The main wind's speed at Full Wind Height and above (mph).
@export_range(0.0, 80.0, 0.5) var wind_mph: float = 10.0
## Which way it starts out blowing FROM, in degrees around the map: 0 = from
## straight ahead of where he starts, 90 = from his right, and so on.
@export_range(0.0, 360.0, 1.0) var wind_from_deg: float = 270.0
## How far the wind's direction drifts back and forth either side of that
## (degrees).
@export_range(0.0, 180.0, 1.0) var direction_wander_deg: float = 45.0
## Roughly how long one drift back and forth takes (seconds). Higher = slower,
## lazier shifts.
@export_range(5.0, 1200.0, 5.0) var direction_wander_seconds: float = 120.0
## How much the main wind's strength rises and falls over time (a share of
## Wind Mph: 0.3 = between 70% and 130%).
@export_range(0.0, 1.0, 0.05) var strength_wander: float = 0.3

@export_group("Height")
## Height above the ground (feet) where the wind reaches full strength. Below
## it the ground slows the air, down to nothing at the ground.
@export_range(10.0, 2000.0, 10.0) var full_wind_height_ft: float = 150.0
## How the wind builds up with height: lower = it's nearly full strength even
## close to the ground; higher = it stays calm lower down for longer.
@export_range(0.05, 1.0, 0.01) var height_curve: float = 0.25

@export_group("Gusts")
## How strong the gusts are, as a share of the main wind's speed where he is
## (0.35 = up to about a third faster, slower or sideways).
@export_range(0.0, 1.5, 0.05) var gust_strength: float = 0.35
## The gust blobs' size (feet). Bigger = longer, smoother gusts; smaller =
## quick, choppy ones.
@export_range(20.0, 2000.0, 10.0) var gust_size_ft: float = 200.0
## How quickly a gust blob changes shape as it's carried along (seconds for
## it to become a different gust).
@export_range(0.5, 60.0, 0.5) var gust_change_seconds: float = 6.0
## How much of a gust is up and down rather than along the ground (a share
## of its strength).
@export_range(0.0, 1.0, 0.05) var gust_vertical: float = 0.3

@export_group("Terrain effects")
## The land's shape changes the wind (ridge lift, sinking air, canyons). Off =
## the same wind everywhere (only slowed near the ground).
@export var terrain_effects: bool = true
## How strongly a slope facing the wind pushes the air up it, and a slope
## facing away lets it sink (1 = the air follows the slope; a cliff square to
## a 10 mph wind gives about 14 ft/s up).
@export_range(0.0, 3.0, 0.05) var ridge_lift: float = 1.0
## How far above a slope its push reaches (feet). The lift is strongest just
## above the slope and halves about every 0.7 x this much higher.
@export_range(50.0, 3000.0, 10.0) var ridge_lift_height_ft: float = 500.0
## How strongly canyons and passes turn the wind to blow along them, below
## their rims (0 = not at all, 1 = fully at the bottom).
@export_range(0.0, 1.0, 0.05) var canyon_steering: float = 1.0
## How much faster the wind blows along a narrow, deep canyon or pass (1.35 =
## 35% faster in the narrowest; wider ones less).
@export_range(1.0, 3.0, 0.05) var canyon_speedup: float = 1.35
## Extra gustiness in sinking air behind ridges, and where canyons meet (0 =
## none; 1 = gusts up to twice as strong there).
@export_range(0.0, 3.0, 0.05) var lee_turbulence: float = 1.0
## Behind a cliff or ridge (downwind of it, below its top), the wall shelters
## the air: how much calmer it is there (0 = not at all, 1 = dead calm right
## behind a sheer cliff). Above the top the wind blows at full strength, so
## at the rim's height there's a sharp change from fast wind to calm air -
## the layer the swoop (dynamic soaring) uses: dive from the fast wind down
## into the calm, turn, and climb back up into the wind for a burst of speed.
@export_range(0.0, 1.0, 0.05) var lee_shelter: float = 0.8
## How thick that layer is (feet): from calm to full wind over this height,
## centred on the top of the wall upwind. Thinner = a sharper, stronger
## swoop.
@export_range(10.0, 500.0, 5.0) var shear_layer_ft: float = 80.0
## THE ROLL IN FRONT OF A CLIFF'S BASE: where the air near the ground runs
## into a wall, the lowest air stalls and rolls backward in a standing swirl
## just in front of the base - down the face, back away from the wall along
## the ground, up again a little way out. This is how fast the air runs
## backward along the ground there, as a share of the air's speed toward the
## wall (0 = no roll).
@export_range(0.0, 1.5, 0.05) var cliff_roll: float = 0.5
## How tall the roll is, as a share of the wall's height (it reaches out
## from the wall about 1.2 times its own height). It's kept between 30 and
## 200 ft.
@export_range(0.05, 0.6, 0.01) var cliff_roll_height: float = 0.25

@export_group("Thermals")
## Thermals on or off.
@export var thermals: bool = true
## How fast the air rises in the middle of a strong thermal (feet per
## second). Each thermal is somewhere between 60% and 120% of this, less over
## poorer ground.
@export_range(0.0, 40.0, 0.5) var thermal_strength_fps: float = 9.0
## About how far apart thermals are (feet). Each patch this size has at most
## one, somewhere in it.
@export_range(500.0, 10000.0, 50.0) var thermal_spacing_ft: float = 2500.0
## A thermal's core width near the ground (feet, across its middle). It
## widens a little higher up.
@export_range(50.0, 2000.0, 10.0) var thermal_width_ft: float = 600.0
## How high thermals rise above the ground they start from (feet), give or
## take 30%.
@export_range(300.0, 10000.0, 50.0) var thermal_top_ft: float = 3000.0
## How long a thermal lives (seconds): it builds up, rises, and dies away.
@export_range(10.0, 1800.0, 5.0) var thermal_life_seconds: float = 240.0
## How long a spot stays quiet between thermals (seconds, give or take half).
@export_range(0.0, 1800.0, 5.0) var thermal_quiet_seconds: float = 120.0
## The sun (for which slopes face it). Set by the scene; without it the sun
## is taken to be high in the south-east-ish sky the scene uses.
var sun: DirectionalLight3D = null

@export_group("Water and waterfalls")
## How fast the air sinks over a lake (feet per second; water stays cooler
## than the land, so the air over it settles).
@export_range(0.0, 10.0, 0.1) var lake_sink_fps: float = 1.5
## The breeze blowing off a lake onto its shore, low down (mph).
@export_range(0.0, 30.0, 0.5) var lake_breeze_mph: float = 5.0
## Where the lake breeze runs head-on into the main wind (the shore the wind
## blows from), the two meet and the air is forced up in a long line: a
## convergence line, which you can ride like a ridge with no cliff. How fast
## it rises at its strongest (feet per second, with the main wind at least
## as strong as the breeze).
@export_range(0.0, 40.0, 0.5) var convergence_lift_fps: float = 10.0
## How high the convergence line's rising air reaches (feet, to about a
## third).
@export_range(100.0, 5000.0, 50.0) var convergence_height_ft: float = 1200.0

@export_group("Air rivers")
## Rivers of air: streams with a fast core, slowing to nothing at their
## edges, that carry you along over the ground like a boat on a river. The
## land says where they run (on the trial: daytime valley winds flowing up
## the valley and cracks - see trial_land.gd's Air rivers settings). They
## blow even with no main wind. Your airspeed doesn't change inside one; the
## ground goes by faster (or slower, against it).
@export var air_rivers := true
## How strongly they blow, as a share of the speeds the land gives them
## (1 = as given; 0.5 = half).
@export_range(0.0, 3.0, 0.05) var river_strength: float = 1.0
## RIVER ENDS: a river that runs into a dead end (a canyon's head wall)
## doesn't vanish - the air turns and climbs the wall, then spills over the
## rim and runs on over the top for a while. How fast it climbs, as a share
## of the river's speed there ...
@export_range(0.0, 1.5, 0.05) var river_end_rise: float = 0.8
## ... how far out from the wall it starts turning upward (feet) ...
@export_range(50.0, 2000.0, 10.0) var river_end_reach_ft: float = 300.0
## ... and how far past the rim it runs on over the top before it's spent
## (feet).
@export_range(50.0, 5000.0, 10.0) var river_end_spill_ft: float = 700.0
## FLOOR WIND: under a canyon's river the air doesn't go still - it keeps
## flowing the same way, slower, all the way down to the canyon floor. This
## is the share of the river's speed that reaches the floor (0 = calm under
## the rivers, as before; 1 = as fast as the river's core). Real canyons:
## about half to most of it.
@export_range(0.0, 1.0, 0.05) var floor_wind: float = 0.6
## Right by the ground, friction slows the air further: over this many feet
## above the ground it eases from full (at the top of this layer) to almost
## nothing (touching the ground). Real ground: about 50 to 100 ft.
@export_range(5.0, 300.0, 5.0) var floor_friction_ft: float = 70.0

@export_group("Jets that follow the wind")
## Some rivers of air only form when the wind blows a certain way, and move
## when it shifts - they're rebuilt (tunnels and all) whenever the wind turns
## or changes strength enough (Rebuild Deg, Rebuild Share).
##   - CORNER JETS: wind meeting the plateau's cliffs squeezes round its two
##     sides (square to the wind), running faster along the foot of the
##     cliffs there - like water speeding round the end of a jetty.
##   - BARRIER JET: wind blowing toward the northern range that can't climb
##     over it turns and runs along the range's foot instead, with the range
##     on its right.
## How much faster the corner jets' cores run than the wind, at the sides
## (0.5 = half as fast again on top of the wind).
@export_range(0.0, 2.0, 0.05) var corner_jet: float = 0.6
## How far out from the cliff top the corner jets' cores are (feet).
@export_range(50.0, 3000.0, 10.0) var corner_jet_out_ft: float = 400.0
## How fast the barrier jet's core runs, as a share of the wind blowing
## toward the range.
@export_range(0.0, 3.0, 0.05) var barrier_jet: float = 1.2
## The barrier jet only forms once the wind toward the range is at least
## this strong (mph).
@export_range(0.0, 30.0, 0.5) var barrier_jet_from_mph: float = 4.0
## The wind has to turn this far (degrees) ...
@export_range(1.0, 45.0, 1.0) var rebuild_deg: float = 6.0
## ... or change strength by this share, before the jets are moved to match.
@export_range(0.05, 1.0, 0.05) var rebuild_share: float = 0.2

@export_group("Rolls and dust devils")
## ROLLS: in a steady wind over sun-warmed land, the lowest few thousand
## feet of air often turns into long rolling tubes lying along the wind,
## side by side, turning opposite ways - rising where two meet going up,
## sinking where two meet going down. The rising lanes run for miles: fly
## along one and it lifts you all the way. Thermals line up along the rising
## lanes too ("thermal streets"), so circling isn't needed - just follow the
## row.
@export var rolls := true
## Rolls form once the wind is at least this strong (mph) ...
@export_range(0.0, 40.0, 0.5) var roll_from_mph: float = 8.0
## ... and are at full strength this much stronger again (mph).
@export_range(1.0, 40.0, 0.5) var roll_full_more_mph: float = 6.0
## How fast the air rises in a rising lane's middle, at full strength (feet
## per second); it sinks as fast in the sinking lanes.
@export_range(0.0, 30.0, 0.5) var roll_lift_fps: float = 4.0
## How far from one rising lane to the next (feet).
@export_range(1000.0, 20000.0, 100.0) var roll_spacing_ft: float = 5000.0
## How deep the rolls are: they turn between the ground and this height
## above it (feet).
@export_range(500.0, 10000.0, 100.0) var roll_depth_ft: float = 2200.0
## How strongly the thermals line up along the rising lanes (0 = not at all;
## 1 = much stronger in the rising lanes, weak in the sinking ones).
@export_range(0.0, 1.0, 0.05) var thermal_streets: float = 0.8
## Rolls are big and slow: they turn to follow the wind's direction only
## gradually, over about this long (seconds), and their lanes are laid out
## from the plateau's middle (the land's middle) - so a wandering wind swings
## them slowly instead of jerking them sideways.
@export_range(5.0, 1200.0, 5.0) var roll_turn_seconds: float = 240.0
## They also take time to form and to die away: their strength follows the
## wind's over about this long (seconds), so a wind wavering round Roll From
## Mph doesn't switch them on and off.
@export_range(1.0, 1200.0, 5.0) var roll_form_seconds: float = 90.0
## DUST DEVILS: spinning columns of rising air over hot, flat ground (the
## plateau top here), drifting with the wind. Each lives a few minutes,
## then dies away; another starts somewhere else. Fly into one and it
## carries you up in a spiral.
@export var dust_devils := true
## How far apart the places they can start are (feet; about one in Devil
## Share of them has one going at any time).
@export_range(500.0, 20000.0, 100.0) var devil_spacing_ft: float = 3500.0
## What share of the time each place has a devil going (0..1).
@export_range(0.0, 1.0, 0.05) var devil_share: float = 0.35
## How long one lasts (seconds).
@export_range(10.0, 1200.0, 5.0) var devil_life_seconds: float = 150.0
## How fast the air rises in its middle (feet per second).
@export_range(0.0, 80.0, 0.5) var devil_lift_fps: float = 22.0
## How fast it spins at its edge (feet per second).
@export_range(0.0, 150.0, 1.0) var devil_spin_fps: float = 40.0
## How wide its spinning core is (feet, across).
@export_range(10.0, 600.0, 5.0) var devil_width_ft: float = 90.0
## How tall it reaches (feet above the ground).
@export_range(100.0, 8000.0, 50.0) var devil_height_ft: float = 1800.0

@export_group("Around spires")
## Air meeting a rock spire parts round it, like a river round a bridge
## pillar:
##   - in front it piles up and slows, and some of it turns down the face
##     (Front Downwash);
##   - it speeds up past both sides (Flank Speedup) - the fast line, tight
##     to the rock;
##   - behind is a calmer wake (Wake Calm, reaching Wake Length spire-widths
##     downstream), which wobbles side to side as swirls peel off the left
##     side, then the right, then the left... each spinning on an upright
##     axis (Eddy Strength, Eddy Spacing), drifting off downstream.
## Above a spire's top the air passes over it as normal.
@export var spire_flow := true
## How much faster the air runs past a spire's sides, at their edge, as a
## share of the speed reaching it (0.5 = half as fast again). It's also how
## much it slows right in front.
@export_range(0.0, 1.0, 0.05) var flank_speedup: float = 0.5
## How much calmer the wake right behind a spire is (0 = not at all, 1 =
## dead calm).
@export_range(0.0, 1.0, 0.05) var wake_calm: float = 0.7
## How far downstream the wake and its swirls reach, in spire-widths (to
## about a third).
@export_range(1.0, 30.0, 0.5) var wake_length: float = 6.0
## How strong the swirls in the wake are (how fast they spin at their edge,
## as a share of the speed reaching the spire).
@export_range(0.0, 2.0, 0.05) var eddy_strength: float = 0.6
## How far apart one swirl is from the next on the same side, in
## spire-widths (real ones: about 4 to 5).
@export_range(1.0, 12.0, 0.1) var eddy_spacing: float = 4.3
## How fast the air turns down the front face, as a share of the speed
## reaching the spire.
@export_range(0.0, 1.0, 0.05) var front_downwash: float = 0.4
## SHORT ROCKS (the air reaches above them): the air crossing a top speeds
## up by this share of its speed ...
@export_range(0.0, 1.0, 0.05) var tip_speedup: float = 0.35
## ... and spills down behind it at up to this share of its speed (with a
## little rising just outside, from the pair of swirls trailing off the
## tip). This is the "swoop over the top": up over a short spire, then a
## downward sweep behind it.
@export_range(0.0, 1.5, 0.05) var tip_downwash: float = 0.5
## CROWDS: among lots of rock the air slows down (the more rock, the
## slower), and the air it pushes out goes over the tops, running faster
## just above them. How much a full crowd slows it (1 = to half speed) ...
@export_range(0.0, 4.0, 0.05) var crowd_drag: float = 0.3
## ... and how much faster it runs just over a full crowd's tops (0.3 = 30%
## faster).
@export_range(0.0, 2.0, 0.05) var crowd_skim: float = 0.35
## GAPS: the air has to get past the rock, so where rock fills part of a
## cross-section, it runs faster through what's left open. 1 = as much
## faster as the air really would (half the way blocked = twice as fast);
## lower = less.
@export_range(0.0, 1.5, 0.05) var gap_squeeze: float = 0.8
## How far round a point (feet) counts as the crowd it's in (and how wide a
## cross-section the gaps share: twice this).
@export_range(100.0, 2000.0, 10.0) var crowd_reach_ft: float = 400.0
## FLIPPING JETS: two rocks side by side with a gap narrower than this many
## spire-widths (their two widths added) make a jet that leans to one side
## behind them and flips now and then ...
@export_range(0.0, 3.0, 0.05) var flip_gap: float = 0.6
## ... pushing sideways at up to this share of the air's speed ...
@export_range(0.0, 1.5, 0.05) var flip_strength: float = 0.8
## ... and flipping roughly this often (seconds; it's uneven on purpose).
@export_range(1.0, 60.0, 0.5) var flip_seconds: float = 6.0
## THE SWIRL ROUND A ROCK'S BASE: air sinking down a rock's front face hits
## the ground and rolls up into a sideways swirl just in front of the base,
## which wraps round both sides and trails behind as two spinning legs (a
## horseshoe shape, seen from above). Flying low past a base, it kicks you
## outward and up on its far side, inward and down on its near side. How
## fast the air spins in it, as a share of the air's speed there (0 = none)
## ...
@export_range(0.0, 1.5, 0.05) var base_swirl: float = 0.6
## ... and how far behind the rock its two legs last, in rock-widths.
@export_range(0.5, 12.0, 0.5) var base_swirl_length: float = 4.0

## FINS (long, thin rock - straight, angled or curved, the way a curved one
## is several short straight pieces): near a fin's faces the air turns to
## run along it, like water along a boat's keel - so a fin angled across the
## wind bends the air sideways, and a field of them throws the fast lines
## diagonally. How much the air near a fin turns to follow it (1 = fully,
## right at its face) ...
@export_range(0.0, 1.0, 0.05) var fin_turning: float = 0.8
## ... and how far from its face that turning reaches (feet; it fades out
## over about this distance).
@export_range(5.0, 400.0, 5.0) var fin_turn_reach_ft: float = 50.0
## Behind a fin (in its shadow, across the wind), the air is calm: how calm
## right behind it (1 = still) ...
@export_range(0.0, 1.0, 0.05) var fin_wake_calm: float = 0.6
## ... and how far behind it the calm lasts, in fin-widths (its width across
## the wind).
@export_range(0.5, 12.0, 0.5) var fin_wake_length: float = 3.0
## The air piling up against a fin's windward face climbs it and goes over
## the top: how fast (as a share of the air's speed) for a fin square
## across the wind, near its top.
@export_range(0.0, 1.0, 0.05) var fin_upwash: float = 0.35

@export_group("Mountain waves")
## Strong wind blowing across a mountain range sets the air bouncing behind
## it in big, smooth waves, like water behind a rock in a stream: past the
## sinking air just behind the range, a band of smooth rising air, then
## sinking, then rising again, each further downwind and a little weaker.
## The rising bands reach far higher than thermals. These settings shape
## them. (Only behind ranges the land marks as wave-makers - the trial's
## northern mountains - and only the part of the wind blowing across the
## range counts.)
@export var mountain_waves := true
## How strong the waves are: how fast the air rises in a wave's rising band,
## as a share of the wind's speed across the range.
@export_range(0.0, 2.0, 0.05) var wave_strength: float = 0.6
## The distance from one rising band to the next (feet) in a 10 mph wind
## across the range; stronger wind stretches them further apart. (Real waves
## are often 2 to 6 miles apart; shorter suits the game's scale.)
@export_range(500.0, 30000.0, 100.0) var wave_length_ft: float = 4000.0
## How far downwind the waves carry on (feet, to about a third of their
## strength).
@export_range(1000.0, 100000.0, 500.0) var wave_reach_ft: float = 16000.0
## How high above the range's top the waves reach (feet, to about a third).
@export_range(500.0, 20000.0, 100.0) var wave_height_ft: float = 4000.0
## How fast the cold air plunges down beside a waterfall (feet per second).
@export_range(0.0, 60.0, 0.5) var waterfall_downdraft_fps: float = 15.0

@export_group("Shared")
## The wind's seed: the same seed and clock gives the same wind for everyone.
## (A different seed = differently shaped gusts and drifts.)
@export var wind_seed: int = 1234

## The wind's clock (seconds). Counts up by itself; a network game can set it.
var time_s := 0.0
## Something to read the land around ahead of time (the dragon). Set by the
## scene. Reading a patch of land takes a moment, so each frame a little of
## the land around him is read in advance (a millisecond and a half's worth),
## nearest first, instead of all at once when the wind is first asked there.
var focus: Node3D = null
## How rough the air was at the last point asked about (0 = smooth; for tests).
var last_rough := 0.0
var _warm_queue: Array[Vector2i] = []
var _warm_center := Vector2i(1 << 30, 0)
## The land (world_terrain.gd), if any, for the height above the ground.
var terrain = null

# The land's shape, read per patch (see _patch): key = patch -> its numbers.
const PATCH_FT := 100.0
var _patches := {}

# Each thermal spot, worked out once: key = spot -> [source x, source z,
# ground there, how good the ground is for thermals (0..1)].
var _thermal_spots := {}
# Lakes and waterfalls from the land (read once).
var _features := {}
var _features_read := false

var _wander := FastNoiseLite.new()
## The solved air (air_solver.gd), if this land has one: once it's solved,
## the steady wind is looked up from it instead of worked out by the land
## rules below (gusts still go on top). Set by the scene.
var solved_air = null
var _gust_x := FastNoiseLite.new()
var _gust_y := FastNoiseLite.new()
var _gust_z := FastNoiseLite.new()


func _ready() -> void:
	for i in 4:
		var n: FastNoiseLite = [_wander, _gust_x, _gust_y, _gust_z][i]
		n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		n.seed = wind_seed + i * 1013
		n.frequency = 1.0


func _process(delta: float) -> void:
	time_s += delta
	_turn_rolls(delta)
	_warm_up()


## The direction the rolls lie along (radians, flat): follows the wind's,
## slowly (see Roll Turn Seconds).
var roll_angle := NAN


## How strong the rolls are now (0..1): follows the wind's strength slowly
## (see Roll Form Seconds).
var roll_power := NAN


func _turn_rolls(delta: float) -> void:
	var full := _main_full()
	var want := _roll_strength_for(full)
	if is_nan(roll_power):
		roll_power = want
	else:
		roll_power = lerpf(roll_power, want, 1.0 - exp(-minf(delta, 0.05) / roll_form_seconds))
	var flat := Vector2(full.x, full.z)
	if flat.length() < 0.01:
		return
	var target := atan2(flat.y, flat.x)
	if is_nan(roll_angle):
		roll_angle = target
	else:
		roll_angle = lerp_angle(roll_angle, target, 1.0 - exp(-minf(delta, 0.05) / roll_turn_seconds))


## The rolls' way (flat, unit) and the point their lanes are laid out from
## (feet).
func _roll_way() -> Vector2:
	if is_nan(roll_angle):
		var full := _main_full()
		roll_angle = atan2(full.z, full.x)
	return Vector2.from_angle(roll_angle)


func _roll_anchor() -> Vector2:
	var pl: Dictionary = _land_features().get("plateau", {})
	return pl.center if not pl.is_empty() else Vector2.ZERO


## Reads the land's patches around the focus in advance, nearest first, for
## about 1.5 ms each frame (out to about 3000 ft).
func _warm_up() -> void:
	if focus == null or not terrain_effects or terrain == null or not terrain.has_terrain():
		return
	var p := focus.global_position / 0.3048
	var c := Vector2i(floori(p.x / PATCH_FT), floori(p.z / PATCH_FT))
	if c.distance_to(_warm_center) > 5.0:
		_warm_center = c
		_warm_queue.clear()
		var reach := 30
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				if dx * dx + dz * dz <= reach * reach:
					_warm_queue.append(c + Vector2i(dx, dz))
		_warm_queue.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (a - c).length_squared() > (b - c).length_squared())
	var t0 := Time.get_ticks_usec()
	while not _warm_queue.is_empty() and Time.get_ticks_usec() - t0 < 1500:
		var k: Vector2i = _warm_queue.pop_back()
		_patch(k.x, k.y)


## The air's movement at this point (feet, in the same space as the flight's
## position_ft): which way and how fast, in feet per second.
func wind_at(pos_ft: Vector3) -> Vector3:
	if not enabled:
		return Vector3.ZERO
	if wind_mph <= 0.0:
		# (No main wind: only the air rivers, which blow regardless - parting
		# round the spires.)
		return river_flow_at(pos_ft)
	var full := _main_full()
	var ground := _ground_ft(pos_ft)
	var main := full * _height_factor(pos_ft.y - ground)
	var rough := 0.0
	var from_solve = solved_air.sample(pos_ft) if solved_air != null else null
	if from_solve != null:
		main = from_solve
	elif terrain_effects and terrain != null and terrain.has_terrain():
		var shaped := _shape(pos_ft, ground, full, main)
		main = Vector3(shaped.x, shaped.y, shaped.z)
		rough = shaped.w
	if gust_strength <= 0.0:
		return main
	# The gust blobs drift with the wind (so a gust you see coming arrives),
	# and slowly change shape as they go. (They drift along the starting
	# direction at Wind Mph, worked out from the clock alone so it's the same
	# for everyone.)
	var drift := -_from_dir(wind_from_deg) * wind_mph * MPH * time_s
	var q := (pos_ft - drift) / gust_size_ft
	var w := time_s / gust_change_seconds
	var g := Vector3(_gust_x.get_noise_3d(q.x, q.y + w, q.z), _gust_y.get_noise_3d(q.x, q.y + w, q.z) * gust_vertical, _gust_z.get_noise_3d(q.x, q.y + w, q.z))
	# (Simplex noise mostly stays within about +-0.7, so it's scaled up to
	# reach the full Gust Strength now and then. Rough air near the ground is
	# gusty even where the steady wind is slowed, so the gusts there go by at
	# least half the full wind.)
	var size := Vector2(main.x, main.z).length()
	if rough > 0.0:
		size = maxf(size, full.length() * 0.5)
	return main + g * 1.4 * gust_strength * (1.0 + lee_turbulence * rough) * size


## Just the gust at a point (feet per second): how much faster, slower,
## sideways or up and down the air is there than the steady wind, right now.
## (The same gust blobs wind_at adds, without the land's rough-air boost;
## for drawing them - see gust_orbs.gd.)
func gust_at(pos_ft: Vector3) -> Vector3:
	if not enabled or wind_mph <= 0.0 or gust_strength <= 0.0:
		return Vector3.ZERO
	var drift := -_from_dir(wind_from_deg) * wind_mph * MPH * time_s
	var q := (pos_ft - drift) / gust_size_ft
	var w := time_s / gust_change_seconds
	var g := Vector3(_gust_x.get_noise_3d(q.x, q.y + w, q.z), _gust_y.get_noise_3d(q.x, q.y + w, q.z) * gust_vertical, _gust_z.get_noise_3d(q.x, q.y + w, q.z))
	var main := main_wind_at(pos_ft)
	return g * 1.4 * gust_strength * Vector2(main.x, main.z).length()


## A quick look at the gust at a point (feet per second): how much faster
## than the steady wind it blows along the wind's direction, taking the wind
## at full strength (the ground's slowing isn't looked up, which is the slow
## part). For drawing lots of gust markers cheaply - see gust_orbs.gd.
func gust_along_quick(pos_ft: Vector3) -> float:
	if not enabled or wind_mph <= 0.0 or gust_strength <= 0.0:
		return 0.0
	var full := _main_full()
	var flat := Vector2(full.x, full.z)
	var size := flat.length()
	if size < 0.001:
		return 0.0
	var drift := -_from_dir(wind_from_deg) * wind_mph * MPH * time_s
	var q := (pos_ft - drift) / gust_size_ft
	var w := time_s / gust_change_seconds
	var g := Vector2(_gust_x.get_noise_3d(q.x, q.y + w, q.z), _gust_z.get_noise_3d(q.x, q.y + w, q.z))
	return g.dot(flat / size) * 1.4 * gust_strength * size


## How fast the gust blobs themselves are carried along (feet per second):
## along the starting wind direction at Wind Mph. (The air inside a gust
## moves faster than this; the gust as a whole moves at this speed.)
func gust_drift_velocity() -> Vector3:
	if not enabled:
		return Vector3.ZERO
	return -_from_dir(wind_from_deg) * wind_mph * MPH


## Which way the main wind is blowing right now (flat, unit length; zero
## in still air).
func wind_direction() -> Vector3:
	var f := _main_full()
	var flat := Vector3(f.x, 0.0, f.z)
	return flat.normalized() if flat.length() > 0.001 else Vector3.ZERO


## The steady air at a point, without gusts (for the air sight): x, y, z =
## how it moves (feet per second), w = how fast the plain wind would be
## there without the land's shaping (to spot where it's sped up). Pass the
## ground's height there if you know it (or NAN to look it up).
func steady_at(pos_ft: Vector3, ground_ft: float = NAN) -> Vector4:
	if not enabled:
		return Vector4.ZERO
	if wind_mph <= 0.0:
		var rv := river_flow_at(pos_ft)
		return Vector4(rv.x, rv.y, rv.z, 0.0)
	var full := _main_full()
	var ground := _ground_ft(pos_ft) if is_nan(ground_ft) else ground_ft
	var main := full * _height_factor(pos_ft.y - ground)
	var plain := Vector2(main.x, main.z).length()
	last_rough = 0.0
	var from_solve = solved_air.sample(pos_ft) if solved_air != null else null
	if from_solve != null:
		var sv: Vector3 = from_solve
		return Vector4(sv.x, sv.y, sv.z, plain)
	if terrain_effects and terrain != null and terrain.has_terrain():
		var shaped := _shape(pos_ft, ground, full, main)
		return Vector4(shaped.x, shaped.y, shaped.z, plain)
	return Vector4(main.x, main.y, main.z, plain)


## How the land shapes the wind at this point: returns the new wind (x, y,
## z, in feet per second) and how rough the air is there (w: 0 = smooth).
##   full   = the main wind at full strength (no slowing near the ground)
##   main   = the main wind slowed for his height above the ground
func _shape(pos_ft: Vector3, ground: float, full: Vector3, main: Vector3) -> Vector4:
	var flat := Vector3(main.x, 0.0, main.z)
	var full_speed := Vector2(full.x, full.z).length()
	var here := _land_at(pos_ft.x, pos_ft.z)
	var rough := 0.0
	# --- Canyons and passes: below the rim, the wind turns along the canyon
	# (the part blowing across it is blocked) and speeds up in narrow ones.
	var along_strength: float = here[5]
	var wall_top: float = here[6]
	if along_strength > 0.0 and pos_ft.y < wall_top:
		var depth := maxf(wall_top - ground, 1.0)
		var inside := clampf((wall_top - pos_ft.y) / maxf(depth * 0.35, 20.0), 0.0, 1.0) * along_strength * canyon_steering
		var ang := atan2(here[4], here[3]) * 0.5
		var axis := Vector3(cos(ang), 0.0, sin(ang))
		var along := axis * flat.dot(axis) * (1.0 + (canyon_speedup - 1.0) * along_strength)
		flat = flat.lerp(along, inside)
	# --- Where canyons meet (walls, but more ways out than a single canyon's
	# two): rough, the flows from each canyon colliding.
	var walls_round: float = here[7]
	var rim_top: float = here[8]
	if walls_round > 0.0 and pos_ft.y < rim_top:
		rough += walls_round * 1.5 * clampf((rim_top - pos_ft.y) / 150.0, 0.0, 1.0)
	# --- Ridge lift and sinking air. Looking downwind along the ground: the
	# steepest rise ahead (ground that climbs into the wind) pushes the air
	# up; looking upwind: ground higher behind (a ridge or rim the wind has
	# just come over) lets it sink and tumble. Both are strongest near the
	# slope's top and fade higher up.
	var up := 0.0
	if full_speed > 0.01 and ridge_lift > 0.0:
		var dir := Vector3(full.x, 0.0, full.z) / full_speed
		var rise := 0.0
		var rise_top := ground
		var rise_d := INF
		var fall := 0.0
		var fall_top := ground
		var fall_d := INF
		for d: float in [200.0, 500.0, 1100.0]:
			var ha := _ground_near(pos_ft.x + dir.x * d, pos_ft.z + dir.z * d)
			var sa: float = (ha - ground) / d
			if sa > rise:
				rise = sa
				rise_top = ha
				rise_d = d
			var hb := _ground_near(pos_ft.x - dir.x * d, pos_ft.z - dir.z * d)
			var sb: float = (hb - ground) / d
			if sb > fall:
				fall = sb
				fall_top = hb
				fall_d = d
		# (Steepness as a share: a gentle slope gives a little, a cliff about
		# the wind's own speed.)
		var lift := rise / sqrt(1.0 + rise * rise) * exp(-maxf(pos_ft.y - rise_top, 0.0) / ridge_lift_height_ft)
		var sheltered := fall / sqrt(1.0 + fall * fall) * exp(-maxf(pos_ft.y - fall_top, 0.0) / ridge_lift_height_ft)
		# Between two walls (a canyon across the wind), the nearer wall wins:
		# rising air up the downwind wall's face, sinking air down behind the
		# upwind wall, mixed in the middle (the air rolls round).
		var near_rise := 1.0 if fall_d == INF else (0.0 if rise_d == INF else fall_d / (rise_d + fall_d))
		up = ridge_lift * full_speed * (lift * near_rise - 0.8 * sheltered * (1.0 - near_rise))
		rough += sheltered
		# Sheltered behind the wall: calm below its top, full wind above,
		# changing sharply across the layer at the top (see Lee Shelter).
		if lee_shelter > 0.0 and fall > 0.0:
			var below := 1.0 - smoothstep(fall_top - shear_layer_ft * 0.5, fall_top + shear_layer_ft * 0.5, pos_ft.y)
			var steep := clampf(fall / sqrt(1.0 + fall * fall) * 1.5, 0.0, 1.0)
			flat *= 1.0 - lee_shelter * steep * below * (1.0 - near_rise)
	# --- Thermals, lakes and waterfalls.
	if thermals and thermal_strength_fps > 0.0:
		up += _thermals_at(pos_ft, full)
	var water := _water_at(pos_ft, ground, full)
	if mountain_waves:
		up += _waves_at(pos_ft, full)
	if rolls:
		var roll := _rolls_at(pos_ft, ground, full)
		flat += Vector3(roll.x, 0.0, roll.z)
		up += roll.y
	if dust_devils:
		var devil := _devils_at(pos_ft, ground, full)
		flat += Vector3(devil.x, 0.0, devil.z)
		up += devil.y
	flat += Vector3(water.x, 0.0, water.z)
	up += water.y
	rough += water.w
	last_rough = clampf(rough, 0.0, 1.5)
	if air_rivers:
		var river := rivers_at(pos_ft, ground)
		flat += Vector3(river.x, 0.0, river.z)
		up += river.y
	# Rolling backward in front of a cliff's base (see Cliff Roll).
	if cliff_roll > 0.0:
		var roll_back := _cliff_roll_at(pos_ft, ground, flat)
		flat += Vector3(roll_back.x, 0.0, roll_back.z)
		up += roll_back.y
	# All of it parts round the spires.
	if spire_flow:
		var bent := _around_spires(pos_ft, Vector3(flat.x, up, flat.z), ground)
		bent = _around_fins(pos_ft, bent)
		flat = Vector3(bent.x, 0.0, bent.z)
		up = bent.y
	return Vector4(flat.x, main.y + up, flat.z, last_rough)


## The standing roll in front of a cliff's base (see Cliff Roll): looking
## the way the air near the ground is flowing, if a wall stands just ahead,
## the lowest air runs backward along the ground, sinks down the wall's
## face and rises again a little way out. Returns the change to the air
## (feet per second).
func _cliff_roll_at(pos_ft: Vector3, ground: float, flat: Vector3) -> Vector3:
	var above := pos_ft.y - ground
	if above > 220.0:
		return Vector3.ZERO
	var speed := Vector2(flat.x, flat.z).length()
	if speed < 0.5:
		return Vector3.ZERO
	var dir := Vector2(flat.x, flat.z) / speed
	# Find the wall: the first step ahead that climbs steeply. (How far
	# ahead it is, and how tall.)
	var wall_d := INF
	var wall_h := 0.0
	for d: float in [40.0, 110.0, 240.0]:
		var rise := _ground_near(pos_ft.x + dir.x * d, pos_ft.z + dir.y * d) - ground
		if rise > 0.7 * d:
			wall_d = d * 0.7
			# (Its full height: keep looking up the face.)
			wall_h = maxf(rise, _ground_near(pos_ft.x + dir.x * (d + 300.0), pos_ft.z + dir.y * (d + 300.0)) - ground)
			break
	if is_inf(wall_d):
		return Vector3.ZERO
	# (A rock standing there isn't a cliff: its base has its own swirl - see
	# Base Swirl.)
	var wall_at := Vector2(pos_ft.x, pos_ft.z) + dir * wall_d / 0.7
	for post in _posts_near(wall_at):
		if wall_at.distance_to(post.center) < float(post.radius_ft) + 60.0:
			return Vector3.ZERO
	var tall := clampf(wall_h * cliff_roll_height, 30.0, 200.0)
	var reach := tall * 1.2
	if wall_d > reach or above > tall:
		return Vector3.ZERO
	var k := (1.0 - smoothstep(tall * 0.6, tall, above)) * (1.0 - smoothstep(reach * 0.5, reach, wall_d))
	# The air flowing at the wall, turned round: from this much toward the
	# wall to this much back away from it.
	var back := -dir * speed * (1.0 + cliff_roll) * k
	# Down by the face, up again at the roll's far edge.
	var updown := speed * cliff_roll * k * 0.5 * (2.0 * wall_d / reach - 1.0)
	return Vector3(back.x, updown, back.y)


## The rising air from thermals at this point (feet per second; a little
## negative in the sinking ring round one). Looks at the thermal spots
## round about.
func _thermals_at(pos_ft: Vector3, full: Vector3) -> float:
	var sp := thermal_spacing_ft
	var cx := floori(pos_ft.x / sp)
	var cz := floori(pos_ft.z / sp)
	var flat_wind := Vector2(full.x, full.z)
	var total := 0.0
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var spot := _thermal_spot(cx + dx, cz + dz)
			var good: float = spot[3]
			if good <= 0.02:
				continue
			# Its life: building up, rising, dying away, then quiet, over and
			# over, each spot on its own schedule (from the seed, so it's the
			# same for everyone).
			var i := cx + dx
			var j := cz + dz
			var life := thermal_life_seconds
			var period := life + thermal_quiet_seconds * (0.5 + _hash(i, j, 3))
			var t := fposmod(time_s + _hash(i, j, 4) * period, period)
			if t >= life:
				continue
			var power := pow(sin(PI * t / life), 0.7) * lerpf(0.6, 1.2, _hash(i, j, 5)) * good
			# (Along the rolls' rising lanes they're stronger, in the sinking
			# lanes weaker: thermal streets.)
			power *= _street_factor(Vector2(spot[0], spot[1]), full)
			var above: float = pos_ft.y - spot[2]
			var top := thermal_top_ft * lerpf(0.7, 1.3, _hash(i, j, 6))
			if above <= 0.0 or above >= top:
				continue
			var w := thermal_strength_fps * power
			# Up high it's been carried downwind while it rose: the column leans.
			var lean := flat_wind * minf(above / maxf(w, 1.0), 3000.0 / maxf(flat_wind.length(), 0.01))
			var c := Vector2(spot[0], spot[1]) + lean
			var r := thermal_width_ft * 0.5 * (1.0 + 0.5 * above / top)
			var d := Vector2(pos_ft.x, pos_ft.z).distance_to(c)
			if d > r * 3.0:
				continue
			var core := exp(-pow(d / r, 2.0)) - 0.2 * exp(-pow((d - r * 1.7) / (r * 0.5), 2.0))
			# (Weak just above the ground, full strength from 150 ft up, fading
			# out near its top.)
			var env := smoothstep(0.0, 150.0, above) * (1.0 - smoothstep(top * 0.75, top, above))
			total += w * core * env
	return total


## A thermal spot (worked out once): where in its patch it starts, the
## ground's height there, and how good that ground is for thermals - flat,
## open ground and slopes facing the sun are good; shaded canyon floors poor;
## water none.
func _thermal_spot(i: int, j: int) -> PackedFloat32Array:
	var key := i * 100003 + j
	if _thermal_spots.has(key):
		return _thermal_spots[key]
	var sp := thermal_spacing_ft
	var x := (i + 0.2 + 0.6 * _hash(i, j, 1)) * sp
	var z := (j + 0.2 + 0.6 * _hash(i, j, 2)) * sp
	var good := 0.0
	var ground := 0.0
	if terrain != null and terrain.has_terrain():
		var land := _land_at(x, z)
		ground = land[0]
		var normal := Vector3(-land[1], 1.0, -land[2]).normalized()
		var flatness := 1.0 - smoothstep(0.12, 0.5, Vector2(land[1], land[2]).length())
		var sunny := clampf(normal.dot(_to_sun()) * 1.15, 0.0, 1.0)
		good = maxf(flatness * 0.85, sunny * (1.0 - flatness * 0.3))
		# Deep in a canyon the floor is shaded most of the day.
		if land[5] > 0.3 and ground < land[6] - 200.0:
			good *= 0.3
		if _over_water(x, z):
			good = 0.0
	else:
		good = 0.85
	var v := PackedFloat32Array([x, z, ground, good])
	_thermal_spots[key] = v
	return v


## Which way is up toward the sun.
func _to_sun() -> Vector3:
	if sun != null:
		return sun.global_transform.basis.z.normalized()
	return Basis.from_euler(Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)).z.normalized()


## A number from 0 to 1 that's always the same for the same spot and kind
## (and Wind Seed), for placing and timing thermals.
func _hash(i: int, j: int, k: int) -> float:
	return fposmod(sin(i * 12.9898 + j * 78.233 + k * 37.719 + wind_seed * 0.6180339) * 43758.5453, 1.0)


## The lakes and waterfalls from the land, read once (World Terrain's
## wind_features): {"water": [{center, radius_ft, level_ft}],
## "downdrafts": [{center, top_ft, bottom_ft, radius_ft}]} - centres are
## Vector2 (x, z) in feet.
func _land_features() -> Dictionary:
	if not _features_read:
		_features_read = true
		if terrain != null and terrain.has_method("wind_features"):
			_features = terrain.wind_features()
	return _features


func _over_water(x: float, z: float) -> bool:
	for lake in _land_features().get("water", []):
		if Vector2(x, z).distance_to(lake.center) < lake.radius_ft:
			return true
	return false


## What lakes and waterfalls do to the air here: x, z = the breeze, y = up
## or down, w = rough air.
func _water_at(pos_ft: Vector3, ground: float, full: Vector3 = Vector3.ZERO) -> Vector4:
	var f := _land_features()
	if f.is_empty():
		return Vector4.ZERO
	var out := Vector4.ZERO
	var p := Vector2(pos_ft.x, pos_ft.z)
	for lake in f.get("water", []):
		var to: Vector2 = p - lake.center
		var r: float = lake.radius_ft
		var q := to.length() / r
		if q > 2.2:
			continue
		var above: float = maxf(pos_ft.y - maxf(ground, lake.level_ft), 0.0)
		# Settling air over the cool water.
		out.y -= lake_sink_fps * (1.0 - smoothstep(0.7, 1.0, q)) * exp(-above / 800.0)
		# The breeze off the water, low down, out across the shore.
		var out_dir := to.normalized() if to.length() > 1.0 else Vector2.ZERO
		var breeze := lake_breeze_mph * MPH * smoothstep(0.6, 1.0, q) * (1.0 - smoothstep(1.2, 1.9, q)) * exp(-above / 250.0)
		out.x += out_dir.x * breeze
		out.z += out_dir.y * breeze
		# Rising air where the breeze runs into the land beyond the shore.
		out.y += lake_breeze_mph * MPH * 0.4 * exp(-pow((q - 1.35) / 0.2, 2.0)) * exp(-above / 600.0)
		# The convergence line: on the shore the main wind blows from, the
		# breeze meets it head-on and the air between them is forced up, in
		# a line just inland, reaching high. (On the other shores the breeze
		# just blows along with the wind.)
		var wind_flat := Vector2(full.x, full.z)
		if convergence_lift_fps > 0.0 and wind_flat.length() > 0.5 and out_dir != Vector2.ZERO:
			var head_on := clampf(-out_dir.dot(wind_flat.normalized()), 0.0, 1.0)
			var meet := clampf(wind_flat.length() / maxf(lake_breeze_mph * MPH, 0.5), 0.0, 1.0)
			out.y += convergence_lift_fps * head_on * meet * exp(-pow((q - 1.3) / 0.12, 2.0)) * exp(-above / convergence_height_ft)
	for fall in f.get("downdrafts", []):
		var d := p.distance_to(fall.center)
		var r: float = fall.radius_ft
		if d > r * 4.0 or pos_ft.y > fall.top_ft + 100.0:
			continue
		var low: float = pos_ft.y - fall.bottom_ft
		# The plunging column beside the falling water.
		out.y -= waterfall_downdraft_fps * exp(-pow(d / r, 2.0)) * smoothstep(-20.0, 60.0, low) * (1.0 - smoothstep(fall.top_ft - 50.0, fall.top_ft + 100.0, pos_ft.y))
		# Spreading out in a gusty rush along the bottom.
		if low < 200.0 and d > 1.0:
			var spread := waterfall_downdraft_fps * 0.6 * smoothstep(0.5, 1.2, d / r) * (1.0 - smoothstep(2.0, 4.0, d / r)) * (1.0 - smoothstep(60.0, 200.0, low))
			var away: Vector2 = (p - fall.center) / d
			out.x += away.x * spread
			out.z += away.y * spread
			out.w += spread / maxf(waterfall_downdraft_fps * 0.6, 0.01)
		out.w += exp(-pow(d / (r * 1.5), 2.0))
	return out


## The air rivers' flow at this point, parted round the spires (feet per
## second) - what the river streaks ride.
func river_flow_at(pos_ft: Vector3) -> Vector3:
	var v := rivers_at(pos_ft)
	if spire_flow and v != Vector3.ZERO:
		v = _around_spires(pos_ft, v)
		v = _around_fins(pos_ft, v)
	return v


var _fin_cells := {}
var _fin_cells_built := false
const FIN_CELL_FT := 500.0


## The fins whose effect on the air could reach this point (sorted once into
## squares 500 ft across, by how far their wakes reach).
func _fins_near(p: Vector2) -> Array:
	if not _fin_cells_built:
		_fin_cells_built = true
		for fin in _land_features().get("fins", []):
			var a: Vector2 = fin.a
			var b: Vector2 = fin.b
			var c := (a + b) * 0.5
			var width := a.distance_to(b) + 2.0 * float(fin.half_ft)
			var reach := width * 0.5 + maxf(fin_turn_reach_ft * 3.0, fin_wake_length * width) + crowd_reach_ft * 0.5
			for cz in range(floori((c.y - reach) / FIN_CELL_FT), floori((c.y + reach) / FIN_CELL_FT) + 1):
				for cx in range(floori((c.x - reach) / FIN_CELL_FT), floori((c.x + reach) / FIN_CELL_FT) + 1):
					var key := Vector2i(cx, cz)
					if not _fin_cells.has(key):
						_fin_cells[key] = []
					_fin_cells[key].append(fin)
	return _fin_cells.get(Vector2i(floori(p.x / FIN_CELL_FT), floori(p.y / FIN_CELL_FT)), [])


## Bends the air (this velocity, at this point) round any fin it's near -
## see the Fin settings: along their faces, calm behind them, through the
## gaps between them faster, up their windward faces near the top.
func _around_fins(pos_ft: Vector3, v: Vector3) -> Vector3:
	var p := Vector2(pos_ft.x, pos_ft.z)
	var fins: Array = _fins_near(p)
	if fins.is_empty():
		return v
	var flat := Vector2(v.x, v.z)
	var U := flat.length()
	if U < 0.5:
		return v
	var e := flat / U
	var n := Vector2(-e.y, e.x)
	var turn_to := Vector2.ZERO
	var turn_most := 0.0
	var calm := 0.0
	var blocked := 0.0
	var up := 0.0
	for fin in fins:
		var top: float = fin.top_ft
		if pos_ft.y > top + 80.0:
			continue
		var a: Vector2 = fin.a
		var b: Vector2 = fin.b
		var half: float = fin.half_ft
		var ab := b - a
		var L := ab.length()
		if L < 0.01:
			continue
		var t := ab / L
		var c := a + t * clampf((p - a).dot(t), 0.0, L)
		var d := p.distance_to(c) - half       # from its face (negative inside)
		if d < 0.0 and pos_ft.y < top:
			# (Inside the rock.)
			return Vector3.ZERO
		# How much of it there is at this height (fading out just above its top).
		var hk := 1.0 - smoothstep(top - 20.0, top + 50.0, pos_ft.y)
		if hk <= 0.0:
			continue
		var mid := (a + b) * 0.5
		var rel := p - mid
		var x := rel.dot(e)       # downwind of its middle
		var y := rel.dot(n)       # across the wind
		var square := absf(t.dot(n))   # 1 = square across the wind, 0 = along it
		var across_half := square * L * 0.5 + half
		var along_half := (1.0 - square) * L * 0.5 + half
		# Rock in the cross-section here (for the gaps between them).
		if absf(x) < along_half:
			blocked += 2.0 * across_half * hk
		# Near its faces the air turns to run along it: the way along it
		# closest to the wind's (for one square across, toward its nearer end).
		var k := exp(-maxf(d, 0.0) / fin_turn_reach_ft) * hk
		var lean := t.dot(e) * 2.0 + rel.dot(t) / maxf(L * 0.5, 1.0) * square
		var along_dir := t if lean >= 0.0 else -t
		turn_to += along_dir * k
		turn_most = maxf(turn_most, k)
		# Behind it, in its shadow: calm.
		if x > -along_half * 0.5:
			var spread := across_half * (1.0 + maxf(x, 0.0) / (8.0 * across_half))
			var shade := 1.0 - smoothstep(spread * 0.7, spread * 1.1, absf(y))
			var behind := smoothstep(-along_half * 0.5, along_half, x)
			calm = maxf(calm, fin_wake_calm * exp(-maxf(x, 0.0) / (fin_wake_length * 2.0 * across_half)) * shade * behind * hk)
		# Up its windward face near the top (more the squarer it stands).
		if x < 0.0 and fin_upwash > 0.0:
			up += fin_upwash * U * square * exp(-maxf(d, 0.0) / 60.0) * smoothstep(top - 250.0, top - 20.0, pos_ft.y) * (1.0 - smoothstep(top, top + 60.0, pos_ft.y))
	var dir := e
	if turn_most > 0.0 and turn_to.length() > 0.001:
		dir = e.lerp(turn_to.normalized(), clampf(turn_most * fin_turning, 0.0, 1.0)).normalized()
	# Through the gaps: the same air has to get past (see Gap Squeeze).
	var open := clampf(1.0 - blocked / (2.0 * crowd_reach_ft), 0.3, 1.0)
	var squeeze := 1.0 + gap_squeeze * (1.0 / open - 1.0)
	var out := dir * U * squeeze * (1.0 - calm)
	return Vector3(out.x, v.y + up, out.y)


var _post_cells := {}
var _post_cells_built := false
const POST_CELL_FT := 1000.0


## Finds the pairs of rocks standing close side by side (see _flip_jets) and
## sorts them into the same squares.
func _find_pairs() -> void:
	var all: Array = _land_features().get("spires", [])
	for a in all.size():
		for b in range(a + 1, all.size()):
			var A: Dictionary = all[a]
			var B: Dictionary = all[b]
			var ca: Vector2 = A.center
			var cb: Vector2 = B.center
			var ra: float = A.radius_ft
			var rb: float = B.radius_ft
			var dist := ca.distance_to(cb)
			var gap := dist - ra - rb
			var d := ra + rb
			if gap <= 0.0 or gap > flip_gap * d:
				continue
			var pr := {"mid": (ca * rb + cb * ra) / (ra + rb), "axis": (cb - ca) / dist, "gap": gap, "d": d, "top": minf(A.top_ft, B.top_ft), "bottom": maxf(A.get("bottom_ft", -INF), B.get("bottom_ft", -INF)), "seed": fposmod(ca.x * 0.013 + cb.y * 0.029, TAU)}
			var mid: Vector2 = pr.mid
			var reach := 7.0 * d
			for cz in range(floori((mid.y - reach) / POST_CELL_FT), floori((mid.y + reach) / POST_CELL_FT) + 1):
				for cx in range(floori((mid.x - reach) / POST_CELL_FT), floori((mid.x + reach) / POST_CELL_FT) + 1):
					var key := Vector2i(cx, cz)
					if not _pairs_cells.has(key):
						_pairs_cells[key] = []
					_pairs_cells[key].append(pr)


## The spires and obstacles whose effect on the air could reach this point:
## they're sorted once into squares 1000 ft across, by how far their wakes
## reach, so each point only looks at the few near it.
func _posts_near(p: Vector2) -> Array:
	if not _post_cells_built:
		_post_cells_built = true
		for sp in _land_features().get("spires", []):
			var c: Vector2 = sp.center
			var reach: float = maxf(float(sp.radius_ft) * (2.0 + wake_length * 1.5), crowd_reach_ft)
			for cz in range(floori((c.y - reach) / POST_CELL_FT), floori((c.y + reach) / POST_CELL_FT) + 1):
				for cx in range(floori((c.x - reach) / POST_CELL_FT), floori((c.x + reach) / POST_CELL_FT) + 1):
					var key := Vector2i(cx, cz)
					if not _post_cells.has(key):
						_post_cells[key] = []
					_post_cells[key].append(sp)
		_find_pairs()
	return _post_cells.get(Vector2i(floori(p.x / POST_CELL_FT), floori(p.y / POST_CELL_FT)), [])


## Bends the air (this velocity, feet per second, at this point) round any
## spire it's near - see the Around spires settings.
func _around_spires(pos_ft: Vector3, v: Vector3, ground_ft: float = NAN) -> Vector3:
	var p := Vector2(pos_ft.x, pos_ft.z)
	var spires: Array = _posts_near(p)
	if spires.is_empty():
		return v
	# (The air as it arrives, before the rocks change it: the pushes below are
	# sized from this.)
	var flat0 := Vector2(v.x, v.z)
	var U := flat0.length()
	if U < 0.5:
		return v
	var e := flat0 / U
	var n := Vector2(-e.y, e.x)
	# --- A crowd of rock slows the air among it a little, and the air it
	# pushes out runs over the tops (see Crowd Drag and Crowd Skim).
	var crowd := _crowd_factor(pos_ft, p, spires)
	# How the rocks change it. Speed-ups (past their sides, over their tops,
	# and through the gaps between them) add up; slow-downs (wakes and the
	# air piling up in front) don't - only the strongest counts, since a
	# point behind two rocks is sheltered once, not twice.
	var faster := 0.0
	var slower := 0.0
	var sideways := 0.0
	var vertical := 0.0
	var blocked := 0.0    # how much of the cross-section here is rock (feet)
	var swirl_flat := Vector2.ZERO    # the swirls round the rocks' bases
	var ground_here := ground_ft    # (looked up only if a base is near, if not given)
	for sp in spires:
		var c: Vector2 = sp.center
		var R: float = sp.radius_ft
		var rel := p - c
		var r := rel.length()
		if r > R * (2.0 + wake_length * 1.5):
			continue
		var top: float = sp.top_ft
		var bottom: float = sp.get("bottom_ft", -INF)
		if pos_ft.y > top + 2.5 * R or pos_ft.y < bottom - R:
			continue
		var x := rel.dot(e)     # downstream of the rock's middle
		var y := rel.dot(n)     # across
		var D := 2.0 * R
		# How much of it there is at this height: full below the top,
		# fading out just above it (and under a floating island's underside).
		var hk := 1.0 - smoothstep(top - R * 0.5, top + R, pos_ft.y)
		if not is_inf(bottom):
			hk *= smoothstep(bottom - R, bottom + R * 0.5, pos_ft.y)
		# (Rock in the cross-section through here.)
		if absf(x) < R:
			blocked += 2.0 * sqrt(maxf(R * R - x * x, 0.0)) * hk
		# --- Over a short rock's top: faster across it, then spilling down
		# behind it, with a pair of tumbling swirls trailing off the tip
		# (down between them, up just outside them).
		if pos_ft.y > top - R and is_inf(bottom):
			var above := pos_ft.y - top
			if above > 0.0 and r < 1.3 * R:
				faster += tip_speedup * U * (1.0 - smoothstep(0.0, 1.5 * R, above)) * (1.0 - smoothstep(0.6 * R, 1.3 * R, r))
			if x > 0.0:
				var sink_at := top - 0.4 * R - x * 0.15
				var hf := exp(-pow((pos_ft.y - sink_at) / (1.2 * R), 2.0))
				var fade_t := exp(-x / (4.0 * D)) * smoothstep(0.0, R, x)
				vertical -= tip_downwash * U * fade_t * hf * exp(-pow(y / R, 2.0))
				vertical += tip_downwash * 0.35 * U * fade_t * hf * exp(-pow((absf(y) - 1.6 * R) / (0.5 * R), 2.0))
			if pos_ft.y > top + R:
				continue
		if r < R:
			if pos_ft.y < top and pos_ft.y > bottom:
				# (Inside the rock.)
				return Vector3.ZERO
			# (Right over a top or under a floating island: over or under it,
			# not round the sides - and the sums below would divide by
			# nothing at its middle.)
			continue
		# The swirl wrapped round a standing rock's base (see Base Swirl).
		if base_swirl > 0.0 and (is_inf(bottom) or bottom < pos_ft.y):
			if is_nan(ground_here):
				ground_here = _ground_ft(pos_ft)
			var stands := is_inf(bottom) or bottom < ground_here + 25.0
			var low := pos_ft.y - ground_here
			var h0 := clampf(0.3 * R, 8.0, 40.0)
			if stands and low < h0 * 5.0:
				var ring := R * 1.6
				var dist_out := 0.0
				var out_dir := Vector2.ZERO
				var fade := 1.0
				if x < 0.0:
					# (In front: the swirl curves round the base.)
					dist_out = r - ring
					out_dir = rel / r
				else:
					# (Behind: its two legs, spreading a little as they go.)
					var leg := ring * (1.0 + x / (6.0 * D))
					dist_out = absf(y) - leg
					out_dir = n * (1.0 if y >= 0.0 else -1.0)
					fade = exp(-x / (base_swirl_length * D))
				var dz := low - h0
				var core_r := 0.6 * h0
				var q2 := dist_out * dist_out + dz * dz
				if q2 < pow(h0 * 4.0, 2.0):
					# Spinning about the swirl's line: outward along the
					# ground under it, inward over its top, down on the
					# rock's side of it, up on the far side. (Fastest just
					# off its core.)
					var spin := 2.0 * base_swirl * U * fade * core_r / (q2 + core_r * core_r) * exp(-q2 / pow(h0 * 2.5, 2.0))
					swirl_flat += out_dir * (-dz) * spin
					vertical += dist_out * spin
		var r4 := r * r * r * r
		# Round a post: faster at its sides, slower in front ...
		var behind := smoothstep(0.0, R, x)
		var du := -U * R * R * (x * x - y * y) / r4 * flank_speedup * (1.0 - behind)
		var dw := -U * 2.0 * R * R * x * y / r4 * flank_speedup * (1.0 - behind)
		# ... and behind, the calm wake, with its swirls peeling off one side
		# then the other, drifting downstream.
		if x > 0.0:
			var spread := R * (1.0 + x / (3.0 * D))
			var fade := exp(-x / (wake_length * D))
			du -= U * wake_calm * fade * exp(-pow(y / spread, 2.0)) * behind
			if eddy_strength > 0.0 and x < wake_length * D and absf(y) < 3.0 * D:
				var gap := eddy_spacing * D * 0.5
				var travel := 0.85 * U * time_s / gap
				var first := floori(travel)
				var part := travel - first
				var core := 0.4 * R
				for k in 4:
					var xk := R + (part + k) * gap
					var m := first - k
					var side := 1.0 if posmod(m, 2) == 0 else -1.0
					var dv := Vector2(x - xk, y - side * 0.3 * D)
					# (One side's swirls spin one way, the other side's the
					# other - each turning back toward the wake's middle.)
					var spin := -side * eddy_strength * U * R * exp(-xk / (wake_length * D)) * smoothstep(R, 2.0 * R, xk)
					var swirl := Vector2(-dv.y, dv.x) * spin / (dv.length_squared() + core * core)
					du += swirl.dot(e)
					dw += swirl.dot(n)
		# Down the front face.
		if x < 0.0:
			vertical -= front_downwash * U * exp(-pow((r - R) / (0.6 * R), 2.0)) * pow(-x / r, 2.0) * hk
		du *= hk
		if du > 0.0:
			faster += du
		else:
			slower = minf(slower, du)
		sideways += dw * hk
	# Through the gaps: the same air has to get past the rock in this
	# cross-section, so it runs faster in what's left open (see Gap Squeeze).
	var open := clampf(1.0 - blocked / (2.0 * crowd_reach_ft), 0.3, 1.0)
	var squeeze := 1.0 + gap_squeeze * (1.0 / open - 1.0)
	var along := (U * squeeze + minf(faster, U * 1.5) + slower) * crowd
	var bent := e * maxf(along, 0.0) + n * sideways + swirl_flat
	v = Vector3(bent.x, v.y + vertical, bent.y)
	# --- Narrow gaps between two rocks side by side: the jet through the gap
	# leans to one side, then flips to the other every so often.
	v = _flip_jets(pos_ft, p, v, U)
	return v


## Crowding (see Crowd Drag and Crowd Skim): how much rock stands round this
## point (within Crowd Reach Ft) slows the air among it, below the rocks'
## tops; just above their tops the air pushed out from among them runs
## faster. Returns the factor its speed is multiplied by.
func _crowd_factor(pos_ft: Vector3, p: Vector2, spires: Array) -> float:
	if crowd_drag <= 0.0 and crowd_skim <= 0.0:
		return 1.0
	var share := 0.0    # how much of the ground round here the rock covers
	var tops := 0.0
	var weight := 0.0
	var reach2 := crowd_reach_ft * crowd_reach_ft
	for sp in spires:
		var R: float = sp.radius_ft
		var d2 := p.distance_squared_to(sp.center)
		if d2 > reach2:
			continue
		var bottom: float = sp.get("bottom_ft", -INF)
		if pos_ft.y < bottom:
			continue
		share += R * R / reach2
		tops += float(sp.top_ft) * R * R
		weight += R * R
	if share <= 0.0:
		return 1.0
	var top := tops / weight
	var dense := share / CROWD_FULL_SHARE
	var depth := 150.0
	var among := 1.0 - smoothstep(top - depth * 0.5, top + depth * 0.5, pos_ft.y)
	var over := smoothstep(top - depth * 0.5, top + depth * 0.5, pos_ft.y) * (1.0 - smoothstep(top + depth, top + depth * 3.0, pos_ft.y))
	return lerpf(1.0, 1.0 / (1.0 + crowd_drag * dense), among) * (1.0 + crowd_skim * minf(dense, 2.0) * over)


## How much of the ground the rock covers in a "full" crowd (a share): at
## this, Crowd Drag applies in full.
const CROWD_FULL_SHARE := 0.05


var _pairs_cells := {}


## The flipping jets (see Flip Strength): for each pair of rocks standing
## close side by side (their gap narrower than Flip Gap spire-widths), the
## air squeezing through the gap leans hard to one side behind them, and
## every so often flips to the other.
func _flip_jets(pos_ft: Vector3, p: Vector2, v: Vector3, arriving: float) -> Vector3:
	if flip_strength <= 0.0:
		return v
	var pairs: Array = _pairs_cells.get(Vector2i(floori(p.x / POST_CELL_FT), floori(p.y / POST_CELL_FT)), [])
	for pr in pairs:
		if pos_ft.y > float(pr.top) or pos_ft.y < float(pr.bottom):
			continue
		var flat := Vector2(v.x, v.z)
		if flat.length() < 0.1:
			continue
		var U := arriving
		var e := flat.normalized()
		var axis: Vector2 = pr.axis
		# (Only for rocks standing side by side across the flow.)
		if absf(axis.dot(e)) > 0.5:
			continue
		var n := Vector2(-e.y, e.x)
		var rel: Vector2 = p - (pr.mid as Vector2)
		var x := rel.dot(e)
		var y := rel.dot(n)
		var D: float = pr.d
		var gap: float = pr.gap
		if x < -0.5 * D or x > 6.0 * D or absf(y) > gap * 0.5 + D:
			continue
		# Which way it leans now: two slow, uneven swings make it flip at
		# odd times.
		var t: float = time_s / flip_seconds + float(pr.seed)
		var lean := clampf((sin(t) + 0.6 * sin(t * 2.37 + 1.3)) * 3.0, -1.0, 1.0)
		var push := flip_strength * U * lean * smoothstep(-0.5 * D, 0.5 * D, x) * exp(-x / (3.0 * D)) * exp(-pow(y / (gap * 0.5 + D * 0.5), 2.0))
		v += Vector3(n.x, 0.0, n.y) * push * signf(axis.dot(n))
	return v


## The air rivers (see the Air rivers settings): how the rivers move the air
## at this point (feet per second; zero outside them). (Pass the ground's
## height under the point if it's already known, to save looking it up.)
func rivers_at(pos_ft: Vector3, ground_ft: float = NAN) -> Vector3:
	var info := river_info(pos_ft, ground_ft)
	var v: Vector3 = info[0]
	if enabled and air_rivers and river_end_rise > 0.0:
		v = _river_ends_at(pos_ft, v)
	return v


## A river that runs into a dead end (see River End Rise): coming up to the
## head wall, its air turns upward and climbs the wall; at the rim it bends
## flat again and runs on over the top, fading. (Rivers say where they end
## with an "end": {at (the wall's foot, feet), way (the river's direction
## there), half_width_ft, floor_ft, rim_ft, speed_mph}.)
func _river_ends_at(pos_ft: Vector3, v: Vector3) -> Vector3:
	for r in _land_features().get("rivers", []):
		if not r.has("end"):
			continue
		var en: Dictionary = r.end
		var way: Vector2 = en.way
		var rel: Vector2 = Vector2(pos_ft.x, pos_ft.z) - (en.at as Vector2)
		var s := rel.dot(way)          # past the wall's foot (+) or short of it (-)
		var u := rel.dot(Vector2(-way.y, way.x)) / float(en.half_width_ft)
		if absf(u) > 1.0 or s < -river_end_reach_ft or s > river_end_spill_ft:
			continue
		var ku := 1.0 - smoothstep(0.5, 1.0, absf(u))
		var V: float = float(en.speed_mph) * MPH * river_strength * river_end_rise * ku
		var rim: float = en.rim_ft
		var over := pos_ft.y - rim
		# How close to the wall (0 = just starting to turn, 1 = at it).
		var near := smoothstep(-river_end_reach_ft, 0.0, s)
		# The river's own flow turns upward as it nears the wall ...
		var flat := Vector2(v.x, v.z) * (1.0 - near * ku)
		# ... and climbs, from just off the floor to the rim (and a little
		# above it, fading), hugging the wall past its foot.
		var rise := V * near * smoothstep(float(en.floor_ft), float(en.floor_ft) + 40.0, pos_ft.y)
		if over > 0.0:
			rise *= exp(-over / 150.0)
		if s > 0.0:
			rise *= exp(-s / 80.0)
		# Over the rim it bends flat and runs on over the top.
		var spill := V * near * smoothstep(-40.0, 80.0, over) * exp(-maxf(over, 0.0) / 300.0) * (1.0 - smoothstep(0.0, river_end_spill_ft, s))
		v = Vector3(flat.x + way.x * spill, v.y + rise, flat.y + way.y * spill)
	return v


## Where a point is in the air rivers: [flow (feet per second), which river
## (-1 = none), how far along it (feet), how far across from its middle
## (-1..1 of its half width, + = right of the way it flows), how far up from
## its core (-1..1 of its half height; below -1 = under the tunnel), how
## strong the tunnel is there (0..1; 0 outside the tunnel itself), how
## strong the flow is there (0..1; this includes the floor wind under it)].
func river_info(pos_ft: Vector3, ground_ft: float = NAN) -> Array:
	var none := [Vector3.ZERO, -1, 0.0, 0.0, 0.0, 0.0, 0.0]
	if not enabled or not air_rivers or river_strength <= 0.0:
		return none
	var rivers: Array = all_rivers()
	var best := none
	var p := Vector2(pos_ft.x, pos_ft.z)
	# (Only the river pieces in this point's square: see _segments_near.)
	for seg_ref in _segments_near(p, rivers):
		var ri: int = seg_ref.x
		var i: int = seg_ref.y
		var r: Dictionary = rivers[ri]
		var pts: PackedVector2Array = r.pts
		var run: float = _river_runs[ri][i]
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var seg := ab.length()
		if seg < 0.001:
			continue
		var t := clampf((p - a).dot(ab) / (seg * seg), 0.0, 1.0)
		var hw: float = lerpf(r.half_width_ft[i], r.half_width_ft[i + 1], t)
		# (How far from the river's middle line, signed: + = to the
		# right of the way it flows.)
		var off := p - (a + ab * t)
		var across := off.length() * (1.0 if off.dot(Vector2(-ab.y, ab.x)) >= 0.0 else -1.0)
		if absf(across) < hw:
			var core: float = lerpf(r.core_ft[i], r.core_ft[i + 1], t)
			var hh: float = lerpf(r.half_height_ft[i], r.half_height_ft[i + 1], t)
			var u := across / hw
			var v := (pos_ft.y - core) / hh
			# A flat core over the middle half, easing to nothing at the
			# edges and top. (k: how strong the tunnel itself is here.)
			var ku := 1.0 - smoothstep(0.5, 1.0, absf(u))
			var kv := 1.0 - smoothstep(0.5, 1.0, absf(v)) if absf(v) < 1.0 else 0.0
			var k := ku * kv
			# Below the core of a canyon's river, the air never drops under
			# the floor share, down to the ground (see Floor Wind). (The
			# jets that follow the wind are out in the open sky: they fade
			# out underneath as before.)
			var kf := k
			if v < 0.0 and not r.get("follows_wind", false):
				kf = ku * maxf(kv, floor_wind)
			if kf > best[6]:
				var mph: float = lerpf(r.speed_mph[i], r.speed_mph[i + 1], t)
				var rise: float = r.core_ft[i + 1] - r.core_ft[i]
				var way := Vector3(ab.x, rise, ab.y).normalized()
				best = [way * mph * MPH * river_strength * kf, ri, run + seg * t, u, v, k, kf]
	# Right by the ground, friction slows it (see Floor Friction Ft).
	if best[6] > 0.0 and floor_friction_ft > 0.0:
		# (The exact ground here - the rough patches would smear a spire's
		# height out round it.)
		var above := pos_ft.y - (_ground_ft(pos_ft) if is_nan(ground_ft) else ground_ft)
		if above < floor_friction_ft:
			best[0] = best[0] * pow(clampf(above / floor_friction_ft, 0.02, 1.0), 0.35)
	return best


var _seg_cells := {}
var _seg_version := -1
var _river_runs: Array = []
const SEG_CELL_FT := 800.0


## The pieces of the air rivers (river, piece) that could reach this point:
## every piece is sorted once (and again whenever the jets that follow the
## wind are rebuilt) into squares 800 ft across, by how wide the river is
## there, so a look-up only checks the few pieces near it.
func _segments_near(p: Vector2, rivers: Array) -> Array:
	if _seg_version != rivers_version:
		_seg_version = rivers_version
		_seg_cells.clear()
		_river_runs.clear()
		for ri in rivers.size():
			var r: Dictionary = rivers[ri]
			var pts: PackedVector2Array = r.pts
			var runs := PackedFloat32Array([0.0])
			for i in pts.size() - 1:
				runs.append(runs[i] + pts[i].distance_to(pts[i + 1]))
				var wide := maxf(r.half_width_ft[i], r.half_width_ft[i + 1]) + 5.0
				var lo := pts[i].min(pts[i + 1]) - Vector2(wide, wide)
				var hi := pts[i].max(pts[i + 1]) + Vector2(wide, wide)
				for cz in range(floori(lo.y / SEG_CELL_FT), floori(hi.y / SEG_CELL_FT) + 1):
					for cx in range(floori(lo.x / SEG_CELL_FT), floori(hi.x / SEG_CELL_FT) + 1):
						var key := Vector2i(cx, cz)
						if not _seg_cells.has(key):
							_seg_cells[key] = []
						_seg_cells[key].append(Vector2i(ri, i))
			_river_runs.append(runs)
	return _seg_cells.get(Vector2i(floori(p.x / SEG_CELL_FT), floori(p.y / SEG_CELL_FT)), [])


var _river_boxes := {}
var _dyn_rivers: Array = []
var _dyn_key := Vector2(INF, INF)   # the wind's angle (radians) and speed when they were built
## Goes up by one each time the wind-following jets are rebuilt (so the
## pictures know to rebuild their tunnels).
var rivers_version := 0


## Every air river: the land's own, then the jets that follow the wind (see
## the Jets that follow the wind settings), rebuilt when the wind has
## shifted enough.
func all_rivers() -> Array:
	var land: Array = _land_features().get("rivers", [])
	var full := _main_full()
	var flat := Vector2(full.x, full.z)
	var key := Vector2(atan2(flat.y, flat.x), flat.length())
	var turned := absf(angle_difference(key.x, _dyn_key.x)) > deg_to_rad(rebuild_deg)
	var changed := absf(key.y - _dyn_key.y) > maxf(_dyn_key.y * rebuild_share, 1.0 * MPH)
	if is_inf(_dyn_key.x) or turned or changed:
		_dyn_key = key
		_dyn_rivers = _wind_jets(flat)
		_river_boxes.clear()
		rivers_version += 1
	if _dyn_rivers.is_empty():
		return land
	return land + _dyn_rivers


## Builds the jets that follow the wind (blowing this way and fast, feet per
## second, flat) - see the Jets that follow the wind settings. Each is an air
## river like the land's, marked "follows_wind".
func _wind_jets(flat: Vector2) -> Array:
	var out: Array = []
	var feats := _land_features()
	var mph := flat.length() / MPH
	if mph < 1.0 or not enabled:
		return out
	var w := flat.normalized()
	# --- Corner jets round the plateau's two sides.
	var pl: Dictionary = feats.get("plateau", {})
	if not pl.is_empty() and corner_jet > 0.0:
		var c: Vector2 = pl.center
		var R: float = float(pl.radius_ft) + corner_jet_out_ft
		var rim: float = pl.rim_ft
		var base: float = pl.base_ft
		var tall := rim - base
		for side: float in [-1.0, 1.0]:
			var pts := PackedVector2Array()
			var core := PackedFloat32Array()
			var hw := PackedFloat32Array()
			var hh := PackedFloat32Array()
			var speed := PackedFloat32Array()
			# From 60 degrees before the side to 60 after, in the way the wind
			# goes past.
			for k in 13:
				var t := -1.0 + k / 6.0
				var ang := atan2(w.y, w.x) + side * (PI * 0.5 + t * PI / 3.0) * -1.0
				var dir := Vector2.from_angle(ang)
				pts.append(c + dir * R)
				core.append(base + tall * 0.5)
				hw.append(corner_jet_out_ft * 0.8)
				hh.append(tall * 0.4)
				# Fastest square to the wind, easing off either way.
				speed.append(corner_jet * mph * pow(cos(t * PI * 0.5), 2.0))
			# (Make sure it runs the way the wind does.)
			if (pts[pts.size() - 1] - pts[0]).dot(w) < 0.0:
				pts.reverse()
				speed.reverse()
			out.append({"pts": pts, "core_ft": core, "half_width_ft": hw, "half_height_ft": hh, "speed_mph": speed, "follows_wind": true})
	# --- The barrier jet along the northern range.
	for r in feats.get("waves", []):
		var across: Vector2 = r.across
		var toward_mph := flat.dot(across) / MPH
		var toward_range := across
		if toward_mph < 0.0:
			toward_mph = -toward_mph
			toward_range = -across
		if toward_mph < barrier_jet_from_mph or barrier_jet <= 0.0:
			continue
		# It runs with the range on its right.
		var way := Vector2(toward_range.y, -toward_range.x)
		var mid: Vector2 = r.center - toward_range * (float(r.width_ft) * 0.5 + 1800.0)
		var half: float = r.half_length_ft
		var base: float = r.base_ft
		var pts := PackedVector2Array()
		var core := PackedFloat32Array()
		var hw := PackedFloat32Array()
		var hh := PackedFloat32Array()
		var speed := PackedFloat32Array()
		for k in 11:
			var t := -1.0 + k / 5.0
			pts.append(mid + way * t * half)
			core.append(base + 600.0)
			hw.append(1200.0)
			hh.append(500.0)
			speed.append(barrier_jet * toward_mph * (1.0 - pow(absf(t), 3.0)))
		out.append({"pts": pts, "core_ft": core, "half_width_ft": hw, "half_height_ft": hh, "speed_mph": speed, "follows_wind": true})
	return out


## How the rolls move the air at this point (feet per second; see the Rolls
## and dust devils settings): up in the rising lanes, down in the sinking
## ones, and across toward the rising lanes near the ground (away from them
## up high), as the rolls turn.
func _rolls_at(pos_ft: Vector3, ground: float, full: Vector3) -> Vector3:
	var k := _roll_strength(full)
	if k <= 0.0:
		return Vector3.ZERO
	var h := pos_ft.y - ground
	if h <= 0.0 or h >= roll_depth_ft or ground > roll_ground_limit() or _over_water(pos_ft.x, pos_ft.z):
		return Vector3.ZERO
	var w := _roll_way()
	var across := Vector2(-w.y, w.x)
	var y := (Vector2(pos_ft.x, pos_ft.z) - _roll_anchor()).dot(across)
	var ky := TAU * y / roll_spacing_ft
	var mz := PI * h / roll_depth_ft
	var A := roll_lift_fps * k
	var rise := A * sin(ky) * sin(mz)
	var side := A * (roll_spacing_ft / (2.0 * roll_depth_ft)) * cos(ky) * cos(mz) * 0.5
	return Vector3(across.x * side, rise, across.y * side)


## Rolls lie over the lowlands and the plateau, not over the mountains: no
## rolls where the ground is higher than this (feet; a little over the
## plateau's rim, or no limit without a plateau).
func roll_ground_limit() -> float:
	var pl: Dictionary = _land_features().get("plateau", {})
	return float(pl.rim_ft) + 300.0 if not pl.is_empty() else INF


## How strong the rolls are now (0..1; see Roll Form Seconds). (Tiny
## leftovers count as none.)
func _roll_strength(full: Vector3) -> float:
	if not rolls or roll_lift_fps <= 0.0:
		return 0.0
	if is_nan(roll_power):
		roll_power = _roll_strength_for(full)
	return roll_power if roll_power > 0.02 else 0.0


## How strong the rolls would become in this wind, given time (0..1).
func _roll_strength_for(full: Vector3) -> float:
	if not rolls or roll_lift_fps <= 0.0:
		return 0.0
	var mph := Vector2(full.x, full.z).length() / MPH
	return clampf((mph - roll_from_mph) / roll_full_more_mph, 0.0, 1.0)


## Where the rolls' rising lanes are, for drawing them: the way they run
## (flat, and as an angle), the way across, the point they're laid out from,
## how far apart, and how far across from that point the first one's middle
## is (feet). Empty when there are none.
func roll_lanes() -> Dictionary:
	var full := _main_full()
	var k := _roll_strength(full)
	if k <= 0.0 or not enabled:
		return {}
	var w := _roll_way()
	return {"way": w, "angle": roll_angle, "across": Vector2(-w.y, w.x), "anchor": _roll_anchor(), "spacing": roll_spacing_ft, "first": roll_spacing_ft * 0.25, "depth": roll_depth_ft, "strength": k}


## Thermal streets: how much stronger (or weaker) a thermal at this spot is,
## for where it sits among the rolls' lanes.
func _street_factor(spot: Vector2, full: Vector3) -> float:
	var k := _roll_strength(full) * thermal_streets
	if k <= 0.0:
		return 1.0
	var w := _roll_way()
	var y := (spot - _roll_anchor()).dot(Vector2(-w.y, w.x))
	return lerpf(1.0, 0.3 + 1.2 * maxf(sin(TAU * y / roll_spacing_ft), 0.0), k)


## The dust devils going now near a point (within this distance, feet): each
## {center (its foot, feet), id, spin (+1 or -1), power (0..1), ground_ft}.
func dust_devils_near(pos_ft: Vector3, within_ft: float) -> Array:
	var out: Array = []
	if not dust_devils or not enabled:
		return out
	var sp := devil_spacing_ft
	var reach := ceili(within_ft / sp) + 1
	var cx := floori(pos_ft.x / sp)
	var cz := floori(pos_ft.z / sp)
	var full := _main_full()
	var drift := Vector2(full.x, full.z) * 0.8
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var d := _devil(cx + dx, cz + dz, drift)
			if d.is_empty():
				continue
			if Vector2(pos_ft.x, pos_ft.z).distance_to(d.center) <= within_ft:
				out.append(d)
	return out


## The dust devil from one starting place, if it has one going now: it
## starts on hot flat ground (the plateau top), drifts with the wind, grows,
## lives, and dies away.
func _devil(i: int, j: int, drift: Vector2) -> Dictionary:
	var period := devil_life_seconds / maxf(devil_share, 0.01)
	var t := fposmod(time_s + _hash(i, j, 11) * period, period)
	if t >= devil_life_seconds:
		return {}
	var start := Vector2((i + 0.15 + 0.7 * _hash(i, j, 12)) * devil_spacing_ft, (j + 0.15 + 0.7 * _hash(i, j, 13)) * devil_spacing_ft)
	if not _hot_flat(start):
		return {}
	var at := start + drift * t
	if not _hot_flat(at):
		return {}
	var power := pow(sin(PI * t / devil_life_seconds), 0.5)
	return {"center": at, "id": i * 100003 + j, "spin": 1.0 if _hash(i, j, 14) < 0.5 else -1.0, "power": power, "ground_ft": _ground_near(at.x, at.y)}


## Whether a spot is hot, flat ground where dust devils can form (the
## plateau's top, away from its edges and cracks).
func _hot_flat(p: Vector2) -> bool:
	var pl: Dictionary = _land_features().get("plateau", {})
	if pl.is_empty():
		return false
	if p.distance_to(pl.center) > float(pl.radius_ft) * 0.85:
		return false
	return _ground_near(p.x, p.y) > float(pl.rim_ft) - 60.0


var _devils_now: Array = []
var _devils_when := -INF


## The dust devils going now within a few miles of the dragon (or of the
## middle of the world), looked up a few times a second and kept.
func _active_devils() -> Array:
	if absf(time_s - _devils_when) < 0.25:
		return _devils_now
	_devils_when = time_s
	var at := Vector3.ZERO
	if focus != null and is_instance_valid(focus):
		at = focus.global_position / 0.3048
	_devils_now = dust_devils_near(at, 15000.0)
	return _devils_now


## How the dust devils move the air at this point (feet per second): rising
## fast in the middle, spinning round it.
func _devils_at(pos_ft: Vector3, _ground: float, _full: Vector3) -> Vector3:
	var out := Vector3.ZERO
	var reach := devil_width_ft * 3.0
	for d in _active_devils():
		if Vector2(pos_ft.x, pos_ft.z).distance_to(d.center) > reach:
			continue
		var h: float = pos_ft.y - float(d.ground_ft)
		if h < 0.0 or h > devil_height_ft:
			continue
		var rc := devil_width_ft * 0.5 * (1.0 + h / devil_height_ft)
		var rel := Vector2(pos_ft.x, pos_ft.z) - (d.center as Vector2)
		var r := rel.length()
		var p: float = d.power * (1.0 - smoothstep(devil_height_ft * 0.6, devil_height_ft, h))
		var x := r / rc
		out.y += devil_lift_fps * p * exp(-x * x)
		if r > 0.01:
			var spin: float = devil_spin_fps * p * 2.0 * x / (1.0 + x * x) * float(d.spin)
			var t := Vector2(-rel.y, rel.x) / r * spin
			out.x += t.x
			out.z += t.y
	return out




## Mountain waves (see the Mountain waves settings): how fast the air rises
## (+) or sinks (-) at this point from the waves behind the land's
## wave-making ranges (feet per second).
func _waves_at(pos_ft: Vector3, full: Vector3) -> float:
	var total := 0.0
	var p := Vector2(pos_ft.x, pos_ft.z)
	for r in _land_features().get("waves", []):
		var across: Vector2 = r.across   # unit, square to the range
		var u := Vector2(full.x, full.z).dot(across)
		if absf(u) < 1.0:
			continue
		var downwind := across * signf(u)
		var rel: Vector2 = p - r.center
		# Past the crest, downwind (the lee slope first, then the waves).
		var d := rel.dot(downwind) - float(r.width_ft) * 0.5
		if d <= 0.0:
			continue
		var along := rel.dot(Vector2(-across.y, across.x))
		var side := 1.0 - smoothstep(float(r.half_length_ft) * 0.7, float(r.half_length_ft) * 1.2, absf(along))
		if side <= 0.0:
			continue
		var speed := absf(u)
		var lam := wave_length_ft * maxf(speed / (10.0 * MPH), 0.5)
		# Sinking just behind the range, rising half a wave further on, and
		# so on, weakening downwind.
		var wave := -sin(TAU * d / lam) * exp(-d / wave_reach_ft)
		# From a little above the ground up past the range's top, fading out
		# above.
		var top: float = r.top_ft
		var env := smoothstep(r.base_ft + 200.0, r.base_ft + 1200.0, pos_ft.y) * exp(-maxf(pos_ft.y - top, 0.0) / wave_height_ft)
		total += wave_strength * speed * wave * env * side
	return total


## The ground's height near a point (feet), blended from the patches round
## it (quicker than asking the land itself, and smoothed over about 100 ft).
func _ground_near(x: float, z: float) -> float:
	var fx := x / PATCH_FT
	var fz := z / PATCH_FT
	var cx := floori(fx)
	var cz := floori(fz)
	var tx := fx - cx
	var tz := fz - cz
	return lerpf(lerpf(_patch(cx, cz)[0], _patch(cx + 1, cz)[0], tx), lerpf(_patch(cx, cz + 1)[0], _patch(cx + 1, cz + 1)[0], tx), tz)


## The land's shape at a point (feet), blended from the patches round it:
## [ground, slope x, slope z, canyon direction (2 numbers), how canyon-like,
## canyon wall top, how much it's a meeting of canyons, local rim top].
func _land_at(x: float, z: float) -> PackedFloat32Array:
	var fx := x / PATCH_FT
	var fz := z / PATCH_FT
	var cx := floori(fx)
	var cz := floori(fz)
	var tx := fx - cx
	var tz := fz - cz
	var a := _patch(cx, cz)
	var b := _patch(cx + 1, cz)
	var c := _patch(cx, cz + 1)
	var d := _patch(cx + 1, cz + 1)
	var out := PackedFloat32Array()
	out.resize(a.size())
	for i in a.size():
		out[i] = lerpf(lerpf(a[i], b[i], tx), lerpf(c[i], d[i], tx), tz)
	return out


## Reads (once) the land's shape at a patch corner: the ground's height and
## slope, and whether it's in a canyon or pass (walls on both sides, open both
## ways along it) - checked at two distances, for narrow cracks and for wide
## canyons and mountain passes.
func _patch(cx: int, cz: int) -> PackedFloat32Array:
	var key := cx * 100003 + cz
	if _patches.has(key):
		return _patches[key]
	var x := cx * PATCH_FT
	var z := cz * PATCH_FT
	var h0 := _h(x, z)
	var s := 130.0
	var gx := (_h(x + s, z) - _h(x - s, z)) / (2.0 * s)
	var gz := (_h(x, z + s) - _h(x, z - s)) / (2.0 * s)
	var best := 0.0
	var best_ang := 0.0
	var best_top := h0
	var walls_round := 0.0
	var rim_top := h0
	# (Round in 8 directions close in, 16 further out, so narrower cracks
	# between the samples aren't missed.)
	for ring in [[400.0, 8], [1200.0, 16]]:
		var r: float = ring[0]
		var n: int = ring[1]
		var hs := PackedFloat32Array()
		for k in n:
			var a := k * TAU / n
			hs.append(_h(x + cos(a) * r, z + sin(a) * r))
		# Where canyons meet: going round, the walls come in three or more
		# separate stretches with ways out between them (a single canyon has
		# two walls, a lone cliff one).
		# ("Wall" = at least halfway up to the highest ground round the ring,
		# so the floors of side cracks count as ways out.)
		var top := h0
		for hv in hs:
			top = maxf(top, hv)
		rim_top = maxf(rim_top, top)
		var wall_h := h0 + maxf(60.0, (top - h0) * 0.5)
		var walls := 0
		for k in n:
			if hs[k] > wall_h and hs[(k + n - 1) % n] <= wall_h:
				walls += 1
		walls_round = maxf(walls_round, clampf(walls - 2.0, 0.0, 1.0))
		# A canyon or pass: both ends of a line through here open, both sides
		# across it walled.
		@warning_ignore("integer_division")
		var half := n / 2
		@warning_ignore("integer_division")
		var quarter := n / 4
		for k in half:
			var ends := maxf(hs[k], hs[k + half])
			var j := (k + quarter) % n
			var sides := minf(hs[j], hs[(j + half) % n])
			if sides - h0 < 40.0:
				continue
			var strength := clampf((sides - ends) / (sides - h0), 0.0, 1.0)
			if strength > best:
				best = strength
				best_ang = k * TAU / n
				best_top = sides
	# (The canyon's direction is stored doubled, as cos and sin of twice the
	# angle, so a canyon running one way and the same canyon "the other way"
	# blend together instead of cancelling out.)
	var v := PackedFloat32Array([h0, gx, gz, cos(best_ang * 2.0), sin(best_ang * 2.0), best, best_top, walls_round, rim_top])
	_patches[key] = v
	return v


func _h(x: float, z: float) -> float:
	return terrain.height_ft_quick(x, z)


func _ground_ft(pos_ft: Vector3) -> float:
	if terrain != null and terrain.has_terrain():
		return terrain.height_ft_at(pos_ft)
	return 0.0


## The main wind only (no gusts) at this point: its drifting direction and
## strength, slowed near the ground.
func main_wind_at(pos_ft: Vector3) -> Vector3:
	if not enabled or wind_mph <= 0.0:
		return Vector3.ZERO
	return _main_full() * _height_factor(pos_ft.y - _ground_ft(pos_ft))


## The main wind at full strength (up high, before the ground slows it): its
## drifting direction and strength right now.
func _main_full() -> Vector3:
	var dir_deg := wind_from_deg + direction_wander_deg * _wander.get_noise_1d(time_s / direction_wander_seconds) * 1.4
	var strength := 1.0 + strength_wander * _wander.get_noise_1d(1000.0 + time_s / (direction_wander_seconds * 0.5)) * 1.4
	# Blowing FROM dir_deg means moving toward the opposite way.
	return -_from_dir(dir_deg) * wind_mph * MPH * maxf(strength, 0.0)


## The direction the wind comes FROM, for a compass angle: 0 = from straight
## ahead of where he starts (he starts facing +Z), 90 = from his right.
func _from_dir(deg: float) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(-sin(a), 0.0, cos(a))


## 0 at the ground, rising to 1 at Full Wind Height and staying 1 above it
## (so Wind Mph is the wind's real speed up high).
## (Given his height above the ground, in feet.)
func _height_factor(above_ground_ft: float) -> float:
	var h := maxf(above_ground_ft, 0.0)
	return clampf(pow(h / full_wind_height_ft, height_curve), 0.0, 1.0)
