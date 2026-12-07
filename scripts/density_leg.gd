extends Node3D
## Density Leg (the canyon leg, built from a density field)
## ---------------------------------------------------------------------------
## A test of building race legs from a DENSITY FIELD instead of a heightmap.
## A density field answers one question for every point in space: "how far
## is this point from the rock?" - negative inside rock, positive in the air,
## zero on the surface. (This kind is also called a "signed distance
## field".) Because it works in full 3D, it can make things a heightmap
## can't: overhangs, ledges, caves, arches and floating islands. This first
## leg is a canyon; later legs (caves, island fields, fossil forests, sea
## cliffs) would be other recipes of shapes in the same kind of field.
##
## WHAT THIS LEG IS (all distances in feet):
##   - You start just inside the canyon's open mouth, facing up the canyon,
##     with the main wind and the canyon's air river at your back.
##   - Behind the start, the plateau ends in a slope down to the lowland.
##   - The canyon is narrow and winding: tight SLOTS alternate with wider
##     BASINS. Its floor climbs gently the whole way, so the air river (the
##     daytime valley wind) flows up it, the way you're flying.
##   - Its walls are rough, with ledges in bands (the rock's layers), and
##     some overhang a little - things only a density field can make.
##   - It's crowded with rock: round SPIRES (some short enough to swoop
##     over), straight FINS (some along the canyon, some across it, some
##     angled), and CURVED FINS (shards curving like broken bark).
##   - It ends in a DEAD END. The river doesn't fade out there any more: it
##     turns and climbs the head wall, then spills over the rim onto the
##     plateau (see wind_field.gd's River End settings) - an exit ramp.
##
## HOW IT'S BUILT: the space round the canyon is cut into blocks ("chunks"),
## 32 cells on a side. Chunks nowhere near the surface are skipped. In the
## rest, the field is measured on a grid of points and a surface is drawn
## through the places where it changes from rock to air ("surface nets").
## The chunks are built on several threads at once. Outside the canyon's
## band, the flat plateau top and the lowland are plain flat strips.
## When it's done, a line at the top of the screen says how long the build
## took and how many triangles it made, and shows the frames per second -
## that's the test: can a phone build and run this?
##
## TO THE REST OF THE GAME it looks like World Terrain (world_terrain.gd):
## it answers the same questions (height_ft_at, normal_at, wind_features
## ...), plus solid_push, which the flight's body-part markers use to bump
## off the rock exactly (walls, ledges, overhangs and all).
## (height_ft_at answers with the top of the rock straight down from above,
## without the wall roughness: right for standing and landing; the exact
## bumps come from solid_push.)
## ---------------------------------------------------------------------------

const FT := 0.3048
## Step (feet) between the stored samples of the canyon's middle line.
const STEP := 10.0
## Where the stored middle line starts, behind the start (feet along).
const Z0 := -2200.0
## The cells in a chunk, along each side.
const N := 32
## Feature grid square size (feet) for finding nearby spires and fins.
const FEAT_CELL := 200.0

@export_group("Canyon leg shape")
## Change this to get a different canyon (same kind, different layout).
@export var leg_seed: int = 11
## How far from the start to the dead end (feet). About 1 minute of flight
## at 90 mph is 7,900 ft.
@export_range(2000.0, 20000.0, 100.0) var leg_length_ft: float = 8000.0
## The plateau's top (feet).
@export_range(300.0, 2000.0, 10.0) var rim_ft: float = 900.0
## The canyon floor's height at the start and at the dead end (feet): it
## climbs between them, so the valley wind flows up it, ahead of you.
@export_range(0.0, 1000.0, 10.0) var floor_start_ft: float = 120.0
@export_range(0.0, 1000.0, 10.0) var floor_end_ft: float = 280.0
## Half the canyon's width in its slots and in its basins (feet; the whole
## width is twice this).
@export_range(30.0, 400.0, 5.0) var slot_half_width_ft: float = 78.0
@export_range(30.0, 600.0, 5.0) var basin_half_width_ft: float = 204.0
## How far from one slot to the next, along the canyon (feet).
@export_range(400.0, 5000.0, 50.0) var slot_spacing_ft: float = 1300.0
## How far the canyon wanders to each side (feet), and how long one full
## wander is (feet).
@export_range(0.0, 600.0, 10.0) var bend_ft: float = 170.0
@export_range(800.0, 10000.0, 100.0) var bend_length_ft: float = 2800.0
## How rough the canyon walls are (feet, in and out) ...
@export_range(0.0, 60.0, 1.0) var wall_roughness_ft: float = 14.0
## ... and the ledges of the rock's layers: how far they stick out (feet)
## and how far apart they are up the wall (feet).
@export_range(0.0, 30.0, 0.5) var ledge_ft: float = 5.0
@export_range(10.0, 200.0, 1.0) var ledge_spacing_ft: float = 45.0

@export_group("Spires and fins")
## On average, one spire or fin every this many feet along the canyon.
@export_range(40.0, 1000.0, 5.0) var feature_spacing_ft: float = 120.0
## What share are round spires and straight fins (the rest are curved fins).
@export_range(0.0, 1.0, 0.05) var spire_share: float = 0.4
@export_range(0.0, 1.0, 0.05) var straight_fin_share: float = 0.35
## Of the straight fins: the share lying along the canyon, and across it
## (the rest are angled 25-55 degrees to it).
@export_range(0.0, 1.0, 0.05) var fin_along_share: float = 0.3
@export_range(0.0, 1.0, 0.05) var fin_across_share: float = 0.2
## Spire radius, least and most (feet).
@export_range(5.0, 150.0, 1.0) var spire_radius_least_ft: float = 14.0
@export_range(5.0, 150.0, 1.0) var spire_radius_most_ft: float = 40.0
## Straight fin length and thickness, least and most (feet).
@export_range(20.0, 600.0, 5.0) var fin_length_least_ft: float = 70.0
@export_range(20.0, 600.0, 5.0) var fin_length_most_ft: float = 230.0
@export_range(5.0, 80.0, 1.0) var fin_thickness_least_ft: float = 16.0
@export_range(5.0, 80.0, 1.0) var fin_thickness_most_ft: float = 32.0
## Curved fins: the radius of their curve (feet) and how far round it they
## reach (degrees), least and most.
@export_range(30.0, 500.0, 5.0) var curve_radius_least_ft: float = 70.0
@export_range(30.0, 500.0, 5.0) var curve_radius_most_ft: float = 170.0
@export_range(20.0, 180.0, 1.0) var curve_span_least_deg: float = 60.0
@export_range(20.0, 180.0, 1.0) var curve_span_most_deg: float = 130.0
## The share of spires and fins that are SHORT, with tops this far below
## the rim (feet, least and most) - the ones you can swoop over. The rest
## reach to between 20 and 140 ft below the rim.
@export_range(0.0, 1.0, 0.05) var short_share: float = 0.35
@export_range(50.0, 800.0, 10.0) var short_below_least_ft: float = 260.0
@export_range(50.0, 800.0, 10.0) var short_below_most_ft: float = 430.0
## The narrowest way past every spire and fin: at least this wide on BOTH
## sides of it, between it and the canyon wall (feet). (Its rough walls can
## pinch a gap a little.)
@export_range(10.0, 200.0, 1.0) var keep_open_ft: float = 45.0

