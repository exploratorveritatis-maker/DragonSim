extends "res://scripts/pose_test.gd"
## Mobile Game (the phone layout)
## ---------------------------------------------------------------------------
## The same world, dragon, flight and camera as the Pose Test (it is built on
## pose_test.gd, so the two never drift apart), but with the phone's screen
## layout instead of the PC's side panels:
##
##   PEN PAD        (bottom corner) - where the S Pen is used. Pen Reader
##                  (pen_reader.gd) reads the real pen: touch, pressure, tilt,
##                  hover, side button. Only a touch that starts on the pad
##                  counts as the pen.
##   LAYOUT button  (top corner) - opens the layout editor: the game pauses,
##                  and the pen pad can be dragged anywhere on the screen and
##                  resized with the slider. "Reset" puts it back in its
##                  corner; "Done" saves the spot and carries on. The spot is
##                  saved on the phone (user://mobile_layout.cfg), so it's
##                  still there next time.
##   Readout        (top middle) - the flight readout, and the nose / bank dial.
##
##   CONTROLS       (in the layout editor) - switches between the S Pen (the
##                  pen pad) and the TOUCH STICKS (touch_controls.gd, laid out
##                  like the Red Wyvern Flight prototype: floating sticks that
##                  appear under your thumbs - left = nose up/down and bank,
##                  right = throttle, brake and yaw - plus a Breath button,
##                  which can be dragged in the layout editor). The choice is
##                  saved.
##
## Breath: with the touch sticks, the Breath button. With the S Pen, the
## side button while the tip is off the screen (it isn't reaching the game on
## the S25 Ultra yet).
## Phone tilt: turns his head (the same as in the Pose Test).
##
## ON THE PC: the scene runs, but there's no pen. Holding the left mouse
## button on the pad stands in for the pen touching (at Pc Mouse Pressure in
## Pen Reader's settings), moving the mouse without a button is hovering, and
## the right button is the side button. It's for checking the layout; fly
## with the keyboard in the Pose Test.
## ---------------------------------------------------------------------------

const PenReaderScript := preload("res://scripts/pen_reader.gd")
const PenPadScript := preload("res://scripts/pen_pad.gd")
const TouchSticksScript := preload("res://scripts/touch_controls.gd")
## Where the pad's spot and size are saved on the phone.
const LAYOUT_FILE := "user://mobile_layout.cfg"

@export_group("Mobile layout")
## Which bottom corner the pen pad starts in (and goes back to on "Reset").
## Bottom right suits holding the pen in the right hand.
@export_enum("Bottom right", "Bottom left") var pen_pad_corner: int = 0
## The pen pad's starting size (it's square). All sizes here are in layout
## pixels: the screen's short side is always Layout Short Side (648) of them
## (see _build_ui), so 340 is a little over half of it. The slider in the layout editor
## changes it in-game; that size is saved.
@export_range(100.0, 640.0, 10.0) var pen_pad_size: float = 340.0
## Gap between the pen pad and the screen's edges in its corner (layout
## pixels).
@export_range(0.0, 300.0, 2.0) var pen_pad_margin: float = 24.0
## Which top corner the LAYOUT button sits in.
@export_enum("Top right", "Top left") var layout_button_corner: int = 0
## Size of the LAYOUT button (layout pixels: its height; it's twice as wide).
@export_range(40.0, 240.0, 2.0) var layout_button_size: float = 56.0
## Size of the flight readout's text at the top of the screen.
@export_range(8, 48, 1) var readout_font_size: int = 16
## The screen's short side, in layout pixels: every size in this layout is
## measured on a screen this many layout pixels across its short side (648 =
## the height held sideways, the width held upright), scaled up to the real
## screen. Lower = everything bigger.
@export_range(300.0, 1200.0, 4.0) var layout_short_side: float = 648.0
## Extra gap kept between the controls and the screen's edges (layout
## pixels), on top of any part of the screen the phone keeps for itself (the
## camera cut-out, rounded corners, the gesture bar).
@export_range(0.0, 120.0, 2.0) var edge_gap: float = 16.0

## Which controls start in use the first time (after that, the choice made
## in the layout editor is saved and used).
@export_enum("S Pen", "Touch sticks") var start_controls: int = 1

