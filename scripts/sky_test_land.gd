extends Node3D
## Sky Test (the wind solver's test ground)
## ---------------------------------------------------------------------------
## Open sky over flat ground, with a handful of obstacles in a row ahead of
## the start, each one there to show a different thing the solved air does
## (see air_solver.gd - the air here isn't written as rules; it's worked out
## from the rock):
##
##   1. A LONE SPIRE       - air parting round it, faster at its sides, and
##                           the sheltered air behind it.
##   2. A SPIRE PAIR       - the squeeze through the gap between two spires.
##   3. A RIDGE WITH A NOTCH - air lifted over a wall, and squeezed through
##                           the notch cut in it.
##   4. A FLOATING ISLAND  - air splitting over and under it.
##   5. A MOUNTAIN         - lift up the windward side, sinking air behind.
##   6. A SPIRE CLUSTER    - many gaps and wakes tangled together.
##
## The wind blows the way he starts out facing (at his back). Distances are in
## feet, measured from the start: "ahead" along his facing, "right" across.
##
## TO THE REST OF THE GAME it looks like the other lands (world_terrain.gd,
## density_leg.gd): it answers height_ft_at, normal_at, distance_ft,
## solid_push and wind_features. Its rock is simple shapes (cones, ellipsoids,
## boxes), the same list the air solver uses, so what you see is exactly
## what the air flows round.
## ---------------------------------------------------------------------------

const FT := 0.3048

@export_group("Look")
@export var rock_color := Color(0.80, 0.77, 0.70)

## (World Terrain's fields some scripts look for: none here.)
var terrain = null
var trial = null
var obstacles: Array = []

## The obstacles, in the shape list the air solver also uses. Each entry:
##   {kind: "cone", base: Vector3 (feet, local), height, r_bottom, r_top}
##   {kind: "ellipsoid", center: Vector3, radii: Vector3}
##   {kind: "box", center: Vector3, half: Vector3, yaw_deg}
## Local space: x = right, y = up, z = ahead.
var shapes: Array = []

## The boost gates and lift arrows (see boost_pads.gd), local feet:
##   {kind: "boost", at: middle of the gate, size: Vector2(width, height)}
##     - a gate facing along the wind (fly through it heading ahead)
##   {kind: "lift", at: the arrow's middle}
var pads: Array = []

var _fwd := Vector2(0.0, 1.0)     # his facing at the start (world x, z)
var _right := Vector2(1.0, 0.0)


func _init() -> void:
	_plan()


## The test layout (see the list at the top).
func _plan() -> void:
	shapes = [
		# 1. Lone spire.
		{"kind": "cone", "base": Vector3(0, 0, 900), "height": 520.0, "r_bottom": 70.0, "r_top": 45.0},
		# 2. Spire pair: a 70 ft gap between them.
		{"kind": "cone", "base": Vector3(-95, 0, 1900), "height": 480.0, "r_bottom": 60.0, "r_top": 40.0},
		{"kind": "cone", "base": Vector3(95, 0, 1900), "height": 480.0, "r_bottom": 60.0, "r_top": 40.0},
		# 3. Ridge across the wind, 280 ft tall, with an 80 ft notch cut
		#    through it left of the middle (two walls with a gap).
		{"kind": "box", "center": Vector3(-570, 140, 2900), "half": Vector3(330, 140, 60), "yaw_deg": 0.0},
		{"kind": "box", "center": Vector3(370, 140, 2900), "half": Vector3(450, 140, 60), "yaw_deg": 0.0},
		# 4. Floating island.
		{"kind": "ellipsoid", "center": Vector3(250, 420, 3800), "radii": Vector3(260, 70, 200)},
		# 5. Mountain.
		{"kind": "cone", "base": Vector3(-450, 0, 4700), "height": 700.0, "r_bottom": 560.0, "r_top": 50.0},
		# 6. Spire cluster.
		{"kind": "cone", "base": Vector3(420, 0, 5000), "height": 380.0, "r_bottom": 45.0, "r_top": 30.0},
		{"kind": "cone", "base": Vector3(560, 0, 5150), "height": 440.0, "r_bottom": 50.0, "r_top": 32.0},
		{"kind": "cone", "base": Vector3(380, 0, 5320), "height": 360.0, "r_bottom": 40.0, "r_top": 28.0},
		{"kind": "cone", "base": Vector3(600, 0, 5450), "height": 400.0, "r_bottom": 48.0, "r_top": 30.0},
	]
	pads = [
		# Out of the lone spire's sheltered air: a lift.
		{"kind": "lift", "at": Vector3(0, 200, 1300)},
		# Through the spire pair's gap.
		{"kind": "boost", "at": Vector3(0, 180, 1900), "size": Vector2(70, 160)},
		# Through the ridge's notch ...
		{"kind": "boost", "at": Vector3(-160, 140, 2900), "size": Vector2(130, 200)},
		# ... or a lift to hop over it.
		{"kind": "lift", "at": Vector3(300, 200, 2700)},
		# Under the floating island.
		{"kind": "boost", "at": Vector3(250, 280, 3800), "size": Vector2(260, 100)},
		# Up the mountain's front.
		{"kind": "lift", "at": Vector3(-450, 160, 3950)},
		# Between two spires of the cluster.
		{"kind": "boost", "at": Vector3(490, 150, 5075), "size": Vector2(60, 150)},
	]


