extends Node
## The air's free-speed tricks (a quick tool), on the plateau trial. Writes
## res://tests/boost_report.txt and pictures.
##   1. Dive boost: dive, level out, zoom up - the dive boost and its lines.
##   2. Gusts: flying into a gusty wind - the wind boost, and whether his
##      energy (height plus speed) grows faster when it's showing.
##   3. The swoop: the wind behind the east cliff (lee) by height, then a
##      climb up through the rim's layer into the wind, with and without the
##      shelter.
##   4. The convergence line at the lake's upwind shore.
##   5. Mountain waves behind the northern range.
##   6. Pictures: gust orbs filling gusts, the convergence line, the waves.

const FT := 0.3048
const MPH := 1.46667
const G := 32.174
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var fl
var sticks
var wf
var wt
var tl


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	sticks.invert_pitch = false   # (up = climb, for the test)
	wf = game.wind
	wt = game.world_terrain
	tl = wt.trial
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.thermals = false
	var C: Vector2 = tl.center / FT
	var R: float = tl.radius / FT
	var rim: float = tl.rim / FT
	# --- 1. Dive boost.
	wf.wind_mph = 0.0
	_place(Vector3(C.x, rim + 1500.0, C.y), TL.EAST, 50.0)
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	var line := "1. DIVE BOOST (time: airspeed mph, nose deg, dive boost mph, orange lines showing):"
	for step in [["dive", Vector2(0, -1), 3.0], ["level", Vector2.ZERO, 2.0], ["zoom up", Vector2(0, 1), 2.0], ["let go", Vector2.ZERO, 4.0]]:
		line += "\n   %s:" % step[0]
		var t := 0.0
		while t < step[2]:
			await _hold(step[1], Vector2.ZERO, 0.5)
			t += 0.5
			line += " %.1fs %.0f mph %+.0f deg boost %.1f (%d)," % [t, fl.air_velocity.length() / MPH, fl.pitch_deg, fl.dive_boost_mph, _showing(game.dive_lines)]
	lines.append(line)
	# --- 2. Gusts.
	wf.wind_mph = 15.0
	wf.wind_from_deg = 45.0
	wf.gust_strength = 0.35
	lines.append("wind blowing toward %s (from the west = toward +x +z... east is (0.71, -0.71))" % str(wf.wind_direction()))
	_place(Vector3(C.x, rim + 600.0, C.y) + Vector3(TL.EAST.x, 0, TL.EAST.y) * 2000.0, TL.WEST, 45.0)
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	var t2 := 0.0
	var e_last := _energy()
	var boosted := Vector2.ZERO   # (energy change, seconds)
	var plain := Vector2.ZERO
	var most := 0.0
	var shown := 0.0
	while t2 < 20.0:
		await _wait(0.1)
		t2 += 0.1
		var e := _energy()
		if fl.wind_boost_mph > 3.0:
			boosted += Vector2(e - e_last, 0.1)
		elif fl.wind_boost_mph < 1.0:
			plain += Vector2(e - e_last, 0.1)
		e_last = e
		most = maxf(most, fl.wind_boost_mph)
		if fl.wind_boost_mph > game.wind_lines.boost_from_mph:
			shown += 0.1
	lines.append("2. GUSTS (15 mph wind, flying into it 20 s): wind boost up to %.1f mph, lines showing %.0f%% of the time; his energy (height + speed, as feet of height) changed %+.1f ft/s while boosted over 3 mph (%.1f s), %+.1f ft/s while under 1 mph (%.1f s)" % [most, 100.0 * shown / 20.0, boosted.x / maxf(boosted.y, 0.01), boosted.y, plain.x / maxf(plain.y, 0.01), plain.y])
	# --- 3. The swoop behind the east cliff.
	wf.gust_strength = 0.0
	var east_face := _face_point(C, TL.EAST, R)
	var lee: Vector2 = east_face + TL.EAST * 400.0
	var row := "3. SWOOP: wind speed 400 ft behind the east cliff (lee), by height from the rim:"
	for dh in [-300.0, -150.0, -60.0, -30.0, 0.0, 30.0, 60.0, 150.0, 300.0]:
		var w: Vector3 = wf.wind_at(Vector3(lee.x, rim + dh, lee.y))
		row += " %+d ft %.1f mph," % [int(dh), Vector2(w.x, w.z).length() / MPH]
	lines.append(row)
	for shelter in [0.8, 0.0]:
		wf.lee_shelter = shelter
		var start: Vector2 = east_face + TL.EAST * 500.0
		_place(Vector3(start.x, rim - 60.0, start.y), TL.WEST, 70.0)
		await _hold(Vector2.ZERO, Vector2.ZERO, 0.3)
		var e0 := _energy()
		var peak := 0.0
		var t3 := 0.0
		while t3 < 3.0:
			await _hold(Vector2(0, 1.0), Vector2.ZERO, 0.1)
			t3 += 0.1
			peak = maxf(peak, fl.wind_boost_mph)
		lines.append("   climbing upwind out of the lee through the rim (shelter %.1f): now %+.0f ft from the rim, %.0f mph; wind boost peak %.1f mph; energy %+.0f ft" % [shelter, fl.position_ft.y - rim, fl.air_velocity.length() / MPH, peak, _energy() - e0])
	wf.lee_shelter = 0.8
	# --- 4. The convergence line.
	wf.wind_mph = 10.0
	var f: Dictionary = wt.wind_features()
	var lake: Dictionary = f.water[0]
	var lc: Vector2 = lake.center
	var lr: float = lake.radius_ft
	var wd: Vector3 = wf.wind_direction()
	var up_dir := -Vector2(wd.x, wd.z)   # toward the shore the wind comes from
	for side in [["upwind shore (breeze meets the wind head-on)", up_dir], ["downwind shore", -up_dir]]:
		row = "4. LAKE, 10 mph wind, %s - rising air (ft/s) 300 ft up, by distance from the middle (x lake radius):" % side[0]
		for q in [1.0, 1.1, 1.2, 1.3, 1.4, 1.5, 1.7]:
			var p: Vector2 = lc + side[1] * lr * q
			var g: float = wt.height_ft_at(Vector3(p.x, 0, p.y))
			row += " %.1f: %+.1f," % [q, wf.steady_at(Vector3(p.x, g + 300.0, p.y)).y]
		lines.append(row)
	var p13: Vector2 = lc + up_dir * lr * 1.3
	var g13: float = wt.height_ft_at(Vector3(p13.x, 0, p13.y))
	row = "   on the line (1.3), by height:"
	for h in [100.0, 300.0, 600.0, 1200.0, 2000.0]:
		row += " %d ft %+.1f," % [int(h), wf.steady_at(Vector3(p13.x, g13 + h, p13.y)).y]
	lines.append(row)
	# --- 5. Mountain waves.
	wf.wind_mph = 15.0
	wf.wind_from_deg = 135.0
	var wv: Dictionary = f.waves[0]
	var mc: Vector2 = wv.center
	wd = wf.wind_direction()
	lines.append("5. MOUNTAIN WAVES, 15 mph wind toward %s (range across %s, top %d ft):" % [str(wd), str(wv.across), int(wv.top_ft)])
	for h in [1500.0, 3000.0, 5000.0, 8000.0]:
		row = "   %d ft up, rising air (ft/s) by distance downwind of the crest:" % int(h)
		for d in range(0, 20001, 2000):
			var p: Vector2 = mc + Vector2(wd.x, wd.z) * float(d)
			row += " %dk %+.1f," % [int(d / 1000.0), wf.steady_at(Vector3(p.x, h, p.y)).y]
		lines.append(row)
	# --- 6. Pictures and costs.
	var cam := Camera3D.new()
	cam.far = 20000.0
	add_child(cam)
	cam.current = true
	# Gusts over the plateau.
	wf.wind_from_deg = 45.0
	wf.gust_strength = 0.35
	var from: Vector2 = C + TL.WEST * R * 0.6
	var to: Vector2 = C + TL.EAST * R * 0.3
	cam.position = Vector3(from.x, rim + 120.0, from.y) * FT
	cam.look_at(Vector3(to.x, rim + 60.0, to.y) * FT, Vector3.UP)
	await _wait(8.0)
	var go = game.gust_orbs
	var fills := 0
	for o in go._orbs:
		if o.fill:
			fills += 1
	await _wait(3.0)
	var cost := 0.0
	var t_draw := Time.get_ticks_usec()
	go._draw(cam.global_position / FT)
	var draw_ms := (Time.get_ticks_usec() - t_draw) / 1000.0
	for k in 8:
		var t0 := Time.get_ticks_usec()
		go._process(0.016)
		cost += (Time.get_ticks_usec() - t0) / 1000.0
	lines.append("6. gust orbs: %d at fronts, %d filling gusts; one update %.2f ms on average, of which drawing %.2f ms; filling orbs %s" % [go._orbs.size() - fills, fills, cost / 8.0, draw_ms, str(go.fill_stats)])
	_shot("boost_gusts")
	# The convergence line, from over the lake looking at the upwind shore.
	wf.gust_strength = 0.0
	wf.wind_mph = 10.0
	var eye4: Vector2 = lc - up_dir * lr * 0.3
	cam.position = Vector3(eye4.x, lake.level_ft + 400.0, eye4.y) * FT
	cam.look_at(Vector3(p13.x, g13 + 300.0, p13.y) * FT, Vector3.UP)
	await _wait(10.0)
	_shot("boost_convergence")
	# The waves, from the side.
	wf.wind_mph = 15.0
	wf.wind_from_deg = 135.0
	var mid: Vector2 = mc + Vector2(wd.x, wd.z) * 6000.0
	var side_dir := Vector2(-wd.z, wd.x)
	var eye5: Vector2 = mid + side_dir * 9000.0
	cam.position = Vector3(eye5.x, 3500.0, eye5.y) * FT
	cam.look_at(Vector3(mid.x, 3000.0, mid.y) * FT, Vector3.UP)
	await _wait(12.0)
	_shot("boost_waves")
	var file := FileAccess.open("res://tests/boost_report.txt", FileAccess.WRITE)
	file.store_string("\n".join(lines))
	file.close()
	get_tree().quit()


