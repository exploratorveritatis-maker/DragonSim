extends Node3D
## World Terrain
## ---------------------------------------------------------------------------
## The ground he flies over, made with the Terrain3D add-on
## (addons/terrain_3d). It does three jobs:
##
##   1. Builds the land. The first time the game runs, it generates a test
##      landscape (a gentle plain where he starts, rolling hills around it,
##      mountains further out) and saves it into the project at
##      res://terrain_data/. Every run after that just loads that folder.
##      To get a fresh landscape (for example after changing the settings
##      below), delete the terrain_data folder and run again.
##      Once you turn on the Terrain3D plugin (Project > Project Settings >
##      Plugins), you can open res://scenes/terrain_edit.tscn in the editor and
##      sculpt or paint the same land by hand; the game will then load your
##      version.
##
##   2. Answers "how high is the ground here?" (height_ft_at). The flight
##      physics, the camera and the fireballs all ask this, so he lands on
##      hills, crashes into mountainsides, and the camera never dips
##      underground.
##
##   3. Keeps Terrain3D's own collision switched on around the dragon, for
##      anything that uses Godot's physics engine (later: ragdoll, crashing).
##
## THE GROUND'S LOOK (textures) is set on the Terrain3D node in
## res://scenes/terrain_edit.tscn, not here. It uses Terrain3D's automatic
## texturing ("auto shader"): grass on the flatter ground, rock on the steep
## slopes, worked out from the slope everywhere with nothing to paint. Texture
## 0 is Rock (the steep-slope texture, "Auto Base Texture"), texture 1 is Grass
## (the flat-ground texture, "Auto Overlay Texture"); "Auto Slope" on the
## node's Material sets how steep the ground has to be before the rock shows.
## You can still paint over it by hand in the editor.
## IMPORTANT: the texture images are Terrain3D's demo ones, in
## res://demo/assets/textures/ (free CC0 textures from ambientCG). Don't
## delete the demo folder, or the ground goes back to the grey checkerboard.
## Their "displacement" is set to 0 on purpose: displacement would push the
## drawn ground up and down off the true heights the physics stands him on.
##
## LAND KIND: "Test hills" is the original test landscape above. "Plateau
## trial" is the cracked-plateau landscape made by trial_land.gd (see the
## notes at the top of that file); it's saved in its own folder,
## res://terrain_trial_data/, and rebuilt by itself whenever a setting in
## trial_land.gd changes. It also adds the river and lake water, and turns on
## Terrain3D's side projection for the rock texture, so steep cliff and spire
## walls get the rock texture square-on instead of smeared up the wall.
##
## If the Terrain3D add-on is missing, has_terrain() is false and everyone
## falls back to a flat ground at height 0.
##
## Units: Godot works in meters; the rest of this game talks in feet. The
## functions here take and return feet, and say so in their names.
## ---------------------------------------------------------------------------

const FT := 0.3048
## Where the generated land is saved (and loaded from on later runs).
const DATA_DIR := "res://terrain_data"
## Where the plateau trial's land is saved.
const TRIAL_DATA_DIR := "res://terrain_trial_data"
## The settings the trial land was made with (to notice when they change).
const TRIAL_SIGNATURE_FILE := "res://terrain_trial_data/settings_signature.txt"
const TrialLandScript := preload("res://scripts/trial_land.gd")
## The Terrain3D node itself lives in this scene, so that anything you set or
## paint on it in the editor (textures, material, sample spacing) is what the
## game uses too.
const TERRAIN_SCENE := "res://scenes/terrain_edit.tscn"

## Which land to use (see LAND KIND above). The game scenes set this.
@export_enum("Test hills", "Plateau trial") var land_kind: int = 0

