extends Node
## Trial Land
## ---------------------------------------------------------------------------
## Generates the "plateau trial" landscape (World Terrain builds it with this
## when its Land Kind is "Plateau trial"). The lore it follows:
##
##   The giants flattened a small mountain at the southern foot of a mountain
##   range and used it as a chopping block. Their axe strikes cracked the
##   stone: long fracture canyons spread out from the impact points, and the
##   corners where the cracks meet are chipped and broken. One crack broke
##   into an underground river, which now pours out at the head of that crack
##   and runs southwest along it, out of the plateau and across a valley into
##   a lake. An outlet river leaves the lake heading west.
##
## WHERE THINGS ARE (compass directions; the dragon starts facing southwest,
## which is "heading 0" in the game's readout):
##   - You start on the plateau's rim at the head of the main crack, at the
##     middle of the world (0, 0), facing southwest down the canyon.
##   - The impact hub (where several cracks meet) is partway down the main
##     crack, at the plateau's middle.
##   - Other cracks run from the hub northwest and south-southwest to the
##     plateau's edge, one runs east and dies out partway, and a separate
##     crack from a smaller impact east of the hub runs roughly north-south
##     (across the usual west wind). A curved ring crack arcs round the hub
##     on its west side.
##   - The valley and lake are southwest of the plateau; the mountains are to
##     the north, with a pass (a gap in the ridge) due north of the plateau.
##   - Rock spires stand in the main canyon, on the side away from the river.
##
## Every distance below is in feet. Changing any of them rebuilds the land the
## next time the game runs (it takes a few seconds; World Terrain notices the
## settings changed). Changing Land Seed gives different jagged crack shapes
## and different hills with everything else the same.
## ---------------------------------------------------------------------------

const FT := 0.3048
## Bump this when the generator's code changes, so saved land is rebuilt.
const VERSION := 7

# Compass directions on the ground (x, z). The dragon starts facing +z, and
# that's southwest.
const SW := Vector2(0.0, 1.0)
const NE := Vector2(0.0, -1.0)
const NW := Vector2(-1.0, 0.0)
const SE := Vector2(1.0, 0.0)
const NORTH := Vector2(-0.70710678, -0.70710678)
const SOUTH := Vector2(0.70710678, 0.70710678)
const EAST := Vector2(0.70710678, -0.70710678)
const WEST := Vector2(-0.70710678, 0.70710678)

@export_group("Plateau")
## How far the plateau reaches from its middle to its outer cliffs.
@export_range(3000.0, 12000.0, 100.0) var plateau_radius_ft: float = 7200.0
## How high the plateau's flat top is above the lowland around it.
@export_range(300.0, 2500.0, 10.0) var rim_height_ft: float = 985.0
## How wide (across, seen from above) the outer cliff is. Smaller = steeper.
@export_range(100.0, 800.0, 10.0) var cliff_width_ft: float = 260.0
## How far from the start (the head of the main crack) the impact hub is.
@export_range(1500.0, 6000.0, 100.0) var start_to_hub_ft: float = 3600.0

@export_group("Main crack (the river canyon)")
## How deep the canyon is at its head, below your starting rim.
@export_range(200.0, 1500.0, 10.0) var canyon_depth_ft: float = 800.0
## Rim to rim at the head (a quarter mile is 1320 ft).
@export_range(300.0, 3000.0, 10.0) var canyon_width_head_ft: float = 1320.0
## Rim to rim where it leaves the plateau (half a mile is 2640 ft).
@export_range(300.0, 5000.0, 10.0) var canyon_width_exit_ft: float = 2640.0

@export_group("Slots and basins (main crack)")
## Along the main crack the walls close in and open out by turns: narrow
## SLOTS, where the air river is squeezed into a fast, tight tunnel, and wide
## BASINS between them, crowded with spires, where it slows and spreads and
## racers can overtake (if they find a way through). The head, the hub and
## the mouth keep their normal width.
## How many slots.
@export_range(0, 8, 1) var slot_count: int = 4
## How wide a slot is, as a share of the canyon's normal width there.
@export_range(0.15, 1.0, 0.05) var slot_width: float = 0.35
## How wide a basin is, as a share of the canyon's normal width there.
@export_range(0.8, 2.0, 0.05) var basin_width: float = 1.15

@export_group("Spire fields (in the basins)")
## Each basin is littered with spires in staggered rows across it, so the
## air (and you) must weave: a slalom through the gaps, sheltered pockets
## behind rocks, fast jets between close pairs, and short rocks to swoop
## over.
## How much of each basin's length the field fills (0..1).
@export_range(0.0, 1.0, 0.05) var field_length: float = 0.9
## How far apart the rows are, along the canyon (feet).
@export_range(80.0, 1000.0, 10.0) var field_row_spacing_ft: float = 260.0
## How far apart the spires in a row are, across the canyon (feet).
@export_range(80.0, 1000.0, 10.0) var field_across_spacing_ft: float = 300.0
## Their widths, least and most (feet).
@export_range(20.0, 300.0, 5.0) var field_width_least_ft: float = 40.0
@export_range(20.0, 400.0, 5.0) var field_width_most_ft: float = 150.0
## How often a spire gets a close partner beside it (0..1).
@export_range(0.0, 1.0, 0.05) var field_pair_chance: float = 0.25
## What share of them are short, and how far below the rim their tops are
## (feet; the canyon is about 800 ft deep, and the air river's top about
## 300 ft below the rim).
@export_range(0.0, 1.0, 0.05) var field_short_share: float = 0.4
@export_range(100.0, 900.0, 10.0) var field_short_below_least_ft: float = 380.0
@export_range(100.0, 900.0, 10.0) var field_short_below_most_ft: float = 600.0

@export_group("Sky obstacles (stand-in shapes)")
## Rock islands floating in the air and stone arches, standing in the air's
## way: they split the currents into fast jets through the gaps between them
## (the dangerous speed tunnels), with choppy wakes behind. For now they're
## simple shapes standing in for the real models. You can land on top of
## them; flying into one hard enough is a crash.
@export var sky_obstacles := true
## How many floating islands along the valley (across the air river from the
## canyon's mouth to the lake), round the plateau's sides (in the corner
## jets), and high over the land.
@export_range(0, 30, 1) var valley_islands: int = 12
@export_range(0, 40, 1) var ring_islands: int = 16
@export_range(0, 20, 1) var high_islands: int = 6
## How many stone arches across the valley's air river.
@export_range(0, 8, 1) var valley_arches: int = 3
## Islands floating inside the canyon's air rivers, at their cores' height:
## how many in each slot (small ones - a slot's fast lane with a rock in
## it), in each basin (bigger, with the spires), and along each side crack.
@export_range(0, 4, 1) var slot_islands: int = 1
@export_range(0, 8, 1) var basin_islands: int = 3
@export_range(0, 10, 1) var side_crack_islands: int = 3

