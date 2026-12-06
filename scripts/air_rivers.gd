extends Node3D
## Air Rivers (the picture)
## ---------------------------------------------------------------------------
## Shows the rivers of air you can ride (see wind_field.gd's Air rivers
## settings, and trial_land.gd's for where they run) as streams of flowing
## light, like a river you can see: streaks drifting along inside each river,
## thick and bright through its fast core, thinning and fading toward its
## edges, top and bottom - so you can see where it starts, where it runs,
## how wide and tall it is, and where the fast middle is.
##
## The streaks flow the way the river does, at its speed there (times Flow
## Speedup, so the movement reads from a distance). Fly into the bright core
## going the same way and the ground slides by faster.
##
## Around each river is a TUNNEL: a see-through tube the river's size,
## faint where you look straight through its wall and brighter where you
## see the wall side-on - so its outline shows from outside, and from inside
## it wraps around you. Bands and spiralling swirls slide along its walls at
## the river's speed (times Flow Speedup), so you can read which way it
## flows and how fast at a glance. A smaller, brighter inner tube marks the
## fast core. The tubes are built once and animated by the graphics chip, so
## they cost very little; the streaks inside are extra (fewer are needed
## with the tunnels on).
##
## Set wind_field (the scene does). The streaks are rebuilt each frame as one
## mesh.
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667
const TRAIL_POINTS := 6   # points kept along each streak's trail (more = smoother curls, more to draw)

@export_group("How many and where")
## How many streaks at once (shared among the rivers in view).
@export_range(0, 1000, 5) var count: int = 60
## They appear within this distance of the camera (feet).
@export_range(500.0, 30000.0, 100.0) var view_ft: float = 4500.0
## How many spots are tried each frame for new streaks.
@export_range(1, 200, 1) var tries_per_frame: int = 40
## How strongly new streaks gather near you along each river (1 = evenly
## out to View Ft; higher = more of them close by).
@export_range(1.0, 4.0, 0.1) var gather: float = 2.2
## How much of each river's edge to fill (0..1 of its half width and half
## height). Below 1 leaves the faint outer edge empty.
@export_range(0.3, 1.0, 0.05) var fill: float = 0.95

@export_group("Tunnels")
## Draw the tunnels round the rivers.
@export var tunnels := true
## How bright a tunnel's wall is where you look straight through it (keep
## this low: on a phone, big see-through walls filling the screen are what
## costs).
@export_range(0.0, 0.5, 0.005) var wall_glow: float = 0.035
## How bright its wall is side-on, at its outline.
@export_range(0.0, 2.0, 0.05) var edge_glow: float = 0.45
## How sharply the brightness gathers at the outline (higher = thinner,
## crisper outline).
@export_range(1.0, 8.0, 0.5) var edge_sharpness: float = 3.0
## How far apart the bands sliding along the walls are (feet).
@export_range(20.0, 2000.0, 10.0) var band_spacing_ft: float = 160.0
## How strong the spiralling swirls are, compared with the bands (0 = none).
@export_range(0.0, 2.0, 0.05) var swirl: float = 0.6
## Walls closer than this (feet) are hidden, fading in out to Near Fade To
## Ft - so inside a tunnel it guides you ahead without filling the screen.
@export_range(0.0, 2000.0, 10.0) var near_fade_from_ft: float = 150.0
@export_range(10.0, 4000.0, 10.0) var near_fade_to_ft: float = 900.0
## INSIDE a tunnel it looks different, so you can see it round you: the
## walls' even glow is turned down (inside, every wall is seen side-on, so
## it would wash over everything), the flowing bands are turned up (rings of
## light rushing past you show the tunnel and its speed), and walls are
## shown much closer.
## How much of the walls' even glow shows from inside (0..1).
@export_range(0.0, 1.0, 0.01) var inside_wash: float = 0.12
## How much brighter the flowing bands are from inside.
@export_range(0.0, 8.0, 0.1) var inside_bands: float = 2.5
## From inside, walls closer than this (feet) are hidden, fading in out to
## Inside Near To Ft.
@export_range(0.0, 1000.0, 5.0) var inside_near_from_ft: float = 40.0
@export_range(10.0, 2000.0, 10.0) var inside_near_to_ft: float = 200.0
## Draw the smaller, brighter inner tube marking the fast core.
@export var core_tube := true
## The inner tube's size, as a share of the tunnel's (the core is the middle
## half).
@export_range(0.2, 0.9, 0.05) var core_size: float = 0.5
## How bright the inner tube is, compared with the tunnel.
@export_range(0.0, 3.0, 0.05) var core_glow: float = 0.8
## How far a tunnel's wall keeps clear of a spire (feet) as it wraps round
## it.
@export_range(0.0, 200.0, 5.0) var spire_clearance_ft: float = 25.0
## How far apart the rings the tunnels are built from are (feet; smaller =
## smoother bends, more to draw).
@export_range(10.0, 400.0, 5.0) var ring_spacing_ft: float = 40.0
## The same, for the jets that follow the wind (rebuilt when it shifts, so
## built coarser and quicker).
@export_range(20.0, 1000.0, 10.0) var wind_ring_spacing_ft: float = 400.0
## How many sides each ring has.
@export_range(6, 48, 1) var ring_sides: int = 28