@export_group("Generated land (only used when terrain_data doesn't exist yet)")
## How many height samples along each side. The distance between samples is
## the Terrain3D node's Vertex Spacing (in terrain_edit.tscn: 4 m, about
## 13 ft), so 2048 samples makes a square about 5 miles across.
@export_enum("1024:1024", "2048:2048") var samples_per_side: int = 2048
## Radius of the gentle plain around the start, in feet.
@export_range(500.0, 15000.0, 100.0) var plain_radius_ft: float = 4000.0
## Height of the rolling hills, in feet (top to bottom).
@export_range(0.0, 2000.0, 10.0) var hill_height_ft: float = 250.0
## Height of the tallest mountains, in feet.
@export_range(0.0, 5000.0, 50.0) var mountain_height_ft: float = 1500.0
## Change this for a different landscape (with the same settings).
@export var land_seed: int = 3

var terrain: Node3D = null   # the Terrain3D node (null if the add-on is missing)
var trial = null             # the plateau trial's generator (trial_land.gd), when in use
## The sky obstacles set on the land (see trial_land.gd's Sky obstacles), in
## feet: islands {"kind": "island", "center" (flat), "radius", "top",
## "bottom"} (a flat top narrowing to a point underneath, like an upside-down
## cone) and boxes {"kind": "box", "center" (3D), "half" (half sizes, 3D),
## "yaw" (radians)} - the legs and top beams of arches. The flight bumps into
## them and can stand on them; the wind parts round them.
var obstacles: Array = []


## Builds or loads the land. Call once, after this node is in the scene.
func build(collision_target: Node3D) -> void:
	if not ClassDB.class_exists("Terrain3D"):
		push_warning("World Terrain: the Terrain3D add-on isn't loaded, so the ground is flat.")
		return
	var dir := DATA_DIR
	if land_kind == 1:
		dir = TRIAL_DATA_DIR
		trial = TrialLandScript.new()
		trial.name = "TrialLand"
		add_child(trial)
		trial.plan()
		_clear_trial_if_changed()
	var has_data := DirAccess.dir_exists_absolute(dir) and _region_files(dir).size() > 0
	if ResourceLoader.exists(TERRAIN_SCENE):
		terrain = (load(TERRAIN_SCENE) as PackedScene).instantiate()
	else:
		terrain = ClassDB.instantiate("Terrain3D")
		terrain.vertex_spacing = 4.0
		terrain.free_editor_textures = false
	terrain.name = "Terrain3D"
	# (Only point it at the saved land if there is some; otherwise it starts
	# empty and _generate fills it.)
	terrain.data_directory = dir if has_data else ""
	# Collision only near the dragon (cheap, and enough for anything he hits).
	terrain.collision_mode = 1   # Terrain3DCollision "Dynamic / Game"
	if collision_target:
		terrain.collision_target = collision_target
	add_child(terrain)
	if has_data:
		print("World Terrain: loaded the land from ", dir)
	elif land_kind == 1:
		_generate_trial()
	else:
		_generate()
	if land_kind == 1:
		_use_side_projection()
		trial.make_water(self)
		_set_obstacles()


