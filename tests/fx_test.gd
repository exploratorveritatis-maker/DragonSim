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
	# Check every showing line's pieces bend the way he's turning: the
	# piece nearest him should be near his nose's direction, and pieces
	# further ahead turned further the way he's yawing.
	var sl = game.speed_lines
	lines.append("yaw: his nose swinging %.0f deg/s (smoothed, for the curve)" % rad_to_deg(sl._turn.length()))
	# A hard banked turn (left stick right) for a picture of the curve.
	await _hold(Vector2(1, 0), Vector2.ZERO, 1.5)
	_shot("fx_turn")
	# Over the next second, frame by frame: how fast his nose really swings,
	# and the rate the lines' curve is using, both averaged.
	var real := 0.0
	var used := 0.0
	var frames := 0
	var tt := 0.0
	var last: Vector3 = fl.nose_dir
	var h_start: float = fl.heading_deg
	while tt < 1.0:
		await get_tree().process_frame
		var dt := minf(get_process_delta_time(), 0.05)
		tt += dt
		# (His heading's change, so the wingbeat's little nods of the nose
		# up and down don't count as turning.)
		var flat_last := Vector3(last.x, 0.0, last.z).normalized()
		var flat_now := Vector3(fl.nose_dir.x, 0.0, fl.nose_dir.z).normalized()
		real += rad_to_deg(flat_last.angle_to(flat_now)) / dt
		used += rad_to_deg(sl._turn.length())
		last = fl.nose_dir
		frames += 1
	lines.append("turn: heading went from %.0f to %.0f in that second" % [h_start, fl.heading_deg])
	lines.append("turn: his heading really turning %.0f deg/s on average; lines' curve uses %.0f deg/s on average (%d frames)" % [real / frames, used / frames, frames])
	await _hold(Vector2.ZERO, Vector2.ZERO, 0.1)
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