@export_group("Lift lanes and dust devils")
## Show the rolls' rising lanes as long gold tunnels lying along the wind.
@export var show_lift_lanes := true
## Their colour (gold: rising air).
@export var lane_colour: Color = Color(1.0, 0.78, 0.3)
## How many lanes either side of you are drawn.
@export_range(0, 6, 1) var lanes_each_side: int = 2
## How far ahead and behind you along the wind they're drawn (feet).
@export_range(2000.0, 40000.0, 500.0) var lane_reach_ft: float = 9000.0
## Show the dust devils as spinning, rising columns.
@export var show_dust_devils := true
## Their colour (dusty).
@export var devil_colour: Color = Color(1.0, 0.82, 0.55)
## How far away they're shown (feet).
@export_range(1000.0, 30000.0, 500.0) var devil_view_ft: float = 9000.0

@export_group("Movement")
## How much faster than the river itself the streaks flow (1 = its true
## speed). A little faster reads better from far away.
@export_range(0.5, 6.0, 0.1) var flow_speedup: float = 2.0
## Streaks are at full brightness where the river's air moves at least this
## fast (mph); slower air (its edges, a spire's wake) draws them fainter.
@export_range(1.0, 60.0, 0.5) var bright_from_mph: float = 14.0
## How long one lasts at most (seconds).
@export_range(1.0, 60.0, 0.5) var life_seconds: float = 10.0

@export_group("Looks")
## The rivers' colour (mint, so they're never mistaken for the gold rising
## air, the blue sinking air or the silvery gusts).
@export var colour: Color = Color(0.4, 1.0, 0.75)
## How bright in the core (0..1).
@export_range(0.0, 1.0, 0.05) var brightness: float = 0.9
## How long each streak is (feet).
@export_range(5.0, 1000.0, 5.0) var streak_ft: float = 140.0
## How wide (feet), close up; further away they're drawn wider so they stay
## visible.
@export_range(0.2, 30.0, 0.1) var width_ft: float = 4.0
## Beyond this distance (feet) they start being drawn wider.
@export_range(50.0, 5000.0, 10.0) var widen_from_ft: float = 300.0
## How quickly they fade in and out (seconds).
@export_range(0.05, 3.0, 0.05) var fade_seconds: float = 0.6

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

