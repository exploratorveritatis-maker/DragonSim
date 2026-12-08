extends Node3D
## Air Dust
## ---------------------------------------------------------------------------
## Coloured dust that lives only in the air worth aiming for or steering
## around, and always hangs there, blowing with the real wind:
##
##   GREEN = good air: faster than the wind around it (a jet: the squeeze
##           between rocks, the push past a spire's side), or rising (lift
##           up a slope, a thermal, the upwash in front of a rock).
##   RED   = bad air: slower than the wind around it, or blowing back
##           against it (the wake behind a spire, a calm pocket), sinking
##           (behind a ridge or cliff), or rough and tumbling.
##
## Plain wind and the air rivers themselves aren't dusted (the rivers have
## their own flowing light - air_rivers.gd), so the open sky stays clear and
## the dust marks only the spots that are different. Watch which way the
## dust drifts to see which way that air will push you: a green jet blowing
## against your way is still a jet, just not one to fly into.
##
## The dust takes the zones' true shapes on its own - the tapering wedge of
## calm behind a spire, the ragged band of lift along a cliff's rim - because
## each speck is carried by the real wind, and fades away the moment it
## drifts out of its zone (a new one appears back inside a zone).
##
## HOW IT WORKS (for anyone changing it):
##   - The air is checked in little boxes (Cell Ft on a side), each once,
##     then remembered: how it moves there, and whether it's good, bad or
##     neither (see _sample). Boxes are checked as specks need them, plus a
##     few random ones around the camera each frame to find new zones
##     (Explore Per Frame), all within a time limit (Budget Ms).
##   - Each speck flies straight across one box at a time. The graphics card
##     moves it (it's told where the speck started, how fast it's going and
##     when), so the game only touches a speck when it crosses into the next
##     box - about twice a second each, not every frame.
##   - Only zones within Reach Ft of the camera get dust, so the cost stays
##     the same however big the map is. All the specks are drawn in one go
##     (a MultiMesh).
##
## Set wind_field and terrain (the scene does).
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

@export_group("What counts")
## Air at least this much faster than the wind around it (mph, along the
## way that wind blows) is good: a jet. Lower = more jets marked.
@export_range(1.0, 30.0, 0.5) var faster_from_mph: float = 5.0
## Air rising at least this fast (feet per second) is good: lift.
@export_range(1.0, 30.0, 0.5) var rising_from_fps: float = 5.0
## Air at least this much slower than the wind around it (mph, along the
## way that wind blows; blowing backward counts as slower still) is bad.
@export_range(1.0, 40.0, 0.5) var slower_from_mph: float = 6.0
## Air sinking at least this fast (feet per second) is bad.
@export_range(1.0, 30.0, 0.5) var sinking_from_fps: float = 5.0
## Air at least this rough (the wind's own roughness: 0 = smooth, 1 = very
## rough - behind ridges, where canyons meet, beside waterfalls) is bad.
## Set to 1.5 to never count roughness.
@export_range(0.1, 1.5, 0.05) var rough_from: float = 0.6
## How far past the "from" amounts the dust is at its brightest (the same
## share for all of them: 3 = brightest at three times the amount).
@export_range(1.5, 6.0, 0.25) var brightest_at: float = 3.0

@export_group("Dust")
## How many specks at most (all zones together). More = thicker swarms,
## at a small cost each.
@export_range(100, 8000, 50) var speck_count: int = 2500
## How big each speck is up close (feet). Specks far away are drawn bigger
## (Far Growth), so distant zones still show as a haze of colour.
@export_range(0.1, 6.0, 0.05) var speck_size_ft: float = 1.5
## How much bigger specks get with distance: extra feet of size for every
## 100 feet away.
@export_range(0.0, 5.0, 0.05) var far_growth: float = 1.0
## How solid each speck is at its brightest (0 = invisible). They overlap
## in thick swarms, so keep this fairly low.
@export_range(0.0, 1.0, 0.01) var opacity: float = 0.6
## The colours.
@export var good_colour := Color(0.25, 1.0, 0.35)
@export var bad_colour := Color(1.0, 0.2, 0.15)
## How long a speck lives at most (seconds) before it fades and a new one
## appears somewhere else (keeps every zone stirred, not just one).
@export_range(1.0, 30.0, 0.5) var speck_life_s: float = 6.0
## How long specks take to fade in and out (seconds).
@export_range(0.05, 2.0, 0.05) var fade_s: float = 0.4