@export_group("Air river")
## The canyon's air river (the daytime valley wind), at its core (mph) ...
@export_range(0.0, 60.0, 0.5) var river_speed_mph: float = 22.0
## ... faster through the slots and slower in the basins: 1 = as much as
## the air really would (half the width = twice as fast) ...
@export_range(0.0, 2.0, 0.05) var river_squeeze: float = 1.0
## ... up to this many times its speed.
@export_range(1.0, 4.0, 0.1) var squeeze_most: float = 2.0

@export_group("Standing")
## Ground he can stand (and land) on has to face up at least this much: 1 =
## dead flat only, 0.7 = slopes up to about 45 degrees, 0.5 = about 60.
## Steeper rock is wall: brushing it is a bump, never a landing.
@export_range(0.0, 1.0, 0.05) var standable_facing: float = 0.65

@export_group("Mesh")
## The grid's cell size (feet). Smaller = finer rock, but slower to build
## and more triangles to draw.
@export_range(6.0, 40.0, 1.0) var cell_ft: float = 16.0
## The spires' and fins' colour: pale fossil stone, to stand out from the
## warm canyon walls behind them ...
@export var feature_color := Color(0.86, 0.84, 0.78)
## ... and how brightly their edges are outlined (0 = not at all).
@export_range(0.0, 2.0, 0.05) var feature_edge_glow: float = 0.35
## Rock closer to the camera than this (feet) is drawn see-through - fully
## right at the camera, fading in to solid at this distance - so a spire or
## wall between the camera and the dragon doesn't block your view.
@export_range(0.0, 150.0, 1.0) var near_fade_ft: float = 35.0
## Build on several threads at once.
@export var use_threads := true
## Show the build report and frames per second at the top of the screen.
@export var show_report := true

var terrain = null      # (World Terrain's Terrain3D node: none here)
var trial = null        # (World Terrain's trial generator: none here)
var obstacles: Array = []   # (no separate sky obstacles: all rock is in the field)
var build_seconds := 0.0
var triangle_count := 0
var chunk_count := 0
var chunks_meshed := 0
var points_measured := 0      # how many times the field was measured building the mesh
var field_seconds := 0.0      # how long measuring the field and finding the surface took
var assemble_seconds := 0.0   # how long making the meshes and their collision took

# The canyon's middle line, sampled every STEP feet along the leg (leg
# space: z along the leg, x to its right): sideways position, its slope,
# half width, floor height, the plateau top there.
var _cx := PackedFloat32Array()
var _slope := PackedFloat32Array()
var _hw := PackedFloat32Array()
var _fl := PackedFloat32Array()
var _rim := PackedFloat32Array()
var _noise := FastNoiseLite.new()
# The spires and fins: [{kind, ...}] (leg space), and a grid of them.
var _feats: Array = []
var _fp := PackedFloat32Array()   # the same, packed (see _plan_features)
var _feat_cells := {}             # grid square key -> PackedInt32Array of starts in _fp
const FS := 13                    # numbers per feature in _fp
var EMPTY := PackedInt32Array()   # (an empty list, shared)
# Leg space to world: the leg's forward and right (flat, world).
var _fwd := Vector2(0.0, 1.0)
var _right := Vector2(1.0, 0.0)
# The mesh build.
var _box_min := Vector3.ZERO
var _chunk_list: Array = []
var _results: Array = []
var _mat: ShaderMaterial
var _label: Label
var _fps_time := 0.0


# =============================================================================
# BUILDING
# =============================================================================

## Builds the leg: the canyon's shape and its spires and fins at once (the
## flight, the wind and the camera can use them straight away), then the
## mesh, on worker threads in the background. The game waits, paused, with
## a progress line at the top of the screen, until the mesh is ready.
## (In the tests, Wait For Mesh builds it all before going on.)
func build(_collision_target: Node3D) -> void:
	_t_start = Time.get_ticks_usec()
	_noise.seed = leg_seed
	_noise.frequency = 1.0 / 140.0
	_noise.fractal_octaves = 2
	_plan_canyon()
	_plan_features()
	_make_material()
	_mesh_flats()
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	# (Along the bottom of the screen, clear of the readouts at the top.)
	_label = Label.new()
	_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_label.offset_top = -90.0
	_label.offset_bottom = -50.0
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)
	_start_field()
	if wait_for_mesh:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_finish_field()
	else:
		# (Everything else waits; this node keeps running to watch the build.)
		process_mode = Node.PROCESS_MODE_ALWAYS
		get_tree().paused = true


## Build everything before carrying on (no pause, no background: for tests).
var wait_for_mesh := false
var _t_start := 0
var _task := -1
var _done := 0
var _done_lock := Mutex.new()


## Turns the leg to run along this direction (world, flat): the start stays
## at the middle of the world. (Called once, before anything asks about the
## land, so the canyon runs the way the dragon starts out facing.)
func face(forward_world: Vector3) -> void:
	var f := Vector2(forward_world.x, forward_world.z)
	if f.length() < 0.01:
		return
	_fwd = f.normalized()
	# (Godot's right-hand rule: right = up x forward.)
	var right3 := Vector3.UP.cross(Vector3(_fwd.x, 0.0, _fwd.y))
	_right = Vector2(right3.x, right3.z)
	transform.basis = Basis(right3, Vector3.UP, Vector3(_fwd.x, 0.0, _fwd.y))


func _process(delta: float) -> void:
	if _label == null:
		return
	if _task >= 0:
		# Still building: show how far it's got; when it's done, finish up
		# and let the game run.
		if WorkerThreadPool.is_group_task_completed(_task):
			WorkerThreadPool.wait_for_group_task_completion(_task)
			_task = -1
			_finish_field()
			get_tree().paused = false
		else:
			_label.text = "Building the canyon leg from its density field: %d of %d blocks (%.0f s)" % [_done, chunk_count, (Time.get_ticks_usec() - _t_start) / 1e6]
		return
	if not show_report:
		_label.text = ""
		return
	_fps_time += delta
	if _fps_time > 0.5:
		_fps_time = 0.0
		_label.text = "Canyon leg (density field): built in %.1f s, %d triangles, %d spires and fins   |   %d frames per second" % [build_seconds, triangle_count, _feats.size(), Engine.get_frames_per_second()]


