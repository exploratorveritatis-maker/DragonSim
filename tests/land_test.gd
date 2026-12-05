extends Node
## Plateau trial land check (a quick tool): loads the trial scene (making the
## land if needed), measures key heights, and takes pictures: a map from
## straight above (north up), the view at the start, over the canyon, down
## among the spires, and north to the mountains. Writes res://tests/land_*.png
## and land_report.txt, then closes.

const FT := 0.3048
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var wt
var tl
var cam: Camera3D


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	var t0 := Time.get_ticks_msec()
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	lines.append("scene ready in %.1f s (includes making the land if it was needed)" % ((Time.get_ticks_msec() - t0) / 1000.0))
	await _wait(1.5)
	_shot("land_start")
	wt = game.world_terrain
	tl = wt.trial
	# Heights (feet) at the places that matter.
	var C: Vector2 = tl.center
	_h("start (rim)", Vector2.ZERO)
	_h("main crack floor just past the head", Vector2(0, (tl.canyon_width_head_ft * FT * 0.5 + 60.0)))
	_h("hub floor", C)
	for s in tl.spires:
		_h("spire top (planned %d ft)" % int(s.top_h / FT), s.c)
	_h("lake middle (water at %d ft)" % int(tl.lake_level / FT), tl.lake_center)
	_h("mountain crest middle", tl.mountain_mid + TL.EAST * 1500.0)
	_h("the pass", tl.mountain_mid)
	_h("plateau edge 300 ft outside, southeast", C + TL.SE * (tl.radius + 90.0))
	# Along each river: the ground at its middle (should be about 10 ft under
	# the water) and 2 river-widths out (should be above the water).
	for ri in tl.rivers.size():
		var rv: Dictionary = tl.rivers[ri]
		var pts: PackedVector2Array = rv.pts
		var row := "river %d (%d points):" % [ri, pts.size()]
		for k in 6:
			var i := int(k / 5.0 * (pts.size() - 2))
			var p: Vector2 = pts[i]
			var dir: Vector2 = (pts[i + 1] - pts[i]).normalized().orthogonal()
			var mid_h: float = wt.height_ft_at(Vector3(p.x, 0, p.y) / FT)
			var side: Vector2 = p + dir * rv.hw * 2.0
			var bank_h: float = wt.height_ft_at(Vector3(side.x, 0, side.y) / FT)
			row += "  [water %d, middle %d, bank %d]" % [int(rv.water[i] / FT), int(mid_h), int(bank_h)]
		lines.append(row)
	# Densely, every 20 ft along each river: how often the ground in its
	# middle pokes up through the water (should be never).
	for ri in tl.rivers.size():
		var rv: Dictionary = tl.rivers[ri]
		var pts: PackedVector2Array = rv.pts
		var checked := 0
		var dry := 0
		for i in pts.size() - 1:
			var steps := int(pts[i].distance_to(pts[i + 1]) / 6.0) + 1
			for k in steps:
				var f := float(k) / steps
				var p: Vector2 = pts[i].lerp(pts[i + 1], f)
				var wl: float = lerpf(rv.water[i], rv.water[i + 1], f) / FT
				checked += 1
				var gh: float = wt.height_ft_at(Vector3(p.x, 0, p.y) / FT)
				if wl - gh < 0.5:
					dry += 1
					if dry <= 4:
						lines.append("   dry: river %d piece %d of %d, %.0f%% along it: water %.1f ft, ground %.1f ft" % [ri, i, pts.size() - 1, f * 100.0, wl, gh])
		lines.append("river %d: %d of %d points along its middle are above the water" % [ri, dry, checked])
	for ch in wt.get_children():
		if ch is MeshInstance3D:
			lines.append("water mesh %s: %d vertices at %s" % [ch.name, ch.mesh.get_faces().size(), str(ch.position)])
	var top := -INF
	for k in 41:
		var p: Vector2 = tl.mountain_mid + TL.EAST * (k - 20) * 150.0
		top = maxf(top, wt.height_ft_at(Vector3(p.x, 0, p.y) / FT))
	lines.append("highest point along the ridge: %d ft" % int(top))
	# Our own camera for the pictures.
	cam = Camera3D.new()
	cam.far = 12000.0
	add_child(cam)
	cam.current = true
	# 1. Map from above, north up.
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 11000.0
	var mid := Vector3(-800.0, 0.0, 1000.0)
	cam.position = mid + Vector3(0, 5000, 0)
	cam.look_at(mid, Vector3(TL.NORTH.x, 0, TL.NORTH.y))
	await _wait(0.6)
	_shot("land_map")
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 70.0
	# 2. High over the start, looking down the canyon.
	_look(Vector3(0, tl.rim + 350.0, -500.0), Vector3(C.x, tl.rim - 150.0, C.y + 800.0))
	await _wait(0.6)
	_shot("land_canyon")
	# 3. Down among the spires.
	if tl.spires.size() > 1:
		var s0: Vector2 = tl.spires[0].c
		var s1: Vector2 = tl.spires[1].c
		var floor_y: float = wt.height_m_at(Vector3(s0.x, 0, s0.y) + Vector3(-60, 0, -200))
		_look(Vector3(s0.x - 80.0, floor_y + 60.0, s0.y - 380.0), Vector3(s1.x, floor_y + 80.0, s1.y))
		await _wait(0.6)
		_shot("land_spires")
	# 4. From the plateau, north to the mountains and the pass.
	var from: Vector2 = C + TL.NORTH * tl.radius * 0.7
	_look(Vector3(from.x, tl.rim + 120.0, from.y), Vector3(tl.mountain_mid.x, 500.0, tl.mountain_mid.y))
	await _wait(0.6)
	_shot("land_north")
	# 5. Over the valley toward the lake.
	var vfrom: Vector2 = C + TL.SW * (tl.radius - 300.0)
	_look(Vector3(vfrom.x, tl.rim + 200.0, vfrom.y), Vector3(tl.lake_center.x, 0.0, tl.lake_center.y))
	await _wait(0.6)
	_shot("land_valley")
	# 6. Low over the valley river, close up.
	var vr: PackedVector2Array = tl.rivers[1].pts
	var va: Vector2 = vr[2]
	var vb: Vector2 = vr[5]
	_look(Vector3(va.x, 40.0, va.y), Vector3(vb.x, 5.0, vb.y))
	await _wait(0.6)
	_shot("land_river_close")
	var f := FileAccess.open("res://tests/land_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _h(label: String, p: Vector2) -> void:
	lines.append("%s: %d ft" % [label, int(wt.height_ft_at(Vector3(p.x, 0, p.y) / FT))])


func _look(from: Vector3, at: Vector3) -> void:
	cam.position = from
	cam.look_at(at, Vector3.UP)


func _shot(name_: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % name_))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