## His energy as feet of height: his height plus the height his airspeed
## could climb.
func _energy() -> float:
	var v: float = fl.air_velocity.length()
	return fl.position_ft.y + v * v / (2.0 * G)


## How many of a set of speed lines are showing.
func _showing(sl) -> int:
	var n := 0
	for i in sl.count:
		if sl._live[i] == 1:
			n += 1
	return n


func _shot(file_name: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % file_name))


func _face_point(c: Vector2, dir: Vector2, r: float) -> Vector2:
	var rim: float = tl.rim / FT
	var d := r + 1500.0
	while d > r - 1500.0:
		var p: Vector2 = c + dir * d
		if wt.height_ft_at(Vector3(p.x, 0, p.y)) > rim - 100.0:
			return p
		d -= 5.0
	return c + dir * r


func _place(p: Vector3, facing: Vector2, mph: float) -> void:
	fl.restart()
	sticks._hovering = false
	sticks._hover_sinking = false
	sticks._hover_catch = false
	fl.position_ft = p
	var ang := atan2(facing.x, facing.y)
	fl.attitude = Basis(Vector3.UP, ang)
	fl.velocity = Vector3(facing.x, 0.0, facing.y) * mph * MPH
	sticks._cruise_mph = mph


func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99
	await _wait(seconds)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
