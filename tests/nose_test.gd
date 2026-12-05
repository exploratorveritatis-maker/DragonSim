extends Node
## Nose-limit trace (a quick tool): holds the left stick fully up for 8 s and
## records his nose, lean and turning every 0.25 s. Writes
## res://tests/nose_report.txt, then closes.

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
	sticks.invert_pitch = false
	fl.restart()
	await _wait(1.0)
	var t := 0.0
	var mark := 0.0
	while t < 8.0:
		sticks._left.value = Vector2(0, 1)
		sticks._left.finger = 0
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
		if t >= mark:
			mark += 0.25
			var right: Vector3 = (fl.attitude * fl._fwd_flat.cross(Vector3.UP)).normalized()
			lines.append("%.2fs nose %+.1f lean %+.1f right.y %+.3f spin(p %+.2f y %+.2f r %+.2f) %.0f mph hang %.2f holding %s tilt %s hold_d.y %.2f heading %.0f" % [t, fl.pitch_deg, fl.lean_deg, right.y, fl.spin.x, fl.spin.y, fl.spin.z, fl.velocity.length() / MPH, fl.hang_pose, str(game.pen.steering_now), str(game.pen.raw_tilt_work()), fl._hold_d.y, fl.heading_deg])
	var f := FileAccess.open("res://tests/nose_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
