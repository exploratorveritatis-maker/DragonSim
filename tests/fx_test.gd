extends Node
## Effects check (a quick tool): screenshots of the wind arrow, the speed
## lines at speed, and the current streaks (with gusts made strongly up and
## down so they show, since there are no thermals yet). Writes
## res://tests/fx_*.png and fx_report.txt, then closes.

const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	fl = game.flight
	sticks = game.sticks
	var wind = game.wind
	wind.wind_mph = 14.0
	wind.wind_from_deg = 300.0
	wind.direction_wander_deg = 0.0
	fl.restart()
	# Fast, for the speed lines.
	var t := 0.0
	while fl.air_velocity.length() / MPH < 95.0 and t < 12.0:
		await _hold(Vector2.ZERO, Vector2(0, 1), 0.05)
		t += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	_shot("fx_fast")
	# Yawing hard at speed (right stick sideways): the lines should swing
	# round with his nose.
	await _hold(Vector2.ZERO, Vector2(1, 0), 1.5)
	_shot("fx_yaw")
	# Check every showing line's long axis lines up with his nose.
	var worst := 0.0
	var shown := 0
	for i in game.speed_lines.count:
		if game.speed_lines._live[i] == 1:
			var b: Basis = game.speed_lines._mm.get_instance_transform(i).basis
			# (A line has no front or back, so pointing exactly backwards counts as lined up.)
			var off := rad_to_deg(b.z.normalized().angle_to(fl.nose_dir))
			worst = maxf(worst, minf(off, 180.0 - off))
			shown += 1
	lines.append("yaw: %d lines; the worst is %.1f deg off his nose; his heading %.0f" % [shown, worst, fl.heading_deg])
	lines.append("yaw: heading %.0f, nose vs path %+.0f deg (sideslip)" % [fl.heading_deg, rad_to_deg(fl.nose_dir.signed_angle_to(fl.air_velocity.normalized(), Vector3.UP))])
	lines.append("fast: airspeed %.0f mph, wind %.0f mph from %s" % [fl.air_velocity.length() / MPH, fl.wind_ft.length() / MPH, game._wind_note()])
	# Slow (no speed lines), with strong up-and-down gusts for the streaks.
	wind.gust_strength = 1.2
	wind.gust_vertical = 1.0
	wind.wind_mph = 25.0
	fl.restart()
	await _wait(3.0)
	_shot("fx_currents")
	var n := 0
	for i in game.wind_streaks.count:
		if game.wind_streaks._age[i] >= 0.0:
			n += 1
	lines.append("currents: %d of %d streaks showing; airspeed %.0f mph" % [n, game.wind_streaks.count, fl.air_velocity.length() / MPH])
	var f := FileAccess.open("res://tests/fx_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _shot(name_: String) -> void:
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://tests/%s.png" % name_))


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