## Lays the course out ahead of the way he faces (call before build).
func face(forward_world: Vector3) -> void:
	var f := Vector2(forward_world.x, forward_world.z)
	if f.length() < 0.01:
		return
	_fwd = f.normalized()
	var right3 := Vector3.UP.cross(Vector3(_fwd.x, 0.0, _fwd.y))
	_right = Vector2(right3.x, right3.z)
	transform.basis = Basis(right3, Vector3.UP, Vector3(_fwd.x, 0.0, _fwd.y))


## The box (local feet) the air solver should cover: the obstacles with
## room round them.
func air_box() -> AABB:
	return AABB(Vector3(-1400, 0, -500), Vector3(2800, 1150, 6600))


func to_local_ft(world_ft: Vector3) -> Vector3:
	var d := Vector2(world_ft.x, world_ft.z)
	return Vector3(d.dot(_right), world_ft.y, d.dot(_fwd))


func to_world_dir(local: Vector3) -> Vector3:
	return Vector3(_right.x * local.x + _fwd.x * local.z, local.y, _right.y * local.x + _fwd.y * local.z)


## Draws the obstacles, with collision for the body markers.
func build(_collision_target: Node3D) -> void:
	var rock := StandardMaterial3D.new()
	rock.albedo_color = rock_color
	rock.roughness = 0.95
	# (The ground is the scene's checkered plane, which shows speed and
	# height well.)
	for s in shapes:
		var mi := MeshInstance3D.new()
		var mesh: Mesh
		var at := Vector3.ZERO
		var rot := Basis.IDENTITY
		match String(s.kind):
			"cone":
				var cm := CylinderMesh.new()
				cm.height = float(s.height) * FT
				cm.bottom_radius = float(s.r_bottom) * FT
				cm.top_radius = float(s.r_top) * FT
				cm.radial_segments = 32
				mesh = cm
				at = s.base + Vector3(0, float(s.height) * 0.5, 0)
			"ellipsoid":
				var sm := SphereMesh.new()
				sm.radius = 1.0
				sm.height = 2.0
				mesh = sm
				at = s.center
				rot = Basis.from_scale(Vector3(s.radii) * FT)
			"box":
				var bm := BoxMesh.new()
				bm.size = Vector3(s.half) * 2.0 * FT
				mesh = bm
				at = s.center
				rot = Basis(Vector3.UP, deg_to_rad(float(s.yaw_deg)))
		mesh.surface_set_material(0, rock)
		mi.mesh = mesh
		mi.transform = Transform3D(rot, at * FT)
		add_child(mi)
		# (Collision from the drawn triangles, shaped in place - a collision
		# shape can't be stretched unevenly the way the island's mesh is.)
		var faces := mesh.get_faces()
		for i in faces.size():
			faces[i] = rot * faces[i]
		var tri := ConcavePolygonShape3D.new()
		tri.set_faces(faces)
		var body := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = tri
		shape.position = at * FT
		body.add_child(shape)
		add_child(body)


func has_terrain() -> bool:
	return true


## How far a local point is from the rock (feet): negative inside. (The
## ground is everything below 0.)
func _sdf(p: Vector3) -> float:
	var d := p.y
	for s in shapes:
		d = minf(d, _shape_sdf(s, p))
	return d