@export_group("Reach and detail")
## How far from the camera zones get dust (feet).
@export_range(300.0, 5000.0, 50.0) var reach_ft: float = 1500.0
## Zones are looked for from the ground up to this high above it (feet).
@export_range(100.0, 3000.0, 50.0) var top_ft: float = 700.0
## The size of the boxes the air is checked in (feet). Smaller = sharper
## zone shapes, but more boxes to check (eight times as many at half the
## size).
@export_range(8.0, 100.0, 1.0) var cell_ft: float = 24.0
## How much time each frame may spend checking the air (milliseconds). On
## a phone that stutters, lower it (zones are then found more slowly).
@export_range(0.2, 8.0, 0.1) var budget_ms: float = 1.5
## Random boxes checked each frame to find new zones (within the budget).
@export_range(0, 200, 1) var explore_per_frame: int = 30
## A checked box is checked again after this long (seconds) when a speck
## goes through it, since the wind slowly wanders.
@export_range(2.0, 120.0, 1.0) var recheck_s: float = 20.0

## The wind (wind_field.gd) and the land (world_terrain.gd). Set by the scene.
var wind_field = null
var terrain = null

## The last frame's work, for the HUD or a test: specks showing, zone boxes
## known, boxes checked this frame, and the time spent (milliseconds).
var shown := 0
var zone_boxes := 0
var checked_now := 0
var spent_ms := 0.0

var _mm := MultiMesh.new()
var _mat := ShaderMaterial.new()
var _now := 0.0
var _rng := RandomNumberGenerator.new()
# Every box checked: key -> [kind (1 good, -1 bad, 0 neither), strength
# (0..1), velocity (feet per second), when checked].
var _boxes := {}
# The zone boxes (kind not 0), for new specks to appear in.
var _zones: Array[Vector3i] = []
# Each speck: where it started this box (feet), its velocity (feet per
# second), when it started it, its kind, when it was born and when it dies
# (fades out by).
var _pos: PackedVector3Array = []
var _vel: PackedVector3Array = []
var _t0: PackedFloat32Array = []
var _kind: PackedInt32Array = []
var _born: PackedFloat32Array = []
var _dies: PackedFloat32Array = []
var _strength: PackedFloat32Array = []
# When each speck next needs looking at, sorted into time slots (a slot =
# SLOT_S seconds): slot number -> the specks due then.
const SLOT_S := 0.05
var _due := {}
var _slot_done := -1