@export_group("Air rivers (daytime valley winds)")
## On a sunny day the ground warms the air over the land, and air flows UP
## the valleys toward the warm high ground, all day - "valley winds". Here
## they make rivers of air you can ride: from over the lake, up the valley,
## into the main crack and up it to its head; and from the hub out along the
## northwest and south-southwest cracks. Each has a fast core, slowing toward
## its edges, roughly in the lower middle of the crack (see wind_field.gd's
## Air rivers settings for how strongly they blow in the game).
## How fast the main river's core blows (mph): lake, valley, main crack.
@export_range(0.0, 60.0, 0.5) var valley_wind_mph: float = 20.0
## How fast the side rivers' cores blow (mph): the northwest and
## south-southwest cracks.
@export_range(0.0, 60.0, 0.5) var side_valley_wind_mph: float = 14.0
## Where the core sits between a crack's floor and its rim (0 = floor,
## 1 = rim).
@export_range(0.05, 0.95, 0.05) var valley_wind_core_height: float = 0.35
## How tall the river is, as a share of the crack's depth (the core is the
## middle half of that; it slows to nothing at the top and bottom).
@export_range(0.1, 1.0, 0.05) var valley_wind_thickness: float = 0.55
## How wide the river is, as a share of the crack's width (rim to rim).
@export_range(0.1, 1.0, 0.05) var valley_wind_width: float = 0.6
## Out over the valley and lake (no crack walls): the river's width and
## height (feet), and how high its middle is above the ground.
## Squeezed through a slot, the river speeds up to get the same air through:
## half the width = this much faster (1 = twice as fast, as water would;
## 0 = no faster). It's capped at Squeeze Most times its normal speed.
@export_range(0.0, 1.5, 0.05) var river_squeeze: float = 1.0
@export_range(1.0, 4.0, 0.05) var squeeze_most: float = 2.0
@export_range(100.0, 5000.0, 10.0) var open_valley_wind_width_ft: float = 1400.0
@export_range(50.0, 2000.0, 10.0) var open_valley_wind_thickness_ft: float = 300.0
@export_range(20.0, 2000.0, 10.0) var open_valley_wind_height_ft: float = 200.0

@export_group("Other cracks and the impact hub")
## Rim to rim of the other cracks.
@export_range(150.0, 2000.0, 10.0) var side_crack_width_ft: float = 800.0
## How deep the other cracks are.
@export_range(100.0, 1200.0, 10.0) var side_crack_depth_ft: float = 600.0
## How far the broken-open pit at the impact hub reaches from its middle.
@export_range(300.0, 3000.0, 10.0) var hub_radius_ft: float = 1000.0
## How hard the corners around impact points are chipped (0 = clean, 1 = a
## lot: chunks broken off in steps up to about half the plateau's height).
@export_range(0.0, 1.0, 0.05) var chipping: float = 0.7

@export_group("Spires (in the main canyon)")
## How many rock spires stand in the main canyon (at most 7).
@export_range(0, 7, 1) var spire_count: int = 6
## The width of a spire's top, smallest and largest (the ground's points are
## about 13 ft apart, so 80 ft is a ring of about 20 points round the top).
@export_range(40.0, 400.0, 5.0) var spire_top_min_ft: float = 70.0
@export_range(40.0, 400.0, 5.0) var spire_top_max_ft: float = 110.0
## How far below the rim the spires' tops are, least and most.
@export_range(0.0, 600.0, 5.0) var spire_below_rim_min_ft: float = 30.0
@export_range(0.0, 600.0, 5.0) var spire_below_rim_max_ft: float = 200.0

@export_group("Valley, river and lake")
## How far past the plateau's southwest cliffs the lake's middle is.
@export_range(1500.0, 10000.0, 100.0) var lake_distance_ft: float = 4300.0
## The lake's width (half a mile is 2640 ft).
@export_range(500.0, 6000.0, 50.0) var lake_width_ft: float = 2640.0
## The river's width in the canyon and in the valley.
@export_range(30.0, 400.0, 5.0) var river_width_ft: float = 160.0
## How high the valley's sides rise above its floor (low ridges either side
## of it, out to about half a mile from the river's line).
@export_range(0.0, 1000.0, 10.0) var valley_side_height_ft: float = 300.0
## How many times the river swings side to side down the canyon.
@export_range(0.0, 8.0, 0.5) var river_swings: float = 3.5

@export_group("Lowland and mountains")
## How tall the rolling hills of the lowland are.
@export_range(0.0, 600.0, 5.0) var hill_height_ft: float = 180.0
## How tall the mountain ridge to the north is.
@export_range(0.0, 6000.0, 50.0) var mountain_height_ft: float = 3100.0
## How far north of the plateau's cliffs the ridge's crest line is.
@export_range(2000.0, 10000.0, 100.0) var mountain_distance_ft: float = 4300.0
## How wide the pass (the gap in the ridge, due north of the plateau) is.
@export_range(300.0, 5000.0, 50.0) var pass_width_ft: float = 1600.0

@export_group("Variety")
## Change for different jagged crack shapes and hills, same layout.
@export var land_seed: int = 1

# --- The plan (worked out by plan(), in meters) ------------------------------
var center := Vector2.ZERO         # the plateau's middle, and the impact hub
var radius := 0.0                  # the plateau's radius
var rim := 0.0                     # the plateau top's height
var cracks: Array = []             # each {pts, w (half widths), floor}
var impacts: Array = []            # each {c, r, floor, chip}
var spires: Array = []             # each {c, top_r, top_h}
var rivers: Array = []             # each {pts, water, hw}
var lake_center := Vector2.ZERO
var lake_radius := 0.0
var lake_level := 6.0
var valley_pts := PackedVector2Array()
var mountain_mid := Vector2.ZERO
var _rng := RandomNumberGenerator.new()


## A text that changes whenever a setting that shapes the land changes (World
## Terrain saves it with the land and rebuilds when it doesn't match).
func signature() -> String:
	var parts: Array = [VERSION]
	for p in get_property_list():
		if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE and p.usage & PROPERTY_USAGE_EDITOR:
			parts.append("%s=%s" % [p.name, str(get(p.name))])
	return ",".join(parts)


