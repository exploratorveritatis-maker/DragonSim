extends Node
## Hover descent check (a quick tool): on the test hills with the touch sticks.
##   1. Brake held the whole time from flying: does he stop, then drop?
##   2. From a hover, the brake pulled part way (30%, 60%) and all the way,
##      held until he lands: how fast he comes down, and how he lands.
##   3. From a hover, a 2-second drop, then let go: where he ends up.
## Times are game time. Writes res://tests/descent_report.txt.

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
	if game.get("wind") != null:
		game.wind.wind_mph = 0.0
	# --- 1. Brake held from flying.
	await _restart()
	var line := "1. BRAKE HELD from flying (height above ground, sinking, across mph, hovering/dropping):"
	var t := 0.0
	var mark := 0.0
	while t < 14.0:
		_set_sticks(Vector2.ZERO, Vector2(0, -1))
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if t >= mark:
			line += "\n   %4.1fs %4.0f ft, %+5.1f ft/s, %4.1f mph%s%s" % [t, fl.height_above_ground_ft, fl.velocity.y, _across(), " hovering" if sticks._hovering else "", " DROPPING" if sticks._hover_sinking else ""]
			mark += 1.0
		if fl.on_ground:
			line += "\n   landed at %.1fs: %.1f ft/s down -> %s" % [t, fl.last_touchdown_fps, fl.last_landing]
			break
	lines.append(line)
	# --- 2. Pull part way, from a hover.
	for pull in [0.3, 0.5, 0.7, 1.0]:
		await _to_hover(120.0)
		line = "2. From a hover %.0f ft up, brake pulled %d%%:" % [fl.height_above_ground_ft, int(pull * 100)]
		t = 0.0
		mark = 0.0
		while t < 40.0:
			_set_sticks(Vector2.ZERO, Vector2(0, -pull))
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t >= mark:
				line += " | %.0fs %.0f ft %+.1f ft/s" % [t, fl.height_above_ground_ft, fl.velocity.y]
				if mark == 3.0:
					line += " (asked %.1f ft/s%s)" % [sticks.pen.hover_sink_fps, ", dropping" if sticks._hover_dropping else ""]
				mark += 1.0
			if fl.on_ground:
				break
		line += " || %s at %.1fs: %.1f ft/s down -> %s" % ["landed" if fl.on_ground else "still up", t, fl.last_touchdown_fps, fl.last_landing]
		lines.append(line)
	# --- 3. Drop for 2 s, then let go.
	for drop in [[1.0, 2.0], [0.5, 3.0]]:
		await _to_hover(120.0)
		var h0: float = fl.height_above_ground_ft
		await _hold(Vector2(0, -drop[0]), drop[1])
		line = "3. From a hover %.0f ft up, brake %d%% for %.0f s (now %.0f ft, %+.1f ft/s), then let go:" % [h0, int(drop[0] * 100), drop[1], fl.height_above_ground_ft, fl.velocity.y]
		t = 0.0
		mark = 0.0
		while t < 10.0:
			_set_sticks(Vector2.ZERO, Vector2.ZERO)
			await get_tree().process_frame
			t += minf(get_process_delta_time(), 0.05)
			if t >= mark:
				line += " | %.1fs %.0f ft %+.1f" % [t, fl.height_above_ground_ft, fl.velocity.y]
				mark += 0.5
		lines.append(line)
	# --- 4. Hovering low: does he hold the height, or rise?
	for h in [15.0, 30.0]:
		await _to_hover(h)
		line = "4. Hovering %.0f ft up, sticks let go:" % fl.height_above_ground_ft
		for k in 8:
			await _hold(Vector2.ZERO, 1.0)
			line += " %.0f" % fl.height_above_ground_ft
		lines.append(line)
	var f := FileAccess.open("res://tests/descent_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


## Brings him to a hover about this high above the ground: restarts, brakes
## to a stop, lets go, then works him up or down to the height.
func _to_hover(above_ft: float) -> void:
	await _restart()
	var t := 0.0
	while not sticks._hovering and t < 20.0:
		await _hold(Vector2(0, -1), 0.1)
		t += 0.1
	await _hold(Vector2.ZERO, 1.5)
	# (Straight to the height, then hold it there.)
	fl.position_ft.y = fl.ground_here_ft + fl.hips_above_ground_ft + above_ft
	fl.velocity = Vector3.ZERO
	sticks._hover_height = fl.position_ft.y
	sticks._hover_sinking = false
	sticks._hover_catch = false
	await _hold(Vector2.ZERO, 2.0)


func _across() -> float:
	return Vector2(fl.air_velocity.x, fl.air_velocity.z).length() / MPH


func _hold(r: Vector2, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		_set_sticks(Vector2.ZERO, r)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)


func _restart() -> void:
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._cruise_trim = 0.0
	sticks._roll_armed = true
	sticks._level_left = 0.0
	sticks._hovering = false
	sticks._hover_catch = false
	sticks._hover_sinking = false
	sticks._hover_dropping = false
	fl.restart()
	await _wait(0.3)


func _set_sticks(l: Vector2, r: Vector2) -> void:
	sticks._left.value = l
	sticks._left.finger = 0 if l != Vector2.ZERO else -99
	sticks._right.value = r
	sticks._right.finger = 1 if r != Vector2.ZERO else -99


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