var reader          # reads the real S Pen (pen_reader.gd)
var sticks          # the touch sticks and breath button (touch_controls.gd)
var _use_sticks := false
var _controls_btn: Button
var _layout_choice_btn: Button
var pad             # the pen pad (pen_pad.gd)
var _layout_btn: Button
var _editor: PanelContainer
var _size_slider: HSlider
var _editing := false
## The pad's top-left corner as a share of the screen's width and height
## (so it stays in the same place if the screen size changes). Negative =
## not moved yet: use the corner.
var _pad_spot := Vector2(-1.0, -1.0)


# (The phone has no keyboard, and the PC's pen fields don't exist here.)
func _keyboard_pen(_delta: float) -> void:
	pass


func _process(delta: float) -> void:
	# Breath is the S Pen's side button (it can only be read while hovering;
	# the Pose Test's _process passes it on only while the pen isn't touching).
	var pen_breath: bool = reader != null and reader.side_button_held
	var stick_breath: bool = sticks != null and sticks.visible and sticks.breath_held
	_ui_breath_down = (pen_breath or stick_breath) and not _editing
	super._process(delta)
	# With the touch sticks, the breath button always works, however he's
	# flying. (The Pose Test only lets the pen's breath through while the pen
	# is lifted, and the sticks count as a touching pen while they fly him.)
	if _use_sticks:
		breath.set_button(_ui_breath_down)
	_stack_readouts()


func _build_ui() -> void:
	# Screen sizes: every size in this layout (pad, button, text) is measured
	# on a screen Layout Short Side (648) "layout pixels" across its short
	# side - its height held sideways, its width held upright - and scaled up
	# to the real screen. So it looks the same on the PC window and the
	# phone, however many real pixels the phone has, and whichever way it's
	# held. (Longer screens just get more room along the long side.)
	var win := get_tree().root
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_fit_screen()
	var layer := CanvasLayer.new()
	# (The screen controls keep working while the game is paused for the
	# layout editor.)
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	# Flight readout, across the top (wrapping onto more lines on a narrow,
	# upright screen; the dial and breath state sit under it - see
	# _stack_readouts).
	hud = Label.new()
	hud.set_anchors_preset(Control.PRESET_TOP_WIDE)
	hud.offset_top = 6
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hud.add_theme_font_size_override("font_size", readout_font_size)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	attitude_readout = AttitudeIndicatorScript.new()
	attitude_readout.flight = flight
	attitude_readout.top_gap = 60.0
	layer.add_child(attitude_readout)
	# Crosshair and lock-on over the game view.
	targeting = TargetingScript.new()
	targeting.rig = rig
	targeting.breath = breath
	layer.add_child(targeting)
	# Breath state, under the readout.
	status = Label.new()
	status.set_anchors_preset(Control.PRESET_CENTER_TOP)
	status.offset_left = -200
	status.offset_right = 200
	status.offset_top = 150
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.add_theme_font_size_override("font_size", readout_font_size)
	status.add_theme_color_override("font_outline_color", Color.BLACK)
	status.add_theme_constant_override("outline_size", 5)
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(status)
	# The pen pad, and the real pen reading it.
	pad = PenPadScript.new()
	pad.pen = pen
	pad.size = Vector2(pen_pad_size, pen_pad_size)
	layer.add_child(pad)
	pad.moved.connect(_remember_pad_spot)
	reader = PenReaderScript.new()
	reader.name = "PenReader"
	reader.pen = pen
	reader.pad = pad
	add_child(reader)
	# The touch sticks (shown instead of the pen pad when chosen).
	sticks = TouchSticksScript.new()
	sticks.pen = pen
	sticks.flight = flight
	sticks.visible = false
	layer.add_child(sticks)
	# The LAYOUT button, top corner.
	_layout_btn = Button.new()
	_layout_btn.text = "LAYOUT"
	_layout_btn.add_theme_font_size_override("font_size", int(layout_button_size * 0.35))
	_layout_btn.size = Vector2(layout_button_size * 2.0, layout_button_size)
	_layout_btn.pressed.connect(_start_editing)
	layer.add_child(_layout_btn)
	sticks.keep_clear = [_layout_btn]
	_build_editor(layer)
	_use_sticks = start_controls == 1
	_load_layout()
	_apply_controls()
	get_viewport().size_changed.connect(func():
		_fit_screen()
		_place_controls())
	_place_controls()