## The canyon's middle line, width, floor and the plateau's top, sampled
## along the leg.
func _plan_canyon() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = leg_seed
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var count := int((leg_length_ft + 1200.0 - Z0) / STEP) + 1
	_cx.resize(count)
	_slope.resize(count)
	_hw.resize(count)
	_fl.resize(count)
	_rim.resize(count)
	# (Each slot-and-basin stretch gets its own slightly different widths.)
	var wobble := []
	for k in int(leg_length_ft / slot_spacing_ft) + 4:
		wobble.append(Vector2(rng.randf_range(0.8, 1.15), rng.randf_range(0.85, 1.2)))
	for i in count:
		var z := Z0 + i * STEP
		var zc := clampf(z, -600.0, leg_length_ft)
		# Wandering side to side (straight behind the start, easing in).
		var ease_in := smoothstep(-600.0, 400.0, z)
		_cx[i] = ease_in * (bend_ft * sin(TAU * zc / bend_length_ft + ph1) + bend_ft * 0.35 * sin(TAU * zc / (bend_length_ft * 0.37) + ph2) - bend_ft * sin(ph1) - bend_ft * 0.35 * sin(ph2))
		# Slots and basins: the start is in a basin, then they alternate.
		var u := maxf(z, 0.0) / slot_spacing_ft
		var cyc := int(floor(u))
		var w: Vector2 = wobble[clampi(cyc, 0, wobble.size() - 1)]
		var open := 0.5 + 0.5 * cos(TAU * u)
		var hw := lerpf(slot_half_width_ft * w.x, basin_half_width_ft * w.y, open)
		# Behind the start the canyon opens out to the lowland.
		hw += maxf(-z - 300.0, 0.0) * 0.6
		_hw[i] = hw
		_fl[i] = lerpf(floor_start_ft, floor_end_ft, clampf(z / leg_length_ft, 0.0, 1.0))
		# The plateau ends behind the start, in a slope down to the lowland
		# (at the canyon floor's height there).
		_rim[i] = lerpf(floor_start_ft, rim_ft, smoothstep(-1700.0, -900.0, z))
	for i in count:
		var a := maxi(i - 1, 0)
		var b := mini(i + 1, count - 1)
		_slope[i] = (_cx[b] - _cx[a]) / ((b - a) * STEP)


## Where the canyon's middle line is at this distance along: [x, slope,
## half width, floor, rim].
func _line(z: float) -> PackedFloat32Array:
	var f := clampf((z - Z0) / STEP, 0.0, float(_cx.size() - 1) - 0.001)
	var i := int(f)
	var t := f - i
	return PackedFloat32Array([lerpf(_cx[i], _cx[i + 1], t), lerpf(_slope[i], _slope[i + 1], t), lerpf(_hw[i], _hw[i + 1], t), lerpf(_fl[i], _fl[i + 1], t), lerpf(_rim[i], _rim[i + 1], t)])


## The spires and fins along the canyon.
func _plan_features() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = leg_seed * 7 + 3
	_feats.clear()
	# Each spire or fin's size, shape and place come only from its own
	# settings and its own dice - never from how wide the canyon is. Every
	# one rolls all its dice, in the same order, whether it's used or not, so
	# changing the canyon's width doesn't reshuffle the others. The canyon's
	# width only decides whether it fits (with Keep Open Ft clear on both
	# sides - if not, it's left out, never shrunk) and how far to the side
	# it may sit: its offset from the middle is a share of the spare room,
	# so a wider canyon only makes the gaps beside it wider.
	var z := 250.0
	while z < leg_length_ft - 150.0:
		z += feature_spacing_ft * rng.randf_range(0.5, 1.5)
		var dice := PackedFloat32Array()
		for k in 12:
			dice.append(rng.randf())
		var ln := _line(z)
		var cx: float = ln[0]
		var hw: float = ln[2]
		var fl: float = ln[3]
		var room := hw - keep_open_ft   # how far each side of the middle a feature may reach
		var short := dice[0] < short_share
		var top := rim_ft - (lerpf(short_below_least_ft, short_below_most_ft, dice[1]) if short else lerpf(20.0, 140.0, dice[1]))
		var dir := Vector2(_slope_dir(z))   # the canyon's way here (x, z)
		var side_dir := Vector2(dir.y, -dir.x)
		var pick := dice[2]
		var side_share := dice[3] * 2.0 - 1.0   # where across the spare room it sits (-1 .. 1)
		var f := {}
		if pick < spire_share:
			var r := lerpf(spire_radius_least_ft, spire_radius_most_ft, dice[4])
			if r > room:
				continue
			f = {"kind": 0, "c": Vector2(cx + side_share * (room - r), z), "r": r, "top": top, "bottom": fl - 60.0}
			f["reach"] = r * 1.4 + 10.0
		elif pick < spire_share + straight_fin_share:
			# Which way it lies: along, across, or angled.
			var which := dice[4]
			var ang := 0.0
			if which < fin_along_share:
				ang = deg_to_rad(lerpf(-10.0, 10.0, dice[5]))
			elif which < fin_along_share + fin_across_share:
				ang = deg_to_rad(90.0 + lerpf(-10.0, 10.0, dice[5]))
			else:
				ang = deg_to_rad(lerpf(25.0, 55.0, dice[5])) * (1.0 if dice[6] < 0.5 else -1.0)
			var th := lerpf(fin_thickness_least_ft, fin_thickness_most_ft, dice[7])
			var length := lerpf(fin_length_least_ft, fin_length_most_ft, dice[8])
			var axis := dir.rotated(ang)
			var half_across := absf(axis.dot(side_dir)) * length * 0.5 + th * 0.5
			if half_across > room:
				continue
			f = {"kind": 1, "c": Vector2(cx + side_share * (room - half_across), z), "axis": axis, "half_len": length * 0.5, "half_th": th * 0.5, "top": top, "bottom": fl - 60.0, "tilt": lerpf(-0.3, 0.3, dice[9])}
			f["reach"] = length * 0.5 + th + 10.0
		else:
			# A curved shard: part of a ring, its middle facing a random way.
			var R := lerpf(curve_radius_least_ft, curve_radius_most_ft, dice[4])
			var span := deg_to_rad(lerpf(curve_span_least_deg, curve_span_most_deg, dice[5]))
			var th := lerpf(fin_thickness_least_ft, fin_thickness_most_ft, dice[7])
			var mid_ang := dice[8] * TAU
			# (How far it reaches across the canyon: its two ends and its middle.)
			var lo := INF
			var hi := -INF
			for q in [Vector2.from_angle(mid_ang - span * 0.5) * R, Vector2.from_angle(mid_ang) * R, Vector2.from_angle(mid_ang + span * 0.5) * R]:
				lo = minf(lo, (q as Vector2).dot(side_dir))
				hi = maxf(hi, (q as Vector2).dot(side_dir))
			var half_across := (hi - lo) * 0.5 + th * 0.5
			if half_across > room:
				continue
			var mid_across := (hi + lo) * 0.5
			# (The ring's centre, placed so the shard's middle across sits there.)
			var c := Vector2(cx + side_share * (room - half_across), z) - side_dir * mid_across
			f = {"kind": 2, "c": c, "R": R, "mid": mid_ang, "half_span": span * 0.5, "half_th": th * 0.5, "top": top, "bottom": fl - 60.0}
			f["reach"] = R + th + 10.0
		_feats.append(f)
	# The same spires and fins packed into one list of numbers (FS numbers
	# each), which the field reads far faster than the dictionaries above:
	#   0 kind (0 spire, 1 straight fin, 2 curved fin), 1-2 middle (x, z),
	#   3 top, 4 bottom, then by kind -
	#   spire: 5 radius;
	#   fin: 5-6 its direction (x, z), 7 half length, 8 half thickness,
	#        9 how its top slopes along it;
	#   curved: 5 ring radius, 6 the angle of its middle, 7 half its span
	#        (radians), 8 half thickness, 9-12 its two ends (x, z each).
	_fp = PackedFloat32Array()
	_fp.resize(_feats.size() * FS)
	for i in _feats.size():
		var f: Dictionary = _feats[i]
		var b := i * FS
		var c: Vector2 = f.c
		_fp[b] = f.kind
		_fp[b + 1] = c.x
		_fp[b + 2] = c.y
		_fp[b + 3] = f.top
		_fp[b + 4] = f.bottom
		match int(f.kind):
			0:
				_fp[b + 5] = f.r
			1:
				var axis: Vector2 = f.axis
				_fp[b + 5] = axis.x
				_fp[b + 6] = axis.y
				_fp[b + 7] = f.half_len
				_fp[b + 8] = f.half_th
				_fp[b + 9] = f.tilt
			2:
				_fp[b + 5] = f.R
				_fp[b + 6] = f.mid
				_fp[b + 7] = f.half_span
				_fp[b + 8] = f.half_th
				var e1: Vector2 = c + Vector2.from_angle(float(f.mid) - float(f.half_span)) * float(f.R)
				var e2: Vector2 = c + Vector2.from_angle(float(f.mid) + float(f.half_span)) * float(f.R)
				_fp[b + 9] = e1.x
				_fp[b + 10] = e1.y
				_fp[b + 11] = e2.x
				_fp[b + 12] = e2.y
	# The grid: each square lists where its nearby features start in _fp.
	var cells := {}
	for i in _feats.size():
		var f: Dictionary = _feats[i]
		var c: Vector2 = f.c
		var reach: float = f.reach
		for gz in range(floori((c.y - reach) / FEAT_CELL), floori((c.y + reach) / FEAT_CELL) + 1):
			for gx in range(floori((c.x - reach) / FEAT_CELL), floori((c.x + reach) / FEAT_CELL) + 1):
				var key := gx * 100003 + gz
				if not cells.has(key):
					cells[key] = PackedInt32Array()
				cells[key].append(i * FS)
	_feat_cells = cells