## The saved land's region files in a folder.
func _region_files(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("terrain3d") and f.ends_with(".res"):
			out.append(f)
	return out


## If the trial land was saved with different settings, deletes it (only its
## own region files, in its own folder) so it gets made again.
func _clear_trial_if_changed() -> void:
	if not DirAccess.dir_exists_absolute(TRIAL_DATA_DIR):
		return
	var saved := ""
	if FileAccess.file_exists(TRIAL_SIGNATURE_FILE):
		saved = FileAccess.get_file_as_string(TRIAL_SIGNATURE_FILE)
	if saved == trial.signature():
		return
	print("World Terrain: the trial land's settings changed, so it will be made again.")
	for f in _region_files(TRIAL_DATA_DIR):
		DirAccess.remove_absolute(TRIAL_DATA_DIR.path_join(f))


## Makes the plateau trial's land and saves it (with its settings).
func _generate_trial() -> void:
	print("World Terrain: making the plateau trial land (a few seconds)...")
	var t0 := Time.get_ticks_msec()
	var n := 3072
	var spacing: float = terrain.vertex_spacing
	# The land covers 3072 points each way (about 7.6 miles at 13 ft apart),
	# placed so the mountains (north, toward -x and -z) and the valley and lake
	# (southwest, +z) both fit. (Its corner sits on Terrain3D's region grid,
	# every 256 points.)
	var x0 := -n * spacing * 0.5
	var z0 := -n * spacing / 3.0
	var heights: PackedFloat32Array = trial.generate(n, spacing, x0, z0)
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	var maps: Array[Image] = [img, null, null]
	terrain.data.import_images(maps, Vector3(x0, 0.0, z0), 0.0, 1.0)
	DirAccess.make_dir_recursive_absolute(TRIAL_DATA_DIR)
	terrain.data.save_directory(TRIAL_DATA_DIR)
	var f := FileAccess.open(TRIAL_SIGNATURE_FILE, FileAccess.WRITE)
	f.store_string(trial.signature())
	f.close()
	print("World Terrain: trial land made and saved to %s in %.1f s" % [TRIAL_DATA_DIR, (Time.get_ticks_msec() - t0) / 1000.0])


## Turns on Terrain3D's side ("vertical") projection for the rock texture,
## so it's laid on steep walls from the side. (Done in code, for this land
## only; the names are looked up, so a Terrain3D version without it just
## skips it and says so.)
func _use_side_projection() -> void:
	var done: Array[String] = []
	var mat = terrain.get("material")
	if mat != null:
		for p in mat.get_property_list():
			if "projection" in String(p.name) and p.type == TYPE_BOOL:
				mat.set(p.name, true)
				done.append("material." + String(p.name))
	var assets = terrain.get("assets")
	if assets != null:
		var list = assets.get("texture_list")
		if list != null and list.size() > 0:
			var rock = list[0]
			for p in rock.get_property_list():
				if "projection" in String(p.name) and p.type == TYPE_BOOL:
					rock.set(p.name, true)
					done.append("rock." + String(p.name))
	print("World Terrain: side projection settings turned on: ", done)


## True when the Terrain3D land is in place.
func has_terrain() -> bool:
	return terrain != null


## Ground height (feet) under a point given in feet. Off the edge of the land
## (or with no Terrain3D) it's 0.
##
## (Terrain3D stores one height per grid point, 4 m = about 13 ft apart, and
## asking it between the points gave a stair-step on steep ground - steps of 5
## to 15 ft on the mountains, which threw him off his feet. So this reads the
## four grid points around him and blends between them smoothly.)
func height_ft_at(pos_ft: Vector3) -> float:
	if terrain == null:
		return 0.0
	var c := _corners(pos_ft * FT)
	if c.is_empty():
		return 0.0
	var fx: float = c[4]
	var fz: float = c[5]
	var h := lerpf(lerpf(c[0], c[1], fx), lerpf(c[2], c[3], fx), fz)
	return h / FT


## The heights (meters) of the four grid points around a point (meters), and
## how far across the square the point is (0..1 each way):
## [near-left, near-right, far-left, far-right, across x, across z].
## Empty off the edge of the land.
func _corners(pos_m: Vector3) -> Array:
	var sp: float = terrain.vertex_spacing
	var gx := floorf(pos_m.x / sp)
	var gz := floorf(pos_m.z / sp)
	var hs: Array = []
	for dz in 2:
		for dx in 2:
			var h: float = terrain.data.get_height(Vector3((gx + dx) * sp, 0.0, (gz + dz) * sp))
			if is_nan(h):
				return []
			hs.append(h)
	hs.append(pos_m.x / sp - gx)
	hs.append(pos_m.z / sp - gz)
	return hs


## What the wind needs to know about water on this land (wind_field.gd
## reads it once): lakes, and waterfalls (their plunging cold air). Places
## are (x, z) in feet. The test hills have none.
func wind_features() -> Dictionary:
	if trial == null:
		return {}
	var f: Dictionary = trial.wind_features()
	# The wind parts round the sky obstacles as round the spires: each island
	# and each arch leg is a post with a bottom and a top.
	var posts: Array = f.get("spires", []).duplicate()
	for o in obstacles:
		if o.kind == "island":
			posts.append({"center": o.center, "radius_ft": float(o.radius) * 0.85, "top_ft": o.top, "bottom_ft": o.bottom})
		elif o.get("leg", false):
			var h: Vector3 = o.half
			var c3: Vector3 = o.center
			posts.append({"center": Vector2(c3.x, c3.z), "radius_ft": maxf(h.x, h.z) * 1.1, "top_ft": c3.y + h.y, "bottom_ft": c3.y - h.y})
	f["spires"] = posts
	return f


## Sets the planned sky obstacles on the land: works out their heights from
## the ground under them, and builds their stand-in shapes (plain rock-grey
## cones with grassy tops for islands, boxes for arches).
func _set_obstacles() -> void:
	obstacles.clear()
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.47, 0.44, 0.40)
	rock.roughness = 1.0
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.33, 0.46, 0.22)
	grass.roughness = 1.0
	var holder := Node3D.new()
	holder.name = "SkyObstacles"
	add_child(holder)
	for o in trial.obstacles:
		var c: Vector2 = o.c / FT
		var ground := height_ft_quick(c.x, c.y)
		if o.kind == "island":
			var r: float = o.r / FT
			var bottom: float = ground + float(o.above) / FT
			var top: float = bottom + float(o.thick) / FT
			obstacles.append({"kind": "island", "center": c, "radius": r, "top": top, "bottom": bottom})
			var cone := CylinderMesh.new()
			cone.top_radius = r * FT
			cone.bottom_radius = r * FT * ISLAND_TIP
			cone.height = (top - bottom) * FT
			cone.radial_segments = 9
			cone.rings = 1
			cone.material = rock
			var mi := MeshInstance3D.new()
			mi.mesh = cone
			mi.position = Vector3(c.x, (top + bottom) * 0.5, c.y) * FT
			mi.rotation.y = fposmod(c.x * 0.37 + c.y * 0.11, TAU)
			holder.add_child(mi)
			_solid(mi, cone.create_convex_shape())
			var cap := CylinderMesh.new()
			cap.top_radius = r * FT * 0.97
			cap.bottom_radius = r * FT * 0.97
			cap.height = 1.0
			cap.radial_segments = 9
			cap.material = grass
			var ci := MeshInstance3D.new()
			ci.mesh = cap
			ci.position = Vector3(c.x * FT, top * FT + 0.4, c.y * FT)
			ci.rotation.y = mi.rotation.y
			holder.add_child(ci)
		else:
			var yaw: float = o.yaw
			var across := Vector2.from_angle(yaw)
			var span: float = o.span / FT
			var high: float = o.high / FT
			var leg: float = o.leg / FT
			var lintel: float = o.lintel / FT
			# Two legs either side of the gap, and the beam across the top.
			var parts: Array = []
			for sgn: float in [-1.0, 1.0]:
				var lc := c + across * sgn * (span * 0.5 + leg * 0.5)
				var g := height_ft_quick(lc.x, lc.y)
				var base := minf(g, ground) - 20.0
				var leg_top := ground + high + lintel
				parts.append({"center": Vector3(lc.x, (base + leg_top) * 0.5, lc.y), "half": Vector3(leg * 0.5, (leg_top - base) * 0.5, leg * 0.5), "leg": true})
			parts.append({"center": Vector3(c.x, ground + high + lintel * 0.5, c.y), "half": Vector3(span * 0.5 + leg, lintel * 0.5, leg * 0.5), "leg": false})
			for part in parts:
				var box_o := {"kind": "box", "center": part.center, "half": part.half, "yaw": yaw, "leg": part.leg}
				obstacles.append(box_o)
				var bm := BoxMesh.new()
				bm.size = (part.half as Vector3) * 2.0 * FT
				bm.material = rock
				var bi := MeshInstance3D.new()
				bi.mesh = bm
				bi.position = (part.center as Vector3) * FT
				bi.rotation.y = -yaw
				holder.add_child(bi)
				var shape := BoxShape3D.new()
				shape.size = bm.size
				_solid(bi, shape)