## Works out where everything goes (cracks, hub, spires, rivers, lake).
## Cheap, and always the same for the same settings, so it's run on every
## start (the water needs it even when the land was loaded from disk).
func plan() -> void:
	_rng.seed = land_seed * 7919 + 13
	radius = plateau_radius_ft * FT
	rim = rim_height_ft * FT
	center = SW * start_to_hub_ft * FT
	cracks.clear()
	impacts.clear()
	spires.clear()
	rivers.clear()
	# --- The main crack: from its head (just ahead of the start) through the
	# hub and out past the plateau's southwest cliffs.
	var w_head := canyon_width_head_ft * FT * 0.5
	var w_exit := canyon_width_exit_ft * FT * 0.5
	# (The head's rounded end reaches back w_head from its point, so the point
	# sits w_head plus a little ahead of the start: the rim is just in front.)
	var head := SW * (w_head + 60.0)
	var exit_pt := center + SW * (radius + 260.0)
	var pts := _jag(head, center, 3, 0.07)
	var rest := _jag(center, exit_pt, 3, 0.07)
	for i in range(1, rest.size()):
		pts.append(rest[i])
	var ts := _ts(pts)
	var water_head := rim - canyon_depth_ft * FT - 1.5
	var water_exit := 10.0
	# (Where along the main crack the hub is: the point that IS the hub.)
	var hub_t := 0.0
	for i in pts.size():
		if pts[i] == center:
			hub_t = ts[i]
	_hub_t = hub_t
	_w_head = w_head
	_w_exit = w_exit
	# Many points along it (about every 100 ft), so the slots and basins can
	# be shaped: the width at each is the canyon's normal width there times
	# the slot or basin share (see Slots and basins).
	var dense := PackedVector2Array()
	var w := PackedFloat32Array()
	var w_open := PackedFloat32Array()
	var fl := PackedFloat32Array()
	var count := maxi(int(_length(pts) / (100.0 * FT)), 8)
	for k in count + 1:
		var t := float(k) / count
		dense.append(_along(pts, ts, t)[0])
		w.append(_canyon_half_width(t))
		w_open.append(lerpf(w_head, w_exit, t))
		fl.append(lerpf(water_head, water_exit, t) + 1.5)
	pts = dense
	ts = _ts(pts)
	cracks.append({"pts": pts, "w": w, "floor": fl, "w_open": w_open})
	var main_pts := pts
	var main_ts := ts
	_main_pts = pts
	_main_ts = ts
	_water_head = water_head
	_water_exit = water_exit
	var hub_floor := lerpf(water_head, water_exit, hub_t) + 1.5
	# --- The impact hub, and a smaller impact east of it.
	impacts.append({"c": center, "r": hub_radius_ft * FT, "floor": hub_floor, "chip": 1.0})
	var side_w := side_crack_width_ft * FT * 0.5
	var side_floor := rim - side_crack_depth_ft * FT
	# --- Other cracks from the hub: northwest and south-southwest to the
	# edge, and east dying out partway.
	_add_crack(center, NW.rotated(deg_to_rad(12.0)), radius + 200.0, side_w, side_floor, hub_floor, false, true)
	_add_crack(center, SOUTH.rotated(deg_to_rad(18.0)), radius + 200.0, side_w * 0.85, side_floor + 40.0, hub_floor, false, true)
	_add_crack(center, EAST.rotated(deg_to_rad(-8.0)), radius * 0.68, side_w * 0.8, side_floor + 20.0, hub_floor, false, false)
	# --- A crack from a smaller impact east of the hub, running roughly north
	# to south (across a west wind), dying out at both ends.
	var impact2 := center + EAST * radius * 0.5
	var cross_dir := NORTH.rotated(deg_to_rad(25.0))
	var cross_floor := rim - side_crack_depth_ft * FT * 0.8
	_add_crack(impact2 - cross_dir * radius * 0.36, cross_dir, radius * 0.72, side_w * 0.75, cross_floor, cross_floor, true, false)
	impacts.append({"c": impact2, "r": hub_radius_ft * FT * 0.35, "floor": cross_floor, "chip": 0.6})
	# --- A ring crack: an arc round the hub on its west side.
	var arc := PackedVector2Array()
	var arc_r := radius * 0.32
	for i in 13:
		var a := deg_to_rad(lerpf(112.0, 160.0, i / 12.0))
		arc.append(center + Vector2(cos(a), sin(a)) * arc_r * (1.0 + _rng.randf_range(-0.04, 0.04)))
	var arc_ts := _ts(arc)
	var aw := PackedFloat32Array()
	var af := PackedFloat32Array()
	for t in arc_ts:
		var taper := minf(smoothstep(0.0, 0.35, t), 1.0 - smoothstep(0.65, 1.0, t))
		aw.append(side_w * 0.5 * maxf(taper, 0.06))
		af.append(lerpf(rim + 5.0, rim - 110.0, taper))
	cracks.append({"pts": arc, "w": aw, "floor": af})
	# --- The river: down the main crack, swinging side to side, then across
	# the valley to the lake, then the outlet west.
	lake_radius = lake_width_ft * FT * 0.5
	lake_center = center + SW * (radius + lake_distance_ft * FT)
	var rw := river_width_ft * FT * 0.5
	var canyon_river := PackedVector2Array()
	var canyon_water := PackedFloat32Array()
	var total := _length(main_pts)
	var steps := int(total / 15.0)
	for k in steps + 1:
		var t := float(k) / steps
		var at := _along(main_pts, main_ts, t)
		var p: Vector2 = at[0]
		var n: Vector2 = at[1]
		var amp := 0.35 * _canyon_half_width(t) * smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(0.9, 1.0, t))
		canyon_river.append(p + n * amp * sin(TAU * river_swings * t))
		canyon_water.append(lerpf(water_head, water_exit, t))
	rivers.append({"pts": canyon_river, "water": canyon_water, "hw": rw})
	var lake_in := lake_center + (exit_pt - lake_center).normalized() * lake_radius * 0.85
	var valley_river := _jag(exit_pt, lake_in, 3, 0.08)
	var vw := PackedFloat32Array()
	for t in _ts(valley_river):
		vw.append(lerpf(water_exit, lake_level, t))
	rivers.append({"pts": valley_river, "water": vw, "hw": rw * 1.2})
	var lake_out := lake_center + WEST * lake_radius * 0.85
	var outlet := _jag(lake_out, lake_center + WEST * (lake_radius + 1500.0), 3, 0.08)
	var ow := PackedFloat32Array()
	for t in _ts(outlet):
		ow.append(lerpf(lake_level, lake_level - 1.5, t))
	rivers.append({"pts": outlet, "water": ow, "hw": rw})
	valley_pts = PackedVector2Array([exit_pt, lake_center, lake_center + WEST * (lake_radius + 1600.0)])
	# --- Spires: where the river swings to one side, a spire stands on the
	# other, away from the hub and the head. (One at each swing first, then a
	# second one a little further along each swing, until there are enough.)
	var placed := 0
	var spots: Array[float] = []
	for extra in [0.0, 0.07]:
		for j in 16:
			spots.append((j + 0.25) / maxf(river_swings, 0.5) + extra)
	for t in spots:
		if placed >= spire_count:
			break
		if t < 0.15 or t > 0.95 or absf(t - hub_t) < 0.1:
			continue
		# (None in the slots: they're for flying fast through.)
		if _slot_factor(t) < 0.8:
			continue
		var at := _along(main_pts, main_ts, t)
		var side := -signf(sin(TAU * river_swings * t))
		var wt := _canyon_half_width(t)
		var top_r := _rng.randf_range(spire_top_min_ft, maxf(spire_top_max_ft, spire_top_min_ft)) * FT * 0.5
		var c: Vector2 = at[0] + at[1] * side * wt * _rng.randf_range(0.4, 0.55)
		var top_h := rim - _rng.randf_range(spire_below_rim_min_ft, maxf(spire_below_rim_max_ft, spire_below_rim_min_ft)) * FT
		spires.append({"c": c, "top_r": top_r, "top_h": top_h})
		placed += 1
	# --- Spire fields littering each basin: staggered rows across it (a
	# slalom), some rocks in close side-by-side pairs (flipping jets), mixed
	# widths, and some short enough for the air to spill over (see Spire
	# fields). All clear of the water.
	if slot_count > 0:
		for bi in slot_count + 1:
			var tb := 0.1 + bi * 0.8 / slot_count
			if tb < 0.12 or tb > 0.88 or absf(tb - hub_t) < 0.1:
				continue
			# (The basin reaches about a third of the way to each slot.)
			var span := 0.8 / slot_count * 0.33 * field_length
			var row_t := field_row_spacing_ft * FT / maxf(_length(main_pts), 1.0)
			var rows := int(span * 2.0 / row_t)
			for k in rows + 1:
				var t := tb - span + k * row_t
				if t <= 0.02 or t >= 0.98:
					continue
				var at := _along(main_pts, main_ts, t)
				var half := _canyon_half_width(t)
				var water := 0.35 * half * sin(TAU * river_swings * t)
				var across_gap := field_across_spacing_ft * FT
				# Staggered: every other row shifted half a gap.
				var shift := across_gap * (0.5 if k % 2 == 1 else 0.0)
				var y := -half * 0.85 + shift + _rng.randf_range(-0.15, 0.15) * across_gap
				while y < half * 0.85:
					_field_spire(at, y, water, half)
					# Now and then a close partner beside it.
					if _rng.randf() < field_pair_chance:
						var last: Dictionary = spires[spires.size() - 1] if not spires.is_empty() else {}
						if not last.is_empty():
							var gap := (float(last.top_r) * 2.0) * _rng.randf_range(0.25, 0.55)
							_field_spire(at, y + float(last.top_r) * 2.0 + gap, water, half, float(last.top_r) * _rng.randf_range(0.7, 1.2))
					y += across_gap * _rng.randf_range(0.8, 1.2)
	mountain_mid = center + NORTH * (radius + mountain_distance_ft * FT)
	_plan_obstacles(exit_pt)