## The canyon's direction at this distance along (leg space, x and z).
func _slope_dir(z: float) -> Vector2:
	var ln := _line(z)
	return Vector2(ln[1], 1.0).normalized()


# =============================================================================
# THE DENSITY FIELD (leg space, feet)
# =============================================================================

## How far this point (leg space) is from the rock: negative inside it.
## (Close to a true distance, so big empty or solid blocks can be skipped.)
func _sdf(x: float, y: float, z: float, rough: bool = true) -> float:
	var d := _ground_sdf(x, y, z, rough)
	var cell: PackedInt32Array = _feat_cells.get(floori(x / FEAT_CELL) * 100003 + floori(z / FEAT_CELL), EMPTY)
	for b in cell:
		d = minf(d, _feature_sdf(b, x, y, z, rough))
	return d


## The plateau with the canyon cut into it. (Rough = with the rough walls
## and ledges; without them it's a smoother, truer distance, used to skip
## blocks far from the surface.)
func _ground_sdf(x: float, y: float, z: float, rough: bool) -> float:
	# (The middle line's samples, read directly: this runs millions of times.)
	var fi := clampf((minf(z, leg_length_ft) - Z0) / STEP, 0.0, float(_cx.size() - 1) - 0.001)
	var i := int(fi)
	var t := fi - i
	var cx := lerpf(_cx[i], _cx[i + 1], t)
	var sl := lerpf(_slope[i], _slope[i + 1], t)
	var hw := lerpf(_hw[i], _hw[i + 1], t)
	var fl := lerpf(_fl[i], _fl[i + 1], t)
	var rim := lerpf(_rim[i], _rim[i + 1], t)
	# Distance from the canyon's wall, across (negative inside the canyon).
	var dc := (absf(x - cx) - hw) / sqrt(1.0 + sl * sl)
	if z > leg_length_ft:
		# The dead end: a rounded head wall.
		dc = Vector2(x - cx, z - leg_length_ft).length() - hw
	if rough and absf(dc) < 80.0:
		# Rough walls, with ledges in bands up them (the rock's layers).
		dc += _noise.get_noise_3d(x, y * 1.6, z) * wall_roughness_ft + ledge_ft * sin(TAU * y / ledge_spacing_ft + _noise.get_noise_2d(x * 0.3, z * 0.3) * 2.0)
	var slab := y - rim
	var hollow := maxf(dc, fl - y)
	return maxf(slab, -hollow)


## How far a point is from one spire or fin (its start in _fp).
func _feature_sdf(b: int, x: float, y: float, z: float, rough: bool) -> float:
	var kind := int(_fp[b])
	var qx := x - _fp[b + 1]
	var qz := z - _fp[b + 2]
	var top := _fp[b + 3]
	var bottom := _fp[b + 4]
	var up := clampf((y - bottom) / maxf(top - bottom, 1.0), 0.0, 1.0)
	var d2 := 0.0
	if kind == 0:
		# A spire: a little wider at its foot, rough-sided.
		var r := _fp[b + 5]
		var rr := r * (1.25 - 0.3 * up)
		if rough:
			rr += _noise.get_noise_3d(x * 2.0, y, z * 2.0) * r * 0.15
		d2 = sqrt(qx * qx + qz * qz) - rr
	elif kind == 1:
		# A straight fin: a long slab, its top edge sloping along it.
		var ax := _fp[b + 5]
		var az := _fp[b + 6]
		var along := qx * ax + qz * az
		var across := qz * ax - qx * az
		var bx := absf(along) - _fp[b + 7]
		var bz := absf(across) - _fp[b + 8] * (1.15 - 0.3 * up)
		var ox := maxf(bx, 0.0)
		var oz := maxf(bz, 0.0)
		d2 = sqrt(ox * ox + oz * oz) + minf(maxf(bx, bz), 0.0)
		top += along * _fp[b + 9]
	else:
		# A curved shard: part of a ring.
		var a := wrapf(atan2(qz, qx) - _fp[b + 6], -PI, PI)
		if absf(a) <= _fp[b + 7]:
			d2 = absf(sqrt(qx * qx + qz * qz) - _fp[b + 5]) - _fp[b + 8]
		else:
			var ex := _fp[b + 11] if a > 0.0 else _fp[b + 9]
			var ez := _fp[b + 12] if a > 0.0 else _fp[b + 10]
			d2 = sqrt((x - ex) * (x - ex) + (z - ez) * (z - ez)) - _fp[b + 8]
	return maxf(d2, y - top)