func _ready() -> void:
	_rng.seed = 12345
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	_mat.shader = _dust_shader()
	quad.material = _mat
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = quad
	_mm.instance_count = speck_count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (The shader places the specks itself; never skip them as "off screen".)
	mmi.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(mmi)
	_pos.resize(speck_count)
	_vel.resize(speck_count)
	_t0.resize(speck_count)
	_kind.resize(speck_count)
	_born.resize(speck_count)
	_dies.resize(speck_count)
	_strength.resize(speck_count)
	# Every speck starts hidden, waiting for zones to be found; they're
	# spread over the first second so they don't all come due together.
	for i in speck_count:
		_hide(i)
		_schedule(i, _rng.randf())


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null or terrain == null:
		return
	var t_start := Time.get_ticks_usec()
	_now += delta
	_mat.set_shader_parameter("now", _now)
	_mat.set_shader_parameter("size_m", speck_size_ft * FT)
	_mat.set_shader_parameter("growth", far_growth / 100.0)
	_mat.set_shader_parameter("fade_s", fade_s)
	_mat.set_shader_parameter("reach_m", reach_ft * FT)
	var eye := cam.global_position / FT
	var deadline := t_start + int(budget_ms * 1000.0)
	checked_now = 0
	# The specks that are due: each has crossed into its next box (or died).
	var slot := int(_now / SLOT_S)
	for s in range(maxi(_slot_done + 1, slot - 40), slot + 1):
		if not _due.has(s):
			continue
		var list: Array = _due[s]
		_due.erase(s)
		for i in list:
			_update(i, eye, deadline)
	_slot_done = slot
	# Look for new zones round the camera with whatever time is left.
	for n in explore_per_frame:
		if Time.get_ticks_usec() > deadline:
			break
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * reach_ft
		var x := eye.x + cos(a) * r
		var z := eye.z + sin(a) * r
		var ground: float = terrain.height_ft_at(Vector3(x, 100000.0, z))
		var y := ground + _rng.randf() * top_ft
		_box(_key(Vector3(x, y, z)), true)
	zone_boxes = _zones.size()
	spent_ms = float(Time.get_ticks_usec() - t_start) / 1000.0


## A speck that's due: carry it into its next box, or let it fade and start
## a new one inside a zone.
func _update(i: int, eye: Vector3, deadline: int) -> void:
	# Faded out: start again somewhere in a zone.
	if _kind[i] == 0 or _now >= _dies[i]:
		_respawn(i, eye, deadline)
		return
	var p := _pos[i] + _vel[i] * (_now - _t0[i])
	var box: Array = _box(_key(p), Time.get_ticks_usec() < deadline)
	var gone := box.is_empty() or int(box[0]) != _kind[i] or p.distance_to(eye) > reach_ft
	if box.is_empty() and Time.get_ticks_usec() >= deadline:
		# (Out of time this frame to check its new box: look again next
		# frame, carrying on as it was.)
		_schedule(i, SLOT_S)
		return
	if gone:
		# Out of its zone: fade out, drifting on as it was.
		_dies[i] = minf(_dies[i], _now + fade_s)
		_put(i)
		_schedule(i, fade_s)
		return
	# Still in its zone: on with this box's air.
	_pos[i] = p
	_vel[i] = box[2]
	_t0[i] = _now
	_strength[i] = box[1]
	_put(i)
	_schedule(i, _time_to_leave(p, box[2]))


## Starts speck i again inside a random zone box near the camera (or hides
## it for a moment if none are known yet).
func _respawn(i: int, eye: Vector3, deadline: int) -> void:
	for tries in 6:
		if _zones.is_empty():
			break
		var j := _rng.randi() % _zones.size()
		var k: Vector3i = _zones[j]
		var c := (Vector3(k) + Vector3(0.5, 0.5, 0.5)) * cell_ft
		if c.distance_to(eye) > reach_ft:
			# (Too far now: forget it as a place for specks.)
			_zones[j] = _zones[_zones.size() - 1]
			_zones.pop_back()
			continue
		var box: Array = _box(k, Time.get_ticks_usec() < deadline)
		if box.is_empty() or int(box[0]) == 0:
			continue
		var p := (Vector3(k) + Vector3(_rng.randf(), _rng.randf(), _rng.randf())) * cell_ft
		_pos[i] = p
		_vel[i] = box[2]
		_t0[i] = _now
		_kind[i] = int(box[0])
		_strength[i] = box[1]
		_born[i] = _now
		_dies[i] = _now + speck_life_s * (0.6 + 0.4 * _rng.randf())
		_put(i)
		_schedule(i, _time_to_leave(p, box[2]))
		return
	_hide(i)
	_schedule(i, 0.3 + _rng.randf() * 0.4)