# Each streak: {"r" river index, "s" feet along it, "u" across (-1..1),
# "v" up (-1..1), "age", "fade" (-1 = going, else seconds fading)}.
var _streaks: Array = []
var _rivers: Array = []
var _lengths: Array = []   # per river: PackedFloat32Array of feet along at each point
var _mesh := ImmediateMesh.new()
var _tunnel_nodes: Array = []
var _wind_tunnel_nodes: Array = []   # the tunnels of jets that follow the wind
var _old_wind_nodes: Array = []      # ones being replaced
var _queued: Array = []              # jets whose tunnels are still to build
var _built_version := -1
var _lane_mat: ShaderMaterial
var _devil_mat: ShaderMaterial
var _lane_nodes: Array = []
var _old_lane_nodes: Array = []
var _lane_queue: Array = []
var _lanes_key := Vector3.INF
var _lanes_center := Vector2(INF, INF)
var _inside_lane_k := 0.0
var _lanes_angle := 0.0   # the rolls' angle when the lane tunnels were built
var _devil_nodes := {}
var _materials: Array = []
var _frame_no := 0
var _inside := 0.0   # how far inside a river the camera is (0..1, smoothed)
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _light_shader()
	mi.material_override = mat
	# (Rebuilt each frame wherever they are; never skip them as "off screen".)
	mi.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(mi)
	_rng.randomize()


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null:
		return
	delta = minf(delta, 0.05)
	var eye0 := cam.global_position / FT
	# The rolls' lift lanes and the dust devils (see their own notes).
	if tunnels:
		_update_lanes(eye0)
		_update_devils(eye0)
	if _rivers.is_empty() or wind_field.rivers_version != _built_version:
		var first := _rivers.is_empty()
		_read_rivers()
		if _rivers.is_empty():
			return
		if tunnels:
			if first or _tunnel_nodes.is_empty():
				_build_tunnels()
			else:
				_rebuild_wind_tunnels()
	if not _queued.is_empty() or not _old_wind_nodes.is_empty():
		_build_queued()
	var on_now: bool = wind_field.enabled and wind_field.air_rivers and wind_field.river_strength > 0.0
	for t in _tunnel_nodes:
		t.visible = on_now
	# Inside a river the tunnels show differently (see the Inside settings),
	# changing smoothly as you go in and out.
	if not _materials.is_empty():
		var info: Array = wind_field.river_info(cam.global_position / FT)
		_inside = move_toward(_inside, float(info[5] > 0.0), minf(delta, 0.05) * 2.0)
		for m in _materials:
			m.set_shader_parameter("inside", _inside)
	var eye := cam.global_position / FT
	_frame_no += 1
	var on: bool = wind_field.enabled and wind_field.air_rivers and wind_field.river_strength > 0.0
	# --- Move them with the river's air (so they part round spires and
	# curl through the swirls behind them), leaving a short trail.
	for i in range(_streaks.size() - 1, -1, -1):
		var st: Dictionary = _streaks[i]
		st.age += delta
		if st.fade < 0.0:
			var pos: Vector3 = st.pos
			# (The air's flow is looked up every other frame, half the
			# streaks each frame, to keep them cheap.)
			var flow: Vector3 = st.get("flow", Vector3.ZERO)
			if (_frame_no + i) % 2 == 0 or flow == Vector3.ZERO:
				flow = wind_field.river_flow_at(pos)
				st.flow = flow
			var speed := flow.length()
			st.k = clampf(speed / (bright_from_mph * MPH), 0.15, 1.0)
			pos += flow * flow_speedup * delta
			st.pos = pos
			var trail: PackedVector3Array = st.trail
			if pos.distance_to(trail[trail.size() - 1]) > streak_ft / TRAIL_POINTS:
				trail.append(pos)
				if trail.size() > TRAIL_POINTS + 1:
					trail.remove_at(0)
				st.trail = trail
			if not on or speed < 1.0 or st.age > life_seconds or pos.distance_to(eye) > view_ft * 1.2:
				st.fade = 0.0
		else:
			st.fade += delta
			if st.fade >= fade_seconds:
				_streaks.remove_at(i)
	# --- New ones, at random spots in the rivers near the camera.
	if on:
		# (Where along each river is nearest the camera: new streaks gather
		# there, thinning out further along, so the river round you is full.)
		# Rivers closer to you get more of them.
		var near := PackedFloat32Array()
		var weight := PackedFloat32Array()
		var weights := 0.0
		for ri in _rivers.size():
			near.append(_nearest_along(ri, eye))
			var gap := _place(_frame(ri, near[ri]), 0.0, 0.0).distance_to(eye)
			var w := 1.0 / (1.0 + pow(gap / 1500.0, 2.0))
			weight.append(w)
			weights += w
		var tries := tries_per_frame
		while _streaks.size() < count and tries > 0:
			tries -= 1
			var pick := _rng.randf() * weights
			var ri := 0
			while ri < _rivers.size() - 1 and pick > weight[ri]:
				pick -= weight[ri]
				ri += 1
			var total: float = _lengths[ri][_lengths[ri].size() - 1]
			var s := clampf(near[ri] + (1.0 if _rng.randf() < 0.5 else -1.0) * pow(_rng.randf(), gather) * view_ft, 0.0, total)
			var u := _rng.randf_range(-fill, fill)
			var v := _rng.randf_range(-fill, fill)
			var f := _frame(ri, s)
			if f.mph < 0.5:
				continue
			if _place(f, u, v).distance_to(eye) > view_ft:
				continue
			var at := _place(f, u, v)
			_streaks.append({"age": 0.0, "fade": -1.0, "pos": at, "trail": PackedVector3Array([at]), "k": _profile(u, v)})
	_draw(eye)


## Reads the rivers from the wind (the land's own and the jets that follow
## the wind), and how far along each point is.
func _read_rivers() -> void:
	_rivers = wind_field.all_rivers()
	_built_version = wind_field.rivers_version
	_lengths.clear()
	for r in _rivers:
		var pts: PackedVector2Array = r.pts
		var run := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			run.append(run[i - 1] + pts[i].distance_to(pts[i - 1]))
		_lengths.append(run)


## Builds the tunnels (and inner core tubes): for each river, rings every
## Ring Spacing Ft along it, each an oval the river's width and height round
## its core, joined into a tube. Each corner carries how far along it is
## (for the sliding bands), and the river's speed and strength there (so
## the bands slide at its speed, and the tube fades in and out with it).
func _build_tunnels() -> void:
	_make_materials()
	for ri in _rivers.size():
		_add_river_tubes(ri)