## The highest rock straight down from above this spot (leg space): the
## canyon floor or the plateau top, or a spire's or fin's top. (Without the
## wall roughness.)
func _column_top(x: float, z: float) -> float:
	var fi := clampf((minf(z, leg_length_ft) - Z0) / STEP, 0.0, float(_cx.size() - 1) - 0.001)
	var i := int(fi)
	var t := fi - i
	var cx := lerpf(_cx[i], _cx[i + 1], t)
	var sl := lerpf(_slope[i], _slope[i + 1], t)
	var hw := lerpf(_hw[i], _hw[i + 1], t)
	var dc := (absf(x - cx) - hw) / sqrt(1.0 + sl * sl)
	if z > leg_length_ft:
		dc = Vector2(x - cx, z - leg_length_ft).length() - hw
	var h := lerpf(_fl[i], _fl[i + 1], t) if dc < 0.0 else lerpf(_rim[i], _rim[i + 1], t)
	var cell: PackedInt32Array = _feat_cells.get(floori(x / FEAT_CELL) * 100003 + floori(z / FEAT_CELL), EMPTY)
	for b in cell:
		if _feature_sdf(b, x, -1e5, z, false) < 0.0:
			# (Its footprint covers this spot; its top, sloping for a fin.)
			var top := _fp[b + 3]
			if int(_fp[b]) == 1:
				top += ((x - _fp[b + 1]) * _fp[b + 5] + (z - _fp[b + 2]) * _fp[b + 6]) * _fp[b + 9]
			h = maxf(h, top)
	return h


# =============================================================================
# WHAT THE REST OF THE GAME ASKS (world space, feet)
# =============================================================================

func _to_leg(x: float, z: float) -> Vector2:
	var p := Vector2(x, z)
	return Vector2(p.dot(_right), p.dot(_fwd))


func _to_world(lx: float, lz: float) -> Vector2:
	return _right * lx + _fwd * lz


func has_terrain() -> bool:
	return true


## The ground's height under this point (feet): the first rock straight
## below it. (Close to the rock it feels its way down the field, so a spire's
## narrowing top or a fin's edge is exactly where it's drawn; well above
## everything, the quicker column top is close enough.)
func height_ft_at(pos_ft: Vector3) -> float:
	var l := _to_leg(pos_ft.x, pos_ft.z)
	var top := _column_top(l.x, l.y)
	if pos_ft.y - top > 60.0:
		return top
	# Only ground he could STAND on counts (facing up at least as much as
	# Standable Slope): a wall or a spire's side beside him, or a bulge of
	# rough wall under him, is never "ground" - he'd land on the side of a
	# cliff, then fall off it as if he'd crashed. (Touching those is the body
	# markers' job: see the flight's Hitting Things settings.)
	var y := pos_ft.y
	var d := _sdf(l.x, y, l.y)
	if d >= 0.0:
		for _k in 48:
			if d < 0.3:
				var surface := y - d
				if _facing_up(l.x, surface, l.y) >= standable_facing:
					return surface
				break
			y -= maxf(d, 0.75)
			if y < top - 1000.0:
				break
			d = _sdf(l.x, y, l.y)
	# Steep rock (or inside it): the ground is the canyon's floor here, or
	# the top of a spire or fin he's over - whichever is below him.
	var fi := clampf((minf(l.y, leg_length_ft) - Z0) / STEP, 0.0, float(_cx.size() - 1) - 0.001)
	var floor_here := lerpf(_fl[int(fi)], _fl[int(fi) + 1], fi - int(fi))
	return top if top <= pos_ft.y else floor_here


## How much the rock's surface faces up at this point (leg space): 1 = flat
## ground, 0 = a sheer wall, below 0 = an overhang's underside.
func _facing_up(x: float, y: float, z: float) -> float:
	var e := 1.5
	var g := Vector3(
		_sdf(x + e, y, z) - _sdf(x - e, y, z),
		_sdf(x, y + e, z) - _sdf(x, y - e, z),
		_sdf(x, y, z + e) - _sdf(x, y, z - e))
	return g.normalized().y if g.length() > 0.0001 else 1.0


func height_ft_quick(x_ft: float, z_ft: float) -> float:
	var l := _to_leg(x_ft, z_ft)
	return _column_top(l.x, l.y)


func height_m_at(pos_m: Vector3) -> float:
	return height_ft_at(pos_m / FT) * FT


## Which way the ground under this point faces.
func normal_at(pos_ft: Vector3) -> Vector3:
	var s := 3.0
	var hx := height_ft_quick(pos_ft.x + s, pos_ft.z) - height_ft_quick(pos_ft.x - s, pos_ft.z)
	var hz := height_ft_quick(pos_ft.x, pos_ft.z + s) - height_ft_quick(pos_ft.x, pos_ft.z - s)
	return Vector3(-hx / (2.0 * s), 1.0, -hz / (2.0 * s)).normalized()


## How far this point (world, feet) is from the rock: negative inside it.
func distance_ft(pos_ft: Vector3) -> float:
	var l := _to_leg(pos_ft.x, pos_ft.z)
	return _sdf(l.x, pos_ft.y, l.y)


## If a ball this wide (radius, feet) at this point is in the rock, the push
## (feet, world) that gets it out - square to the rock's surface; otherwise
## zero. (What the flight's body-part markers bump off.)
func solid_push(pos_ft: Vector3, radius_ft: float) -> Vector3:
	var l := _to_leg(pos_ft.x, pos_ft.z)
	var d := _sdf(l.x, pos_ft.y, l.y)
	if d >= radius_ft:
		return Vector3.ZERO
	# Which way is out: the way the distance grows fastest.
	var e := 1.5
	var gx := _sdf(l.x + e, pos_ft.y, l.y) - _sdf(l.x - e, pos_ft.y, l.y)
	var gy := _sdf(l.x, pos_ft.y + e, l.y) - _sdf(l.x, pos_ft.y - e, l.y)
	var gz := _sdf(l.x, pos_ft.y, l.y + e) - _sdf(l.x, pos_ft.y, l.y - e)
	var g := Vector3(gx, gy, gz)
	if g.length() < 0.0001:
		g = Vector3(0.0, 1.0, 0.0)
	g = g.normalized()
	var w := _to_world(g.x, g.z)
	return Vector3(w.x, g.y, w.y) * (radius_ft - d)