## Gives a stand-in shape something solid for physics (his limp body after
## a crash lands on it rather than falling through).
func _solid(on: Node3D, shape: Shape3D) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	on.add_child(body)


## How narrow an island's underside comes to, as a share of its top's width.
const ISLAND_TIP := 0.15


## The top of any sky obstacle he's over (feet), if he's on or above it -
## for standing on islands and arches. -INF if none.
func obstacle_top_ft(pos_ft: Vector3) -> float:
	var best := -INF
	for o in obstacles:
		if o.kind == "island":
			if Vector2(pos_ft.x, pos_ft.z).distance_to(o.center) < float(o.radius) and pos_ft.y > float(o.top) - 25.0:
				best = maxf(best, o.top)
		else:
			var local := _box_local(pos_ft, o)
			var h: Vector3 = o.half
			if absf(local.x) < h.x and absf(local.z) < h.z and local.y > h.y - 25.0:
				var c3: Vector3 = o.center
				best = maxf(best, c3.y + h.y)
	return best


## If a ball this wide (radius, feet) at this point is inside a sky obstacle,
## the shortest push (feet) that gets it out; otherwise zero.
func obstacle_push(pos_ft: Vector3, radius_ft: float) -> Vector3:
	var push := Vector3.ZERO
	for o in obstacles:
		if o.kind == "island":
			var top: float = o.top
			var bottom: float = o.bottom
			if pos_ft.y > top + radius_ft or pos_ft.y < bottom - radius_ft:
				continue
			var rel := Vector2(pos_ft.x, pos_ft.z) - (o.center as Vector2)
			var d := rel.length()
			var k := clampf((pos_ft.y - bottom) / maxf(top - bottom, 1.0), 0.0, 1.0)
			var r_here: float = float(o.radius) * lerpf(ISLAND_TIP, 1.0, k)
			if d > r_here + radius_ft:
				continue
			# Out the side, over the top, or down past the underside -
			# whichever is shortest.
			var out := r_here + radius_ft - d
			var up := top + radius_ft - pos_ft.y
			# (The underside's height at this distance from the middle.)
			var ks := clampf((d / maxf(float(o.radius), 1.0) - ISLAND_TIP) / (1.0 - ISLAND_TIP), 0.0, 1.0)
			var down := pos_ft.y - (bottom + ks * (top - bottom)) + radius_ft
			var dir := rel / d if d > 0.01 else Vector2.RIGHT
			var best := Vector3(dir.x, 0.0, dir.y) * out
			if up < best.length():
				best = Vector3(0.0, up, 0.0)
			if down < best.length():
				best = Vector3(0.0, -down, 0.0)
			push += best
		else:
			var local := _box_local(pos_ft, o)
			var h: Vector3 = (o.half as Vector3) + Vector3.ONE * radius_ft
			var over := h - local.abs()
			if over.x <= 0.0 or over.y <= 0.0 or over.z <= 0.0:
				continue
			var lp := Vector3.ZERO
			if over.x <= over.y and over.x <= over.z:
				lp.x = over.x * signf(local.x)
			elif over.y <= over.z:
				lp.y = over.y * signf(local.y)
			else:
				lp.z = over.z * signf(local.z)
			push += Basis(Vector3.UP, -float(o.yaw)) * lp
	return push


