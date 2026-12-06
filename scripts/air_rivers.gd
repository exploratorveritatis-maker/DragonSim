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
## Set wind_field (the scene does). The streaks are rebuilt each frame as one
## mesh.
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

@export_group("How many and where")
## How many streaks at once (shared among the rivers in view).
@export_range(0, 1000, 5) var count: int = 160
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

@export_group("Movement")
## How much faster than the river itself the streaks flow (1 = its true
## speed). A little faster reads better from far away.
@export_range(0.5, 6.0, 0.1) var flow_speedup: float = 2.0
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
	if _rivers.is_empty():
		_read_rivers()
		if _rivers.is_empty():
			return
	var eye := cam.global_position / FT
	var on: bool = wind_field.enabled and wind_field.air_rivers and wind_field.river_strength > 0.0
	# --- Move them along their rivers.
	for i in range(_streaks.size() - 1, -1, -1):
		var st: Dictionary = _streaks[i]
		st.age += delta
		var r: Dictionary = _rivers[st.r]
		var total: float = _lengths[st.r][_lengths[st.r].size() - 1]
		if st.fade < 0.0:
			var f := _frame(st.r, st.s)
			st.s += f.mph * MPH * wind_field.river_strength * _profile(st.u, st.v) * flow_speedup * delta
			var pos := _place(f, st.u, st.v)
			# (Kept for drawing: where it is and which way the river runs.)
			st.pos = pos
			st.way = Vector3(f.way.x, 0.0, f.way.y)
			if not on or st.s >= total or st.age > life_seconds or pos.distance_to(eye) > view_ft * 1.2 or f.mph < 0.5:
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
			_streaks.append({"r": ri, "s": s, "u": u, "v": v, "age": 0.0, "fade": -1.0, "pos": _place(f, u, v), "way": Vector3(f.way.x, 0.0, f.way.y)})
	_draw(eye)


## Reads the rivers from the wind's land features (once), and how far along
## each point is.
func _read_rivers() -> void:
	_rivers = wind_field._land_features().get("rivers", [])
	_lengths.clear()
	for r in _rivers:
		var pts: PackedVector2Array = r.pts
		var run := PackedFloat32Array([0.0])
		for i in range(1, pts.size()):
			run.append(run[i - 1] + pts[i].distance_to(pts[i - 1]))
		_lengths.append(run)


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
		var k := _profile(st.u, st.v)
		var bright := brightness * life * lerpf(0.15, 1.0, k)
		if bright < 0.01:
			continue
		if not begun:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			begun = true
		# Three points: tail, middle, head (straight back along the river's
		# way: a streak is short enough that the river's bend doesn't show).
		var head: Vector3 = st.pos
		var way: Vector3 = st.way
		var pts: Array[Vector3] = [head - way * streak_ft, head - way * streak_ft * 0.5, head]
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_c := Color()
		for j in 3:
			var p := pts[j]
			var along := j / 2.0
			var tangent := pts[mini(j + 1, 2)] - pts[maxi(j - 1, 0)]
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
