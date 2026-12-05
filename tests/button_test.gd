extends Node
## Button-stick check (a quick tool, not part of the game): presses the glide
## and breath buttons with pretend touches, drags from them, and records what
## the buttons and sticks do. Writes res://tests/button_report.txt, then closes.

var lines: Array[String] = []
var game
var sticks


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _wait(1.0)
	sticks = game.sticks
	var g: Vector2 = sticks._glide.get_global_rect().get_center()
	var b: Vector2 = sticks._breath.get_global_rect().get_center()
	# Glide: press, hold still, drag up and right, let go.
	_touch(3, g, true)
	await _wait(0.2)
	lines.append("GLIDE pressed, held still: glide held %s, left stick %s (out %s), right stick %s" % [str(sticks.glide_held), _who(sticks._left), str(sticks._left.output(sticks.center_dead_zone)), _who(sticks._right)])
	_drag(3, g + Vector2(50, -60))
	await _wait(0.2)
	lines.append("  dragged 50 right, 60 up: glide held %s, left stick out %s, pen tilt %s" % [str(sticks.glide_held), str(sticks._left.output(sticks.center_dead_zone)), str(game.pen.pen_tilt)])
	_touch(3, g + Vector2(50, -60), false)
	await _wait(0.2)
	lines.append("  let go: glide held %s, left stick %s" % [str(sticks.glide_held), _who(sticks._left)])
	# Breath: press, drag up (accelerate), let go.
	await _wait(3.0)
	_touch(4, b, true)
	await _wait(0.1)
	lines.append("BREATH pressed: breath held %s, breath state %d, right stick %s, left stick %s" % [str(sticks.breath_held), game.breath.state, _who(sticks._right), _who(sticks._left)])
	_drag(4, b + Vector2(-20, -80))
	await _wait(0.5)
	lines.append("  dragged 20 left, 80 up: breath held %s (state %d: 3 = flame), right stick out %s, pen pressure %.2f" % [str(sticks.breath_held), game.breath.state, str(sticks._right.output(sticks.center_dead_zone)), game.pen.pen_pressure])
	_touch(4, b + Vector2(-20, -80), false)
	await _wait(0.2)
	lines.append("  let go: breath held %s, right stick %s" % [str(sticks.breath_held), _who(sticks._right)])
	# Both at once, dragged hard right: a corkscrew?
	await _wait(1.0)
	_touch(5, g, true)
	_touch(6, b, true)
	await _wait(0.1)
	_drag(5, g + Vector2(120, 0))
	_drag(6, b + Vector2(120, 0))
	await _wait(0.2)
	lines.append("BOTH dragged hard right: corkscrewing %s, glide %s, breath %s" % [str(game.flight.corkscrew_side != 0), str(sticks.glide_held), str(sticks.breath_held)])
	_touch(5, g + Vector2(120, 0), false)
	_touch(6, b + Vector2(120, 0), false)
	var f := FileAccess.open("res://tests/button_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _who(s) -> String:
	return "finger %d" % s.finger if s.finger != -99 else "off"


func _touch(i: int, pos: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = pos
	e.pressed = down
	Input.parse_input_event(e)


func _drag(i: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = pos
	Input.parse_input_event(e)


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
