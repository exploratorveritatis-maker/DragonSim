extends Node
## Portrait layout check (a quick tool, not part of the game): sizes the window
## upright like a phone, then sideways, and records where the controls and
## text end up (in layout pixels) plus a screenshot of each. Writes
## res://tests/portrait_report.txt and portrait.png / landscape.png.

var lines: Array[String] = []
var game


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	game = load("res://scenes/mobile.tscn").instantiate()
	game.start_controls = 1
	add_child(game)
	for shape in [["portrait", Vector2i(450, 975)], ["landscape", Vector2i(975, 450)]]:
		DisplayServer.window_set_size(shape[1])
		await _wait(1.5)
		var vis: Vector2 = get_viewport().get_visible_rect().size
		var s = game.sticks
		lines.append("%s window %s: layout size %s, screen %s layout px (%.2f real px each)" % [shape[0], str(DisplayServer.window_get_size()), str(get_tree().root.content_scale_size), str(vis), float(DisplayServer.window_get_size().x) / vis.x])
		lines.append("  readout: %s" % _r(game.hud))
		lines.append("  dial: %s" % _r(game.attitude_readout))
		lines.append("  breath state: %s" % _r(game.status))
		lines.append("  LAYOUT button: %s" % _r(game._layout_btn))
		lines.append("  glide button: %s" % _r(s._glide))
		lines.append("  breath button: %s" % _r(s._breath))
		lines.append("  stick reach %.0f" % s.stick_reach)
		var img := get_viewport().get_texture().get_image()
		img.save_png(ProjectSettings.globalize_path("res://tests/%s.png" % shape[0]))
	var f := FileAccess.open("res://tests/portrait_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _r(c: Control) -> String:
	var r := c.get_global_rect()
	return "x %.0f..%.0f, y %.0f..%.0f" % [r.position.x, r.end.x, r.position.y, r.end.y]


func _wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += minf(get_process_delta_time(), 0.05)
