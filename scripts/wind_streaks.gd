extends Node3D
## Wind Streaks (air-current light trails)
## ---------------------------------------------------------------------------
## Shows the air currents you can use or should avoid - air rising or
## sinking - as trails of light carried by the air itself.
##
## Each trail starts a little upstream of a current, then rides the air
## (Speedup times faster than the air really moves, so you can watch it) and
## leaves a glowing curved trail behind it: over a cliff edge you see the air
## curl down into the canyon, cross the bottom and sweep up the far wall -
## whatever path the air actually takes. When the current breaks up into the
## plain wind (rising or sinking slower than Break Up Fps for a moment), the
## trail stops and fades away.
##
## COLOUR shows direction: where the air was rising the trail is Rising
## Colour (gold), where it was sinking Sinking Colour (blue), fading through
## white where it was level - so an arc that dips into a canyon and climbs
## out shades from blue to gold along its length.
## HOW MANY trails a current has shows its strength: the stronger the air
## rises or sinks, the more often trails start in it (from a few in a gentle
## current at Show From Fps to as many as can at Full Frequency Fps). A
## building thermal fills with light; a dying one thins out.
## The trail is brightest at its head (the way the air is going) and fades
## toward its tail. Further-off trails are drawn wider, so they stay visible
## far away.
##
## The ordinary wind isn't shown here (that's the arrow beside the attitude
## dial), and gusts are left out so the trails are clean.
##
## WAVES ONLY: a second set of these (set up by the scene) shows mountain
## waves: long trails started only where the waves are, that ride straight
## through the calm between a wave's rising and sinking bands, so each one
## swoops up and down with the waves - a swarm of swooping lines behind the
## mountains.
##
## Set wind_field (the scene does). The trails are rebuilt each frame as one
## mesh (cheap for a few dozen trails).
## ---------------------------------------------------------------------------

const FT := 0.3048   # meters per foot

## Show only the mountain waves (see above): trails start only where the
## waves rise or sink at least Show From Fps, and don't stop in the calm
## between bands.
@export var waves_only := false

@export_group("How many and where")
## How many trails at most.
@export_range(0, 300, 1) var count: int = 60
## Trails start within this distance of the camera (feet), more often close
## than far.
@export_range(100.0, 8000.0, 50.0) var far_spread_ft: float = 2500.0
## Up to this far from the camera (feet) they're their normal width; further
## off they're drawn wider in step with their distance.
@export_range(20.0, 1000.0, 5.0) var spread_ft: float = 150.0
## How many spots each frame are tried for a new trail (only spots in a
## current start one).
@export_range(1, 100, 1) var tries_per_frame: int = 16

@export_group("Movement")
## How much faster than the real air the trails travel (4 = four times as
## fast). Higher = the arcs draw out quicker.
@export_range(1.0, 20.0, 0.5) var speedup: float = 5.0
## A current starts a trail where the air rises or sinks at least this fast
## (feet per second).
@export_range(0.5, 30.0, 0.5) var show_from_fps: float = 3.0
## The trail stops (the current has broken up into the plain wind) once the
## air it's riding rises or sinks slower than this (feet per second) for
## Break Up Seconds.
@export_range(0.0, 30.0, 0.5) var break_up_fps: float = 1.5
@export_range(0.0, 5.0, 0.05) var break_up_seconds: float = 0.6
## How far upstream of the spot it was found a trail starts (seconds of the
## air's travel, before the speedup), so you see the current's whole arc.
@export_range(0.0, 20.0, 0.5) var start_upstream_seconds: float = 4.0
## Longest a trail can run (seconds of the game).
@export_range(1.0, 60.0, 0.5) var max_life_seconds: float = 14.0

@export_group("Looks")
## How long the glowing trail behind the head is (feet).
@export_range(20.0, 5000.0, 10.0) var trail_length_ft: float = 700.0
## How many points make up a trail (more = smoother curves, a little more
## cost).
@export_range(4, 64, 1) var trail_points: int = 28
## How wide the trail is at its head (feet). It narrows toward its tail and
## its edges are soft.
@export_range(0.1, 20.0, 0.1) var width_ft: float = 2.5
## How bright the trail is at its head (0 = invisible, 1 = full). The trails
## add light to the scene, so overlapping ones glow brighter.
@export_range(0.0, 1.0, 0.05) var brightness: float = 0.8
## How long a trail takes to fade away once it stops (seconds).
@export_range(0.05, 5.0, 0.05) var fade_seconds: float = 0.8

