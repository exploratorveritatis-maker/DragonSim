extends Node
## Corkscrew path recorder (a quick tool, not part of the game): flies straight
## for 1 s, flicks both touch sticks right for a corkscrew, lets him level out,
## and records where he is and how he's turned every 0.025 s of game time.
## Writes res://tests/corkscrew_path.json, then closes.

const MPH := 1.46667
const STEP := 0.025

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
	sticks.invert_pitch = false   # (the tests push up to climb)
	_set_sticks(Vector2.ZERO, Vector2.ZERO)
	sticks._roll_dir = 0
	sticks._cruise_mph = -1.0
	sticks._accel_was = 0
	sticks._mph_avg = -1.0
	sticks._roll_armed = true
	sticks._level_left = 0.0
	fl.restart()
	await _wait(0.5)
	var samples: Array = []
	var origin: Vector3 = fl.position_ft
	var t := 0.0
	var next := 0.0
	var started := false
	var ended_at := -1.0
	while true:
		# 1 s straight, then a 0.12 s flick of both sticks to the right.
		var flick := t >= 1.0 and t < 1.12
		_set_sticks(Vector2(1, 0) if flick else Vector2.ZERO, Vector2(1, 0) if flick else Vector2.ZERO)
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if fl.corkscrew_side != 0:
			started = true
		elif started and ended_at < 0.0:
			ended_at = t
		var phase := "straight"
		if fl.corkscrew_side != 0:
			if fl.corkscrew_catching:
				phase = "catch"
			elif fl.corkscrew_stroke_due:
				phase = "stroke" if fl.stroking_now(fl.velocity.normalized(), fl.attitude * Vector3.UP) else "spin"
			else:
				phase = "spin"
		elif started:
			phase = "after"
		if t >= next:
			next += STEP
			var p: Vector3 = fl.position_ft - origin
			var fwd: Vector3 = (fl.attitude * fl._fwd_flat).normalized()
			var up: Vector3 = (fl.attitude * Vector3.UP).normalized()
			samples.append({
				"t": snappedf(t, 0.001), "phase": phase,
				"p": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)],
				"fwd": [snappedf(fwd.x, 0.001), snappedf(fwd.y, 0.001), snappedf(fwd.z, 0.001)],
				"up": [snappedf(up.x, 0.001), snappedf(up.y, 0.001), snappedf(up.z, 0.001)],
				"mph": snappedf(fl.velocity.length() / MPH, 0.1),
				"g": snappedf(fl.felt_g, 0.01),
				"lean": snappedf(fl.lean_deg, 0.1), "pitch": snappedf(fl.pitch_deg, 0.1)})
		if ended_at > 0.0 and t > ended_at + 3.0:
			break
		if t > 10.0:
			break
	var v0: Vector3 = (fl._fwd_flat).normalized()
	var out := {"start_dir": [v0.x, v0.y, v0.z], "samples": samples}
	var f := FileAccess.open("res://tests/corkscrew_path.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	get_tree().quit()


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
