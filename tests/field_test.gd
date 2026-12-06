extends Node
## Spire fields (a quick tool), on the plateau trial with no main wind (only
## the air rivers). Writes res://tests/field_report.txt and pictures.
##   1. How many spires, close pairs, short ones.
##   2. A speed map of a basin's air river from above, at its core height,
##      and just over the short spires' tops: each character is a spot 60 ft
##      across: '#' rock, ' ' outside the river, digits = speed in 5 mph steps
##      (0 = under 5, 1 = 5-10 ... 9 = 45+). Fast channels show as high digits.
##   3. Crowding: average speed through the field with and without it.
##   4. A flipping jet: sideways air behind a close pair over 30 s.
##   5. Over a short spire: speed over its top, and the downward sweep behind.
##   6. Cost of a wind look-up; pictures.

const FT := 0.3048
const MPH := 1.46667
var lines: Array[String] = []
var game
var wf
var wt
var ar


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	wf = game.wind
	wt = game.world_terrain
	ar = game.air_rivers
	wf.wind_mph = 0.0
	wf.thermals = false
	ar._read_rivers()
	var tl = wt.trial
	var shorts := 0
	for sp in tl.spires:
		if sp.top_h < tl.rim - 350.0 * FT:
			shorts += 1
	wf._posts_near(Vector2.ZERO)
	var pairs := {}
	for cell in wf._pairs_cells.values():
		for pr in cell:
			pairs[pr.mid] = pr
	lines.append("1. %d spires (%d short), %d close side-by-side pairs" % [tl.spires.size(), shorts, pairs.size()])
	# --- 2. A basin's map. (The basin nearest 30% along the main river.)
	var total: float = ar._lengths[0][ar._lengths[0].size() - 1]
	# (Where the spires are thickest along the main river.)
	var best_s := 0.0
	var most := -1
	for k in range(0, 101):
		var f: Dictionary = ar._frame(0, total * k / 100.0)
		var count := 0
		for sp in tl.spires:
			if (sp.c / FT).distance_to(f.p) < 700.0:
				count += 1
		if count > most:
			most = count
			best_s = total * k / 100.0
	lines.append("   (mapping %.0f%% along the main river, where %d spires stand within 700 ft)" % [100.0 * best_s / total, most])
	var mid: Dictionary = ar._frame(0, best_s)
	var core_y: float = mid.core
	for level in [["at the river's core height", core_y], ["200 ft higher (over the short spires)", core_y + 200.0]]:
		lines.append("2. Basin speed map %s (%.0f ft up), flowing upward on the page:" % [level[0], level[1]])
		var way: Vector2 = mid.way
		var side := Vector2(-way.y, way.x)
		for row in range(14, -15, -1):
			var line := "   "
			for col in range(-30, 31):
				var q: Vector2 = mid.p + way * row * 60.0 + side * col * 60.0
				var p3 := Vector3(q.x, level[1], q.y)
				var g: float = wt.height_ft_quick(q.x, q.y)
				if g > level[1]:
					line += "#"
					continue
				var v: Vector3 = wf.river_flow_at(p3)
				var mph := Vector2(v.x, v.z).length() / MPH
				var info: Array = wf.river_info(p3)
				if info[1] < 0:
					line += " "
				else:
					line += str(mini(int(mph / 5.0), 9))
			lines.append(line)
	# --- 3. Crowding.
	var sum_on := 0.0
	var sum_off := 0.0
	var n := 0
	for k in range(-10, 11):
		var f: Dictionary = ar._frame(0, best_s + k * 60.0)
		for u in [-0.4, -0.2, 0.0, 0.2, 0.4]:
			var p3: Vector3 = ar._place(f, u, 0.0)
			if wt.height_ft_quick(p3.x, p3.z) > p3.y:
				continue
			sum_on += Vector2(wf.river_flow_at(p3).x, wf.river_flow_at(p3).z).length()
			n += 1
	var keep: float = wf.crowd_drag
	wf.crowd_drag = 0.0
	for k in range(-10, 11):
		var f: Dictionary = ar._frame(0, best_s + k * 60.0)
		for u in [-0.4, -0.2, 0.0, 0.2, 0.4]:
			var p3: Vector3 = ar._place(f, u, 0.0)
			if wt.height_ft_quick(p3.x, p3.z) > p3.y:
				continue
			sum_off += Vector2(wf.river_flow_at(p3).x, wf.river_flow_at(p3).z).length()
	wf.crowd_drag = keep
	lines.append("3. Average speed through the basin's field: %.1f mph with crowding, %.1f without (%d spots)" % [sum_on / maxf(n, 1) / MPH, sum_off / maxf(n, 1) / MPH, n])
	# --- 4. A flipping jet (a pair inside the river).
	var found = null
	for pr in pairs.values():
		var m: Vector2 = pr.mid
		var y: float = minf(core_y, float(pr.top) - 40.0)
		if wf.river_info(Vector3(m.x, y, m.y))[1] >= 0:
			found = pr
			break
	if found != null:
		var m: Vector2 = found.mid
		var y: float = minf(core_y, float(found.top) - 40.0)
		var raw: Vector3 = wf.rivers_at(Vector3(m.x, y, m.y))
		var e := Vector2(raw.x, raw.z).normalized()
		var nn := Vector2(-e.y, e.x)
		var q: Vector2 = m + e * float(found.d) * 1.5
		var row := "4. Pair (gap %.0f ft, widths %.0f ft): sideways air 1.5 widths behind the gap, every 1.5 s (mph):" % [found.gap, found.d]
		for k in 20:
			var v: Vector3 = wf.river_flow_at(Vector3(q.x, y, q.y))
			row += " %+.0f" % (Vector2(v.x, v.z).dot(nn) / MPH)
			await _wait(1.5)
		lines.append(row)
	# --- 5. Over a short spire in the river.
	for sp in tl.spires:
		var c: Vector2 = sp.c / FT
		var top: float = sp.top_h / FT
		var R: float = sp.top_r / FT
		var info: Array = wf.river_info(Vector3(c.x, top + 40.0, c.y))
		if info[1] < 0 or info[5] < 0.6:
			continue
		var raw: Vector3 = wf.rivers_at(Vector3(c.x, top + 40.0, c.y))
		var e := Vector2(raw.x, raw.z).normalized()
		var over: Vector3 = wf.river_flow_at(Vector3(c.x, top + 30.0, c.y))
		var plain: Vector3 = wf.rivers_at(Vector3(c.x, top + 30.0, c.y))
		var row := "5. Short spire (%.0f ft wide, top %.0f ft): 30 ft over its top the river would be %.1f mph without the rocks, is %.1f mph; behind it (up/down ft/s a little below its top):" % [2.0 * R, top, Vector2(plain.x, plain.z).length() / MPH, Vector2(over.x, over.z).length() / MPH]
		for xb in [1.5, 2.5, 4.0, 6.0]:
			var q: Vector2 = c + e * R * xb
			row += " %.1f widths %+.1f," % [xb / 2.0, wf.river_flow_at(Vector3(q.x, top - 0.4 * R, q.y)).y]
		lines.append(row)
		break
	# --- 6. Cost and pictures.
	var t0 := Time.get_ticks_usec()
	for k in 2000:
		var f: Dictionary = ar._frame(0, best_s + (k % 40 - 20) * 30.0)
		wf.steady_at(ar._place(f, float(k % 7) / 7.0 - 0.5, 0.0))
	lines.append("6. wind look-up in the field: %.1f microseconds each" % ((Time.get_ticks_usec() - t0) / 2000.0))
	var cam := Camera3D.new()
	cam.far = 30000.0
	add_child(cam)
	cam.current = true
	var pm: Vector3 = ar._place(mid, 0.0, 0.0)
	var way3 := Vector3(mid.way.x, 0, mid.way.y)
	game.flight.position_ft = pm + Vector3(0, 1800, 0)
	cam.position = (pm + Vector3(0, 1800.0, 0) - way3 * 900.0) * FT
	cam.look_at(pm * FT, Vector3.UP)
	await _wait(4.0)
	_shot("field_above")
	var low: Dictionary = ar._frame(0, best_s - 900.0)
	var pl: Vector3 = ar._place(low, 0.0, 0.2)
	game.flight.position_ft = pl
	cam.position = pl * FT
	cam.look_at(ar._place(mid, 0.0, 0.0) * FT, Vector3.UP)
	await _wait(4.0)
	_shot("field_inside")
	var file := FileAccess.open("res://tests/field_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


func _shot(file_name: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % file_name))


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