@export_group("Colour and strength")
## The colour where the air is rising.
@export var rising_colour: Color = Color(1.0, 0.78, 0.3)
## The colour where the air is sinking.
@export var sinking_colour: Color = Color(0.35, 0.62, 1.0)
## Air rising or sinking at least this fast (feet per second) starts trails
## as often as it can; between Show From Fps and this, the chance rises from
## Gentle Share to every time.
@export_range(1.0, 100.0, 0.5) var full_frequency_fps: float = 14.0
## How often a gentle current (at Show From Fps) gets a trail, compared with
## a strong one (0.1 = a tenth as often).
@export_range(0.0, 1.0, 0.01) var gentle_share: float = 0.1

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

# Each trail: {"pts": PackedVector3Array (feet, oldest first; the last is the
# head), "rates": PackedFloat32Array (how fast the air was rising there),
# "age", "calm" (how long the air has been calm), "fade" (-1 = still going,
# else seconds since it stopped)}.
var _trails: Array = []
var _mesh := ImmediateMesh.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := ShaderMaterial.new()
	mat.shader = _light_shader()
	mi.material_override = mat
	# (The trails are rebuilt each frame wherever they are; never skip them as
	# "off screen".)
	mi.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(mi)
	_rng.randomize()


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null:
		return
	# (The same time step the flight uses, so slow frames don't make the
	# trails jump.)
	delta = minf(delta, 0.05)
	var eye := cam.global_position / FT
	var far := maxf(far_spread_ft, spread_ft)
	var step_ft := trail_length_ft / maxf(trail_points - 1, 1)
	# --- Move the trails along the air.
	var i := 0
	while i < _trails.size():
		var t: Dictionary = _trails[i]
		var pts: PackedVector3Array = t.pts
		var rates: PackedFloat32Array = t.rates
		t.age += delta
		if t.fade < 0.0:
			var head: Vector3 = pts[pts.size() - 1]
			var a: Vector4 = wind_field.steady_at(head)
			var air := Vector3(a.x, a.y, a.z)
			var next := head + air * speedup * delta
			# Calm air (the current has broken up), into the ground, too old
			# or too far away: it stops and fades.
			t.calm = t.calm + delta if absf(a.y) < break_up_fps and not waves_only else 0.0
			var ground: float = wind_field._ground_near(next.x, next.z)
			if t.calm > break_up_seconds or next.y < ground + 3.0 or t.age > max_life_seconds or next.distance_to(eye) > far * 1.3:
				t.fade = 0.0
			else:
				# The head moves on; a new point is left behind every so often.
				if pts.size() >= 2 and pts[pts.size() - 2].distance_to(next) < step_ft:
					pts[pts.size() - 1] = next
					rates[rates.size() - 1] = a.y
				else:
					pts.append(next)
					rates.append(a.y)
					if pts.size() > trail_points:
						pts.remove_at(0)
						rates.remove_at(0)
		else:
			t.fade += delta
		t.pts = pts
		t.rates = rates
		if t.fade >= fade_seconds:
			_trails.remove_at(i)
		else:
			i += 1
	# --- Start new trails where there's a current.
	var tries := tries_per_frame
	while _trails.size() < count and tries > 0:
		tries -= 1
		var dist := lerpf(spread_ft * 0.5, far, pow(_rng.randf(), 1.8))
		var ang := _rng.randf() * TAU
		var q := eye + Vector3(cos(ang), _rng.randf_range(-0.45, 0.45), sin(ang)).normalized() * dist
		var ground: float = wind_field._ground_near(q.x, q.z)
		if q.y < ground + 20.0:
			q.y = ground + 20.0 + _rng.randf() * 300.0
		var a: Vector4 = wind_field.steady_at(q)
		if waves_only:
			# (Only the waves' share of the rising or sinking counts here.)
			a.y = wind_field._waves_at(q, wind_field._main_full())
		if absf(a.y) < show_from_fps:
			continue
		# Stronger currents start trails more often (see Gentle Share).
		var strength := clampf((absf(a.y) - show_from_fps) / maxf(full_frequency_fps - show_from_fps, 0.1), 0.0, 1.0)
		if _rng.randf() > lerpf(gentle_share, 1.0, strength):
			continue
		# Back up along the air a little, to start where the current begins.
		var start := q
		var back := 0.0
		while back < start_upstream_seconds and not waves_only:
			var b: Vector4 = wind_field.steady_at(start)
			if absf(b.y) < break_up_fps:
				break
			var prev := start - Vector3(b.x, b.y, b.z) * 0.5
			if prev.y < wind_field._ground_near(prev.x, prev.z) + 3.0:
				break
			start = prev
			back += 0.5
		var s: Vector4 = wind_field.steady_at(start)
		_trails.append({"pts": PackedVector3Array([start, start]), "rates": PackedFloat32Array([s.y, s.y]), "age": 0.0, "calm": 0.0, "fade": -1.0})
	_draw_trails(eye)