## The tunnel materials: the rivers' (mint), their cores', the rolls' lift
## lanes' (gold) and the dust devils' (dusty).
func _make_materials() -> void:
	if not _materials.is_empty():
		return
	var mat := ShaderMaterial.new()
	mat.shader = _tunnel_shader()
	mat.set_shader_parameter("tint", colour)
	mat.set_shader_parameter("wall", wall_glow)
	mat.set_shader_parameter("edge", edge_glow)
	mat.set_shader_parameter("sharp", edge_sharpness)
	mat.set_shader_parameter("band_ft", band_spacing_ft)
	mat.set_shader_parameter("swirl", swirl)
	mat.set_shader_parameter("speedup", flow_speedup)
	mat.set_shader_parameter("near_from", near_fade_from_ft * FT)
	mat.set_shader_parameter("near_to", near_fade_to_ft * FT)
	mat.set_shader_parameter("inside_wash", inside_wash)
	mat.set_shader_parameter("inside_bands", inside_bands)
	mat.set_shader_parameter("inside_near_from", inside_near_from_ft * FT)
	mat.set_shader_parameter("inside_near_to", inside_near_to_ft * FT)
	var core_mat: ShaderMaterial = mat.duplicate()
	core_mat.set_shader_parameter("wall", wall_glow * core_glow * 2.0)
	core_mat.set_shader_parameter("edge", edge_glow * core_glow)
	core_mat.set_shader_parameter("tint", colour.lerp(Color.WHITE, 0.35))
	_materials = [mat, core_mat]
	_lane_mat = mat.duplicate()
	# (The lanes' material is dimmed separately: by the rolls' strength, and
	# while you're inside a lane.)
	_lane_mat.set_shader_parameter("tint", lane_colour)
	_lane_mat.set_shader_parameter("band_ft", band_spacing_ft * 3.0)
	_devil_mat = mat.duplicate()
	_devil_mat.set_shader_parameter("tint", devil_colour)
	_devil_mat.set_shader_parameter("band_ft", 60.0)
	_devil_mat.set_shader_parameter("swirl", 1.6)
	_devil_mat.set_shader_parameter("near_from", 20.0 * FT)
	_devil_mat.set_shader_parameter("near_to", 120.0 * FT)


## The tunnel (and core tube) for one river; the ones for jets that follow
## the wind are remembered, to be rebuilt when the wind shifts.
func _add_river_tubes(ri: int) -> void:
	var made: Array = [_tube(ri, 1.0, _materials[0])]
	if core_tube:
		made.append(_tube(ri, core_size, _materials[1]))
	_tunnel_nodes.append_array(made)
	if _rivers[ri].get("follows_wind", false):
		_wind_tunnel_nodes.append_array(made)


## The wind has shifted: the jets that follow it have moved, so their
## tunnels are built again - one a frame (see _build_queued), with the old
## ones kept until the new ones are all up, so nothing stutters or blinks.
func _rebuild_wind_tunnels() -> void:
	_old_wind_nodes.append_array(_wind_tunnel_nodes)
	_wind_tunnel_nodes.clear()
	_queued.clear()
	for ri in _rivers.size():
		if _rivers[ri].get("follows_wind", false):
			_queued.append(ri)


## Builds the next queued jet's tunnel; once they're all built, removes the
## old ones.
func _build_queued() -> void:
	if not _queued.is_empty():
		_add_river_tubes(_queued.pop_front())
		return
	for n in _old_wind_nodes:
		_tunnel_nodes.erase(n)
		n.queue_free()
	_old_wind_nodes.clear()


## One tube along a river, this share of its size.
func _tube(ri: int, size: float, mat: Material) -> MeshInstance3D:
	var total: float = _lengths[ri][_lengths[ri].size() - 1]
	# (Jets that follow the wind are rebuilt whenever it shifts, mid-flight:
	# they're smooth and far from the spires, so they're built from fewer
	# rings, quickly, to avoid a stutter.)
	var moving: bool = _rivers[ri].get("follows_wind", false)
	var spacing := wind_ring_spacing_ft if moving else ring_spacing_ft
	var count_rings := maxi(int(total / spacing), 1) + 1
	var top_mph := 0.1
	for m in _rivers[ri].speed_mph:
		top_mph = maxf(top_mph, m)
	var rings: Array = []
	for k in count_rings:
		var s := minf(k * spacing, total)
		var f := _frame(ri, s)
		var way: Vector2 = f.way
		var mph: float = f.mph
		rings.append({"mid": Vector3(f.p.x, f.core, f.p.y), "side": Vector3(-way.y, 0.0, way.x), "up": Vector3.UP, "hw": float(f.hw) * size, "hh": float(f.hh) * size, "along": s, "mph": mph, "alpha": clampf(mph / top_mph, 0.0, 1.0)})
	var mi := _tube_from(rings, mat, not moving, 16 if moving else ring_sides)
	add_child(mi)
	return mi


