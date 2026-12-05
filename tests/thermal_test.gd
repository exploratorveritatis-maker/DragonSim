extends Node
## Thermals, lake and waterfall air check (a quick tool), on the plateau
## trial with a steady 5 mph west wind and no gusts. Writes
## res://tests/thermal_report.txt (and a picture over the valley).

const FT := 0.3048
const MPH := 1.46667
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var wf
var wt
var tl


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	add_child(game)
	await get_tree().process_frame
	wf = game.wind
	wt = game.world_terrain
	tl = wt.trial
	wf.wind_mph = 5.0
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.gust_strength = 0.0
	wf.wind_from_deg = 45.0
	# --- Thermal spots over the land.

	var good := 0
	var water := 0
	var active := 0
	var best_key := Vector2i.ZERO
	var best_power := 0.0
	var by_kind := {"plateau top": [], "canyon floors": [], "lowland": []}
	var rim_ft: float = tl.rim / FT
	for j in range(-6, 9):
		for i in range(-7, 7):
			var spot: PackedFloat32Array = wf._thermal_spot(i, j)
			var gd: float = spot[3]
			if wf._over_water(spot[0], spot[1]):
				water += 1
			if gd > 0.3:
				good += 1
			var kind := "lowland"
			if spot[2] > rim_ft - 30.0:
				kind = "plateau top"
			elif spot[2] < rim_ft - 300.0 and Vector2(spot[0], spot[1]).distance_to(tl.center / FT) < tl.radius / FT:
				kind = "canyon floors"
			by_kind[kind].append(gd)
			var life: float = wf.thermal_life_seconds
			var period: float = life + wf.thermal_quiet_seconds * (0.5 + wf._hash(i, j, 3))
			var t: float = fposmod(wf.time_s + wf._hash(i, j, 4) * period, period)
			if t < life and gd > 0.02:
				active += 1
				var pw: float = pow(sin(PI * t / life), 0.7) * lerpf(0.6, 1.2, wf._hash(i, j, 5)) * gd
				if pw > best_power:
					best_power = pw
					best_key = Vector2i(i, j)
	lines.append("thermal spots looked at: %d; good ground (over 0.3): %d; over the lake: %d; rising right now: %d" % [14 * 15, good, water, active])
	for k in by_kind:
		var arr: Array = by_kind[k]
		var avg := 0.0
		for v in arr:
			avg += v
		lines.append("  %s: %d spots, average ground quality %.2f" % [k, arr.size(), avg / maxi(arr.size(), 1)])
	# --- The strongest thermal right now, from the ground up.
	var bs: PackedFloat32Array = wf._thermal_spot(best_key.x, best_key.y)
	lines.append("strongest thermal now (power %.2f) at ground %d ft:" % [best_power, int(bs[2])])
	var mid500 := Vector2(bs[0], bs[1])
	for above in [30.0, 150.0, 500.0, 1000.0, 2000.0, 3000.0]:
		# (Searching sideways for its middle at this height, since it leans.)
		var best_up := -INF
		var at := Vector2.ZERO
		for dz in range(-12, 13):
			for dx in range(-12, 13):
				var p := Vector2(bs[0] + dx * 150.0, bs[1] + dz * 150.0)
				var w: Vector3 = wf.wind_at(Vector3(p.x, bs[2] + above, p.y))
				if w.y > best_up:
					best_up = w.y
					at = p
		if above == 500.0:
			mid500 = at
		lines.append("  %d ft up: rising %.1f ft/s at its middle, %d ft downwind of where it starts" % [int(above), best_up, int((at - Vector2(bs[0], bs[1])).dot(TL.EAST))])
	# Across it at 1000 ft, to see the core and the sinking ring.
	var row := "  across it at 500 ft (every 100 ft):"
	for k in range(-12, 13):
		var w2: Vector3 = wf.wind_at(Vector3(mid500.x + k * 100.0, bs[2] + 500.0, mid500.y))
		row += " %+.1f" % w2.y
	lines.append(row)
	# Its life: strength at its middle, 500 ft up, every 30 s for 8 minutes.
	var start: float = wf.time_s
	row = "  over 8 minutes, 500 ft up (every 30 s):"
	for k in 17:
		wf.time_s = start + k * 30.0
		var w3: Vector3 = wf.wind_at(Vector3(mid500.x, bs[2] + 500.0, mid500.y))
		row += " %.1f" % w3.y
	wf.time_s = start
	lines.append(row)
	# --- The lake.
	var f: Dictionary = wt.wind_features()
	var lake: Dictionary = f.water[0]
	var lc: Vector2 = lake.center
	var lr: float = lake.radius_ft
	var level: float = lake.level_ft
	lines.append("lake (%.0f ft across):" % (lr * 2.0))
	_probe("  middle, 200 ft over the water", Vector3(lc.x, level + 200.0, lc.y))
	var out := Vector2(0, -1)
	var sh: Vector2 = lc + out * lr * 1.1
	_probe("  just past the shore, 30 ft up (breeze blows away from the lake)", Vector3(sh.x, wt.height_ft_at(Vector3(sh.x, 0, sh.y)) + 30.0, sh.y), out)
	var cv: Vector2 = lc + out * lr * 1.35
	_probe("  a little inland, 300 ft up (where the breeze meets the land)", Vector3(cv.x, wt.height_ft_at(Vector3(cv.x, 0, cv.y)) + 300.0, cv.y), out)
	# --- The waterfall.
	var fall: Dictionary = f.downdrafts[0]
	var fc: Vector2 = fall.center
	lines.append("waterfall downdraft (from %d ft down to %d ft):" % [int(fall.top_ft), int(fall.bottom_ft)])
	_probe("  beside it, halfway down", Vector3(fc.x, (fall.top_ft + fall.bottom_ft) * 0.5, fc.y))
	var bt: Vector2 = fc + Vector2(0, 1) * float(fall.radius_ft) * 1.6
	_probe("  at the bottom, 200 ft out, 40 ft up (rushing out)", Vector3(bt.x, fall.bottom_ft + 40.0, bt.y), Vector2(0, 1))
	# A picture of the strongest thermal's streaks, from 1500 ft off to one side.
	var cam := Camera3D.new()
	cam.far = 12000.0
	add_child(cam)
	cam.current = true
	var mid := Vector3(mid500.x, bs[2] + 700.0, mid500.y) * FT
	cam.position = mid + Vector3(TL.SOUTH.x, 0.0, TL.SOUTH.y) * 1500.0 * FT + Vector3(0, 150.0 * FT, 0)
	cam.look_at(mid, Vector3.UP)
	var t := 0.0
	while t < 5.0:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/thermal.png"))
	var file := FileAccess.open("res://tests/thermal_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _probe(label: String, p: Vector3, away := Vector2.ZERO) -> void:
	var w: Vector3 = wf.wind_at(p)
	var flat := Vector2(w.x, w.z)
	var row := "%s: up %+.1f ft/s, sideways %.1f mph" % [label, w.y, flat.length() / MPH]
	if away != Vector2.ZERO:
		row += " (%.1f mph of it outward)" % (flat.dot(away) / MPH)
	lines.append(row + ", rough %.2f" % wf.last_rough)
