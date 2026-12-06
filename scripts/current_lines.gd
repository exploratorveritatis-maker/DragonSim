extends Node3D
## Current Lines
## ---------------------------------------------------------------------------
## When the dragon is caught in a current - the air where he is rising or
## sinking at least Catch Fps - a second set of speed lines appears beside
## the white ones, coloured like the current (Rising Colour gold, Sinking
## Colour blue). They rush past him like the white lines, but instead of
## following the path he's flying they bend along the best path through the
## current ahead:
##   - along a cliff's band of ridge lift,
##   - round a thermal's core (it curves where the lift is strongest),
##   - climbing or sinking as the current would carry him.
## The white lines keep showing the path he's holding now. Line the two up
## and he's riding the current.
##
## HOW THE PATH IS FOUND: a few times a second, starting where he is and the
## way he's flying, it steps ahead (Step Ft at a time, Steps times). At each
## step it looks several ways (out to Look Wide Deg each side, Look Ahead Ft
## far), finds the way the current is strongest - rising air for a rising
## current; for sinking air, the way it sinks hardest, so you can see where
## it goes and steer clear - and turns part way toward it, no more than Max
## Turn Deg. Each step it rises or sinks as far as the air
## would carry him in the time he'd take to fly it.
##
## Set flight and wind_field (the scene does). One mesh drawn many times.
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

@export_group("When it shows")
## He's caught in a current when the air where he is rises or sinks at least
## this fast (feet per second).
@export_range(0.5, 30.0, 0.5) var catch_fps: float = 3.0
## The lines are at full brightness in air rising or sinking this fast or
## faster (feet per second); weaker currents show fainter.
@export_range(1.0, 60.0, 0.5) var full_fps: float = 10.0
## How quickly they fade in and out as he enters or leaves a current
## (seconds).
@export_range(0.05, 3.0, 0.05) var fade_seconds: float = 0.5

@export_group("The path")
## How far ahead each step looks (feet).
@export_range(20.0, 400.0, 5.0) var step_ft: float = 90.0
## How many steps ahead (Step Ft x this = how far the path reaches).
@export_range(2, 30, 1) var steps: int = 12
## How sharply the path may turn each step (degrees).
@export_range(0.0, 60.0, 1.0) var max_turn_deg: float = 18.0
## How far to each side it looks for stronger current (degrees). Wide
## enough to spot a thermal's core off to one side; the path still only
## turns Max Turn Deg a step toward it.
@export_range(0.0, 120.0, 5.0) var look_wide_deg: float = 60.0
## How many ways it looks on each side (more = finer, but slower).
@export_range(1, 6, 1) var look_ways: int = 3
## How far down each way it looks (feet).
@export_range(50.0, 2000.0, 10.0) var look_ahead_ft: float = 450.0
## How many places down each way it checks the air.
@export_range(1, 6, 1) var look_samples: int = 3
## How much it prefers going straight when the current is about even
## (feet per second of lift given up per radian of turn). Higher = calmer
## path, but slower to bend toward better air.
@export_range(0.0, 5.0, 0.1) var straight_preference: float = 0.6
## How much of the way toward the best current it turns each step (0..1).
## Lower = smoother path that bends later; 1 = turns straight at it.
@export_range(0.1, 1.0, 0.05) var turn_share: float = 0.5
## How many steps of the path it works out each frame. Each step costs
## about a millisecond on a PC (more on a phone), so 1 keeps the game
## smooth; the path is still redone several times a second.
@export_range(1, 30, 1) var steps_per_frame: int = 1
## How many times a second the path is worked out again (at most; it can't
## go faster than Steps / Steps Per Frame frames).
@export_range(1.0, 30.0, 0.5) var updates_per_second: float = 5.0

@export_group("Looks")
## How many coloured lines.
@export_range(0, 200, 1) var count: int = 36
## How far ahead of him along the path they appear (feet). The bend you
## see is the path within this distance; further ahead they'd be too small
## to see.
@export_range(30.0, 1000.0, 10.0) var ahead_ft: float = 300.0
## How far round the path they're spread: nearest and furthest (feet).
@export_range(1.0, 200.0, 1.0) var near_ft: float = 8.0
@export_range(2.0, 300.0, 1.0) var far_ft: float = 26.0
## Each line's length: the distance he flies in this many seconds.
@export_range(0.01, 1.0, 0.01) var length_seconds: float = 0.25
## How many straight pieces each line is made of, so it can bend.
@export_range(1, 8, 1) var pieces_per_line: int = 4
## How thick (feet).
@export_range(0.02, 2.0, 0.01) var thickness_ft: float = 0.2
## How see-through at their brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0, 0.05) var opacity: float = 0.75
## The colour in rising air.
@export var rising_colour: Color = Color(1.0, 0.78, 0.3)
## The colour in sinking air.
@export var sinking_colour: Color = Color(0.35, 0.62, 1.0)

