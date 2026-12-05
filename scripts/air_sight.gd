extends Node3D
## Air Sight
## ---------------------------------------------------------------------------
## The dragon's always-on sense of the air: soft glows showing the currents
## that help or hinder flight, out to Reach Ft around the camera.
##
##   RISING air (thermals, ridge lift):   green -> yellow -> orange-red
##   SINKING air (behind ridges, over water, beside waterfalls):
##                                        light blue -> purple
##   JETS (wind sped up by a canyon or pass, Jet From x the plain wind or
##   more):                               cyan
##
## Each glow is a soft smear stretched the way the air moves there, so a
## thermal reads as an upright (or downwind-leaning) column, ridge lift as a
## band along the cliff, and a jet as a streak along its canyon. Stronger air
## glows brighter. Plain wind, however strong, isn't shown (that's the arrow
## beside the attitude dial), and neither is gentle air.
##
## Close to the camera the glows fade out (Near Fade Ft): there the current
## streaks (wind_streaks.gd) show the air in detail instead.
##
## HOW IT WORKS: the air is sampled on a grid of spots around the camera
## (Cell Ft apart, at several heights above the ground - Layers Ft), a few
## spots each frame (Budget Ms), nearest first, and each glowing spot is drawn
## as one soft strip. The currents change slowly (a thermal lives minutes),
## so a full refresh every few seconds is plenty.
##
## Set wind_field (the scene does). Kept light for phones: one mesh drawn many
## times (a MultiMesh), and only the spots that glow are drawn.
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

@export_group("Reach and detail")
## How far around the camera the air is shown (feet).
@export_range(1000.0, 20000.0, 100.0) var reach_ft: float = 8000.0
## How far apart the sampled spots are (feet). Smaller = finer, but more
## spots to check (four times as many at half the distance).
@export_range(100.0, 2000.0, 10.0) var cell_ft: float = 400.0
## The heights above the ground the air is sampled at (feet).
@export var layers_ft: PackedFloat32Array = PackedFloat32Array([150.0, 500.0, 1000.0, 1700.0, 2600.0])
## How much time each frame may spend checking spots (milliseconds). Higher =
## the view keeps up faster (on a slow phone, lower it if the game stutters).
@export_range(0.2, 10.0, 0.1) var budget_ms: float = 2.0

@export_group("What shows")
## Air rising or sinking at least this fast (feet per second) glows.
@export_range(0.5, 20.0, 0.5) var show_from_fps: float = 2.5
## Air rising or sinking this fast or faster glows brightest (and is
## orange-red / purple).
@export_range(1.0, 50.0, 0.5) var strong_fps: float = 12.0
## Wind sped up to at least this many times the plain wind (by a canyon or
## pass) glows as a jet - if it's also at least Jet Min Mph faster.
@export_range(1.0, 3.0, 0.05) var jet_from: float = 1.25
@export_range(0.0, 30.0, 0.5) var jet_min_mph: float = 2.0
## Show jets at all.
@export var show_jets: bool = true

@export_group("Look")
## How see-through the glows are at their strongest (0 = invisible). They
## overlap, so keep this low.
@export_range(0.0, 1.0, 0.01) var opacity: float = 0.22
## Each glow's width and length, as a share of Cell Ft (above 1 they
## overlap and blend into smooth shapes).
@export_range(0.2, 4.0, 0.05) var glow_width: float = 1.4
@export_range(0.2, 6.0, 0.05) var glow_length: float = 2.2
## Within this distance of the camera the glows fade out (feet).
@export_range(0.0, 5000.0, 50.0) var near_fade_ft: float = 700.0
## How often the glows are redrawn (every this many frames).
@export_range(1, 30, 1) var redraw_frames: int = 6

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

var _mm := MultiMesh.new()
# Every spot checked so far: key -> [x, y, z (feet), how strong 0..1 (0 =
# doesn't glow), kind (1 rising, -1 sinking, 2 jet), direction x, y, z, rate].
var _spots := {}
# The spots that glow (a set: key -> true), so redrawing only walks those.
var _glowing := {}
# The spots around the camera, nearest first, and where the checking is up to.
var _wanted: Array[Vector3i] = []
var _next := 0
var _center := Vector2i(1 << 30, 0)
var _frame := 0


func _ready() -> void:
	var strip := QuadMesh.new()
	strip.size = Vector2(1.0, 1.0)
	var mat := ShaderMaterial.new()
	mat.shader = _glow_shader()
	strip.material = mat
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = strip
	var n := int(pow(2.0 * reach_ft / cell_ft + 1.0, 2.0) * layers_ft.size() * 0.8)
	_mm.instance_count = n
	_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (The shader places the strips itself; never skip them as "off screen".)
	mmi.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(mmi)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null:
		return
	var eye := cam.global_position / FT
	var c := Vector2i(floori(eye.x / cell_ft), floori(eye.z / cell_ft))
	# Moved a few cells: work out the wanted spots again round here.
	if c.distance_to(_center) > 3.0:
		_center = c
		_plan(c)
	# Check spots, nearest first, round and round, within the time budget.
	var t0 := Time.get_ticks_usec()
	var budget := int(budget_ms * 1000.0)
	var checked := 0
	while not _wanted.is_empty() and Time.get_ticks_usec() - t0 < budget and checked < _wanted.size():
		_check(_wanted[_next])
		_next = (_next + 1) % _wanted.size()
		checked += 1
	_frame += 1
	if _frame % maxi(redraw_frames, 1) == 0:
		_redraw(eye)