## Builds this frame's mesh: each trail a strip through its points, turned to
## face the camera, brightest and widest at the head.
func _draw_trails(eye: Vector3) -> void:
	_mesh.clear_surfaces()
	var any := false
	for t in _trails:
		var pts: PackedVector3Array = t.pts
		if pts.size() >= 2:
			any = true
			break
	if not any:
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for t in _trails:
		var pts: PackedVector3Array = t.pts
		var rates: PackedFloat32Array = t.rates
		var n := pts.size()
		if n < 2:
			continue
		var life: float = 1.0 if t.fade < 0.0 else 1.0 - t.fade / fade_seconds
		# (Fading in over the first moment, too.)
		life *= clampf(t.age / 0.3, 0.0, 1.0)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_c := Color()
		for j in n:
			var p := pts[j]
			var along := float(j) / float(n - 1)   # 0 = tail, 1 = head
			var tangent := (pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)])
			if tangent.length() < 0.001:
				tangent = Vector3.UP
			var side := tangent.cross(eye - p)
			side = side.normalized() if side.length() > 0.0001 else Vector3.RIGHT
			var size := maxf(1.0, p.distance_to(eye) / spread_ft)
			var w := width_ft * size * lerpf(0.3, 1.0, along) * 0.5
			var l := (p - side * w) * FT
			var r := (p + side * w) * FT
			var c := _colour(rates[j])
			c.a = brightness * life * pow(along, 1.6)
			if j > 0:
				# Two triangles between this pair of points and the last
				# (UV.x across: 0 one edge, 1 the other, for the soft edges).
				_vert(prev_l, prev_c, 0.0)
				_vert(prev_r, prev_c, 1.0)
				_vert(r, c, 1.0)
				_vert(prev_l, prev_c, 0.0)
				_vert(r, c, 1.0)
				_vert(l, c, 0.0)
			prev_l = l
			prev_r = r
			prev_c = c
	_mesh.surface_end()


func _vert(p: Vector3, c: Color, u: float) -> void:
	_mesh.surface_set_color(c)
	_mesh.surface_set_uv(Vector2(u, 0.0))
	_mesh.surface_add_vertex(p)


## Rising Colour where the air rises, Sinking Colour where it sinks, through
## white where it's level (blending over the first 2 ft/s either way).
func _colour(rise_fps: float) -> Color:
	var k := clampf(absf(rise_fps) / 2.0, 0.0, 1.0)
	return Color(1.0, 1.0, 1.0).lerp(rising_colour if rise_fps >= 0.0 else sinking_colour, k)


## The trails' shader: light added to the scene (so they glow), soft at the
## edges, a white-hot middle line.
func _light_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void fragment() {
	float across = abs(UV.x * 2.0 - 1.0);
	float soft = 1.0 - smoothstep(0.0, 1.0, across);
	float core = 1.0 - smoothstep(0.0, 0.25, across);
	ALBEDO = mix(COLOR.rgb, vec3(1.0), core * 0.2);
	ALPHA = COLOR.a * soft * soft;
}
"""
	return sh
