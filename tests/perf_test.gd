extends Node
## Speed check (a quick tool): frames per second and time per frame with the
## wind streaks on and off. Writes res://tests/perf_report.txt, then closes.

var lines: Array[String] = []
var game


func _ready() -> void:
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	await _real(2.0)
	for on in [true, false, true]:
		game.wind_streaks.visible = on
		game.wind_streaks.set_process(on)
		await _real(1.0)
		var frames := 0
		var t0 := Time.get_ticks_usec()
		var proc := 0.0
		while Time.get_ticks_usec() - t0 < 4000000:
			await get_tree().process_frame
			frames += 1
			proc += Performance.get_monitor(Performance.TIME_PROCESS)
		var secs := (Time.get_ticks_usec() - t0) / 1e6
		lines.append("streaks %s: %.1f frames per second, scripts take %.2f ms a frame" % ["ON " if on else "OFF", frames / secs, proc / frames * 1000.0])
	var f := FileAccess.open("res://tests/perf_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _real(seconds: float) -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < seconds * 1e6:
		await get_tree().process_frame