## The spots round the camera, nearest first.
func _plan(c: Vector2i) -> void:
	var r := int(ceil(reach_ft / cell_ft))
	var cells: Array[Vector2i] = []
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dz * dz <= r * r:
				cells.append(Vector2i(dx, dz))
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.length_squared() < b.length_squared())
	_wanted.clear()
	for d in cells:
		for layer in layers_ft.size():
			_wanted.append(Vector3i(c.x + d.x, c.y + d.y, layer))
	_next = 0
	# Forget spots far outside the reach (keeps memory steady).
	if _spots.size() > _wanted.size() * 2:
		var keep := {}
		var keep_glow := {}
		for k in _wanted:
			if _spots.has(k):
				keep[k] = _spots[k]
				if _glowing.has(k):
					keep_glow[k] = true
		_spots = keep
		_glowing = keep_glow


## Checks one spot: how the air moves there, and whether (and how) it glows.
func _check(k: Vector3i) -> void:
	# (Each spot is nudged a little off the grid, the same way every time, so
	# the glows don't line up in rows.)
	var jx := fposmod(sin(k.x * 12.9898 + k.y * 78.233) * 43758.5453, 1.0) - 0.5
	var jz := fposmod(sin(k.x * 39.3468 + k.y * 11.135) * 24634.6345, 1.0) - 0.5
	var x := (k.x + 0.5 + jx * 0.6) * cell_ft
	var z := (k.y + 0.5 + jz * 0.6) * cell_ft
	var ground: float = wind_field._ground_near(x, z)
	var y := ground + layers_ft[k.z]
	var a: Vector4 = wind_field.steady_at(Vector3(x, y, z), ground)
	var air := Vector3(a.x, a.y, a.z)
	var flat := Vector2(a.x, a.z).length()
	var plain: float = a.w
	var strength := 0.0
	var kind := 0
	var dir := air.normalized() if air.length() > 0.01 else Vector3.UP
	var rate := absf(a.y)
	if rate >= show_from_fps:
		strength = clampf((rate - show_from_fps) / maxf(strong_fps - show_from_fps, 0.1), 0.0, 1.0) * 0.75 + 0.25
		kind = 1 if a.y > 0.0 else -1
	elif show_jets and plain > 0.5 and flat >= plain * jet_from and flat - plain >= jet_min_mph * MPH:
		strength = clampf((flat / plain - jet_from) / 0.5, 0.0, 1.0) * 0.6 + 0.25
		kind = 2
		rate = flat
	_spots[k] = [x, y, z, strength, kind, dir.x, dir.y, dir.z, rate]
	if strength > 0.0:
		_glowing[k] = true
	else:
		_glowing.erase(k)


## Draws every glowing spot: a soft strip along the air's direction there.
func _redraw(eye: Vector3) -> void:
	var n := 0
	var cap := _mm.instance_count
	var size := cell_ft * FT
	for k in _glowing:
		if n >= cap:
			break
		var s: Array = _spots[k]
		var strength: float = s[3]
		if strength <= 0.0:
			continue
		var p := Vector3(s[0], s[1], s[2])
		var dist := p.distance_to(eye)
		var fade := smoothstep(near_fade_ft * 0.5, near_fade_ft, dist) * (1.0 - smoothstep(reach_ft * 0.85, reach_ft, dist))
		if fade <= 0.0:
			continue
		var dir := Vector3(s[5], s[6], s[7])
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		var shape := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(size * glow_width, size * glow_width, size * glow_length))
		_mm.set_instance_transform(n, Transform3D(shape, p * FT))
		var col := _colour(int(s[4]), float(s[8]))
		col.a = opacity * strength * fade
		_mm.set_instance_color(n, col)
		n += 1
	_mm.visible_instance_count = n


## Rising: green -> yellow -> orange-red; sinking: light blue -> purple; jets:
## cyan.
func _colour(kind: int, rate: float) -> Color:
	var s := clampf((rate - show_from_fps) / maxf(strong_fps - show_from_fps, 0.1), 0.0, 1.0)
	if kind == 2:
		return Color(0.4, 0.95, 1.0)
	if kind < 0:
		return Color(0.55, 0.8, 1.0).lerp(Color(0.65, 0.3, 1.0), s)
	if s < 0.5:
		return Color(0.3, 0.95, 0.45).lerp(Color(1.0, 0.9, 0.25), s * 2.0)
	return Color(1.0, 0.9, 0.25).lerp(Color(1.0, 0.4, 0.2), (s - 0.5) * 2.0)


## The glows' shader: each strip is laid along its spot's air direction,
## turned to face the camera, with a soft round-ended glow that fades to
## nothing at its edges (so neighbours blend into one smooth shape).
func _glow_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled, fog_disabled;
varying vec2 uv;
void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 axis = -(MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	float width = length((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - center;
	vec3 side = cross(axis, to_cam);
	side = length(side) > 0.000001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	uv = vec2(VERTEX.x * 2.0, VERTEX.y * 2.0);
	vec3 world = center + axis * VERTEX.y + side * VERTEX.x * width;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}
void fragment() {
	float d = length(uv);
	float a = 1.0 - smoothstep(0.0, 1.0, d);
	ALBEDO = COLOR.rgb;
	ALPHA = COLOR.a * a * a;
}
"""
	return sh