## Builds the height of every ground point (meters), n by n points spaced sp
## meters apart, the first at (x0, z0). Takes a few seconds.
func generate(n: int, sp: float, x0: float, z0: float) -> PackedFloat32Array:
	plan()
	var hills := FastNoiseLite.new()
	hills.seed = land_seed
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.frequency = 1.0 / 900.0
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 4
	var ridges := FastNoiseLite.new()
	ridges.seed = land_seed + 101
	ridges.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	ridges.frequency = 1.0 / 1300.0
	ridges.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	ridges.fractal_octaves = 5
	var jagn := FastNoiseLite.new()
	jagn.seed = land_seed + 202
	jagn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	jagn.frequency = 1.0 / 90.0
	jagn.fractal_type = FastNoiseLite.FRACTAL_FBM
	jagn.fractal_octaves = 3
	var edgen := FastNoiseLite.new()
	edgen.seed = land_seed + 303
	edgen.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	edgen.frequency = 1.0 / 700.0
	# 1. The lowland (hills, the valley, the mountains), on a coarse grid
	#    every 4 points (it's all gentle, big shapes), blended in later.
	var cs := 4
	@warning_ignore("integer_division")
	var cn := n / cs + 1
	var low := PackedFloat32Array()
	low.resize(cn * cn)
	var hill_m := hill_height_ft * FT
	var mount_m := mountain_height_ft * FT
	var pass_m := maxf(pass_width_ft * FT, 1.0)
	var half := n * sp * 0.5
	var mid := Vector2(x0 + half, z0 + half)
	var vmin := Vector2(INF, INF)
	var vmax := Vector2(-INF, -INF)
	for p in valley_pts:
		vmin = vmin.min(p)
		vmax = vmax.max(p)
	vmin -= Vector2(2700.0, 2700.0)
	vmax += Vector2(2700.0, 2700.0)
	for cz in cn:
		for cx in cn:
			var wx := x0 + cx * cs * sp
			var wz := z0 + cz * cs * sp
			var p := Vector2(wx, wz)
			var h := 14.0 + (hills.get_noise_2d(wx, wz) * 0.5 + 0.5) * hill_m
			# The valley: a broad low floor along the river's line to the lake.
			if p.x > vmin.x and p.x < vmax.x and p.y > vmin.y and p.y < vmax.y:
				var d := _dist_to_line(p, valley_pts)
				h += valley_side_height_ft * FT * smoothstep(450.0, 1100.0, d) * (1.0 - smoothstep(1500.0, 2600.0, d)) * (hills.get_noise_2d(wx * 0.5, wz * 0.5) * 0.35 + 0.8)
				h = lerpf(h, 9.0 + (hills.get_noise_2d(wx * 3.0, wz * 3.0) * 0.5 + 0.5) * 3.0, smoothstep(1300.0, 450.0, d))
			# The land's very edge fades down to the plain beyond.
			var edge := maxf(absf(wx - mid.x), absf(wz - mid.y))
			h = lerpf(h, 1.0, smoothstep(half - 400.0, half - 30.0, edge))
			low[cz * cn + cx] = h
	# (The mountains are added point by point below, not on the coarse grid:
	# blending a coarse grid leaves a criss-cross of creases on steep slopes.)
	# 2. Fine jaggedness for crack walls and cliff edges, every 2 points.
	var js := 2
	@warning_ignore("integer_division")
	var jn := n / js + 1
	var jag := PackedFloat32Array()
	jag.resize(jn * jn)
	for jz in jn:
		for jx in jn:
			jag[jz * jn + jx] = jagn.get_noise_2d(x0 + jx * js * sp, z0 + jz * js * sp)
	# 3. The plateau's outline: its radius all the way round (wobbly).
	var rtab := PackedFloat32Array()
	var rt_n := 1024
	rtab.resize(rt_n)
	for k in rt_n:
		var a := TAU * k / rt_n
		rtab[k] = radius * (1.0 + 0.07 * edgen.get_noise_2d(cos(a) * radius, sin(a) * radius))
	# 4. Every point: lowland, or the plateau and its cliffs.
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var cliff := cliff_width_ft * FT
	var talus := 220.0
	var reach := radius * 1.1 + cliff + talus + 60.0
	for gz in n:
		var wz := z0 + gz * sp
		var cz := float(gz) / cs
		var cz0 := mini(int(cz), cn - 2)
		var fz := cz - cz0
		var jzf := float(gz) / js
		var jz0 := mini(int(jzf), jn - 2)
		var jfz := jzf - jz0
		for gx in n:
			var wx := x0 + gx * sp
			var cx := float(gx) / cs
			var cx0 := mini(int(cx), cn - 2)
			var fx := cx - cx0
			var i0 := cz0 * cn + cx0
			var l := lerpf(lerpf(low[i0], low[i0 + 1], fx), lerpf(low[i0 + cn], low[i0 + cn + 1], fx), fz)
			var h := l
			# The mountains: a ridge running east-west, with a saddle-shaped
			# pass due north of the plateau.
			var mrx := wx - mountain_mid.x
			var mrz := wz - mountain_mid.y
			var across := mrx * NORTH.x + mrz * NORTH.y
			if absf(across) < 2600.0:
				var along := mrx * EAST.x + mrz * EAST.y
				var env := exp(-pow(across / 750.0, 2.0)) * exp(-pow(along / 2800.0, 2.0))
				env *= 1.0 - 0.75 * exp(-pow(along / pass_m, 2.0))
				h += mount_m * env * (0.45 + 0.55 * (ridges.get_noise_2d(wx, wz) * 0.5 + 0.5))
			var dx := wx - center.x
			var dz := wz - center.y
			var r := sqrt(dx * dx + dz * dz)
			if r < reach:
				var jxf := float(gx) / js
				var jx0 := mini(int(jxf), jn - 2)
				var jfx := jxf - jx0
				var j0 := jz0 * jn + jx0
				var jg := lerpf(lerpf(jag[j0], jag[j0 + 1], jfx), lerpf(jag[j0 + jn], jag[j0 + jn + 1], jfx), jfz)
				var a := fposmod(atan2(dz, dx), TAU)
				var rp := r - rtab[int(a / TAU * rt_n) % rt_n] + jg * 25.0
				var foot := l + 40.0
				if rp <= -cliff * 0.5:
					h = rim + jg * 1.2
				elif rp <= cliff * 0.5:
					h = lerpf(rim, foot, smoothstep(-cliff * 0.5, cliff * 0.5, rp))
				elif rp <= cliff * 0.5 + talus:
					h = lerpf(foot, l, smoothstep(cliff * 0.5, cliff * 0.5 + talus, rp))
			heights[gz * n + gx] = h
	# 5. Carve: the cracks, the impact pits and their chipped corners (all
	#    measured from the uncarved land, so crossing cracks don't dig twice).
	var h0 := heights.duplicate()
	var g := {"n": n, "sp": sp, "x0": x0, "z0": z0, "jag": jag, "jn": jn, "js": js}
	for c in cracks:
		_carve_crack(heights, h0, g, c.pts, c.w, c.floor)
	for im in impacts:
		_carve_impact(heights, h0, g, im)
	# 6. Spires stand up from the canyon floor.
	for s in spires:
		_raise_spire(heights, g, s)
	# 7. The river's channel (with banks raised wherever the ground is below
	#    the water, so it never floats), and the lake's basin.
	#    (In this order - every river's banks, then the lake, then every
	#    river's channel - so no bank or shore fills in another's channel.)
	for rv in rivers:
		_river_pass(heights, g, rv.pts, rv.water, rv.hw, false)
	_carve_lake(heights, g)
	for rv in rivers:
		_river_pass(heights, g, rv.pts, rv.water, rv.hw, true)
	return heights


