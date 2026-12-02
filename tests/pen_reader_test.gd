extends Node
## Pen reader check (a quick tool, not part of the game). Feeds Pen Reader
## pen events shaped the way Android sends the S Pen (mouse events with
## pressure and tilt) and checks they reach the pen controls and the dragon.
## Writes res://tests/pen_reader_report.txt, then closes.

var lines: Array[String] = []


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://mobile_layout.cfg"))
	var game = load("res://scenes/mobile.tscn").instantiate()
	add_child(game)
	for i in 60:
		await get_tree().process_frame
	var reader = game.reader
	var pen = game.pen
	var c: Vector2 = game.pad.get_global_rect().get_center()
	# Hover over the pad, tilted.
	_motion(reader, c + Vector2(50, 0), 0, 0.0, Vector2(0.3, 0.0), 0)
	lines.append("hover: touching %s pressure %.3f tilt %s slide %s" % [pen.pen_touching, pen.pen_pressure, pen.pen_tilt, pen.pen_slide])
	# Tip down on the pad, then move with pressure and tilt.
	var b := InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	b.position = c
	b.device = 0
	reader._input(b)
	_motion(reader, c + Vector2(0, -60), MOUSE_BUTTON_MASK_LEFT, 0.6, Vector2(0.0, -0.4), 0)
	lines.append("tip down, moving: touching %s pressure %.3f tilt %s slide %s" % [pen.pen_touching, pen.pen_pressure, pen.pen_tilt, pen.pen_slide])
	for i in 30:
		await get_tree().process_frame
	lines.append("after 0.5 s: rig flap pressure %.3f (should match the pen's)" % game.rig.flap_pressure)
	# A finger's pretend mouse copy must be ignored.
	_motion(reader, c + Vector2(100, 100), MOUSE_BUTTON_MASK_LEFT, 0.0, Vector2.ZERO, InputEvent.DEVICE_ID_EMULATION)
	lines.append("finger copy ignored: pressure still %.3f" % pen.pen_pressure)
	# Tip up.
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = false
	b.position = c
	b.device = 0
	reader._input(b)
	lines.append("tip up: touching %s pressure %.3f" % [pen.pen_touching, pen.pen_pressure])
	# Tip down OFF the pad: not the pen.
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	b.position = Vector2(20, 300)
	b.device = 0
	reader._input(b)
	lines.append("tip down off the pad: touching %s (should be false)" % pen.pen_touching)
	# Side button while hovering: as a button event, then only in a move's mask.
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = false
	b.position = c
	b.device = 0
	reader._input(b)
	_motion(reader, c, 0, 0.0, Vector2.ZERO, 0)
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_RIGHT
	b.pressed = true
	b.position = c
	b.device = 0
	reader._input(b)
	await get_tree().process_frame
	lines.append("side button (button 2) pressed while hovering: held %s" % reader.side_button_held)
	for i in 20:
		await get_tree().process_frame
	lines.append("  breath state after 1/3 s: %d (1 = inhaling)" % game.breath.state)
	b.pressed = false
	reader._input(b)
	_motion(reader, c, 0, 0.0, Vector2.ZERO, 0)
	await get_tree().process_frame
	lines.append("released: held %s" % reader.side_button_held)
	_motion(reader, c, 1 << 5, 0.0, Vector2.ZERO, 0)
	await get_tree().process_frame
	lines.append("side button only in a move's mask (bit 6): held %s" % reader.side_button_held)
	_motion(reader, c, 0, 0.0, Vector2.ZERO, 0)
	await get_tree().process_frame
	lines.append("mask cleared: held %s" % reader.side_button_held)
	# The side button marked device -1 (the way this phone sends it).
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_RIGHT
	b.pressed = true
	b.position = c
	b.device = InputEvent.DEVICE_ID_EMULATION
	reader._input(b)
	await get_tree().process_frame
	lines.append("side button marked device -1: held %s" % reader.side_button_held)
	b.pressed = false
	reader._input(b)
	b = InputEventMouseButton.new()
	b.button_index = -1 as MouseButton
	b.pressed = true
	b.position = c
	b.device = InputEvent.DEVICE_ID_EMULATION
	reader._input(b)
	for i in 2:
		await get_tree().process_frame
	lines.append("side button as button -1, device -1: held %s" % reader.side_button_held)
	# The real phone's way: while it's held, the hovering pen keeps sending
	# moves that DON'T list the button. It must stay held through them.
	for i in 30:
		_motion(reader, c + Vector2(i, 0), 0, 0.0, Vector2.ZERO, 0)
		await get_tree().process_frame
	lines.append("  ...after 30 hovering moves with the button still down: held %s, breath state %d (1 = inhaling)" % [reader.side_button_held, game.breath.state])
	b.pressed = false
	reader._input(b)
	await get_tree().process_frame
	lines.append("  ...released: held %s" % reader.side_button_held)
	b.pressed = false
	reader._input(b)
	_motion(reader, c, 0, 0.0, Vector2.ZERO, 0)
	# A finger's pretend left button (device -1) is still ignored.
	b = InputEventMouseButton.new()
	b.button_index = MOUSE_BUTTON_LEFT
	b.pressed = true
	b.position = c
	b.device = InputEvent.DEVICE_ID_EMULATION
	reader._input(b)
	lines.append("finger's pretend tap on the pad: touching %s (should be false)" % pen.pen_touching)
	# A key press shows on the readout.
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_UNKNOWN
	k.physical_keycode = KEY_UNKNOWN
	reader._input(k)
	lines.append("key press on the readout: %s" % reader._last_button)
	var f := FileAccess.open("res://tests/pen_reader_report.txt", FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	get_tree().quit()


func _motion(reader, at: Vector2, mask: int, pressure: float, tilt: Vector2, device: int) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	m.button_mask = mask
	m.pressure = pressure
	m.tilt = tilt
	m.device = device
	reader._input(m)
