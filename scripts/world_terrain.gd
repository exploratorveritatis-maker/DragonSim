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
## If the Terrain3D add-on is missing, has_terrain() is false and everyone
## falls back to a flat ground at height 0.
##
## Units: Godot works in meters; the rest of this game talks in feet. The
## functions here take and return feet, and say so in their names.
## ---------------------------------------------------------------------------

const FT := 0.3048
## Where the generated land is saved (and loaded from on later runs).
const DATA_DIR := "res://terrain_data"
## The Terrain3D node itself lives in this scene, so that anything you set or
## paint on it in the editor (textures, material, sample spacing) is what the
## game uses too.
const TERRAIN_SCENE := "res://scenes/terrain_edit.tscn"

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


## Builds or loads the land. Call once, after this node is in the scene.
func build(collision_target: Node3D) -> void:
	if not ClassDB.class_exists("Terrain3D"):
		push_warning("World Terrain: the Terrain3D add-on isn't loaded, so the ground is flat.")
		return
	var has_data := DirAccess.dir_exists_absolute(DATA_DIR) and DirAccess.get_files_at(DATA_DIR).size() > 0
	if ResourceLoader.exists(TERRAIN_SCENE):
		terrain = (load(TERRAIN_SCENE) as PackedScene).instantiate()
	else:
		terrain = ClassDB.instantiate("Terrain3D")
		terrain.vertex_spacing = 4.0
		terrain.free_editor_textures = false
	terrain.name = "Terrain3D"
	# (Only point it at the saved land if there is some; otherwise it starts
	# empty and _generate fills it.)
	terrain.data_directory = DATA_DIR if has_data else ""
	# Collision only near the dragon (cheap, and enough for anything he hits).
	terrain.collision_mode = 1   # Terrain3DCollision "Dynamic / Game"
	if collision_target:
		terrain.collision_target = collision_target
	add_child(terrain)
	if has_data:
		print("World Terrain: loaded the land from ", DATA_DIR)
	else:
		_generate()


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
