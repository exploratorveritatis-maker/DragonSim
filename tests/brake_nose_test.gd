extends Node
## Brake nose check (a quick tool): flies him level and fast in still air,
## then holds the brake (right stick fully down) with the left stick
## centered until the sticks have settled him into the hover, then lets go, and logs his nose angle, speed and hover pose every 0.25 s
## until he's stopped. Does the same with his nose about 17 degrees up. Writes
## res://tests/brake_nose_report.txt, then closes.

const MPH := 1.46667
var lines: Array[String] = []
var game
var fl
var sticks
var _way := Vector3.FORWARD   # the way he was flying when the brake went on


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
	await _run("level", 0.0)
	await _run("nose up", 0.6)
	var f := FileAccess.open("res://tests/brake_nose_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _run(label: String, push_down: float) -> void:
	fl.restart()
	var t := 0.0
	while fl.air_velocity.length() / MPH < 80.0 and t < 12.0:
		await _hold(Vector2.ZERO, Vector2(0, 1), 0.05)
		t += 0.05
	# Optional: push the nose down (stick up = nose down, inverted) then let go.
	if push_down > 0.0:
		await _hold(Vector2(0, -push_down), Vector2.ZERO, 0.6)
	await _hold(Vector2.ZERO, Vector2.ZERO, 1.0)
	lines.append("== %s: before brake, nose %+.1f deg, %.0f mph" % [label, _pitch(), fl.air_velocity.length() / MPH])
	var let_go := false
	_way = Vector3(fl.velocity.x, 0.0, fl.velocity.z).normalized()
	for i in 40:
		# Hold the brake until he's hanging in the hover, then let go (holding
		# it in the hover would drop him).
		# (Once let go it stays let go, so the brake doesn't come back on.)
		let_go = let_go or sticks._hovering
		await _hold(Vector2.ZERO, Vector2.ZERO if let_go else Vector2(0, -1), 0.25)
		lines.append("t=%.2f  nose %+.1f deg  airspeed %.0f mph  forward drift %+.1f mph  climb %+.1f ft/s  hover pose %.2f%s" % [(i + 1) * 0.25, _pitch(), fl.air_velocity.length() / MPH, _fwd_drift(), fl.velocity.y, fl.hang_pose, "" if let_go else "  (braking)"])


## His ground speed along the way he was flying when he started braking
## (+ = still forward, - = drifting backwards).
func _fwd_drift() -> float:
	return Vector3(fl.velocity.x, 0.0, fl.velocity.z).dot(_way) / MPH


func _pitch() -> float:
	return fl.pitch_deg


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