## Builds a tube mesh from rings (each: "mid", "side", "up" - its middle and
## the two ways across it, feet - its half sizes "hw" and "hh", how far
## along it is "along" (feet, for the sliding bands), its speed "mph" (how
## fast the bands slide) and "alpha" (how strong it shows there)). With
## clear_spires, its walls wrap round any spire.
func _tube_from(rings: Array, mat: Material, clear_spires: bool, sides: int = -1) -> MeshInstance3D:
	if sides < 3:
		sides = ring_sides
	var spires: Array = wind_field._land_features().get("spires", []) if clear_spires else []
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colours := PackedColorArray()
	var index := PackedInt32Array()
	for rg in rings:
		var mid: Vector3 = rg.mid
		var side: Vector3 = rg.side
		var up: Vector3 = rg.up
		var hw: float = maxf(rg.hw, 0.1)
		var hh: float = maxf(rg.hh, 0.1)
		# (Only the spires and obstacles near this ring can touch it.)
		var near: Array = []
		for sp in spires:
			if Vector2(mid.x, mid.z).distance_to(sp.center) < maxf(hw, hh) + float(sp.radius_ft) * 1.5 + spire_clearance_ft:
				near.append(sp)
		for j in sides + 1:
			var a := TAU * j / sides
			var p := mid + side * cos(a) * hw + up * sin(a) * hh
			if not near.is_empty():
				p = _clear_spires(p, near)
			verts.append(p * FT)
			normals.append((side * cos(a) / hw + up * sin(a) / hh).normalized())
			uvs.append(Vector2(float(j) / sides, rg.along))
			# (r = its speed, for how fast the bands slide; a = how strong it
			# shows here.)
			colours.append(Color(float(rg.mph) / 40.0, 0.0, 0.0, rg.alpha))
	for k in rings.size() - 1:
		for j in sides:
			var a := k * (sides + 1) + j
			var b := a + sides + 1
			index.append_array([a, b, a + 1, a + 1, b, b + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_COLOR] = colours
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## The rolls' rising lanes near you, as long gold tunnels lying along the
## wind (fly along one and it lifts you). Rebuilt when the wind turns, the
## rolls change strength, or you've flown a good way from where they were
## last built.
func _update_lanes(eye: Vector3) -> void:
	# (Lanes still to build are built one a frame; the old ones stay until
	# the new ones are all up.)
	if not _lane_queue.is_empty():
		var job: Dictionary = _lane_queue.pop_front()
		var mi := _lane_tube(job)
		add_child(mi)
		_lane_nodes.append(mi)
		if _lane_queue.is_empty():
			for n in _old_lane_nodes:
				n.queue_free()
			_old_lane_nodes.clear()
		return
	var lanes: Dictionary = wind_field.roll_lanes()
	if lanes.is_empty() or not show_lift_lanes:
		for n in _lane_nodes + _old_lane_nodes:
			n.queue_free()
		_lane_nodes.clear()
		_old_lane_nodes.clear()
		_lanes_key = Vector3.INF
		return
	_make_materials()
	# Between rebuilds, the tunnels are turned smoothly round the lanes'
	# anchor to follow the rolls as they slowly swing with the wind.
	var anchor: Vector2 = lanes.anchor
	var turned: float = angle_difference(_lanes_angle, float(lanes.angle))
	var spin := Transform3D(Basis(Vector3.UP, -turned), Vector3.ZERO)
	var pivot := Vector3(anchor.x, 0.0, anchor.y) * FT
	var swing := Transform3D(Basis(), pivot) * spin * Transform3D(Basis(), -pivot)
	for n in _lane_nodes:
		n.transform = swing
	# (How strong they are is shown by fading them - see below - not by
	# rebuilding them.)
	_lane_mat.set_shader_parameter("dim", float(lanes.strength))
	_lane_mat.set_shader_parameter("inside", _inside_lane(eye, lanes))
	var key := Vector3.ZERO
	var moved := Vector2(eye.x, eye.z).distance_to(_lanes_center) > lane_reach_ft * 0.3
	if key == _lanes_key and not moved and absf(turned) < deg_to_rad(4.0):
		return
	_make_materials()
	_lanes_key = key
	_lanes_center = Vector2(eye.x, eye.z)
	_lanes_angle = float(lanes.angle)
	_old_lane_nodes.append_array(_lane_nodes)
	_lane_nodes.clear()
	var gap: float = lanes.spacing
	var way: Vector2 = lanes.way
	var here := Vector2(eye.x, eye.z) - anchor
	var y_eye := here.dot(lanes.across)
	var nearest := roundi((y_eye - float(lanes.first)) / gap)
	# Nearest lanes first.
	for k in lanes_each_side * 2 + 1:
		var n := nearest + int((k + 1) / 2.0) * (1 if k % 2 == 1 else -1)
		_lane_queue.append({"lanes": lanes, "y": float(lanes.first) + n * gap, "along": here.dot(way)})


## How far inside a lift lane's tunnel a point is (0 = outside, 1 = in it),
## changing smoothly as you enter and leave (see the Inside settings).
func _inside_lane(eye: Vector3, lanes: Dictionary) -> float:
	var gap: float = lanes.spacing
	var depth: float = lanes.depth
	var rel := Vector2(eye.x, eye.z) - (lanes.anchor as Vector2)
	var y := rel.dot(lanes.across) - float(lanes.first)
	var off := y - roundf(y / gap) * gap
	var ground: float = wind_field._ground_near(eye.x, eye.z)
	var up := (eye.y - ground - depth * 0.5) / (depth * 0.3)
	var across := off / (gap * 0.12)
	var d := sqrt(across * across + up * up)
	var target := 1.0 - smoothstep(0.85, 1.15, d)
	_inside_lane_k = move_toward(_inside_lane_k, target, 0.05)
	return _inside_lane_k


## One lift lane's tunnel (see _update_lanes).
func _lane_tube(job: Dictionary) -> MeshInstance3D:
	var lanes: Dictionary = job.lanes
	var way: Vector2 = lanes.way
	var across: Vector2 = lanes.across
	var gap: float = lanes.spacing
	var depth: float = lanes.depth
	var y: float = job.y
	var a_eye: float = job.along
	var anchor: Vector2 = lanes.anchor
	var rings: Array = []
	# (Rings at fixed places along the lane - whole multiples of 250 ft from
	# the anchor - so a rebuilt tunnel has the same shape where it overlaps
	# the old one, and nothing jumps.)
	var from := snappedf(a_eye - lane_reach_ft, 250.0)
	var steps := int(lane_reach_ft * 2.0 / 250.0)
	for k in steps + 1:
		var along := from + k * 250.0
		var a := along - a_eye
		var p := anchor + across * y + way * along
		var ground: float = wind_field._ground_near(p.x, p.y)
		var wet: bool = wind_field._over_water(p.x, p.y) or ground > wind_field.roll_ground_limit()
		var ends := 1.0 - smoothstep(0.6, 1.0, absf(a) / lane_reach_ft)
		rings.append({"mid": Vector3(p.x, ground + depth * 0.5, p.y), "side": Vector3(across.x, 0.0, across.y), "up": Vector3.UP, "hw": gap * 0.12, "hh": depth * 0.3, "along": along, "mph": 5.0, "alpha": 0.0 if wet else ends})
	return _tube_from(rings, _lane_mat, false, 16)


## The dust devils near you, as spinning, rising columns of dusty light -
## each built when it appears, moved as it drifts, faded with its strength,
## and removed when it dies away.
func _update_devils(eye: Vector3) -> void:
	var near: Array = wind_field.dust_devils_near(eye, devil_view_ft) if show_dust_devils else []
	var seen := {}
	for d in near:
		var id: int = d.id
		seen[id] = true
		var node: MeshInstance3D = _devil_nodes.get(id)
		if node == null:
			_make_materials()
			node = _devil_tube()
			node.material_override = _devil_mat.duplicate()
			add_child(node)
			_devil_nodes[id] = node
		var c: Vector2 = d.center
		node.position = Vector3(c.x, d.ground_ft, c.y) * FT
		(node.material_override as ShaderMaterial).set_shader_parameter("dim", float(d.power))
	for id in _devil_nodes.keys():
		if not seen.has(id):
			_devil_nodes[id].queue_free()
			_devil_nodes.erase(id)


## One dust devil's column (around its own foot), as tall and wide as the
## wind's dust devils, widening as it rises, fading out at the top.
func _devil_tube() -> MeshInstance3D:
	var H: float = wind_field.devil_height_ft
	var w: float = wind_field.devil_width_ft
	var rings: Array = []
	var h := 0.0
	while h <= H:
		var r := w * 0.5 * (1.0 + h / H)
		var a := smoothstep(0.0, 60.0, h) * (1.0 - smoothstep(H * 0.55, H, h))
		rings.append({"mid": Vector3(0.0, h, 0.0), "side": Vector3.RIGHT, "up": Vector3.FORWARD, "hw": r, "hh": r, "along": h, "mph": wind_field.devil_lift_fps / MPH, "alpha": a})
		h += 50.0
	return _tube_from(rings, null, false, 16)


## Moves a point of a tunnel's wall (feet) out of the way of any spire it
## would pass through, so the tunnel wraps round the rock (and parts round
## it) instead of going through it. Points already clear of a spire by Spire
## Clearance Ft are hardly moved; the change is smooth.
func _clear_spires(p: Vector3, spires: Array) -> Vector3:
	for sp in spires:
		if p.y > float(sp.top_ft) + float(sp.radius_ft) * 0.5 or p.y < float(sp.get("bottom_ft", -INF)) - float(sp.radius_ft) * 0.5:
			continue
		var c: Vector2 = sp.center
		var clear: float = float(sp.radius_ft) + spire_clearance_ft
		var rel := Vector2(p.x, p.z) - c
		var d := rel.length()
		var t := clear * 1.4 - d
		if t <= 0.0:
			continue
		var dir := rel / d if d > 0.01 else Vector2.RIGHT
		var nd := d + t * t / (clear * 1.6)
		var q := c + dir * nd
		p = Vector3(q.x, p.y, q.y)
	return p


## The tunnels' shader: light added to the scene, faint face-on and bright at
## the outline (side-on), with bands and spiralling swirls sliding along at
## the river's speed. (The sliding is done in two overlapping halves that
## take turns restarting, each fading out as it restarts, so the bands keep
## moving smoothly however the speed changes along the river.)
func _tunnel_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
uniform vec4 tint : source_color = vec4(0.4, 1.0, 0.75, 1.0);
uniform float wall = 0.035;
uniform float edge = 0.55;
uniform float sharp = 3.0;
uniform float band_ft = 160.0;
uniform float swirl = 0.6;
uniform float speedup = 2.0;
uniform float dim = 1.0;
uniform float near_from = 25.0;
uniform float near_to = 120.0;
uniform float inside = 0.0;
uniform float inside_wash = 0.12;
uniform float inside_bands = 2.5;
uniform float inside_near_from = 12.0;
uniform float inside_near_to = 60.0;

float pattern(float along, float around) {
	float bands = smoothstep(0.55, 1.0, 0.5 + 0.5 * sin(along / band_ft * 6.2832));
	float spiral = smoothstep(0.7, 1.0, 0.5 + 0.5 * sin((along / (band_ft * 1.7) + around * 3.0) * 6.2832));
	return 0.6 * bands + swirl * spiral;
}

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float outline = pow(1.0 - facing, sharp);
	float speed = COLOR.r * 40.0 * 1.46667 * speedup;
	float period = 3.0;
	float p0 = fract(TIME / period);
	float p1 = fract(TIME / period + 0.5);
	float f0 = pattern(UV.y - speed * p0 * period, UV.x);
	float f1 = pattern(UV.y - speed * p1 * period, UV.x);
	float w0 = 1.0 - abs(2.0 * p0 - 1.0);
	float flow = f0 * w0 + f1 * (1.0 - w0);
	ALBEDO = tint.rgb;
	// (Walls close by fade away, so from inside you see the tunnel ahead
	// without it washing over the whole view.)
	// From inside (see the Inside settings) the even glow is turned down, the
	// bands up, and walls show much closer.
	float near = smoothstep(mix(near_from, inside_near_from, inside), mix(near_to, inside_near_to, inside), length(VERTEX));
	float glow = wall + edge * outline;
	ALPHA = COLOR.a * glow * (mix(0.45, 0.45 * inside_wash, inside) + flow * mix(1.0, inside_bands, inside)) * near * dim;
}
"""
	return sh


## How far along a river (feet) its middle line comes nearest a point.
func _nearest_along(ri: int, eye: Vector3) -> float:
	var pts: PackedVector2Array = _rivers[ri].pts
	var run: PackedFloat32Array = _lengths[ri]
	var p := Vector2(eye.x, eye.z)
	var best := INF
	var best_s := 0.0
	for i in pts.size() - 1:
		var ab := pts[i + 1] - pts[i]
		var t := clampf((p - pts[i]).dot(ab) / maxf(ab.length_squared(), 0.001), 0.0, 1.0)
		var d := p.distance_to(pts[i] + ab * t)
		if d < best:
			best = d
			best_s = run[i] + (run[i + 1] - run[i]) * t
	return best_s


## A river's shape at a distance along it (feet): its middle point, which way
## it runs (flat), the height of its core, its half width and half height,
## and its core speed (mph).
func _frame(ri: int, s: float) -> Dictionary:
	var r: Dictionary = _rivers[ri]
	var pts: PackedVector2Array = r.pts
	var run: PackedFloat32Array = _lengths[ri]
	var i := 0
	while i < pts.size() - 2 and run[i + 1] < s:
		i += 1
	var seg := maxf(run[i + 1] - run[i], 0.001)
	var t := clampf((s - run[i]) / seg, 0.0, 1.0)
	var way := (pts[i + 1] - pts[i]) / seg
	return {
		"p": pts[i].lerp(pts[i + 1], t),
		"way": way,
		"core": lerpf(r.core_ft[i], r.core_ft[i + 1], t),
		"hw": lerpf(r.half_width_ft[i], r.half_width_ft[i + 1], t),
		"hh": lerpf(r.half_height_ft[i], r.half_height_ft[i + 1], t),
		"mph": lerpf(r.speed_mph[i], r.speed_mph[i + 1], t),
	}


## Where a streak is (feet), from its river's shape there and its place
## across (u) and up (v) in it. (Across matches wind_field.gd's: + = right of
## the way it flows.)
func _place(f: Dictionary, u: float, v: float) -> Vector3:
	var way: Vector2 = f.way
	var side := Vector2(-way.y, way.x)
	var p: Vector2 = f.p + side * u * float(f.hw)
	return Vector3(p.x, float(f.core) + v * float(f.hh), p.y)


## How strong the river is at a place across and up in it (0..1): the same
## flat core easing to nothing at the edges as the wind uses.
func _profile(u: float, v: float) -> float:
	return (1.0 - smoothstep(0.5, 1.0, absf(u))) * (1.0 - smoothstep(0.5, 1.0, absf(v)))


## Builds this frame's mesh: each streak a short strip bending along its
## river, facing the camera, brightest at its head and in the river's core.
func _draw(eye: Vector3) -> void:
	_mesh.clear_surfaces()
	if _streaks.is_empty():
		return
	var begun := false
	for st in _streaks:
		var life: float = clampf(st.age / fade_seconds, 0.0, 1.0)
		if st.fade >= 0.0:
			life *= 1.0 - st.fade / fade_seconds
		var k: float = st.k
		var bright := brightness * life * lerpf(0.15, 1.0, k)
		if bright < 0.01:
			continue
		# Its trail: the last few places it's been, then where it is now,
		# cut to Streak Ft long (so it curls where the air swirls).
		var head: Vector3 = st.pos
		var trail: PackedVector3Array = st.trail
		var pts: Array[Vector3] = [head]
		var left := streak_ft
		for j in range(trail.size() - 1, -1, -1):
			var q: Vector3 = trail[j]
			var d := q.distance_to(pts[0])
			if d < 0.5:
				continue
			if d >= left:
				pts.push_front(pts[0].lerp(q, left / d))
				break
			pts.push_front(q)
			left -= d
		if pts.size() < 2:
			continue
		if not begun:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			begun = true
		var n := pts.size()
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_c := Color()
		for j in n:
			var p := pts[j]
			var along := float(j) / float(n - 1)
			var tangent := pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]
			if tangent.length() < 0.001:
				tangent = Vector3.FORWARD
			var side := tangent.cross(eye - p)
			side = side.normalized() if side.length() > 0.0001 else Vector3.RIGHT
			var size := maxf(1.0, p.distance_to(eye) / widen_from_ft)
			var w := width_ft * size * lerpf(0.4, 1.0, k) * lerpf(0.3, 1.0, along) * 0.5
			var l := (p - side * w) * FT
			var rr := (p + side * w) * FT
			var c := colour
			c.a = bright * pow(along, 1.3)
			if j > 0:
				_vert(prev_l, prev_c, 0.0)
				_vert(prev_r, prev_c, 1.0)
				_vert(rr, c, 1.0)
				_vert(prev_l, prev_c, 0.0)
				_vert(rr, c, 1.0)
				_vert(l, c, 0.0)
			prev_l = l
			prev_r = rr
			prev_c = c
	if begun:
		_mesh.surface_end()


func _vert(p: Vector3, c: Color, u: float) -> void:
	_mesh.surface_set_color(c)
	_mesh.surface_set_uv(Vector2(u, 0.0))
	_mesh.surface_add_vertex(p)


## The streaks' shader: light added to the scene (so they glow), soft at the
## edges, a lighter middle line.
func _light_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float soft = 1.0 - smoothstep(0.0, 1.0, across);
	float core = 1.0 - smoothstep(0.0, 0.25, across);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), core * 0.25);
	ALPHA = COLOR.a * soft * soft;
}
"""
	return sh
