extends "res://scripts/pose_test.gd"
## Mobile Game (the phone layout)
## ---------------------------------------------------------------------------
## The same world, dragon, flight and camera as the Pose Test (it is built on
## pose_test.gd, so the two never drift apart), but with the phone's screen
## layout instead of the PC's side panels:
##
##   TOUCH STICKS   (touch_controls.gd) - floating sticks that appear under
##                  your thumbs, plus the Breath and Glide buttons. See Stick
##                  Layout in touch_controls.gd for what each stick does.
##   LAYOUT button  (top corner) - opens the layout editor: the game pauses,
##                  and the Breath and Glide buttons can be dragged anywhere
##                  on the screen; "Sticks:" switches the stick layout.
##                  "Reset" puts the buttons back; "Done" saves and carries
##                  on. It's saved on the phone (user://mobile_layout.cfg),
##                  so it's still there next time.
##   Readout        (top middle) - the flight readout, and the nose / bank dial.
##
## ON THE PC: the scene runs the same way; the mouse stands in for a thumb
## (hold the left button and drag for a stick).
## ---------------------------------------------------------------------------

const TouchSticksScript := preload("res://scripts/touch_controls.gd")
## Where the layout (button spots, stick layout) is saved on the phone.
const LAYOUT_FILE := "user://mobile_layout.cfg"

@export_group("Mobile layout")
## (All sizes here are in layout pixels: the screen's short side is always
## Layout Short Side (648) of them - see _build_ui.)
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

var sticks          # the touch sticks and breath button (touch_controls.gd)
var _layout_choice_btn: Button
var _layout_btn: Button
var _editor: PanelContainer
var _editing := false


func _process(delta: float) -> void:
	# (The Breath button: the Pose Test's _process passes it to the breath.)
	_ui_breath_down = sticks != null and sticks.breath_held and not _editing
	super._process(delta)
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
	# The touch sticks.
	sticks = TouchSticksScript.new()
	sticks.pen = pen
	sticks.flight = flight
	layer.add_child(sticks)
	touch = sticks
	# The LAYOUT button, top corner.
	_layout_btn = Button.new()
	_layout_btn.text = "LAYOUT"
	_layout_btn.add_theme_font_size_override("font_size", int(layout_button_size * 0.35))
	_layout_btn.size = Vector2(layout_button_size * 2.0, layout_button_size)
	_layout_btn.pressed.connect(_start_editing)
	layer.add_child(_layout_btn)
	sticks.keep_clear = [_layout_btn]
	_build_editor(layer)
	_load_layout()
	get_viewport().size_changed.connect(func():
		_fit_screen()
		_place_controls())
	_place_controls()


## The layout editor's panel (hidden until LAYOUT is pressed): what to do,
## the stick layout, Reset and Done.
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
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 40)
	box.add_child(row)
	var reset := Button.new()
	reset.text = "Reset"
	reset.custom_minimum_size = Vector2(160, 64)
	reset.add_theme_font_size_override("font_size", 24)
	reset.pressed.connect(func():
		sticks.reset_spots()
		_place_controls())
	row.add_child(reset)
	var done := Button.new()
	done.text = "Done"
	done.custom_minimum_size = Vector2(160, 64)
	done.add_theme_font_size_override("font_size", 24)
	done.pressed.connect(_stop_editing)
	row.add_child(done)


## LAYOUT pressed: pause the game and let the buttons be dragged.
func _start_editing() -> void:
	_editing = true
	sticks.editing = true
	_editor.visible = true
	_layout_btn.visible = false
	get_tree().paused = true


## Done: save the layout and carry on.
func _stop_editing() -> void:
	_editing = false
	sticks.editing = false
	_editor.visible = false
	_layout_btn.visible = true
	_save_layout()
	get_tree().paused = false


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
	# (On a track, the race's RESTART button sits in the other top corner,
	# the same size as LAYOUT; the readout keeps clear of it too.)
	var other := 0.0
	if race != null and race.restart_button != null:
		var b: Button = race.restart_button
		b.size = _layout_btn.size
		b.add_theme_font_size_override("font_size", int(layout_button_size * 0.35))
		var screen := get_viewport().get_visible_rect().size
		b.position = Vector2(ins.x if layout_button_corner == 0 else screen.x - ins.z - b.size.x, ins.y)
		if not sticks.keep_clear.has(b):
			sticks.keep_clear.append(b)
		other = b.size.x + 8.0
	hud.offset_left = ins.x + (clear if layout_button_corner == 1 else other)
	hud.offset_right = -ins.z - (clear if layout_button_corner == 0 else other)
	hud.offset_top = ins.y - edge_gap + 6.0
	hud.offset_bottom = hud.offset_top
	var below: float = hud.offset_top + hud.size.y + 6.0
	attitude_readout.top_gap = below
	status.offset_top = below + attitude_readout.dial_size + 6.0
	status.offset_bottom = status.offset_top
	if race != null:
		# The race clock under the breath state.
		race.clock_top = status.offset_top + status.size.y + 6.0


## Puts the sticks' buttons and the LAYOUT button on the screen. Run at the
## start and whenever the screen size changes.
func _place_controls() -> void:
	var screen := get_viewport().get_visible_rect().size
	var ins := _insets()
	sticks.insets = ins
	var bx: float = screen.x - ins.z - _layout_btn.size.x if layout_button_corner == 0 else ins.x
	_layout_btn.position = Vector2(bx, ins.y)
	sticks.place_controls()


func _save_layout() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("sticks", "breath_button", sticks.breath_spot)
	cfg.set_value("sticks", "glide_button", sticks.glide_spot)
	cfg.set_value("sticks", "layout", sticks.stick_layout)
	cfg.save(LAYOUT_FILE)


func _load_layout() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(LAYOUT_FILE) != OK:
		return
	sticks.breath_spot = cfg.get_value("sticks", "breath_button", Vector2(-1.0, -1.0))
	sticks.glide_spot = cfg.get_value("sticks", "glide_button", Vector2(-1.0, -1.0))
	sticks.stick_layout = cfg.get_value("sticks", "layout", sticks.stick_layout)
	if _layout_choice_btn != null:
		_layout_choice_btn.text = "Sticks: %s" % sticks.LAYOUT_NAMES[sticks.stick_layout]
	sticks.place_controls()
