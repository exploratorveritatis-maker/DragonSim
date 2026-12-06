extends Node
## Wind-following jets, rolls and dust devils (a quick tool), on the plateau
## trial. Writes res://tests/jets_report.txt and pictures.
##   1. Corner jets round the plateau in a 12 mph west wind.
##   2. The barrier jet along the north range in a 12 mph south wind.
##   3. Rolls in a 15 mph wind: rising and sinking lanes; thermal streets.
##   4. Dust devils on the plateau top: the air round one; a glide into one.
##   5. Costs: drawing, and rebuilding the tunnels when the wind turns.

const FT := 0.3048
const MPH := 1.46667
const TL := preload("res://scripts/trial_land.gd")
var lines: Array[String] = []
var game
var fl
var sticks
var wf
var ar
var cam: Camera3D


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	wf = game.wind
	ar = game.air_rivers
	wf.direction_wander_deg = 0.0
	wf.strength_wander = 0.0
	wf.gust_strength = 0.0
	var pl: Dictionary = wf._land_features().plateau
	var C: Vector2 = pl.center
	var R: float = pl.radius_ft
	var rim: float = pl.rim_ft
	cam = Camera3D.new()
	cam.far = 30000.0
	add_child(cam)
	# --- 1. Corner jets.
	wf.wind_mph = 12.0
	wf.wind_from_deg = 45.0
	wf.thermals = false
	var rivers: Array = wf.all_rivers()
	var jets := rivers.filter(func(r): return r.get("follows_wind", false))
	lines.append("1. West wind 12 mph (toward %s): %d wind-following jets" % [str(wf.wind_direction()), jets.size()])
	for j in jets:
		var n: int = j.pts.size()
		var mid: Vector2 = j.pts[int(n / 2.0)]
		var h: float = j.core_ft[int(n / 2.0)]
		var here: Vector3 = wf.wind_at(Vector3(mid.x, h, mid.y))
		var far: Vector2 = mid - Vector2(wf.wind_direction().x, wf.wind_direction().z) * 12000.0
		var open: Vector3 = wf.wind_at(Vector3(far.x, h, far.y))
		lines.append("   jet: %d points, core %.0f ft up at its middle, %.0f ft from the plateau's middle (radius %.0f); wind there %.1f mph vs %.1f mph far upwind at that height" % [n, h, mid.distance_to(C), R, Vector2(here.x, here.z).length() / MPH, Vector2(open.x, open.z).length() / MPH])
	cam.current = true
	cam.position = Vector3(C.x, rim + 9000.0, C.y + 100.0) * FT
	cam.look_at(Vector3(C.x, rim, C.y) * FT, Vector3(0, 0, -1))
	await _wait(3.0)
	_shot("jets_corner")
	# --- 2. Barrier jet.
	wf.wind_from_deg = 315.0
	rivers = wf.all_rivers()
	jets = rivers.filter(func(r): return r.get("follows_wind", false))
	lines.append("2. South wind 12 mph (toward %s): %d wind-following jets" % [str(wf.wind_direction()), jets.size()])
	var wave: Dictionary = wf._land_features().waves[0]
	for j in jets:
		var n: int = j.pts.size()
		var mid: Vector2 = j.pts[int(n / 2.0)]
		var h: float = j.core_ft[int(n / 2.0)]
		var here: Vector3 = wf.wind_at(Vector3(mid.x, h, mid.y))
		var way: Vector2 = (j.pts[n - 1] - j.pts[0]).normalized()
		var tag := "barrier jet" if mid.distance_to(wave.center) < 6000.0 else "corner jet"
		lines.append("   %s: runs toward %s, core %.0f ft up; wind there %.1f mph (%.1f mph of it along the jet)" % [tag, str(way), h, Vector2(here.x, here.z).length() / MPH, Vector2(here.x, here.z).dot(way) / MPH])
	var bmid: Vector2 = wave.center - wave.across * 4000.0
	cam.position = Vector3(bmid.x, 6000.0, bmid.y) * FT
	cam.look_at(Vector3(wave.center.x, 800.0, wave.center.y) * FT, Vector3.UP)
	await _wait(3.0)
	_shot("jets_barrier")
	# Rebuild cost when the wind turns.
	wf.wind_from_deg = 300.0
	var worst := 0.0
	for k in 12:
		var t0 := Time.get_ticks_usec()
		if k == 0:
			wf.all_rivers()
		ar._process(0.016)
		worst = maxf(worst, (Time.get_ticks_usec() - t0) / 1000.0)
	lines.append("   when the wind turned 15 degrees, rebuilding the jets and their tunnels (spread over frames): worst frame %.1f ms" % worst)
	# --- 3. Rolls.
	wf.wind_mph = 15.0
	wf.wind_from_deg = 45.0
	wf.thermals = true
	wf.roll_power = NAN
	wf.roll_angle = NAN   # (the rolls turn slowly: line them up with the new wind at once)
	var lanes: Dictionary = wf.roll_lanes()
	var row := "3. Rolls in 15 mph (strength %.2f): rising air (ft/s) 1100 ft above the ground, across the lanes every 625 ft:" % lanes.get("strength", 0.0)
	var low: Vector2 = C + TL.EAST * (R + 9000.0)
	for k in 9:
		var p: Vector2 = low + lanes.across * (k * 625.0)
		var g: float = wf._ground_near(p.x, p.y)
		row += " %+.1f" % wf._rolls_at(Vector3(p.x, g + 1100.0, p.y), g, wf._main_full()).y
	lines.append(row)
	var rise := 0.0
	var sink := 0.0
	var nr := 0
	var ns := 0
	for j in range(-6, 7):
		for i in range(-6, 7):
			var spot: PackedFloat32Array = wf._thermal_spot(i, j)
			if spot[3] < 0.3:
				continue
			var y := Vector2(spot[0], spot[1]).dot(lanes.across)
			var f: float = wf._street_factor(Vector2(spot[0], spot[1]), wf._main_full())
			if sin(TAU * y / wf.roll_spacing_ft) > 0.5:
				rise += f
				nr += 1
			elif sin(TAU * y / wf.roll_spacing_ft) < -0.5:
				sink += f
				ns += 1
	lines.append("   thermal streets: thermals in rising lanes %.2fx strength on average (%d), in sinking lanes %.2fx (%d)" % [rise / maxf(nr, 1), nr, sink / maxf(ns, 1), ns])
	var eye3: Vector2 = low - lanes.way * 3000.0
	var g3: float = wf._ground_near(eye3.x, eye3.y)
	cam.position = Vector3(eye3.x, g3 + 2600.0, eye3.y) * FT
	var look3: Vector2 = low + lanes.way * 4000.0
	cam.look_at(Vector3(look3.x, g3 + 800.0, look3.y) * FT, Vector3.UP)
	game.flight.position_ft = Vector3(eye3.x, g3 + 2600.0, eye3.y)
	await _wait(3.0)
	_shot("jets_lanes")
	# --- 4. Dust devils.
	wf.wind_mph = 6.0
	var devils: Array = wf.dust_devils_near(Vector3(C.x, rim, C.y), R)
	lines.append("4. Dust devils going on the plateau top now: %d" % devils.size())
	if not devils.is_empty():
		var d: Dictionary = devils[0]
		for k in devils:
			if k.power > d.power:
				d = k
		var dc: Vector2 = d.center
		var dg: float = d.ground_ft
		# (The wind keeps the devils near the dragon: bring him over.)
		fl.restart()
		fl.position_ft = Vector3(dc.x - 600.0, dg + 600.0, dc.y)
		await _wait(0.2)
		wf._devils_when = -INF
		row = "   the strongest (power %.2f): 300 ft up, rising / spinning (ft/s) at distance from its middle:" % d.power
		for r in [0.0, 22.0, 45.0, 90.0, 180.0]:
			var p := Vector3(dc.x + r, dg + 300.0, dc.y)
			var dv: Vector3 = wf._devils_at(p, dg, wf._main_full())
			row += " %d ft %+.1f / %.1f," % [int(r), dv.y, Vector2(dv.x, dv.z).length()]
		lines.append(row)
		# A glide into it.
		var start := Vector3(dc.x - 250.0, dg + 400.0, dc.y)
		fl.restart()
		fl.position_ft = start
		fl.attitude = Basis(Vector3.UP, atan2(1.0, 0.0))
		fl.velocity = Vector3(1.0, 0.0, 0.0) * 30.0 * MPH
		sticks._cruise_mph = 30.0
		await _wait(1.0)
		var h0: float = fl.position_ft.y
		var most := 0.0
		var t := 0.0
		while t < 3.0:
			await _wait(0.1)
			t += 0.1
			most = maxf(most, fl.velocity.y)
		lines.append("   flying through it at 30 mph: climbed %+.0f ft over 4 s, rising up to %.1f ft/s" % [fl.position_ft.y - h0 + 0.0, most])
		cam.position = Vector3(dc.x - 1500.0, dg + 500.0, dc.y - 900.0) * FT
		cam.look_at(Vector3(dc.x, dg + 500.0, dc.y) * FT, Vector3.UP)
		fl.position_ft = Vector3(dc.x - 1500.0, dg + 500.0, dc.y - 900.0)
		await _wait(3.0)
		_shot("jets_devil")
	# --- 5. Cost.
	var cost := 0.0
	for k in 10:
		var t1 := Time.get_ticks_usec()
		ar._process(0.016)
		cost += (Time.get_ticks_usec() - t1) / 1000.0
	lines.append("5. air rivers / lanes / devils drawing: %.2f ms a frame on average" % (cost / 10.0))
	var file := FileAccess.open("res://tests/jets_report.txt", FileAccess.WRITE)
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