## The lake and the waterfall (where the river pours out at the head of the
## main crack - the cave and the falling water itself aren't built yet, but
## the cold air plunging beside it is) for the wind, in feet.
func wind_features() -> Dictionary:
	var head: Vector2 = cracks[0].pts[0]
	# (The head wall is behind the river's start, toward the start of the
	# game: the falling water comes down it.)
	var wall := head + NE * canyon_width_head_ft * FT * 0.5 * 0.8
	var floor_ft: float = (rivers[0].water[0] + 1.5) / FT
	return {
		"water": [{"center": lake_center / FT, "radius_ft": lake_radius / FT, "level_ft": lake_level / FT}],
		"downdrafts": [{"center": wall / FT, "top_ft": rim / FT - 100.0, "bottom_ft": floor_ft, "radius_ft": 140.0}],
		# The northern range makes mountain waves (see wind_field.gd): its
		# middle, the way square to it, its width and length, its top and
		# the land at its foot (feet).
		"rivers": _air_rivers(),
		# The plateau, for the wind that follows it (corner jets) and the
		# hot flat ground on top (dust devils): middle, radius, rim and the
		# lowland round it (feet).
		"plateau": {"center": center / FT, "radius_ft": radius / FT, "rim_ft": rim / FT, "base_ft": rim / FT - rim_height_ft},
		# The spires, for the air parting round them: middle, width (half,
		# a little over the column's average for its jagged sides) and top.
		"spires": _spires_ft(),
		"waves": [{"center": mountain_mid / FT, "across": NORTH, "width_ft": 1500.0 / FT, "half_length_ft": 2800.0 * 1.2 / FT, "top_ft": mountain_height_ft + _base_ft(), "base_ft": _base_ft()}],
	}


## One spire of a basin's field: at a point across the canyon (y, meters
## from the middle line at "at"), if it's clear of the water and of the
## other spires. Its width is mixed (Field Width Least/Most, or "r" if
## given); a share of them (Field Short Share) are short, their tops well
## down in the air river so the air spills over them.
func _field_spire(at: Array, y: float, water: float, half: float, r: float = -1.0) -> void:
	if absf(y) > half * 0.9:
		return
	var top_r := r if r > 0.0 else _rng.randf_range(field_width_least_ft, field_width_most_ft) * FT * 0.5
	if absf(y - water) < river_width_ft * FT * 0.5 + top_r + 10.0:
		return
	var c: Vector2 = at[0] + at[1] * y
	for other in spires:
		if c.distance_to(other.c) < top_r + float(other.top_r) + 6.0:
			return
	var below: float
	if _rng.randf() < field_short_share:
		below = _rng.randf_range(field_short_below_least_ft, field_short_below_most_ft)
	else:
		below = _rng.randf_range(spire_below_rim_min_ft, maxf(spire_below_rim_max_ft, spire_below_rim_min_ft))
	spires.append({"c": c, "top_r": top_r, "top_h": rim - below * FT})


## The main canyon's half width (meters) part way along it (t: 0 at its
## head, 1 at its mouth): its normal width there, times the slot or basin
## share.
func _canyon_half_width(t: float) -> float:
	return lerpf(_w_head, _w_exit, t) * _slot_factor(t)


## The slot or basin share part way along the main canyon (see Slots and
## basins): 1 at the head, the hub and the mouth; otherwise slots and basins
## by turns, basins first.
func _slot_factor(t: float) -> float:
	if slot_count <= 0:
		return 1.0
	var u := clampf((t - 0.1) / 0.8, 0.0, 1.0)
	var c := 0.5 - 0.5 * cos(TAU * slot_count * u)
	# (Slots shorter than basins, with fairly quick narrowing.)
	var f := lerpf(basin_width, slot_width, smoothstep(0.55, 0.92, c))
	var keep := smoothstep(0.02, 0.1, t) * (1.0 - smoothstep(0.88, 0.96, t)) * smoothstep(0.05, 0.11, absf(t - _hub_t))
	return lerpf(1.0, f, keep)


var _main_pts := PackedVector2Array()
var _main_ts := PackedFloat32Array()
var _water_head := 0.0
var _water_exit := 0.0
var _hub_t := 0.0
var _w_head := 1.0
var _w_exit := 1.0
## The sky obstacles planned (see Sky obstacles): each {"kind": "island",
## "c": middle (m, flat), "r": top radius (m), "above": how high its
## underside is above the ground (m), "thick": how thick (m)} or {"kind":
## "arch", "c", "yaw": the way its span runs (radians), "span": the gap
## between its legs (m), "high": the gap's height (m), "leg": leg width (m),
## "lintel": the top beam's thickness (m)}. The game sets them on the land
## (world_terrain.gd), working out their heights from the ground there.
var obstacles: Array = []


