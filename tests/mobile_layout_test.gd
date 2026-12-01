extends Node
## Mobile layout check (a quick tool, not part of the game). Opens the mobile
## scene, takes a screenshot, opens the layout editor, drags the pen pad,
## takes another, presses Done, and checks the spot was saved. Writes
## res://tests/mobile_layout_report.txt and two screenshots, then closes.

var lines: Array[String] = []


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	var game = load("res://scenes/mobile.tscn").instantiate()
	add_child(game)
	for i in 90:
		await get_tree().process_frame
	var screen := get_viewport().get_visible_rect().size
	lines.append("screen %s" % screen)
	lines.append("pad at %s size %s; LAYOUT button at %s size %s" % [game.pad.position, game.pad.size, game._layout_btn.position, game._layout_btn.size])
	_shot("res://tests/mobile_layout_playing.png")
	# Press LAYOUT, drag the pad up and left.
	game._layout_btn.pressed.emit()
	await get_tree().process_frame
	lines.append("editing: paused %s, pen reader on %s, pad takes touches %s" % [get_tree().paused, game.reader.enabled, game.pad.mouse_filter == Control.MOUSE_FILTER_STOP])
	var m := InputEventMouseMotion.new()
	m.button_mask = MOUSE_BUTTON_MASK_LEFT
	m.relative = Vector2(-600, -150)
	game.pad._gui_input(m)
	await get_tree().process_frame
	await get_tree().process_frame
	_shot("res://tests/mobile_layout_editing.png")
	lines.append("after drag: pad at %s" % game.pad.position)
	# Drag far off the screen: it should stop at the edge.
	m.relative = Vector2(-5000, -5000)
	game.pad._gui_input(m)
	lines.append("after dragging past the corner: pad at %s (should be 0, 0)" % game.pad.position)
	m.relative = Vector2(500, 300)
	game.pad._gui_input(m)
	var want: Vector2 = game.pad.position
	# Done.
	for c in game._editor.find_children("*", "Button", true, false):
		if c.text == "Done":
			c.pressed.emit()
	await get_tree().process_frame
	lines.append("done: paused %s, pen reader on %s" % [get_tree().paused, game.reader.enabled])
	var cfg := ConfigFile.new()
	lines.append("saved file: %s, spot %s size %s" % [cfg.load("user://mobile_layout.cfg") == OK, cfg.get_value("pen_pad", "spot", null), cfg.get_value("pen_pad", "size", null)])
	# A fresh scene loads the saved spot.
	game.queue_free()
	await get_tree().process_frame
	var game2 = load("res://scenes/mobile.tscn").instantiate()
	add_child(game2)
	for i in 30:
		await get_tree().process_frame
	lines.append("fresh scene: pad at %s (wanted %s)" % [game2.pad.position, want])
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	var f := FileAccess.open("res://tests/mobile_layout_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _shot(path: String) -> void:
	get_viewport().get_texture().get_image().save_png(path)