## The box a point is in.
func _key(p: Vector3) -> Vector3i:
	return Vector3i(floori(p.x / cell_ft), floori(p.y / cell_ft), floori(p.z / cell_ft))


## What's known about a box: [kind, strength, velocity, when checked]. Checks
## it (or checks it again, if it's old) when allowed; returns [] when it
## hasn't been checked and checking isn't allowed now.
func _box(k: Vector3i, may_check: bool) -> Array:
	var b: Array = _boxes.get(k, [])
	if not b.is_empty() and (_now - float(b[3]) < recheck_s or not may_check):
		return b
	if not may_check:
		return b
	var was := 0 if b.is_empty() else int(b[0])
	b = _sample((Vector3(k) + Vector3(0.5, 0.5, 0.5)) * cell_ft)
	checked_now += 1
	_boxes[k] = b
	if int(b[0]) != 0 and was == 0:
		_zones.append(k)
	# (Keep memory steady: past a limit, forget every box out of reach.)
	if _boxes.size() > 400000:
		_forget_far()
	return b


## Checks the air at a point: [kind (1 good, -1 bad, 0 neither), strength
## 0..1, velocity (feet per second), when, why (0 faster, 1 rising, 2 slower,
## 3 sinking, 4 rough; -1 none)].
##
## "The wind around it" is the plain wind there (slowed near the ground) plus
## any air river it's in - what the air would do with no rocks, slopes or
## cliffs shaping it. Good and bad are how far the real air differs from
## that; where several apply (air slowing as it rises in front of a rock,
## say), the strongest one decides.
func _sample(p: Vector3) -> Array:
	var ground: float = terrain.height_ft_at(p)
	if p.y < ground + 2.0 or _in_rock(p):
		return [0, 0.0, Vector3.ZERO, _now, -1]
	var a: Vector4 = wind_field.steady_at(p, ground)
	var air := Vector3(a.x, a.y, a.z)
	var rough: float = wind_field.last_rough
	var plain: Vector3 = wind_field._main_full() * wind_field._height_factor(p.y - ground)
	var river: Vector3 = wind_field.river_info(p, ground)[0]
	var usual := Vector2(plain.x + river.x, plain.z + river.z)
	var along := Vector2(a.x, a.z).length()
	var usual_speed := usual.length()
	if usual_speed > 0.5:
		along = Vector2(a.x, a.z).dot(usual / usual_speed)
	# (Each reason's amount: 1 = just at its "from" setting.)
	var amounts := [
		(along - usual_speed) / (faster_from_mph * MPH),   # 0 faster
		a.y / rising_from_fps,                              # 1 rising
		(usual_speed - along) / (slower_from_mph * MPH),   # 2 slower
		-a.y / sinking_from_fps,                            # 3 sinking
		rough / rough_from,                                 # 4 rough
	]
	var kind := 0
	var amount := 0.0
	var reason := -1
	for r in 5:
		if amounts[r] >= 1.0 and amounts[r] > amount:
			amount = amounts[r]
			reason = r
			kind = 1 if r < 2 else -1
	# (Dimmest, 0.35, at the "from" amount; brightest, 1, at Brightest At
	# times it.)
	var strength := 0.35 + 0.65 * clampf((amount - 1.0) / maxf(brightest_at - 1.0, 0.01), 0.0, 1.0) if kind != 0 else 0.0
	return [kind, strength, air, _now, reason]


## Inside a floating island or an arch leg (the rock the ground height
## doesn't know about)?
func _in_rock(p: Vector3) -> bool:
	for sp in wind_field._posts_near(Vector2(p.x, p.z)):
		if not sp.has("bottom_ft"):
			continue
		if p.y > float(sp.bottom_ft) and p.y < float(sp.top_ft) and Vector2(p.x, p.z).distance_to(sp.center) < float(sp.radius_ft) * 0.9:
			return true
	return false


