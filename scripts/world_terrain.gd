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
	return trial.wind_features()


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