## The layout editor's panel (hidden until LAYOUT is pressed): what to do, the
## pad size slider, Reset and Done.
func _build_editor(layer: CanvasLayer) -> void:
	_editor = PanelContainer.new()
	_editor.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_editor.offset_left = -260
	_editor.offset_right = 260
	_editor.offset_top = 20
	_editor.visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.95)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(14)
	_editor.add_theme_stylebox_override("panel", style)
	layer.add_child(_editor)
	var box := VBoxContainer.new()
	_editor.add_child(box)
	var note := Label.new()
	note.text = "LAYOUT (game paused)\nDrag the controls where you want them."
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", 22)
	box.add_child(note)
	_controls_btn = Button.new()
	_controls_btn.custom_minimum_size = Vector2(480, 64)
	_controls_btn.add_theme_font_size_override("font_size", 22)
	_controls_btn.pressed.connect(func():
		_use_sticks = not _use_sticks
		_apply_controls()
		pad.editing = not _use_sticks
		sticks.editing = _use_sticks)
	box.add_child(_controls_btn)
	# Which stick layout (see Stick Layout in touch_controls.gd).
	_layout_choice_btn = Button.new()
	_layout_choice_btn.custom_minimum_size = Vector2(480, 64)
	_layout_choice_btn.add_theme_font_size_override("font_size", 22)
	_layout_choice_btn.text = "Sticks: %s" % sticks.LAYOUT_NAMES[sticks.stick_layout]
	_layout_choice_btn.pressed.connect(func():
		sticks.stick_layout = (sticks.stick_layout + 1) % sticks.LAYOUT_NAMES.size()
		_layout_choice_btn.text = "Sticks: %s" % sticks.LAYOUT_NAMES[sticks.stick_layout]
		_save_layout())
	box.add_child(_layout_choice_btn)
	var size_label := Label.new()
	size_label.text = "Pen pad size"
	size_label.add_theme_font_size_override("font_size", 20)
	box.add_child(size_label)
	_size_slider = HSlider.new()
	_size_slider.min_value = 100.0
	_size_slider.max_value = 640.0
	_size_slider.step = 10.0
	_size_slider.custom_minimum_size = Vector2(480, 48)
	_size_slider.value_changed.connect(func(v):
		# Grow or shrink around the pad's center, kept on the screen.
		var c: Vector2 = pad.position + pad.size * 0.5
		pad.size = Vector2(v, v)
		pad.position = c - pad.size * 0.5
		pad.keep_on_screen()
		_remember_pad_spot())
	box.add_child(_size_slider)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	box.add_child(row)
	var reset := Button.new()
	reset.text = "Reset"
	reset.custom_minimum_size = Vector2(160, 64)
	reset.add_theme_font_size_override("font_size", 24)
	reset.pressed.connect(func():
		_pad_spot = Vector2(-1.0, -1.0)
		sticks.reset_spots()
		pad.size = Vector2(pen_pad_size, pen_pad_size)
		_size_slider.set_value_no_signal(pen_pad_size)
		_place_controls())
	row.add_child(reset)
	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size = Vector2(160, 64)
	done.add_theme_font_size_override("font_size", 24)
	done.pressed.connect(_stop_editing)
	row.add_child(done)


## LAYOUT pressed: pause the game, stop reading the pen, let the pad be dragged.
func _start_editing() -> void:
	_editing = true
	reader.enabled = false
	reader._label.visible = false   # (the raw pen readings; back when play resumes)
	pad.editing = not _use_sticks
	sticks.editing = _use_sticks
	_size_slider.set_value_no_signal(pad.size.x)
	_editor.visible = true
	_layout_btn.visible = false
	get_tree().paused = true


## Done: save the layout and carry on.
func _stop_editing() -> void:
	_editing = false
	pad.editing = false
	sticks.editing = false
	_editor.visible = false
	_layout_btn.visible = true
	_save_layout()
	_apply_controls()
	get_tree().paused = false


## Shows the chosen controls and switches the other ones off: the S Pen (pen
## pad + pen reader) or the touch sticks.
func _apply_controls() -> void:
	pad.visible = not _use_sticks
	sticks.visible = _use_sticks
	reader.enabled = not _use_sticks and not _editing
	reader.show_raw_readings = not _use_sticks
	if _use_sticks:
		reader._label.visible = false
	_size_slider.editable = not _use_sticks
	_controls_btn.text = "Controls: TOUCH STICKS  (tap for S Pen)" if _use_sticks else "Controls: S PEN  (tap for touch sticks)"


## Sizes the layout for the way the phone is held: the short side of the
## screen is always Layout Short Side layout pixels, held sideways or upright,
## so the controls and text are the same size either way.
func _fit_screen() -> void:
	var win := get_tree().root
	var long_side := int(round(layout_short_side * 16.0 / 9.0))
	var want := Vector2i(int(layout_short_side), long_side) if win.size.y > win.size.x else Vector2i(long_side, int(layout_short_side))
	if win.content_scale_size != want:
		win.content_scale_size = want


