extends Node3D
## Gust Orbs
## ---------------------------------------------------------------------------
## Shows gusts as orbs of light with ribbon tails. Gusts are blobs of faster
## air carried along by the wind; where a gust's front runs into the calmer
## air ahead of it, the air tumbles and rolls (what a leaf or a bag does when
## a gust hits). That's where the orbs appear.
##
## Each orb rides the real, gusty air (Speedup times its real speed), plus a
## rolling tumble - forward over the top and down the front, like a breaking
## wave, faster for a stronger gust - and a little sideways wander, so it
## weaves a messy path. Its ribbon tail follows the path it took. It fades
## once the gust it's riding dies down, or after a few seconds.
##
## Silvery-white (Orb Colour), so they're never mistaken for the rising
## (gold) and sinking (blue) current trails. More orbs appear at stronger
## gusts' fronts.
##
## Set wind_field (the scene does). Drawn as one mesh rebuilt each frame
## (cheap for a couple of dozen orbs).
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

@export_group("How many and where")
## How many orbs at most.
@export_range(0, 200, 1) var count: int = 24
## Orbs start within this distance of the camera (feet), more often close
## than far.
@export_range(100.0, 8000.0, 50.0) var far_spread_ft: float = 2000.0
## Up to this far from the camera (feet) they're their normal size; further
## off they're drawn bigger, in step with their distance.
@export_range(20.0, 1000.0, 5.0) var spread_ft: float = 150.0
## How many spots are tried each frame for a gust front.
@export_range(1, 100, 1) var tries_per_frame: int = 10

@export_group("Which gusts")
## A gust shows once it's at least this much faster than the steady wind
## (mph).
@export_range(0.5, 50.0, 0.5) var gust_from_mph: float = 3.0
## Gusts this much faster or more (mph) start orbs at every chance; weaker
## ones less often (down to a fifth as often).
@export_range(1.0, 80.0, 0.5) var gust_full_mph: float = 10.0
## How far ahead of a spot (feet, along the wind) to look for calmer air -
## the front is where the gust is faster than the air this far ahead.
@export_range(10.0, 1000.0, 5.0) var front_look_ft: float = 120.0

@export_group("Movement")
## How much faster than the real air the orbs travel (1 = real speed).
@export_range(0.5, 10.0, 0.1) var speedup: float = 1.8
## How big the tumbling roll is (feet across).
@export_range(0.0, 400.0, 5.0) var roll_size_ft: float = 60.0
## How many times a second a strong gust's roll turns over.
@export_range(0.0, 5.0, 0.05) var roll_turns_per_second: float = 0.7
## How much the orbs wander sideways (feet per second, at most).
@export_range(0.0, 100.0, 1.0) var wander_fps: float = 12.0
## How long an orb lasts at most (seconds).
@export_range(0.5, 20.0, 0.5) var life_seconds: float = 7.0

@export_group("Looks")
## The orbs' and ribbons' colour.
@export var orb_colour: Color = Color(0.92, 0.95, 1.0)
## How wide an orb is (feet).
@export_range(0.5, 40.0, 0.5) var orb_size_ft: float = 5.0
## How long the ribbon tail behind each orb is (feet).
@export_range(10.0, 3000.0, 10.0) var tail_length_ft: float = 180.0
## How many points make up a tail (more = smoother).
@export_range(4, 64, 1) var tail_points: int = 24
## How wide the tail is right behind the orb (feet); it narrows to nothing.
@export_range(0.1, 20.0, 0.1) var tail_width_ft: float = 1.8
## How bright they are (0 = invisible, 1 = full). They add light, so
## overlapping ones glow brighter.
@export_range(0.0, 1.0, 0.05) var brightness: float = 0.85
## How long an orb takes to fade away (seconds).
@export_range(0.05, 5.0, 0.05) var fade_seconds: float = 0.7

## The wind (wind_field.gd). Set by the scene.
var wind_field = null