## Plans the sky obstacles (see Sky obstacles).
func _plan_obstacles(exit_pt: Vector2) -> void:
	obstacles.clear()
	if not sky_obstacles:
		return
	# Along the valley: across the air river between the canyon's mouth and
	# the lake, floating at the river's height, side to side by turns, with
	# arches across the river between them.
	var lake_side := lake_center + (exit_pt - lake_center).normalized() * lake_radius * 0.2
	var along := lake_side - exit_pt
	var way := along.normalized()
	var side := Vector2(-way.y, way.x)
	# (In the river's path: within its middle two thirds across, and at its
	# core's height, so each one splits it.)
	for k in valley_islands:
		var t := (k + 0.6) / float(valley_islands + 0.2)
		var c := exit_pt + along * t + side * _rng.randf_range(15.0, 120.0) * (1.0 if k % 2 == 0 else -1.0)
		var thick := _rng.randf_range(25.0, 45.0)
		obstacles.append({"kind": "island", "c": c, "r": _rng.randf_range(20.0, 45.0), "above": open_valley_wind_height_ft * FT - thick * _rng.randf_range(0.2, 0.8), "thick": thick})
	for k in valley_arches:
		var t := (k + 1.0) / float(valley_arches + 1)
		var c := exit_pt + along * t + side * _rng.randf_range(-40.0, 40.0)
		obstacles.append({"kind": "arch", "c": c, "yaw": atan2(side.y, side.x), "span": _rng.randf_range(90.0, 140.0), "high": _rng.randf_range(60.0, 90.0), "leg": _rng.randf_range(18.0, 26.0), "lintel": _rng.randf_range(14.0, 22.0)})
	# Round the plateau's sides, out from the cliffs at about half their
	# height (in the corner jets, whichever way the wind blows).
	for k in ring_islands:
		var a := TAU * (k + _rng.randf_range(-0.2, 0.2)) / maxf(ring_islands, 1)
		var c := center + Vector2.from_angle(a) * (radius + _rng.randf_range(60.0, 200.0))
		if c.distance_to(lake_center) < lake_radius + 150.0 or c.distance_to(exit_pt) < 350.0:
			continue
		obstacles.append({"kind": "island", "c": c, "r": _rng.randf_range(30.0, 70.0), "above": rim * _rng.randf_range(0.25, 0.6), "thick": _rng.randf_range(35.0, 70.0)})
	# Inside the canyon's air rivers, at the core's height: one small one in
	# each slot (choose a side), a few bigger ones in each basin, and some
	# along each side crack.
	if slot_count > 0 and not _main_pts.is_empty():
		for b in slot_count:
			# (A slot's middle is halfway between two basins' middles.)
			var ts_ := 0.1 + (b + 0.5) * 0.8 / slot_count
			if absf(ts_ - _hub_t) < 0.12:
				continue
			for k in slot_islands:
				_canyon_island(ts_ + _rng.randf_range(-0.01, 0.01), _rng.randf_range(-0.3, 0.3), _rng.randf_range(12.0, 20.0))
		for b in slot_count + 1:
			var tb := 0.1 + b * 0.8 / slot_count
			if tb < 0.12 or tb > 0.88 or absf(tb - _hub_t) < 0.1:
				continue
			for k in basin_islands:
				_canyon_island(tb + _rng.randf_range(-0.03, 0.03), _rng.randf_range(-0.6, 0.6), _rng.randf_range(20.0, 40.0))
	for ci in [1, 2]:
		if ci >= cracks.size():
			continue
		var cp: PackedVector2Array = cracks[ci].pts
		var cw: PackedFloat32Array = cracks[ci].w
		var cf: PackedFloat32Array = cracks[ci].floor
		for k in side_crack_islands:
			var i := clampi(int(cp.size() * (k + 1.0) / (side_crack_islands + 1.0)), 1, cp.size() - 2)
			var dir := (cp[i + 1] - cp[i - 1]).normalized()
			var c := cp[i] + Vector2(-dir.y, dir.x) * cw[i] * valley_wind_width * _rng.randf_range(-0.5, 0.5)
			var depth := rim - cf[i]
			var thick := clampf(depth * 0.15, 15.0, 35.0)
			var r := clampf(cw[i] * 0.2, 12.0, 30.0)
			obstacles.append({"kind": "island", "c": c, "r": r, "above": depth * valley_wind_core_height - thick * 0.5, "thick": thick})
	# High over the land, in the lift lanes' way.
	for k in high_islands:
		var c := center + Vector2.from_angle(_rng.randf() * TAU) * radius * sqrt(_rng.randf()) * 1.5
		obstacles.append({"kind": "island", "c": c, "r": _rng.randf_range(50.0, 110.0), "above": _rng.randf_range(150.0, 450.0), "thick": _rng.randf_range(50.0, 100.0)})


## One island inside the main canyon's air river: part way along (t),
## across (-1..1 of the river's half width) and of this top radius (m), at
## the river's core height, clear of the spires.
func _canyon_island(t: float, across: float, r: float) -> void:
	var at := _along(_main_pts, _main_ts, t)
	var half := _canyon_half_width(t)
	var c: Vector2 = at[0] + at[1] * across * half * valley_wind_width
	for sp in spires:
		if c.distance_to(sp.c) < r + float(sp.top_r) + 25.0:
			return
	var floor_h := lerpf(_water_head, _water_exit, t)
	var depth := rim - floor_h
	var thick := clampf(r * 0.9, 12.0, 35.0)
	obstacles.append({"kind": "island", "c": c, "r": r, "above": depth * valley_wind_core_height - thick * 0.5, "thick": thick})


## The spires in feet, for the wind.
func _spires_ft() -> Array:
	var out: Array = []
	for sp in spires:
		out.append({"center": sp.c / FT, "radius_ft": sp.top_r * 1.1 / FT, "top_ft": sp.top_h / FT})
	return out


## The air rivers (see the Air rivers settings), for the wind: each a line of
## points along its middle (feet), in the way it flows, with at each point
## the height of its core (feet), its half width and half height (feet) and
## its core speed (mph - easing in at the start and out at the end).
func _air_rivers() -> Array:
	var out: Array = []
	var main: Dictionary = cracks[0]
	var mpts: PackedVector2Array = main.pts
	var mw: PackedFloat32Array = main.w
	var mfl: PackedFloat32Array = main.floor
	# --- The main river: from over the lake, up the valley to the crack's
	# mouth, then up the crack (its points reversed: mouth to head).
	var pts := PackedVector2Array()
	var core := PackedFloat32Array()
	var hw := PackedFloat32Array()
	var hh := PackedFloat32Array()
	var mouth: Vector2 = mpts[mpts.size() - 1]
	var lake_side := lake_center + (mouth - lake_center).normalized() * lake_radius * 0.2
	var open_h := open_valley_wind_height_ft * FT
	for k in 6:
		var t := k / 6.0
		var p := lake_side.lerp(mouth, t)
		var ground := lerpf(lake_level, mfl[mfl.size() - 1], t)
		pts.append(p)
		core.append(ground + open_h)
		hw.append(open_valley_wind_width_ft * FT * 0.5)
		hh.append(open_valley_wind_thickness_ft * FT * 0.5)
	var squeeze := PackedFloat32Array()
	for k in pts.size():
		squeeze.append(1.0)
	var mopen: PackedFloat32Array = main.w_open
	for i in range(mpts.size() - 1, -1, -1):
		_river_point(pts, core, hw, hh, mpts[i], mfl[i], mw[i])
		# (Through a slot it runs faster, through a basin a little slower:
		# the same air has to get through.)
		squeeze.append(clampf(pow(mopen[i] / maxf(mw[i], 1.0), river_squeeze), 0.5, squeeze_most))
	out.append(_river_dict(pts, core, hw, hh, valley_wind_mph, squeeze))
	# --- The side rivers: from the hub out along the northwest and
	# south-southwest cracks (cracks 1 and 2).
	for ci in [1, 2]:
		var c: Dictionary = cracks[ci]
		var cp: PackedVector2Array = c.pts
		var cw: PackedFloat32Array = c.w
		var cf: PackedFloat32Array = c.floor
		var sp := PackedVector2Array()
		var sc := PackedFloat32Array()
		var sw := PackedFloat32Array()
		var sh := PackedFloat32Array()
		for i in cp.size():
			_river_point(sp, sc, sw, sh, cp[i], cf[i], cw[i])
		out.append(_river_dict(sp, sc, sw, sh, side_valley_wind_mph))
	return out


## Adds one point of an air river in a crack: its middle over the crack's
## middle, its core part way up from the floor, its size a share of the
## crack's (see the Air rivers settings). (Metres in, metres stored.)
func _river_point(pts: PackedVector2Array, core: PackedFloat32Array, hw: PackedFloat32Array, hh: PackedFloat32Array, p: Vector2, floor_m: float, half_w: float) -> void:
	var depth := maxf(rim - floor_m, 30.0)
	pts.append(p)
	core.append(floor_m + depth * valley_wind_core_height)
	hw.append(maxf(half_w * valley_wind_width, 30.0))
	hh.append(maxf(depth * valley_wind_thickness * 0.5, 15.0))