## How far in from each screen edge the controls should stay (layout pixels):
## Edge Gap, plus any part of the screen the phone keeps for itself (only
## known on the phone). x = left, y = top, z = right, w = bottom.
func _insets() -> Vector4:
	var g := edge_gap
	var out := Vector4(g, g, g, g)
	if not OS.has_feature("mobile"):
		return out
	var win := get_tree().root
	var safe := DisplayServer.get_display_safe_area()
	var vis := get_viewport().get_visible_rect().size
	if win.size.x <= 0 or win.size.y <= 0 or vis.x <= 0.0:
		return out
	var k := vis / Vector2(win.size)     # layout pixels per real pixel
	out.x += maxf(safe.position.x, 0) * k.x
	out.y += maxf(safe.position.y, 0) * k.y
	out.z += maxf(win.size.x - safe.end.x, 0) * k.x
	out.w += maxf(win.size.y - safe.end.y, 0) * k.y
	return out


## Puts the flight readout across the top, inside the edges, and the dial and
## breath state just under it (it wraps onto more lines on a narrow screen).
## Run every frame, since the readout's length changes.
func _stack_readouts() -> void:
	if hud == null:
		return
	var ins := _insets()
	# (Kept clear of the LAYOUT button in its top corner.)
	var clear := _layout_btn.size.x + 8.0 if _layout_btn.visible else 0.0
	hud.offset_left = ins.x + (clear if layout_button_corner == 1 else 0.0)
	hud.offset_right = -ins.z - (clear if layout_button_corner == 0 else 0.0)
	hud.offset_top = ins.y - edge_gap + 6.0
	hud.offset_bottom = hud.offset_top
	var below: float = hud.offset_top + hud.size.y + 6.0
	attitude_readout.top_gap = below
	status.offset_top = below + attitude_readout.dial_size + 6.0
	status.offset_bottom = status.offset_top


## Puts the pad (in its saved spot, or its corner) and the LAYOUT button on
## the screen. Run at the start and whenever the screen size changes.
func _place_controls() -> void:
	var screen := get_viewport().get_visible_rect().size
	var ins := _insets()
	sticks.insets = ins
	if _pad_spot.x < 0.0:
		var x: float = screen.x - pen_pad_margin - pad.size.x if pen_pad_corner == 0 else pen_pad_margin
		pad.position = Vector2(x, screen.y - pen_pad_margin - pad.size.y)
	else:
		pad.position = _pad_spot * screen
	pad.keep_on_screen()
	var bx: float = screen.x - ins.z - _layout_btn.size.x if layout_button_corner == 0 else ins.x
	_layout_btn.position = Vector2(bx, ins.y)
	sticks.place_controls()


## Remembers where the pad is, as a share of the screen.
func _remember_pad_spot() -> void:
	_pad_spot = pad.position / get_viewport().get_visible_rect().size


func _save_layout() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("pen_pad", "spot", _pad_spot)
	cfg.set_value("pen_pad", "size", pad.size.x)
	cfg.set_value("controls", "twin_sticks", _use_sticks)
	cfg.set_value("sticks", "breath_button", sticks.breath_spot)
	cfg.set_value("sticks", "glide_button", sticks.glide_spot)
	cfg.set_value("sticks", "layout", sticks.stick_layout)
	cfg.save(LAYOUT_FILE)


func _load_layout() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(LAYOUT_FILE) != OK:
		return
	_pad_spot = cfg.get_value("pen_pad", "spot", Vector2(-1.0, -1.0))
	var s: float = cfg.get_value("pen_pad", "size", pen_pad_size)
	pad.size = Vector2(s, s)
	_use_sticks = cfg.get_value("controls", "twin_sticks", _use_sticks)
	sticks.breath_spot = cfg.get_value("sticks", "breath_button", Vector2(-1.0, -1.0))
	sticks.glide_spot = cfg.get_value("sticks", "glide_button", Vector2(-1.0, -1.0))
	sticks.stick_layout = cfg.get_value("sticks", "layout", sticks.stick_layout)
	if _layout_choice_btn != null:
		_layout_choice_btn.text = "Sticks: %s" % sticks.LAYOUT_NAMES[sticks.stick_layout]
	sticks.place_controls()