## How far a local point is from one shape (feet; close enough for bumping
## and for the air solver's "is this rock?").
func _shape_sdf(s: Dictionary, p: Vector3) -> float:
	match String(s.kind):
		"cone":
			var b: Vector3 = s.base
			var h := float(s.height)
			var t := clampf((p.y - b.y) / h, 0.0, 1.0)
			var r := lerpf(float(s.r_bottom), float(s.r_top), t)
			var side := Vector2(p.x - b.x, p.z - b.z).length() - r
			var ends := maxf(b.y - p.y, p.y - (b.y + h))
			return maxf(side, ends)
		"ellipsoid":
			var r3: Vector3 = s.radii
			var q := (p - Vector3(s.center)) / r3
			return (q.length() - 1.0) * minf(r3.x, minf(r3.y, r3.z))
		"box":
			var q := p - Vector3(s.center)
			q = Basis(Vector3.UP, -deg_to_rad(float(s.yaw_deg))) * q
			var e := Vector3(absf(q.x), absf(q.y), absf(q.z)) - Vector3(s.half)
			return Vector3(maxf(e.x, 0.0), maxf(e.y, 0.0), maxf(e.z, 0.0)).length() + minf(maxf(e.x, maxf(e.y, e.z)), 0.0)
	return INF


## The top of the rock straight below this point (feet): the ground, or the
## top of an obstacle he's over.
func height_ft_at(pos_ft: Vector3) -> float:
	var p := to_local_ft(pos_ft)
	var top := 0.0
	for s in shapes:
		var t := _top_of(s, p)
		if t <= p.y + 1.0:
			top = maxf(top, t)
	return top


## The top surface of one shape above (x, z), or -INF if it isn't there.
func _top_of(s: Dictionary, p: Vector3) -> float:
	match String(s.kind):
		"cone":
			var b: Vector3 = s.base
			if Vector2(p.x - b.x, p.z - b.z).length() <= float(s.r_top):
				return b.y + float(s.height)
		"ellipsoid":
			var c: Vector3 = s.center
			var r3: Vector3 = s.radii
			var k := 1.0 - pow((p.x - c.x) / r3.x, 2.0) - pow((p.z - c.z) / r3.z, 2.0)
			if k > 0.0:
				return c.y + r3.y * sqrt(k)
		"box":
			var q := Basis(Vector3.UP, -deg_to_rad(float(s.yaw_deg))) * (p - Vector3(s.center))
			var hh: Vector3 = s.half
			if absf(q.x) <= hh.x and absf(q.z) <= hh.z:
				return Vector3(s.center).y + hh.y
	return -INF


func height_ft_quick(x_ft: float, z_ft: float) -> float:
	return height_ft_at(Vector3(x_ft, 100000.0, z_ft))


func height_m_at(pos_m: Vector3) -> float:
	return height_ft_at(pos_m / FT) * FT


## Which way the ground faces here. (Measured each way on the side that
## carries on from the point itself, so at the edge of a cliff top the ground
## still faces up - not toward the drop, which would read as a wall in front
## of him and stop him at the edge.)
func normal_at(pos_ft: Vector3) -> Vector3:
	var s := 3.0
	var h := height_ft_at(pos_ft)
	var gx := _gentler(height_ft_at(pos_ft + Vector3(s, 0, 0)) - h, h - height_ft_at(pos_ft - Vector3(s, 0, 0)))
	var gz := _gentler(height_ft_at(pos_ft + Vector3(0, 0, s)) - h, h - height_ft_at(pos_ft - Vector3(0, 0, s)))
	return Vector3(-gx / s, 1.0, -gz / s).normalized()


## Of the rise ahead and the rise behind, the gentler one.
func _gentler(a: float, b: float) -> float:
	return a if absf(a) < absf(b) else b


func distance_ft(pos_ft: Vector3) -> float:
	return _sdf(to_local_ft(pos_ft))


## If a ball this wide at this point is in the rock, the push that gets it
## out (feet, world); otherwise zero.
func solid_push(pos_ft: Vector3, radius_ft: float) -> Vector3:
	var p := to_local_ft(pos_ft)
	var d := _sdf(p)
	if d >= radius_ft:
		return Vector3.ZERO
	var e := 1.5
	var g := Vector3(
		_sdf(p + Vector3(e, 0, 0)) - _sdf(p - Vector3(e, 0, 0)),
		_sdf(p + Vector3(0, e, 0)) - _sdf(p - Vector3(0, e, 0)),
		_sdf(p + Vector3(0, 0, e)) - _sdf(p - Vector3(0, 0, e)))
	if g.length() < 0.0001:
		g = Vector3.UP
	return to_world_dir(g.normalized()) * (radius_ft - d)


## No written wind features here: the air is solved from the rock instead.
func wind_features() -> Dictionary:
	return {}
