extends Node3D
## Wind Streaks (air currents)
## ---------------------------------------------------------------------------
## Shows the air currents you can use or should avoid - air rising or
## sinking - as short lines drifting with the air around the camera, out to
## Far Spread Ft. Further-off streaks are drawn bigger (thicker and longer,
## growing with their distance), so currents stay visible a long way off,
## about the same size on screen as the near ones. The
## ordinary wind isn't shown here (that's the arrow beside the attitude dial);
## only air moving up or down faster than Show From Fps gets a streak.
## Each streak is a soft, wispy comet: faint and thin at its tail, fuller
## and brighter toward its head, which points the way the air is moving.
## It's stretched longer the faster the air moves, and colour coded:
##   RISING air:  green (gentle)  ->  yellow  ->  orange-red (strong)
##   SINKING air: light blue (gentle)  ->  purple (strong)
## (the speeds for each colour are the Colour settings below).
##
## Set wind_field (the scene does). Kept light for phones: one mesh drawn
## many times (a MultiMesh).
## ---------------------------------------------------------------------------

const FT := 0.3048     # meters per foot
const MPH := 1.46667   # feet per second in one mile per hour

@export_group("Streaks")
## How many streaks there are around the camera at once.
@export_range(0, 1000, 10) var count: int = 300
## Close to the camera (within this many feet) streaks are their normal size;
## further off they're drawn bigger, in step with their distance (at twice
## this far, twice the size), so they look about the same size on screen.
@export_range(20.0, 600.0, 5.0) var spread_ft: float = 120.0
## How far from the camera streaks can be (feet). More of them are kept close
## than far: about a quarter within Spread Ft.
@export_range(100.0, 8000.0, 50.0) var far_spread_ft: float = 2500.0
## Each streak's length: the distance the air moves in this many seconds.
## Higher = longer streaks.
@export_range(0.02, 10.0, 0.05) var length_seconds: float = 3.0
## The shortest a streak gets, even in still air (feet), so calm air still
## shows (as short blue dashes).
@export_range(0.0, 100.0, 0.5) var min_length_ft: float = 12.0
## How wide the streaks are at their heads (feet). Their edges are soft and
## they narrow toward the tail, so they look thinner than this.
@export_range(0.02, 4.0, 0.01) var thickness_ft: float = 0.6
## How long each streak lives before it fades and a new one appears (seconds).
@export_range(0.3, 10.0, 0.1) var life_seconds: float = 2.5
## How see-through the streaks are at their brightest (0 = invisible, 1 = solid).
@export_range(0.0, 1.0, 0.05) var opacity: float = 0.65

## Only air rising or sinking faster than this (feet per second) gets a
## streak. Lower = gentler currents show too (and more streaks overall).
@export_range(0.0, 30.0, 0.5) var show_from_fps: float = 3.0
## Each frame, how many spots around the camera are tried for a new streak
## (only spots in a current get one). Higher = currents fill in faster.
@export_range(1, 200, 1) var tries_per_frame: int = 20
## Each streak asks the wind how it's moving only every this many frames
## (taking turns). Lower = follows the air more exactly but costs more.
@export_range(1, 10, 1) var wind_refresh_frames: int = 4

@export_group("Colour (rising or sinking, feet per second)")
## Rising or sinking this fast is the gentlest colour (green / light blue).
@export_range(0.0, 50.0, 0.5) var gentle_fps: float = 3.0
## Rising this fast is yellow (sinking: halfway to purple).
@export_range(0.0, 50.0, 0.5) var medium_fps: float = 8.0
## Rising this fast or faster is orange-red (sinking: purple).
@export_range(0.0, 100.0, 0.5) var strong_fps: float = 15.0

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