## A point (feet) in a box obstacle's own frame: across its span (x), up
## (y), through it (z), from its middle.
func _box_local(pos_ft: Vector3, o: Dictionary) -> Vector3:
	var rel: Vector3 = pos_ft - (o.center as Vector3)
	return Basis(Vector3.UP, float(o.yaw)) * rel


## Ground height (feet) at the nearest stored point (about 13 ft apart), no
## blending: quicker, for things that only need the land's rough shape (the
## wind reading the land). Off the edge of the land it's 0.
func height_ft_quick(x_ft: float, z_ft: float) -> float:
	if terrain == null:
		return 0.0
	var h: float = terrain.data.get_height(Vector3(x_ft * FT, 0.0, z_ft * FT))
	return 0.0 if is_nan(h) else h / FT


## Ground height (meters) under a point given in meters - for things that
## work in Godot's meters (the camera, fireballs).
func height_m_at(pos_m: Vector3) -> float:
	return height_ft_at(pos_m / FT) * FT


## Which way the ground faces under a point given in feet (straight up off
## the edge of the land).
func normal_at(pos_ft: Vector3) -> Vector3:
	if terrain == null:
		return Vector3.UP
	# (Worked out from the same smooth blend as the height, so the slope he
	# runs along matches the ground he stands on.)
	var c := _corners(pos_ft * FT)
	if c.is_empty():
		return Vector3.UP
	var sp: float = terrain.vertex_spacing
	var fx: float = c[4]
	var fz: float = c[5]
	var dhdx := lerpf(c[1] - c[0], c[3] - c[2], fz) / sp
	var dhdz := (lerpf(c[2], c[3], fx) - lerpf(c[0], c[1], fx)) / sp
	return Vector3(-dhdx, 1.0, -dhdz).normalized()


