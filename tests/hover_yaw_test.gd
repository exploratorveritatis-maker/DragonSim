extends Node
## Hover yaw check (a quick tool): brakes him to a hover in still air, then
## pushes the right stick fully right for 3 s, then fully left for 3 s, and
## logs his heading, lean, nose and drift every 0.5 s. Writes
## res://tests/hover_yaw_report.txt, then closes.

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
	game.wind.gust_strength = 0.0
	fl.restart()
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	var t := 0.0
	while not sticks._hovering and t < 15.0:
		await _hold(Vector2.ZERO, Vector2(0, -1), 0.05)
		t += 0.05
	await _hold(Vector2.ZERO, Vector2.ZERO, 2.0)
	lines.append("hovering after %.1f s of brake" % t)
	_log("start")
	for i in 6:
		await _hold(Vector2.ZERO, Vector2(1, 0), 0.5)
		_log("right")
	for i in 6:
		await _hold(Vector2.ZERO, Vector2(-1, 0), 0.5)
		_log("left")
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	_log("let go")
	var f := FileAccess.open("res://tests/hover_yaw_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _log(label: String) -> void:
	lines.append("%-7s heading %05.1f  lean %+.1f  nose %+.1f  drift %.1f mph  hover pose %.2f  still hovering %s" % [label, fl.heading_deg, fl.lean_deg, fl.pitch_deg, Vector2(fl.velocity.x, fl.velocity.z).length() / MPH, fl.hang_pose, sticks._hovering])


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