## One air river, in feet, with its speed easing in over the first tenth of
## its length and out over the last tenth.
func _river_dict(pts: PackedVector2Array, core: PackedFloat32Array, hw: PackedFloat32Array, hh: PackedFloat32Array, mph: float, squeeze: PackedFloat32Array = PackedFloat32Array()) -> Dictionary:
	var ts := _ts(pts)
	var ft_pts := PackedVector2Array()
	var speed := PackedFloat32Array()
	for i in pts.size():
		ft_pts.append(pts[i] / FT)
		core[i] /= FT
		hw[i] /= FT
		hh[i] /= FT
		var sq := squeeze[i] if i < squeeze.size() else 1.0
		speed.append(mph * sq * smoothstep(0.0, 0.1, ts[i]) * (1.0 - smoothstep(0.9, 1.0, ts[i])))
	return {"pts": ft_pts, "core_ft": core, "half_width_ft": hw, "half_height_ft": hh, "speed_mph": speed}


## The lowland's height near the mountains' foot (feet), for the waves.
func _base_ft() -> float:
	return hill_height_ft * 0.5


## Adds the water: the rivers as ribbons on their channels, and the lake.
func make_water(parent: Node3D) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.27, 0.36, 0.86)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic_specular = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for rv in rivers:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pts: PackedVector2Array = rv.pts
		var water: PackedFloat32Array = rv.water
		var hw: float = rv.hw * 0.95
		for i in pts.size() - 1:
			var d0: Vector2 = (pts[i + 1] - pts[maxi(i - 1, 0)]).normalized()
			var d1: Vector2 = (pts[mini(i + 2, pts.size() - 1)] - pts[i]).normalized()
			var n0 := d0.orthogonal() * hw
			var n1 := d1.orthogonal() * hw
			var a := Vector3(pts[i].x + n0.x, water[i], pts[i].y + n0.y)
			var b := Vector3(pts[i].x - n0.x, water[i], pts[i].y - n0.y)
			var c := Vector3(pts[i + 1].x + n1.x, water[i + 1], pts[i + 1].y + n1.y)
			var d := Vector3(pts[i + 1].x - n1.x, water[i + 1], pts[i + 1].y - n1.y)
			# (Wound so the top face points up, so it's lit from above.)
			for v in [a, c, b, b, c, d]:
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
		var mi := MeshInstance3D.new()
		mi.name = "River"
		mi.mesh = st.commit()
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
	var lake := MeshInstance3D.new()
	lake.name = "Lake"
	var cyl := CylinderMesh.new()
	cyl.top_radius = lake_radius * 1.3
	cyl.bottom_radius = lake_radius * 1.3
	cyl.height = 0.05
	cyl.radial_segments = 64
	lake.mesh = cyl
	lake.material_override = mat
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lake.position = Vector3(lake_center.x, lake_level, lake_center.y)
	parent.add_child(lake)


# --- Carving helpers ---------------------------------------------------------

## The grid points (as [first x, last x, first z, last z]) inside a box.
func _box(g: Dictionary, lo: Vector2, hi: Vector2) -> Array:
	var sp: float = g.sp
	var n: int = g.n
	return [clampi(int(floor((lo.x - g.x0) / sp)), 0, n - 1), clampi(int(ceil((hi.x - g.x0) / sp)), 0, n - 1),
		clampi(int(floor((lo.y - g.z0) / sp)), 0, n - 1), clampi(int(ceil((hi.y - g.z0) / sp)), 0, n - 1)]


## The jaggedness (-1..1) at a grid point.
func _jag_at(g: Dictionary, gx: int, gz: int) -> float:
	var js: int = g.js
	var jn: int = g.jn
	var jag: PackedFloat32Array = g.jag
	var xf := float(gx) / js
	var zf := float(gz) / js
	var x0 := mini(int(xf), jn - 2)
	var z0 := mini(int(zf), jn - 2)
	var i := z0 * jn + x0
	return lerpf(lerpf(jag[i], jag[i + 1], xf - x0), lerpf(jag[i + jn], jag[i + jn + 1], xf - x0), zf - z0)


## Cuts a crack along a line of points: a floor in the middle, near-vertical
## jagged walls up to the land on each side.
func _carve_crack(h: PackedFloat32Array, h0: PackedFloat32Array, g: Dictionary, pts: PackedVector2Array, w: PackedFloat32Array, fl: PackedFloat32Array) -> void:
	var n: int = g.n
	var sp: float = g.sp
	var gx0: float = g.x0
	var gz0: float = g.z0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var wmax := maxf(w[i], w[i + 1]) * 1.3 + 20.0
		var bx := _box(g, a.min(b) - Vector2(wmax, wmax), a.max(b) + Vector2(wmax, wmax))
		var ab := b - a
		var len2 := maxf(ab.length_squared(), 0.0001)
		for gz in range(bx[2], bx[3] + 1):
			for gx in range(bx[0], bx[1] + 1):
				var p := Vector2(gx0 + gx * sp, gz0 + gz * sp)
				var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				var wt := lerpf(w[i], w[i + 1], t)
				if d > wt * 1.25 + 15.0:
					continue
				var jg := _jag_at(g, gx, gz)
				var q := (d + jg * wt * 0.12) / maxf(wt, 0.5)
				if q >= 1.0:
					continue
				var k := gz * n + gx
				var f := lerpf(fl[i], fl[i + 1], t) + jg * 1.5
				var target := f + (h0[k] - f) * smoothstep(0.72, 1.0, q)
				if target < h[k]:
					h[k] = target


## The broken-open pit at an impact point, and its chipped corners: around
## the pit, the stone between the cracks is broken away in uneven blocks,
## stepping down toward the pit.
func _carve_impact(h: PackedFloat32Array, h0: PackedFloat32Array, g: Dictionary, im: Dictionary) -> void:
	var n: int = g.n
	var sp: float = g.sp
	var gx0: float = g.x0
	var gz0: float = g.z0
	var c: Vector2 = im.c
	var r: float = im.r
	var fl: float = im.floor
	var reach := r * 1.9
	var bx := _box(g, c - Vector2(reach, reach), c + Vector2(reach, reach))
	var drop := (rim - fl) * 0.55 * chipping * float(im.chip)
	for gz in range(bx[2], bx[3] + 1):
		for gx in range(bx[0], bx[1] + 1):
			var p := Vector2(gx0 + gx * sp, gz0 + gz * sp)
			var d := p.distance_to(c)
			if d > reach:
				continue
			var k := gz * n + gx
			var jg := _jag_at(g, gx, gz)
			var q := d / (r * (1.0 + 0.22 * jg))
			if q < 1.0:
				var target := fl + (h0[k] - fl) * smoothstep(0.78, 1.0, q)
				if target < h[k]:
					h[k] = target
			# Chipped corners: blocks (about 130 ft, turned at an odd angle)
			# each broken down by a random step, less further out.
			if q > 0.9 and q < 1.9 and drop > 0.0:
				var rp := (p - c).rotated(0.65)
				var bxi := floori(rp.x / 40.0)
				var bzi := floori(rp.y / 40.0)
				var hsh := fposmod(sin(bxi * 12.9898 + bzi * 78.233 + float(land_seed)) * 43758.5453, 1.0)
				var steps := floorf(hsh * 4.0) / 3.0
				var fall := 1.0 - smoothstep(0.9, 1.9, q)
				var target2 := rim - drop * steps * fall + jg * 2.0
				if target2 < h[k]:
					h[k] = maxf(target2, fl)