## What the wind needs to know about the leg (see wind_field.gd): the air
## river, the spires (round posts), the fins (straight pieces: a curved fin
## is several), and the plateau.
func wind_features() -> Dictionary:
	var posts: Array = []
	var fins: Array = []
	for f in _feats:
		var c: Vector2 = f.c
		match int(f.kind):
			0:
				posts.append({"center": _to_world(c.x, c.y), "radius_ft": float(f.r) * 1.1, "top_ft": f.top})
			1:
				var axis: Vector2 = f.axis
				var a: Vector2 = c - axis * float(f.half_len)
				var b: Vector2 = c + axis * float(f.half_len)
				fins.append({"a": _to_world(a.x, a.y), "b": _to_world(b.x, b.y), "half_ft": f.half_th, "top_ft": f.top})
			2:
				var pieces := 5
				for k in pieces:
					var a0: float = float(f.mid) - float(f.half_span) + 2.0 * float(f.half_span) * k / pieces
					var a1: float = float(f.mid) - float(f.half_span) + 2.0 * float(f.half_span) * (k + 1) / pieces
					var pa: Vector2 = c + Vector2.from_angle(a0) * float(f.R)
					var pb: Vector2 = c + Vector2.from_angle(a1) * float(f.R)
					fins.append({"a": _to_world(pa.x, pa.y), "b": _to_world(pb.x, pb.y), "half_ft": f.half_th, "top_ft": f.top})
	# The air river: up the canyon's middle, from the lowland to the head
	# wall, where it climbs the wall and spills over (its "end").
	var pts := PackedVector2Array()
	var core := PackedFloat32Array()
	var hws := PackedFloat32Array()
	var hhs := PackedFloat32Array()
	var speed := PackedFloat32Array()
	var mean_hw := (slot_half_width_ft + basin_half_width_ft) * 0.5
	var z := -1800.0
	while z <= leg_length_ft + 0.1:
		var ln := _line(z)
		var depth := maxf(float(ln[4]) - float(ln[3]), 500.0)
		pts.append(_to_world(ln[0], z))
		core.append(float(ln[3]) + depth * 0.35)
		hws.append(float(ln[2]) * 0.85)
		hhs.append(depth * 0.3)
		var sq := clampf(pow(mean_hw / maxf(float(ln[2]), 1.0), river_squeeze), 0.6, squeeze_most)
		speed.append(river_speed_mph * sq * smoothstep(-1800.0, -1300.0, z))
		z += 100.0
	var end := _line(leg_length_ft)
	var river := {"pts": pts, "core_ft": core, "half_width_ft": hws, "half_height_ft": hhs, "speed_mph": speed,
		"end": {"at": _to_world(end[0], leg_length_ft + end[2]), "way": _fwd, "half_width_ft": end[2] * 1.2, "floor_ft": end[3], "rim_ft": end[4], "speed_mph": river_speed_mph * clampf(pow(mean_hw / maxf(float(end[2]), 1.0), river_squeeze), 0.6, squeeze_most)}}
	var mid := _line(leg_length_ft * 0.5)
	return {"rivers": [river], "spires": posts, "fins": fins,
		"plateau": {"center": _to_world(mid[0], leg_length_ft * 0.5), "radius_ft": leg_length_ft * 0.5 + 3000.0, "rim_ft": rim_ft, "base_ft": floor_start_ft}}


# =============================================================================
# THE MESH
# =============================================================================