## The flight (flight.gd) and the wind (wind_field.gd). Set by the scene.
var flight = null
var wind_field = null

## The path through the current ahead of him (feet; first point = where he
## was when it was worked out). Empty when he isn't in a current. (For the
## assist, later.)
var path := PackedVector3Array()
## How caught he is right now (0 = not in a current, 1 = fully), and whether
## the current is rising (+1) or sinking (-1).
var caught := 0.0
var rising := 1.0

var _mm := MultiMesh.new()
var _along: PackedFloat32Array = []
var _out: PackedFloat32Array = []
var _round: PackedFloat32Array = []
var _live: PackedByteArray = []
var _rng := RandomNumberGenerator.new()
var _since := 0.0
var _path_len := 0.0
var _pieces := 0
# The path being worked out, a few steps a frame.
var _planning := false
var _new_path := PackedVector3Array()
var _plan_p := Vector3.ZERO
var _plan_dir := Vector3.FORWARD
var _plan_speed := 60.0
## How long this script took last frame (milliseconds; for the tests).
var last_ms := 0.0


func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	box.material = mat
	_pieces = maxi(pieces_per_line, 1)
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = box
	_mm.instance_count = count * _pieces
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (So the lines are never skipped as "off screen": they're moved every
	# frame, so their real box is always out of date.)
	mmi.custom_aabb = AABB(Vector3(-1e6, -1e6, -1e6), Vector3(2e6, 2e6, 2e6))
	add_child(mmi)
	_along.resize(count)
	_out.resize(count)
	_round.resize(count)
	_live.resize(count)
	for k in count * _pieces:
		_mm.set_instance_color(k, Color(0, 0, 0, 0))


func _process(delta: float) -> void:
	if flight == null or wind_field == null:
		return
	var t0 := Time.get_ticks_usec()
	_draw_lines(delta)
	last_ms = (Time.get_ticks_usec() - t0) / 1000.0


func _draw_lines(delta: float) -> void:
	delta = minf(delta, 0.05)
	var here: Vector3 = flight.position_ft
	var air_v: Vector3 = flight.air_velocity
	var speed := maxf(air_v.length(), 10.0)
	# --- Is he in a current?
	var w: Vector4 = wind_field.steady_at(here)
	var in_current := absf(w.y) >= catch_fps
	var target := clampf((absf(w.y) - catch_fps * 0.5) / maxf(full_fps - catch_fps * 0.5, 0.1), 0.0, 1.0) if in_current else 0.0
	caught = move_toward(caught, target, delta / maxf(fade_seconds, 0.01))
	if in_current:
		rising = signf(w.y)
	# --- Work out the path through it now and then, a few steps a frame.
	_since += delta
	if caught > 0.0 and not _planning and _since >= 1.0 / updates_per_second:
		_since = 0.0
		_begin_plan(here, air_v)
	if _planning:
		for k in maxi(steps_per_frame, 1):
			if _planning:
				_plan_step()
	if caught <= 0.0:
		_planning = false
		path.clear()
		for k in count * _pieces:
			_mm.set_instance_color(k, Color(0, 0, 0, 0))
		for i in count:
			_live[i] = 0
		return
	if path.size() < 2:
		return
	# --- The lines rush back along the path toward him and past.
	var piece_ft := maxf(speed * length_seconds, 1.0) / float(_pieces)
	var colour := rising_colour if rising > 0.0 else sinking_colour
	# (Measured from where he is now along the path.)
	var offset := _closest_along(here)
	for i in count:
		if _live[i] == 1:
			_along[i] -= speed * delta
			# (Gone past him, or too far ahead - after he's jumped somewhere new.)
			if _along[i] < offset - 30.0 or _along[i] > offset + _reach(offset) + 1.0:
				_live[i] = 0
		if _live[i] == 0:
			_along[i] = offset + _rng.randf_range(0.1, 1.0) * _reach(offset)
			_out[i] = _rng.randf_range(near_ft, far_ft)
			_round[i] = _rng.randf() * TAU
			_live[i] = 1
		var t := clampf((_along[i] - (offset - 30.0)) / maxf(_reach(offset) + 30.0, 1.0), 0.0, 1.0)
		var c := colour
		c.a = opacity * caught * clampf(t * 6.0, 0.0, 1.0) * clampf((1.0 - t) * 4.0, 0.0, 1.0)
		var a := _point(_along[i], _out[i], _round[i])
		for j in _pieces:
			var b := _point(_along[i] + piece_ft * (j + 1), _out[i], _round[i])
			var chord := (b - a) * FT
			var k := i * _pieces + j
			if chord.length() > 0.0001:
				var up := Vector3.UP if absf(chord.normalized().y) < 0.95 else Vector3.RIGHT
				var shape := Basis.looking_at(chord, up) * Basis.from_scale(Vector3(thickness_ft * FT, thickness_ft * FT, chord.length()))
				_mm.set_instance_transform(k, Transform3D(shape, (a + b) * 0.5 * FT))
				_mm.set_instance_color(k, c)
			else:
				_mm.set_instance_color(k, Color(0, 0, 0, 0))
			a = b


## Works out the whole path through the current ahead in one go (see the
## notes at the top). (The game spreads this over several frames instead,
## with _begin_plan and _plan_step; the tests use this.)
func _plan(start: Vector3, air_v: Vector3) -> void:
	_begin_plan(start, air_v)
	while _planning:
		_plan_step()


## Starts working out a new path from where he is, the way he's flying.
func _begin_plan(start: Vector3, air_v: Vector3) -> void:
	var flat := Vector3(air_v.x, 0.0, air_v.z)
	var dir: Vector3 = flat.normalized() if flat.length() > 1.0 else flight.nose_dir
	_plan_dir = Vector3(dir.x, 0.0, dir.z).normalized()
	_plan_speed = maxf(air_v.length(), 20.0)
	_plan_p = start
	_new_path = PackedVector3Array([start])
	_planning = true


## One step of the new path. When the last is done, it becomes the path the
## lines follow.
func _plan_step() -> void:
	var looks := maxi(look_ways, 1)
	# Look several ways, each as far as Look Ahead Ft, and find the way with
	# the best current along it.
	var best_angle := 0.0
	var best := -INF
	for k in looks * 2 + 1:
		var angle := deg_to_rad(look_wide_deg) * float(k - looks) / float(looks)
		var d := _plan_dir.rotated(Vector3.UP, angle)
		var sum := 0.0
		for m in look_samples:
			var a: Vector4 = wind_field.steady_at(_plan_p + d * look_ahead_ft * float(m + 1) / float(look_samples))
			sum += a.y
		# (For a rising current, the most rising air; for sinking, the most
		# sinking. Going straight wins near-ties, so it doesn't wobble in
		# even air.)
		var score := sum / float(look_samples) * rising - absf(angle) * straight_preference
		if score > best:
			best = score
			best_angle = angle
	# Turn part way toward it (Turn Share), but no more than Max Turn Deg
	# this step.
	var turn := clampf(best_angle * turn_share, -deg_to_rad(max_turn_deg), deg_to_rad(max_turn_deg))
	_plan_dir = _plan_dir.rotated(Vector3.UP, turn)
	var q := _plan_p + _plan_dir * step_ft
	# He'd rise or sink with the air over the time he takes this step.
	var rise: float = wind_field.steady_at(q).y
	_plan_p = q + Vector3.UP * rise * (step_ft / _plan_speed)
	_new_path.append(_plan_p)
	if _new_path.size() > steps:
		# The new path starts where he was when it was begun, a little way
		# along the old one: move the lines back by that much, so they stay
		# where they were instead of jumping ahead.
		if path.size() > 1:
			var shift := _closest_along(_new_path[0])
			for i in count:
				_along[i] -= shift
		path = _new_path
		_path_len = step_ft * steps
		_planning = false


## How far ahead of him the lines can appear (feet): Ahead Ft, or less if
## the path doesn't reach that far.
func _reach(offset: float) -> float:
	return maxf(minf(ahead_ft, _path_len - offset), 1.0)


## The point a given distance along the path, moved out round it (feet):
## "out" from the path, at angle "ang" around it.
func _point(s: float, out: float, ang: float) -> Vector3:
	var n := path.size()
	var f := clampf(s / step_ft, 0.0, float(n - 1) - 0.0001)
	var i := int(f)
	var a := path[i]
	var b := path[mini(i + 1, n - 1)]
	var p := a.lerp(b, f - i)
	var tangent := (b - a).normalized() if (b - a).length() > 0.001 else Vector3.FORWARD
	var up := Vector3.UP if absf(tangent.y) < 0.95 else Vector3.RIGHT
	var side_a := tangent.cross(up).normalized()
	var side_b := tangent.cross(side_a).normalized()
	return p + (side_a * cos(ang) + side_b * sin(ang)) * out


## How far along the path the point nearest him is (feet).
func _closest_along(here: Vector3) -> float:
	var best := INF
	var best_s := 0.0
	for i in path.size() - 1:
		var a := path[i]
		var ab := path[i + 1] - a
		var t := clampf((here - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var d := here.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = (i + t) * step_ft
	return best_s
