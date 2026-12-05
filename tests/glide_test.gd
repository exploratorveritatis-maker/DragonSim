extends Node
## Glide button check (a quick tool): presses the glide button with a real
## touch event in different situations and reports whether he actually stops
## flapping. Still air, the phone layout. Writes res://tests/glide_report.txt.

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
	game.wind.wind_mph = 0.0
	for mph in [70.0, 40.0, 30.0, 25.0, 15.0]:
		await _case("glide pressed at %d mph" % int(mph), mph, false)
	await _case("thumb slid from the left stick onto the glide button, 60 mph", 60.0, true)
	var f := FileAccess.open("res://tests/glide_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _case(label: String, mph: float, slide_on: bool) -> void:
	fl.restart()
	fl.velocity = Vector3(0, 0, 1) * mph * MPH
	sticks._cruise_mph = mph
	await _wait(0.5)
	var g: Control = sticks._glide
	var at: Vector2 = g.get_global_rect().get_center()
	if slide_on:
		# Thumb down on the left stick area first, then dragged onto the button.
		var start := at + Vector2(0, 260)
		_touch(5, start, true)
		await _wait(0.2)
		for k in 6:
			_drag(5, start.lerp(at, (k + 1) / 6.0))
			await _wait(0.05)
	else:
		_touch(5, at, true)
	var t := 0.0
	var flapping := 0
	var frames := 0
	var lowest_mph := 999.0
	while t < 2.0:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		frames += 1
		if fl.rig.flap_pressure >= fl.rig.flap_start_pressure:
			flapping += 1
		lowest_mph = minf(lowest_mph, fl.air_velocity.length() / MPH)
	lines.append("%s: button held %s, he still flapped in %d%% of frames (lowest airspeed %d mph, hovering %s)" % [label, str(sticks.glide_held), int(100.0 * flapping / frames), int(lowest_mph), str(sticks._hovering)])
	_touch(5, at, false)
	await _wait(0.3)


func _touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	get_viewport().push_input(e)


func _drag(i: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	get_viewport().push_input(e)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