# Each orb: {"pts": PackedVector3Array (feet, oldest first; the last is the
# orb), "age", "fade" (-1 = going, else seconds since it started fading),
# "phase" (its roll), "spin" (turns per second), "seed"}.
var _orbs: Array = []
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
	var eye := cam.global_position / FT
	var dir: Vector3 = wind_field.wind_direction()
	var far := maxf(far_spread_ft, spread_ft)
	var step_ft := tail_length_ft / maxf(tail_points - 1, 1)
	# --- Move the orbs.
	var i := 0
	while i < _orbs.size():
		var o: Dictionary = _orbs[i]
		var pts: PackedVector3Array = o.pts
		o.age += delta
		if o.fade < 0.0:
			var head: Vector3 = pts[pts.size() - 1]
			var air: Vector3 = wind_field.wind_at(head)
			var gust: Vector3 = wind_field.gust_at(head)
			# The roll: around a level line square to the wind, turning so the
			# top goes forward and the front comes down (a breaking wave).
			var spin: float = o.spin
			var phase: float = o.phase + TAU * spin * delta
			o.phase = phase
			var roll := (dir * cos(phase) - Vector3.UP * sin(phase)) * (roll_size_ft * 0.5 * TAU * spin)
			# A little sideways wander (each orb its own way).
			var age: float = o.age
			var sd: float = o.seed
			var side := dir.cross(Vector3.UP)
			var wander := side * sin(age * 1.7 + sd) * wander_fps + Vector3.UP * sin(age * 2.3 + sd * 2.0) * wander_fps * 0.5
			var next := head + (air * speedup + roll + wander) * delta
			# Fades once its gust has died down, at the ground, when it's old,
			# or far off.
			var ground: float = wind_field._ground_near(next.x, next.z)
			if (gust.dot(dir) < gust_from_mph * MPH * 0.15 and age > 2.0) or next.y < ground + 3.0 or age > life_seconds or next.distance_to(eye) > far * 1.3:
				o.fade = 0.0
			elif pts.size() >= 2 and pts[pts.size() - 2].distance_to(next) < step_ft:
				pts[pts.size() - 1] = next
			else:
				pts.append(next)
				if pts.size() > tail_points:
					pts.remove_at(0)
		else:
			o.fade += delta
		o.pts = pts
		if o.fade >= fade_seconds:
			_orbs.remove_at(i)
		else:
			i += 1
	# --- New orbs at gust fronts.
	if dir != Vector3.ZERO:
		var tries := tries_per_frame
		while _orbs.size() < count and tries > 0:
			tries -= 1
			var dist := lerpf(spread_ft * 0.5, far, pow(_rng.randf(), 1.8))
			var ang := _rng.randf() * TAU
			var q := eye + Vector3(cos(ang), _rng.randf_range(-0.4, 0.4), sin(ang)).normalized() * dist
			var ground: float = wind_field._ground_near(q.x, q.z)
			if q.y < ground + 15.0:
				q.y = ground + 15.0 + _rng.randf() * 250.0
			var here: float = wind_field.gust_at(q).dot(dir)
			if here < gust_from_mph * MPH:
				continue
			# The front: calmer air a little way ahead.
			var ahead: float = wind_field.gust_at(q + dir * front_look_ft).dot(dir)
			if ahead > here * 0.75:
				continue
			var strength := clampf((here / MPH - gust_from_mph) / maxf(gust_full_mph - gust_from_mph, 0.1), 0.0, 1.0)
			if _rng.randf() > lerpf(0.2, 1.0, strength):
				continue
			_orbs.append({"pts": PackedVector3Array([q, q]), "age": 0.0, "fade": -1.0, "phase": _rng.randf() * TAU, "spin": roll_turns_per_second * lerpf(0.5, 1.0, strength) * _rng.randf_range(0.8, 1.2), "seed": _rng.randf() * 100.0})
	_draw(eye)