## How long (seconds) until a speck at p moving at v crosses out of its box
## (at least one slot, at most a second, so it's looked at now and then).
func _time_to_leave(p: Vector3, v: Vector3) -> float:
	var k := _key(p)
	var lo := Vector3(k) * cell_ft
	var t := 1.0
	for ax in 3:
		if absf(v[ax]) > 0.01:
			var edge := lo[ax] + (cell_ft if v[ax] > 0.0 else 0.0)
			t = minf(t, (edge - p[ax]) / v[ax])
	return clampf(t + 0.01, SLOT_S, 1.0)


## Puts speck i in the slot it's due in, this many seconds from now.
func _schedule(i: int, after_s: float) -> void:
	var s := int((_now + after_s) / SLOT_S)
	s = maxi(s, _slot_done + 1)
	if not _due.has(s):
		_due[s] = []
	_due[s].append(i)


## Tells the graphics card about speck i: where it started this box (in the
## transform's position), its velocity and start time (custom data), its
## colour and strength, and its size, birth and death times (packed into the
## transform's first column - the shader unpacks them).
func _put(i: int) -> void:
	var col := good_colour if _kind[i] > 0 else bad_colour
	col.a = opacity * _strength[i]
	var packed := Basis(Vector3(1.0, _born[i], _dies[i]), Vector3.UP, Vector3.BACK)
	_mm.set_instance_transform(i, Transform3D(packed, _pos[i] * FT))
	var v := _vel[i] * FT
	_mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, _t0[i]))
	_mm.set_instance_color(i, col)


## Hides speck i (no zone to put it in yet).
func _hide(i: int) -> void:
	_kind[i] = 0
	_dies[i] = -1.0
	_mm.set_instance_transform(i, Transform3D(Basis(Vector3(0.0, -10.0, -10.0), Vector3.UP, Vector3.BACK), Vector3(0.0, -100000.0, 0.0)))
	_mm.set_instance_color(i, Color(0, 0, 0, 0))


## Forgets every checked box out of reach of the camera.
func _forget_far() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var eye := cam.global_position / FT
	var keep := {}
	for k in _boxes:
		if ((Vector3(k) + Vector3(0.5, 0.5, 0.5)) * cell_ft).distance_to(eye) < reach_ft * 1.2:
			keep[k] = _boxes[k]
	_boxes = keep


## The specks' shader: each speck is a soft round dot facing the camera,
## moved along its velocity by the graphics card, bigger further away, fading
## in when born, out when it dies, and out at the edge of Reach Ft.
func _dust_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
uniform float now = 0.0;
uniform float size_m = 0.25;
uniform float growth = 0.006;
uniform float fade_s = 0.4;
uniform float reach_m = 450.0;
varying vec2 uv;
varying float fade;
void vertex() {
	// (Unpacked: the transform's position = where it started this box; its
	// first column = 1, born, dies; custom = velocity xyz, start time.)
	vec3 start = MODEL_MATRIX[3].xyz;
	float born = MODEL_MATRIX[0].y;
	float dies = MODEL_MATRIX[0].z;
	vec3 center = start + INSTANCE_CUSTOM.xyz * (now - INSTANCE_CUSTOM.w);
	float dist = length(INV_VIEW_MATRIX[3].xyz - center);
	float size = size_m * (1.0 + dist * growth);
	fade = smoothstep(born, born + fade_s, now) * (1.0 - smoothstep(dies - fade_s, dies, now));
	fade *= 1.0 - smoothstep(reach_m * 0.85, reach_m, dist);
	uv = VERTEX.xy * 2.0;
	vec3 view_center = (VIEW_MATRIX * vec4(center, 1.0)).xyz;
	VERTEX = view_center + vec3(VERTEX.xy * size, 0.0);
}
void fragment() {
	float d = length(uv);
	float a = 1.0 - smoothstep(0.3, 1.0, d);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * a * fade;
}
"""
	return sh