var _mm := MultiMesh.new()
var _pos: PackedVector3Array = []    # each streak's middle (meters)
var _age: PackedFloat32Array = []
var _life: PackedFloat32Array = []
var _wind: PackedVector3Array = []   # each streak's air movement (feet per second), refreshed now and then
var _frame := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	# Each streak is a flat strip that turns to face the camera along its
	# length (in the shader below), soft-edged, fading in from the tail and
	# brightest just behind its head.
	var strip := QuadMesh.new()
	strip.size = Vector2(1.0, 1.0)   # (stretched per streak)
	var mat := ShaderMaterial.new()
	mat.shader = _strip_shader()
	strip.material = mat
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = strip
	_mm.instance_count = count
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# (The shader moves the strips' corners itself, so Godot's own guess of
	# where they are would be wrong: never skip drawing them for being "off
	# screen" - the shader is cheap.)
	mmi.custom_aabb = AABB(Vector3(-100000, -100000, -100000), Vector3(200000, 200000, 200000))
	add_child(mmi)
	_pos.resize(count)
	_age.resize(count)
	_life.resize(count)
	_wind.resize(count)
	for i in count:
		_age[i] = -1.0   # (placed on the first frame, once there's a camera)


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or wind_field == null:
		return
	var center: Vector3 = cam.global_position
	var spread := spread_ft * FT
	var far := maxf(far_spread_ft, spread_ft) * FT
	var tries := tries_per_frame
	_frame += 1
	for i in count:
		_age[i] += delta
		var p: Vector3 = _pos[i]
		var dead: bool = _age[i] < 0.0 or _age[i] > _life[i] or p.distance_to(center) > far * 1.1
		if dead:
			# Hidden until a spot in a current is found for it.
			_mm.set_instance_color(i, Color(0, 0, 0, 0))
			if tries <= 0:
				continue
			tries -= 1
			# (A random direction, mostly sideways, at a distance that's more
			# often close than far.)
			var dist := lerpf(spread * 0.1, far, pow(_rng.randf(), 2.2))
			var a := _rng.randf() * TAU
			var q := center + Vector3(cos(a), _rng.randf_range(-0.45, 0.45), sin(a)).normalized() * dist
			if absf(wind_field.wind_at(q / FT).y) < show_from_fps:
				_age[i] = -1.0
				continue
			p = q
			_life[i] = life_seconds * _rng.randf_range(0.7, 1.3)
			_age[i] = 0.0
			_wind[i] = wind_field.wind_at(p / FT)
		# (Each streak asks the wind again only every few frames, taking turns,
		# since asking is the costly part and the air changes smoothly.)
		if (_frame + i) % maxi(wind_refresh_frames, 1) == 0:
			_wind[i] = wind_field.wind_at(p / FT)
		var w_ft: Vector3 = _wind[i]   # feet per second
		p += w_ft * FT * delta
		_pos[i] = p
		# Bigger further off (see Spread Ft).
		var size := maxf(1.0, p.distance_to(center) / spread)
		var length := maxf(w_ft.length() * length_seconds, min_length_ft) * FT * size
		var dir := w_ft.normalized() if w_ft.length() > 0.01 else Vector3.UP
		var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT
		# (The stretch goes on the line's own axes - long along its own
		# direction - so it's applied after turning it, not along the world's.)
		var b := Basis.looking_at(dir, up) * Basis.from_scale(Vector3(thickness_ft * FT * size, thickness_ft * FT * size, length))
		_mm.set_instance_transform(i, Transform3D(b, p))
		# Fade in, then out, over its life - and out early if it drifts out
		# of the current.
		var t := _age[i] / maxf(_life[i], 0.001)
		var fade := clampf(minf(t, 1.0 - t) * 5.0, 0.0, 1.0)
		fade *= clampf(absf(w_ft.y) / maxf(show_from_fps, 0.1), 0.0, 1.0)
		var c := _colour(w_ft.y)
		c.a = opacity * fade
		_mm.set_instance_color(i, c)


## The strips' shader. Each streak's own placement (its transform) holds its
## middle, its direction and length (along its Z), and its head width (its
## X). The strip is laid along that direction and turned about it to face
## the camera; "along" runs 0 at the tail to 1 at the head.
func _strip_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, skip_vertex_transform, shadows_disabled;
varying float along;
varying float across;
void vertex() {
	vec3 center = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 axis = -(MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	float width = length((MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz);
	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - center;
	vec3 side = cross(axis, to_cam);
	side = length(side) > 0.000001 ? normalize(side) : vec3(1.0, 0.0, 0.0);
	along = VERTEX.y + 0.5;
	across = VERTEX.x * 2.0;
	// Narrow at the tail, full width near the head.
	float taper = mix(0.15, 1.0, smoothstep(0.0, 0.85, along));
	vec3 world = center + axis * VERTEX.y + side * VERTEX.x * width * taper;
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
}
void fragment() {
	// Fades in from the tail, brightest just behind the head, then a quick
	// soft fade at the very tip; soft edges side to side.
	float a = smoothstep(0.0, 0.85, along) * (1.0 - smoothstep(0.9, 1.0, along));
	a *= 1.0 - smoothstep(0.2, 1.0, abs(across));
	ALBEDO = mix(COLOR.rgb, vec3(1.0), smoothstep(0.7, 0.92, along) * 0.35);
	ALPHA = COLOR.a * a;
}
"""
	return sh


## Rising: green -> yellow -> orange-red; sinking: light blue -> purple.
func _colour(rise_fps: float) -> Color:
	var s := absf(rise_fps)
	if rise_fps < 0.0:
		return Color(0.55, 0.8, 1.0).lerp(Color(0.65, 0.3, 1.0), clampf((s - gentle_fps) / maxf(strong_fps - gentle_fps, 0.1), 0.0, 1.0))
	var green := Color(0.3, 0.95, 0.45)
	var yellow := Color(1.0, 0.9, 0.25)
	var red := Color(1.0, 0.4, 0.2)
	if s < medium_fps:
		return green.lerp(yellow, clampf((s - gentle_fps) / maxf(medium_fps - gentle_fps, 0.1), 0.0, 1.0))
	return yellow.lerp(red, clampf((s - medium_fps) / maxf(strong_fps - medium_fps, 0.1), 0.0, 1.0))