## This frame's mesh: each orb a glowing disc facing the camera, and its tail
## a strip through its path, narrowing and fading behind it.
func _draw(eye: Vector3) -> void:
	_mesh.clear_surfaces()
	if _orbs.is_empty():
		return
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for o in _orbs:
		var pts: PackedVector3Array = o.pts
		var n := pts.size()
		var life: float = clampf(o.age / 0.3, 0.0, 1.0) * (1.0 if o.fade < 0.0 else 1.0 - o.fade / fade_seconds)
		# The tail (UV.y 0 marks a tail, for the shader's soft edges).
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		var prev_c := Color()
		for j in n:
			var p := pts[j]
			var along := float(j) / float(maxi(n - 1, 1))
			var tangent := pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]
			if tangent.length() < 0.001:
				tangent = Vector3.UP
			var side := tangent.cross(eye - p)
			side = side.normalized() if side.length() > 0.0001 else Vector3.RIGHT
			var size := maxf(1.0, p.distance_to(eye) / spread_ft)
			var w := tail_width_ft * size * along * 0.5
			var l := (p - side * w) * FT
			var r := (p + side * w) * FT
			var c := orb_colour
			c.a = brightness * life * pow(along, 1.4) * 0.7
			if j > 0:
				_vert(prev_l, prev_c, Vector2(0.0, 0.0))
				_vert(prev_r, prev_c, Vector2(1.0, 0.0))
				_vert(r, c, Vector2(1.0, 0.0))
				_vert(prev_l, prev_c, Vector2(0.0, 0.0))
				_vert(r, c, Vector2(1.0, 0.0))
				_vert(l, c, Vector2(0.0, 0.0))
			prev_l = l
			prev_r = r
			prev_c = c
		# The orb: a square facing the camera (UV.y 1 marks an orb: the shader
		# makes it a round glow).
		var head := pts[n - 1]
		var to_eye := (eye - head).normalized()
		var right := to_eye.cross(Vector3.UP)
		right = right.normalized() if right.length() > 0.001 else Vector3.RIGHT
		var up := right.cross(to_eye).normalized()
		var s := orb_size_ft * maxf(1.0, head.distance_to(eye) / spread_ft) * 0.5
		var c2 := orb_colour
		c2.a = brightness * life
		var a := (head - right * s - up * s) * FT
		var b := (head + right * s - up * s) * FT
		var cc := (head + right * s + up * s) * FT
		var d := (head - right * s + up * s) * FT
		_vert(a, c2, Vector2(0.0, 1.0))
		_vert(b, c2, Vector2(1.0, 1.0))
		_vert(cc, c2, Vector2(1.0, 2.0))
		_vert(a, c2, Vector2(0.0, 1.0))
		_vert(cc, c2, Vector2(1.0, 2.0))
		_vert(d, c2, Vector2(0.0, 2.0))
	_mesh.surface_end()


func _vert(p: Vector3, c: Color, uv: Vector2) -> void:
	_mesh.surface_set_color(c)
	_mesh.surface_set_uv(uv)
	_mesh.surface_add_vertex(p)


## The shader: added light. Tails (UV.y 0) are soft-edged strips; orbs (UV.y
## 1 to 2) are round glows with a white-hot middle.
func _light_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
void fragment() {
	if (UV.y < 0.5) {
		float across = abs(UV.x * 2.0 - 1.0);
		float soft = 1.0 - smoothstep(0.0, 1.0, across);
		ALBEDO = COLOR.rgb;
		ALPHA = COLOR.a * soft * soft;
	} else {
		vec2 q = vec2(UV.x * 2.0 - 1.0, (UV.y - 1.0) * 2.0 - 1.0);
		float d = length(q);
		float glow = 1.0 - smoothstep(0.0, 1.0, d);
		float core = 1.0 - smoothstep(0.0, 0.3, d);
		ALBEDO = mix(COLOR.rgb, vec3(1.0), core);
		ALPHA = COLOR.a * (glow * glow + core);
	}
}
"""
	return sh
