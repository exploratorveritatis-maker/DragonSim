extends Node
## Frames per second on the plateau trial (a quick tool, for comparison).
## Writes res://tests/fps_report.txt.

func _ready() -> void:
	var game = load("res://scenes/trial.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	for k in 60:
		await get_tree().process_frame
	var f := 0
	var ts := Time.get_ticks_usec()
	while Time.get_ticks_usec() - ts < 5000000:
		await get_tree().process_frame
		f += 1
	var file := FileAccess.open("res://tests/fps_report.txt", FileAccess.WRITE)
	file.store_string("plateau trial: %.0f frames per second; game code %.1f ms a frame; %d triangles drawn" % [f / 5.0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	file.close()
	get_tree().quit()