## Raises a rock spire: a jagged column with a broad, uneven top.
func _raise_spire(h: PackedFloat32Array, g: Dictionary, s: Dictionary) -> void:
	var n: int = g.n
	var sp: float = g.sp
	var gx0: float = g.x0
	var gz0: float = g.z0
	var c: Vector2 = s.c
	var top_r: float = s.top_r
	var top: float = s.top_h
	var flare := 14.0
	var reach := top_r * 1.4 + flare + 8.0
	var bx := _box(g, c - Vector2(reach, reach), c + Vector2(reach, reach))
	var phase := fposmod(c.x * 0.013 + c.y * 0.007, TAU)
	for gz in range(bx[2], bx[3] + 1):
		for gx in range(bx[0], bx[1] + 1):
			var p := Vector2(gx0 + gx * sp, gz0 + gz * sp)
			var d := p.distance_to(c)
			var a := atan2(p.y - c.y, p.x - c.x)
			var jg := _jag_at(g, gx, gz)
			var rr := top_r * (1.0 + 0.16 * sin(5.0 * a + phase) + 0.1 * sin(9.0 * a - phase) + 0.12 * jg)
			var k := gz * n + gx
			var hs := -INF
			if d < rr:
				hs = top + jg * 4.0 - pow(d / rr, 2.0) * 5.0
			elif d < rr + flare:
				hs = lerpf(top - 5.0, h[k], smoothstep(rr, rr + flare, d))
			if hs > h[k]:
				h[k] = hs


## One pass over a river: its banks (channel = false: the ground near it
## raised to at least a little above the water, so the water never hangs in
## the air) or its channel (channel = true: cut 15 ft deep, flat-bottomed).
func _river_pass(h: PackedFloat32Array, g: Dictionary, pts: PackedVector2Array, water: PackedFloat32Array, hw: float, channel: bool) -> void:
	var n: int = g.n
	var sp: float = g.sp
	var gx0: float = g.x0
	var gz0: float = g.z0
	var reach := hw * (1.2 if channel else 2.6)
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var bx := _box(g, a.min(b) - Vector2(reach, reach), a.max(b) + Vector2(reach, reach))
		var ab := b - a
		var len2 := maxf(ab.length_squared(), 0.0001)
		for gz in range(bx[2], bx[3] + 1):
			for gx in range(bx[0], bx[1] + 1):
				var p := Vector2(gx0 + gx * sp, gz0 + gz * sp)
				var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
				var d := p.distance_to(a + ab * t)
				if d > reach:
					continue
				var k := gz * n + gx
				var wl := lerpf(water[i], water[i + 1], t)
				var q := d / hw
				if not channel:
					# Banks: at least a little above the water near the river.
					if h[k] < wl + 1.2:
						h[k] = wl + 1.2
				elif q < 1.1:
					# The channel: a flat bed 15 ft under the water across most
					# of its width, so it still shows from a distance (far from
					# the camera Terrain3D draws the ground with fewer points,
					# and a narrow V of a channel would get skipped over).
					var bed := wl - 4.5
					var target := bed + (wl + 1.2 - bed) * smoothstep(0.85, 1.1, q)
					if target < h[k]:
						h[k] = target


## Cuts the lake's basin, with a shore just above the water all round.
func _carve_lake(h: PackedFloat32Array, g: Dictionary) -> void:
	var n: int = g.n
	var sp: float = g.sp
	var gx0: float = g.x0
	var gz0: float = g.z0
	var reach := lake_radius * 1.35
	var bx := _box(g, lake_center - Vector2(reach, reach), lake_center + Vector2(reach, reach))
	for gz in range(bx[2], bx[3] + 1):
		for gx in range(bx[0], bx[1] + 1):
			var p := Vector2(gx0 + gx * sp, gz0 + gz * sp)
			var jg := _jag_at(g, gx, gz)
			var q := p.distance_to(lake_center) / (lake_radius * (1.0 + 0.12 * jg))
			var k := gz * n + gx
			if q < 1.0:
				h[k] = minf(h[k], lake_level - 1.0 - 12.0 * (1.0 - q * q))
			elif q < 1.3:
				# The shore rises just above the water, then meets the land.
				var shore := lerpf(lake_level + 0.8, h[k], smoothstep(1.05, 1.3, q))
				h[k] = maxf(shore, lake_level + 0.8)


# --- Plan helpers ------------------------------------------------------------

## A crack from a point, in a direction, for a length. "full" = it reaches
## the plateau's edge open (no closing tip); otherwise it narrows and closes
## at its far end. "both_ends" = it also closes at its start (a crack that
## doesn't start at the hub). From the hub, its floor starts at the hub's
## floor and rises to its own over the first quarter.
func _add_crack(from: Vector2, dir: Vector2, length: float, w: float, own_floor: float, start_floor: float, both_ends: bool, full: bool) -> void:
	var pts := _jag(from, from + dir * length, 3, 0.08)
	var ts := _ts(pts)
	var ws := PackedFloat32Array()
	var fs := PackedFloat32Array()
	for t in ts:
		var taper := 1.0 if full else 1.0 - smoothstep(0.6, 1.0, t)
		if both_ends:
			taper = minf(taper, smoothstep(0.0, 0.4, t))
		ws.append(w * maxf(taper, 0.06))
		var base := own_floor if both_ends else lerpf(start_floor, own_floor, smoothstep(0.0, 0.25, t))
		fs.append(lerpf(rim + 5.0, base, taper))
	cracks.append({"pts": pts, "w": ws, "floor": fs})


## A jagged line from a to b: split in half again and again, each middle
## nudged sideways a little (amount = how far, as a share of the piece's
## length).
func _jag(a: Vector2, b: Vector2, depth: int, amount: float) -> PackedVector2Array:
	var pts := PackedVector2Array([a, b])
	for level in depth:
		var out := PackedVector2Array()
		for i in pts.size() - 1:
			var p := pts[i]
			var q := pts[i + 1]
			var m := (p + q) * 0.5 + (q - p).orthogonal().normalized() * _rng.randf_range(-1.0, 1.0) * amount * p.distance_to(q)
			out.append(p)
			out.append(m)
		out.append(pts[pts.size() - 1])
		pts = out
	return pts


## How far along a line each of its points is (0 at the start, 1 at the end).
func _ts(pts: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var total := _length(pts)
	var run := 0.0
	out.append(0.0)
	for i in range(1, pts.size()):
		run += pts[i].distance_to(pts[i - 1])
		out.append(run / maxf(total, 0.001))
	return out


func _length(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	return total


## The point a share t (0..1) along a line, and the direction square to it
## there (to its left): [point, side].
func _along(pts: PackedVector2Array, ts: PackedFloat32Array, t: float) -> Array:
	for i in pts.size() - 1:
		if t <= ts[i + 1] or i == pts.size() - 2:
			var f := clampf((t - ts[i]) / maxf(ts[i + 1] - ts[i], 0.00001), 0.0, 1.0)
			var d := (pts[i + 1] - pts[i]).normalized()
			return [pts[i].lerp(pts[i + 1], f), d.orthogonal()]
	return [pts[0], Vector2.RIGHT]


## The distance from a point to the nearest part of a line of points.
func _dist_to_line(p: Vector2, pts: PackedVector2Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a := pts[i]
		var ab := pts[i + 1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best
