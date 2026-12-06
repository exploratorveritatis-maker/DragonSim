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
	_warm_up()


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
	if terrain_effects and terrain != null and terrain.has_terrain():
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
	flat += Vector3(water.x, 0.0, water.z)
	up += water.y
	rough += water.w
	last_rough = clampf(rough, 0.0, 1.5)
	if air_rivers:
		var river := rivers_at(pos_ft)
		flat += Vector3(river.x, 0.0, river.z)
		up += river.y
	# All of it parts round the spires.
	if spire_flow:
		var bent := _around_spires(pos_ft, Vector3(flat.x, up, flat.z))
		flat = Vector3(bent.x, 0.0, bent.z)
		up = bent.y
	return Vector4(flat.x, main.y + up, flat.z, last_rough)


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
	return v


## Bends the air (this velocity, feet per second, at this point) round any
## spire it's near - see the Around spires settings.
func _around_spires(pos_ft: Vector3, v: Vector3) -> Vector3:
	var spires: Array = _land_features().get("spires", [])
	if spires.is_empty():
		return v
	var p := Vector2(pos_ft.x, pos_ft.z)
	for sp in spires:
		var c: Vector2 = sp.center
		var R: float = sp.radius_ft
		var rel := p - c
		var r := rel.length()
		if r > R * (2.0 + 2.0 * wake_length):
			continue
		var top: float = sp.top_ft
		if pos_ft.y > top + R:
			continue
		var flat := Vector2(v.x, v.z)
		var U := flat.length()
		if U < 0.5:
			continue
		if r < R:
			# (Inside the rock.)
			return Vector3.ZERO
		# How much of it there is at this height: full below the top,
		# fading out just above it.
		var hk := 1.0 - smoothstep(top - R * 0.5, top + R, pos_ft.y)
		var e := flat / U
		var n := Vector2(-e.y, e.x)
		var x := rel.dot(e)     # downstream of the spire's middle
		var y := rel.dot(n)     # across
		var r2 := r * r
		var r4 := r2 * r2
		# Flowing round a round post: faster at the sides, slower in front
		# (scaled down to Flank Speedup) ...
		var du := -U * R * R * (x * x - y * y) / r4 * flank_speedup
		var dw := -U * 2.0 * R * R * x * y / r4 * flank_speedup
		# ... behind, the wake takes over from that.
		var behind := smoothstep(0.0, R, x)
		du *= 1.0 - behind
		dw *= 1.0 - behind
		var D := 2.0 * R
		if x > 0.0:
			var spread := R * (1.0 + x / (3.0 * D))
			var fade := exp(-x / (wake_length * D))
			du -= U * wake_calm * fade * exp(-pow(y / spread, 2.0)) * behind
			# The swirls: peeling off one side then the other, drifting
			# downstream at most of the speed.
			if eddy_strength > 0.0:
				var gap := eddy_spacing * D * 0.5
				var travel := 0.85 * U * time_s / gap
				var first := floori(travel)
				var part := travel - first
				var core := 0.4 * R
				for k in 6:
					var xk := R + (part + k) * gap
					var m := first - k
					var side := 1.0 if posmod(m, 2) == 0 else -1.0
					var yk := side * 0.3 * D
					var dv := Vector2(x - xk, y - yk)
					var d2 := dv.length_squared()
					# (The swirls on one side spin one way, the other side the
					# other - each turning back toward the wake's middle.)
					var spin := -side * eddy_strength * U * R * exp(-xk / (wake_length * D)) * smoothstep(R, 2.0 * R, xk)
					var swirl := Vector2(-dv.y, dv.x) * spin / (d2 + core * core)
					du += swirl.x
					dw += swirl.y
		# Down the front face.
		var dz := 0.0
		if x < 0.0:
			dz = -front_downwash * U * exp(-pow((r - R) / (0.6 * R), 2.0)) * pow(-x / r, 2.0)
		var bent := e * (U + du * hk) + n * dw * hk
		v = Vector3(bent.x, v.y + dz * hk, bent.y)
	return v


## The air rivers (see the Air rivers settings): how the rivers move the air
## at this point (feet per second; zero outside them).
func rivers_at(pos_ft: Vector3) -> Vector3:
	var info := river_info(pos_ft)
	return info[0]


## Where a point is in the air rivers: [flow (feet per second), which river
## (-1 = none), how far along it (feet), how far across from its middle
## (-1..1 of its half width, + = right of the way it flows), how far up from
## its core (-1..1 of its half height), how strong there (0..1)].
func river_info(pos_ft: Vector3) -> Array:
	var none := [Vector3.ZERO, -1, 0.0, 0.0, 0.0, 0.0]
	if not enabled or not air_rivers or river_strength <= 0.0:
		return none
	var rivers: Array = _land_features().get("rivers", [])
	var best := none
	var p := Vector2(pos_ft.x, pos_ft.z)
	for ri in rivers.size():
		var r: Dictionary = rivers[ri]
		var box: Rect2 = _river_box(ri, r)
		if not box.has_point(p):
			continue
		var pts: PackedVector2Array = r.pts
		var run := 0.0
		for i in pts.size() - 1:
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
				if absf(v) < 1.0:
					# A flat core over the middle half, easing to nothing at
					# the edges, top and bottom.
					var k := (1.0 - smoothstep(0.5, 1.0, absf(u))) * (1.0 - smoothstep(0.5, 1.0, absf(v)))
					if k > best[5]:
						var mph: float = lerpf(r.speed_mph[i], r.speed_mph[i + 1], t)
						var rise: float = r.core_ft[i + 1] - r.core_ft[i]
						var way := Vector3(ab.x, rise, ab.y).normalized()
						best = [way * mph * MPH * river_strength * k, ri, run + seg * t, u, v, k]
			run += seg
	return best


var _river_boxes := {}


## The area a river covers (flat, feet), worked out once.
func _river_box(ri: int, r: Dictionary) -> Rect2:
	if _river_boxes.has(ri):
		return _river_boxes[ri]
	var pts: PackedVector2Array = r.pts
	var box := Rect2(pts[0], Vector2.ZERO)
	var widest := 0.0
	for i in pts.size():
		box = box.expand(pts[i])
		widest = maxf(widest, r.half_width_ft[i])
	box = box.grow(widest + 10.0)
	_river_boxes[ri] = box
	return box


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
