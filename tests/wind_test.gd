extends Node
## Wind check (a quick tool, not part of the game), with the touch sticks:
## flying into, with and across a steady 10 mph wind, hovering in it, gusts,
## and the readout; plus a screenshot with the wind streaks. Game time.
## Writes res://tests/wind_report.txt and wind.png, then closes.

const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var wind


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	sticks.invert_pitch = false
	wind = game.wind
	# Steady wind for measuring: no drifting, no gusts.
	wind.direction_wander_deg = 0.0
	wind.strength_wander = 0.0
	wind.gust_strength = 0.0
	wind.wind_mph = 10.0
	for c in [["HEADWIND (from 12 o'clock)", 0.0], ["TAILWIND (from 6)", 180.0], ["CROSSWIND (from his right, 3)", 90.0]]:
		wind.wind_from_deg = c[1]
		await _restart()
		await _wait(6.0)
		var g: Vector3 = fl.velocity
		var a: Vector3 = fl.air_velocity
		var drift := rad_to_deg(Vector2(a.x, a.z).angle_to(Vector2(g.x, g.z)))
		lines.append("%s: airspeed %.1f mph, over the ground %.1f mph, path %+.0f deg off his heading; wind here %.1f mph; readout says '%s'" % [c[0], a.length() / MPH, Vector2(g.x, g.z).length() / MPH, drift, fl.wind_ft.length() / MPH, game._wind_note()])
	# Hovering in a 10 mph wind from his right: braked to a stop in the air.
	wind.wind_from_deg = 90.0
	await _restart()
	var t := 0.0
	while Vector2(fl.air_velocity.x, fl.air_velocity.z).length() / MPH > 1.0 and t < 15.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.05)
		t += 0.05
	var p0: Vector3 = fl.position_ft
	var y0: float = fl.position_ft.y
	await _hold(Vector2.ZERO, Vector2.ZERO, 5.0)
	var moved: Vector3 = fl.position_ft - p0
	lines.append("HOVER in a 10 mph wind (braked to a stop in %.1f s): over 5 s carried %.0f ft (%.1f mph) - wind is %.1f mph here; airspeed %.1f mph; height %+.1f ft; hovering %s" % [t, Vector2(moved.x, moved.z).length(), Vector2(moved.x, moved.z).length() / 5.0 / MPH, fl.wind_ft.length() / MPH, fl.air_velocity.length() / MPH, fl.position_ft.y - y0, str(sticks._hovering)])
	# No wind: the hover as before.
	wind.enabled = false
	await _restart()
	t = 0.0
	while Vector2(fl.air_velocity.x, fl.air_velocity.z).length() / MPH > 1.0 and t < 15.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.05)
		t += 0.05
	p0 = fl.position_ft
	await _hold(Vector2.ZERO, Vector2.ZERO, 5.0)
	moved = fl.position_ft - p0
	lines.append("HOVER with no wind: over 5 s moved %.1f ft across, height %+.1f ft" % [Vector2(moved.x, moved.z).length(), moved.y])
	# Gusts: level flight for 10 s, with and without.
	wind.enabled = true
	for gs in [0.0, 0.35, 0.7]:
		wind.gust_strength = gs
		wind.wind_from_deg = 0.0
		await _restart()
		await _wait(2.0)
		var lo := 999.0
		var hi := 0.0
		var hlo := 999.0
		var hhi := -999.0
		var llo := 999.0
		var lhi := -999.0
		var yy: float = fl.position_ft.y
		var tt := 0.0
		while tt < 10.0:
			await get_tree().process_frame
			tt += minf(get_process_delta_time(), 0.05)
			var asp: float = fl.air_velocity.length() / MPH
			lo = minf(lo, asp)
			hi = maxf(hi, asp)
			hlo = minf(hlo, fl.position_ft.y - yy)
			hhi = maxf(hhi, fl.position_ft.y - yy)
			llo = minf(llo, fl.lean_deg)
			lhi = maxf(lhi, fl.lean_deg)
		lines.append("GUSTS %.2f (10 mph headwind), 10 s level, no sticks: airspeed %.1f to %.1f mph, height %+.1f to %+.1f ft, lean %+.0f to %+.0f" % [gs, lo, hi, hlo, hhi, llo, lhi])
	# A screenshot with the streaks, in a stronger gusty wind from the left.
	wind.gust_strength = 0.35
	wind.wind_mph = 20.0
	wind.wind_from_deg = 270.0
	await _restart()
	await _wait(3.0)
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/wind.png"))
	lines.append("SCREENSHOT: 20 mph from his left (9 o'clock), gusts 0.35; readout '%s'" % game._wind_note())
	var f := FileAccess.open("res://tests/wind_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _hold(l: Vector2, r: Vector2, seconds: float) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99
	await _wait(seconds)


func _restart() -> void:
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.0)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._cruise_trim = 0.0
	sticks._hovering = false
	sticks._level_left = 0.0
	fl.restart()
	await _wait(0.3)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