## Makes the test landscape and saves it to DATA_DIR. Takes a few seconds,
## once.
func _generate() -> void:
	print("World Terrain: generating the land (first run only, a few seconds)...")
	var t0 := Time.get_ticks_msec()
	var n := samples_per_side
	var spacing: float = terrain.vertex_spacing
	var half_m := n * spacing * 0.5
	# Rolling hills: soft, layered noise.
	var hills := FastNoiseLite.new()
	hills.seed = land_seed
	hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	hills.frequency = 1.0 / 900.0          # one hill every ~900 m
	hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	hills.fractal_octaves = 4
	# Mountains: ridged noise (sharp crests, long valleys).
	var peaks := FastNoiseLite.new()
	peaks.seed = land_seed + 101
	peaks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	peaks.frequency = 1.0 / 2600.0
	peaks.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	peaks.fractal_octaves = 5
	var plain_m := plain_radius_ft * FT
	var hill_m := hill_height_ft * FT
	var peak_m := mountain_height_ft * FT
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for y in n:
		var wz := -half_m + y * spacing
		for x in n:
			var wx := -half_m + x * spacing
			var d := sqrt(wx * wx + wz * wz)
			# Hills, flattened toward the start so there's room to land.
			var hv := (hills.get_noise_2d(wx, wz) * 0.5 + 0.5) * hill_m
			hv *= lerpf(0.15, 1.0, smoothstep(0.0, plain_m, d))
			# Mountains only beyond the plain, rising with distance.
			var pv := peaks.get_noise_2d(wx, wz) * 0.5 + 0.5
			pv = pv * pv * peak_m * smoothstep(plain_m, plain_m * 2.5, d)
			var h := hv + pv + 1.0
			# Fade to flat at the very edge, so the land meets the open plain
			# beyond it instead of ending in a cliff.
			var edge := maxf(absf(wx), absf(wz))
			h *= smoothstep(half_m * 0.98, half_m * 0.88, edge)
			heights[y * n + x] = h
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	var maps: Array[Image] = [img, null, null]
	terrain.data.import_images(maps, Vector3(-half_m, 0.0, -half_m), 0.0, 1.0)
	DirAccess.make_dir_recursive_absolute(DATA_DIR)
	terrain.data.save_directory(DATA_DIR)
	print("World Terrain: land made and saved to %s in %.1f s" % [DATA_DIR, (Time.get_ticks_msec() - t0) / 1000.0])