func _make_material() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode cull_back;
uniform float rim_ft = 900.0;
uniform float near_fade_ft = 35.0;
uniform vec3 feature_color = vec3(0.86, 0.84, 0.78);
uniform float feature_edge_glow = 0.35;
varying vec3 wpos;
varying vec3 wnrm;
varying float feature;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz / 0.3048;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	feature = COLOR.r;
}
void fragment() {
	// Rock right by the camera is see-through (a fine dither, thinning out
	// toward the camera), so a spire or wall slipping between the camera
	// and the dragon never blocks the view - and the camera never has to
	// move for it. (From inside rock, its faces point away and aren't drawn.)
	float cam_dist = length(VERTEX) / 0.3048;
	if (cam_dist < near_fade_ft) {
		float pattern = fract(dot(floor(FRAGCOORD.xy), vec2(0.5, 0.25)) + fract(FRAGCOORD.y * 0.5) * 0.5);
		if (pattern > (cam_dist / near_fade_ft) * (cam_dist / near_fade_ft)) {
			discard;
		}
	}
	// The canyon: rock in warm layered bands, a little patchy; grass on the
	// plateau top and sandy flats lower down.
	float band = 0.5 + 0.5 * sin(wpos.y / 23.0 + sin(wpos.x / 310.0 + wpos.z / 270.0) * 1.7);
	vec3 rock = mix(vec3(0.50, 0.32, 0.22), vec3(0.74, 0.54, 0.38), band);
	float speck = fract(sin(dot(floor(wpos / 7.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
	rock *= 0.9 + 0.15 * speck;
	float flat_ground = smoothstep(0.72, 0.9, wnrm.y);
	vec3 top = wpos.y > rim_ft - 30.0 ? vec3(0.40, 0.47, 0.26) : vec3(0.70, 0.60, 0.43);
	vec3 col = mix(rock, top, flat_ground);
	// Spires and fins: pale fossil stone with dark vertical grooves (like
	// petrified bark), darker toward their feet - so they stand out from
	// the warm walls behind them.
	float grooves = 0.5 + 0.5 * sin((wpos.x + wpos.z) * 0.45 + sin(wpos.y * 0.03) * 2.0);
	vec3 fossil = feature_color * mix(0.62, 1.0, grooves) * mix(0.6, 1.0, smoothstep(150.0, 700.0, wpos.y));
	col = mix(col, fossil, smoothstep(0.3, 0.7, feature));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	// A soft bright edge round each spire and fin, where it turns away
	// from the camera, outlining it against whatever's behind.
	float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = feature_color * edge * feature_edge_glow * smoothstep(0.3, 0.7, feature);
}
"""
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("rim_ft", rim_ft)
	_mat.set_shader_parameter("near_fade_ft", near_fade_ft)
	_mat.set_shader_parameter("feature_color", Vector3(feature_color.r, feature_color.g, feature_color.b))
	_mat.set_shader_parameter("feature_edge_glow", feature_edge_glow)


## Starts building the rock's surface chunk by chunk (see the notes at the
## top), on worker threads.
func _start_field() -> void:
	# The box round the canyon (leg space, feet).
	var xmin := INF
	var xmax := -INF
	for i in _cx.size():
		var z := Z0 + i * STEP
		if z < -1300.0:
			continue
		xmin = minf(xmin, _cx[i] - _hw[i])
		xmax = maxf(xmax, _cx[i] + _hw[i])
	xmin -= 150.0
	xmax += 150.0
	var zmin := -1300.0
	var zmax := leg_length_ft + basin_half_width_ft * 1.5 + 150.0
	var ymin := minf(floor_start_ft, floor_end_ft) - 40.0
	var ymax := rim_ft + 30.0
	_box_min = Vector3(xmin, ymin, zmin)
	var size := N * cell_ft
	var nx := int(ceil((xmax - xmin) / size))
	var ny := int(ceil((ymax - ymin) / size))
	var nz := int(ceil((zmax - zmin) / size))
	# (The rock's mesh covers exactly the chunks' span; the flat strips
	# start where it stops.)
	# (A cell's overlap, the strips a hair lower, so there's no gap or
	# flicker where they meet.)
	_band = Vector2(xmin + cell_ft, xmin + nx * size - cell_ft)
	_zband = Vector2(zmin + cell_ft, zmin + nz * size - cell_ft)
	_chunk_list.clear()
	for iz in nz:
		for iy in ny:
			for ix in nx:
				_chunk_list.append(Vector3i(ix, iy, iz))
	chunk_count = _chunk_list.size()
	_results.resize(chunk_count)
	_tf = Time.get_ticks_usec()
	_done = 0
	if use_threads:
		_task = WorkerThreadPool.add_group_task(_mesh_chunk, chunk_count, -1, true, "density leg")
	else:
		for i in chunk_count:
			_mesh_chunk(i)
		_task = WorkerThreadPool.add_group_task(func(_j: int): pass, 1)


var _tf := 0


## The chunks are built: hand them to the scene.
func _finish_field() -> void:
	field_seconds = (Time.get_ticks_usec() - _tf) / 1e6
	var ta := Time.get_ticks_usec()
	# Hand the finished chunks to the scene (only here, on the main thread).
	for i in chunk_count:
		var r = _results[i]
		if r == null:
			continue
		points_measured += int(r[3])
		var verts: PackedVector3Array = r[0]
		var norms: PackedVector3Array = r[1]
		var idx: PackedInt32Array = r[2]
		if idx.is_empty():
			continue
		chunks_meshed += 1
		triangle_count += int(idx.size() / 3.0)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_COLOR] = r[4]
		arrays[Mesh.ARRAY_INDEX] = idx
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = am
		mi.material_override = _mat
		add_child(mi)
		# (Solid for Godot's physics too - the ragdoll lands on it.)
		var faces := PackedVector3Array()
		faces.resize(idx.size())
		for k in idx.size():
			faces[k] = verts[idx[k]]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		add_child(body)
	_results.clear()
	assemble_seconds = (Time.get_ticks_usec() - ta) / 1e6
	build_seconds = (Time.get_ticks_usec() - _t_start) / 1e6
	print("Density Leg: built in %.2f s - %d of %d chunks had rock surface, %d triangles, %d spires and fins; the field measured at %d points in %.2f s, the meshes and their collision made in %.2f s" % [build_seconds, chunks_meshed, chunk_count, triangle_count, _feats.size(), points_measured, field_seconds, assemble_seconds])


var _band := Vector2.ZERO    # the meshed band's sides (leg x, feet)
var _zband := Vector2.ZERO   # and its ends (leg z, feet)


## One chunk: measure the field on its grid (skipping blocks far from the
## surface), then draw the surface through it ("surface nets": one point in
## each cell the surface passes through, joined into squares across each
## grid edge where rock meets air). Runs on a worker thread: it only reads
## the leg's plan and writes its own result.
func _mesh_chunk(i: int) -> void:
	var ch: Vector3i = _chunk_list[i]
	var cs := cell_ft
	var origin := _box_min + Vector3(ch) * (N * cs)
	# Far from any surface: nothing to do. (The field is close to a true
	# distance, so if the chunk's middle is further from the rock than the
	# chunk's corners are from its middle - with some room for the rough
	# walls - the whole chunk is rock or air.)
	var half_diag := N * cs * 0.5 * sqrt(3.0)
	var mid := origin + Vector3.ONE * (N * cs * 0.5)
	if absf(_sdf(mid.x, mid.y, mid.z, false)) > half_diag * SKIP_STRETCH + _rough_most():
		_results[i] = null
		_count_done()
		return
	# The grid: points -1 .. N+1 on each side (stored from 0), so the cells
	# round this chunk's edges are there too.
	var P := N + 3
	var vals := PackedFloat32Array()
	vals.resize(P * P * P)
	# Measured in blocks of 4 points: a block far from the surface is all one
	# value (measured with the smooth field, plus room for the rough walls).
	var B := 4
	var rough_most := _rough_most()
	var measured := 0
	var nb := int(ceil(float(P) / B))
	for bz in nb:
		for by in nb:
			for bx in nb:
				var x0 := bx * B
				var y0 := by * B
				var z0 := bz * B
				var x1 := mini(x0 + B, P)
				var y1 := mini(y0 + B, P)
				var z1 := mini(z0 + B, P)
				var bmid := origin + (Vector3(x0 + x1 - 1, y0 + y1 - 1, z0 + z1 - 1) * 0.5 - Vector3.ONE) * cs
				var bd := _sdf(bmid.x, bmid.y, bmid.z, false)
				var bhalf := Vector3(x1 - x0, y1 - y0, z1 - z0).length() * cs * 0.5
				var whole := absf(bd) > bhalf * SKIP_STRETCH + rough_most
				measured += 1 if whole else (x1 - x0) * (y1 - y0) * (z1 - z0) + 1
				for z in range(z0, z1):
					for y in range(y0, y1):
						var row := (z * P + y) * P
						for x in range(x0, x1):
							if whole:
								vals[row + x] = bd
							else:
								# (The smooth field first; the rough walls only matter
								# close to the surface.)
								var p := origin + Vector3(x - 1, y - 1, z - 1) * cs
								var sm := _sdf(p.x, p.y, p.z, false)
								vals[row + x] = sm if absf(sm) > rough_most + cs else _sdf(p.x, p.y, p.z, true)
	# A point in each cell the surface passes through (cells -1 .. N).
	var C := N + 2
	var cell_vert := PackedInt32Array()
	cell_vert.resize(C * C * C)
	cell_vert.fill(-1)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var corner := PackedFloat32Array()
	corner.resize(8)
	for z in C:
		for y in C:
			for x in C:
				var inside := 0
				for k in 8:
					var v := vals[((z + (k >> 2)) * P + (y + ((k >> 1) & 1))) * P + (x + (k & 1))]
					corner[k] = v
					if v < 0.0:
						inside += 1
				if inside == 0 or inside == 8:
					continue
				# Average of where the surface crosses the cell's 12 edges.
				var sum := Vector3.ZERO
				var count := 0
				for e in EDGES:
					var a: int = e[0]
					var b: int = e[1]
					var va := corner[a]
					var vb := corner[b]
					if (va < 0.0) == (vb < 0.0):
						continue
					var t := va / (va - vb)
					var pa := Vector3(a & 1, (a >> 1) & 1, a >> 2)
					var pb := Vector3(b & 1, (b >> 1) & 1, b >> 2)
					sum += pa.lerp(pb, t)
					count += 1
				var local := sum / count
				# The surface's facing: the way the field grows across the cell.
				var g := Vector3(
					(corner[1] + corner[3] + corner[5] + corner[7]) - (corner[0] + corner[2] + corner[4] + corner[6]),
					(corner[2] + corner[3] + corner[6] + corner[7]) - (corner[0] + corner[1] + corner[4] + corner[5]),
					(corner[4] + corner[5] + corner[6] + corner[7]) - (corner[0] + corner[1] + corner[2] + corner[3]))
				cell_vert[(z * C + y) * C + x] = verts.size()
				var p_ft := origin + (Vector3(x - 1, y - 1, z - 1) + local) * cs
				verts.append(p_ft * FT)
				# Spire or fin, or the canyon itself? (Whichever surface is
				# nearer: the shader colours them differently, so the spires
				# and fins stand out from the walls behind them.)
				var is_feature := 0.0
				var cell_f: PackedInt32Array = _feat_cells.get(floori(p_ft.x / FEAT_CELL) * 100003 + floori(p_ft.z / FEAT_CELL), EMPTY)
				if not cell_f.is_empty():
					var dg := absf(_ground_sdf(p_ft.x, p_ft.y, p_ft.z, true))
					for fb in cell_f:
						if absf(_feature_sdf(fb, p_ft.x, p_ft.y, p_ft.z, true)) < dg:
							is_feature = 1.0
							break
				cols.append(Color(is_feature, 0.0, 0.0))
				norms.append(g.normalized() if g.length() > 0.0001 else Vector3.UP)
	# Squares across each grid edge where rock meets air (edges starting at
	# points 0 .. N-1 belong to this chunk; the four cells round each edge).
	var idx := PackedInt32Array()
	for z in range(1, N + 1):
		for y in range(1, N + 1):
			for x in range(1, N + 1):
				var v0 := vals[(z * P + y) * P + x]
				for axis in 3:
					var v1 := 0.0
					if axis == 0:
						v1 = vals[(z * P + y) * P + x + 1]
					elif axis == 1:
						v1 = vals[(z * P + y + 1) * P + x]
					else:
						v1 = vals[((z + 1) * P + y) * P + x]
					if (v0 < 0.0) == (v1 < 0.0):
						continue
					# The four cells round this edge (cell index = point - 1 ...
					# point, in the two other directions).
					var q := PackedInt32Array()
					q.resize(4)
					var ok := true
					for k in 4:
						var du := -1 + (1 if k == 1 or k == 2 else 0)
						var dv := -1 + (1 if k >= 2 else 0)
						var cx := x
						var cy := y
						var cz := z
						if axis == 0:
							cy += du
							cz += dv
						elif axis == 1:
							cz += du
							cx += dv
						else:
							cx += du
							cy += dv
						var vi := cell_vert[(cz * C + cy) * C + cx]
						if vi < 0:
							ok = false
							break
						q[k] = vi
					if not ok:
						continue
					# Wind the square so it faces out of the rock.
					var n := (verts[q[1]] - verts[q[0]]).cross(verts[q[2]] - verts[q[0]])
					var out := Vector3.ZERO
					out[axis] = 1.0 if v0 < 0.0 else -1.0
					if n.dot(out) > 0.0:
						idx.append_array([q[0], q[2], q[1], q[0], q[3], q[2]])
					else:
						idx.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	_results[i] = [verts, norms, idx, measured, cols]
	_count_done()


## One more chunk finished (for the progress line).
func _count_done() -> void:
	_done_lock.lock()
	_done += 1
	_done_lock.unlock()


## The smooth field can be off from the true distance by up to this share
## (its bends and slopes), so skipped blocks are checked with room to spare.
const SKIP_STRETCH := 1.25


## How far the rough walls and ledges can move the surface (feet).
func _rough_most() -> float:
	return wall_roughness_ft + ledge_ft + 4.0


## The 12 edges of a cell, as pairs of its corners (corner k = x: bit 0,
## y: bit 1, z: bit 2).
const EDGES := [[0, 1], [2, 3], [4, 5], [6, 7], [0, 2], [1, 3], [4, 6], [5, 7], [0, 4], [1, 5], [2, 6], [3, 7]]


## The flat ground outside the meshed band: the plateau's top beside it,
## the lowland behind the start, and the plateau beyond the dead end.
func _mesh_flats() -> void:
	var far := 14000.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quads: Array = []
	# Beside the band, in strips following the plateau's top (which drops
	# down behind the start).
	var z := _zband.x
	while z < _zband.y:
		var z2 := minf(z + 100.0, _zband.y)
		var h1: float = _line(z)[4] - 0.5
		var h2: float = _line(z2)[4] - 0.5
		quads.append([Vector3(-far, h1, z), Vector3(_band.x, h1, z), Vector3(_band.x, h2, z2), Vector3(-far, h2, z2)])
		quads.append([Vector3(_band.y, h1, z), Vector3(far, h1, z), Vector3(far, h2, z2), Vector3(_band.y, h2, z2)])
		z = z2
	# Behind the start: the lowland. Beyond the dead end: the plateau.
	var low: float = _line(_zband.x)[4] - 0.5
	quads.append([Vector3(-far, low, -far), Vector3(far, low, -far), Vector3(far, low, _zband.x), Vector3(-far, low, _zband.x)])
	quads.append([Vector3(-far, rim_ft - 0.5, _zband.y), Vector3(far, rim_ft - 0.5, _zband.y), Vector3(far, rim_ft - 0.5, far), Vector3(-far, rim_ft - 0.5, far)])
	var faces := PackedVector3Array()
	for qd in quads:
		var a: Vector3 = qd[0] * FT
		var b: Vector3 = qd[1] * FT
		var c: Vector3 = qd[2] * FT
		var d: Vector3 = qd[3] * FT
		for tri in [[a, c, b], [a, d, c]]:
			for v in tri:
				# (Black: not a spire or fin - see the shader.)
				st.set_color(Color(0.0, 0.0, 0.0))
				st.set_normal(Vector3.UP)
				st.add_vertex(v)
				faces.append(v)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	# (The flats are drawn from both sides: their own copy of the material.)
	var flat_mat: ShaderMaterial = _mat.duplicate()
	var flat_sh := Shader.new()
	flat_sh.code = _mat.shader.code.replace("render_mode cull_back;", "render_mode cull_disabled;")
	flat_mat.shader = flat_sh
	mi.material_override = flat_mat
	add_child(mi)
	triangle_count += int(faces.size() / 3.0)
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
