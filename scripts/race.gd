extends Node3D
## The Race (clock, checkpoint rings, finish, best times)
## ---------------------------------------------------------------------------
## Runs a race on a track land (track_land.gd): its "checkpoints" list is the
## rings, flown in order; the last one is the finish.
##
##   READY     - he stands at the start. The clock waits until he moves (runs
##               or takes off), so there's no rush to get your thumbs on.
##   RACING    - the clock runs. Fly through the rings in order: the next one
##               glows yellow with a beam of light over it, so you can find it
##               from far off. Each ring you pass shows your split: the time
##               so far, and how far ahead (-) or behind (+) your best run you
##               were at that ring.
##   CRASHED   - he's put back at the last ring he passed (or on the start
##               mesa), flying on, after Respawn Seconds. The clock keeps
##               running: the crash costs you the time.
##   FINISHED  - your time, and your best. A new best is saved on the phone
##               (best time and its splits).
##
## RESTART (the button, or Backspace on the PC) puts him back on the start
## mesa and resets the clock.
##
## Set land, flight and game (the scene does). The game can place the RESTART
## button itself (see restart_button) and where the clock sits (clock_top).
## ---------------------------------------------------------------------------

const FT := 0.3048
const MPH := 1.46667

## After a crash, how long until he's put back at his last ring (seconds).
@export_range(0.0, 5.0, 0.1) var respawn_seconds: float = 1.5
## How fast he's flying when he's put back (mph).
@export_range(0.0, 150.0, 1.0) var respawn_mph: float = 70.0
## How thick the rings are (feet).
@export_range(1.0, 30.0, 0.5) var ring_thickness_ft: float = 8.0
## The next ring's colour.
@export var next_colour := Color(1.0, 0.85, 0.1)
## The colour of rings still to come after it.
@export var later_colour := Color(1.0, 1.0, 1.0, 0.35)
## The colour of rings already passed.
@export var passed_colour := Color(0.3, 1.0, 0.4, 0.15)
## How tall the beam of light over the next ring is (feet).
@export_range(0.0, 3000.0, 50.0) var beam_height_ft: float = 1200.0
## Clock text size, and the size of the split / message text under it.
@export_range(10, 120, 1) var clock_font_size: int = 40
@export_range(8, 60, 1) var note_font_size: int = 18

var land = null
var flight = null
var game = null

## The RESTART button (the game may move it; see mobile_game.gd).
var restart_button: Button
## How far down the screen the clock sits (the game sets it under its own
## readouts).
var clock_top := 70.0:
	set(v):
		clock_top = v
		if _ui != null:
			_ui.offset_top = v

enum State { READY, RACING, FINISHED }
var state := State.READY
## The clock (seconds).
var time := 0.0
## The next ring to fly through (index into the land's checkpoints).
var next_ring := 0
## This run's time at each ring passed.
var splits: Array[float] = []
var best_time := -1.0
var best_splits: Array = []

var _rings: Array[Node3D] = []
var _ring_mats: Array[StandardMaterial3D] = []
var _beam: MeshInstance3D
var _last_ft := Vector3.INF
var _crash_wait := 0.0
var _note_left := 0.0
var _ui: VBoxContainer
var _clock_label: Label
var _note_label: Label
var _save_path := "user://track_best.cfg"


func _ready() -> void:
	if land == null or not ("checkpoints" in land):
		return
	_save_path = "user://%s_best.cfg" % String(land.name).to_lower()
	_load_best()
	_build_rings()
	_build_ui()
	reset()


## Back to the start: on the start mesa, clock at zero, waiting for him to
## move.
func reset() -> void:
	if flight != null:
		flight.restart()
	state = State.READY
	time = 0.0
	next_ring = 0
	splits.clear()
	_crash_wait = 0.0
	_last_ft = Vector3.INF
	_note_left = 0.0
	_show_rings()
	_note("Run off the edge (right stick up) or take off (pull the left stick back).  Go when you're ready.", 9999.0)


func _process(delta: float) -> void:
	if flight == null or land == null or _rings.is_empty():
		return
	# The clock starts the moment he moves.
	if state == State.READY:
		var moving: bool = (not flight.on_ground) or flight.velocity.length() > 1.0 * MPH
		if moving:
			state = State.RACING
			_note("GO!", 1.0)
	if state == State.RACING:
		time += delta
	# Crashed: put him back at his last ring, flying on.
	if flight.fallen and state != State.FINISHED:
		_crash_wait += delta
		if _crash_wait >= respawn_seconds:
			_crash_wait = 0.0
			_respawn()
			return
	else:
		_crash_wait = 0.0
	# Through the next ring?
	var now: Vector3 = flight.position_ft
	if _last_ft != Vector3.INF and now.distance_to(_last_ft) < 400.0 and state == State.RACING:
		if _crossed(next_ring, _last_ft, now):
			_pass_ring()
	_last_ft = now
	# The texts.
	_clock_label.text = _time_text(time)
	if _note_left > 0.0:
		_note_left -= delta
		if _note_left <= 0.0:
			_note_label.text = ""
	if _beam != null:
		_beam.visible = state != State.FINISHED


## Did his path this frame (world feet) go through ring i?
func _crossed(i: int, from_w: Vector3, to_w: Vector3) -> bool:
	if i >= land.checkpoints.size():
		return false
	var c: Dictionary = land.checkpoints[i]
	var from: Vector3 = land.to_local_ft(from_w) - Vector3(c.at)
	var to: Vector3 = land.to_local_ft(to_w) - Vector3(c.at)
	var n: Vector3 = land.checkpoint_facing(i)
	var a := from.dot(n)
	var b := to.dot(n)
	if (a < 0.0) == (b < 0.0) or absf(a - b) < 0.0001:
		return false
	var hit := from.lerp(to, a / (a - b))
	return hit.length() <= float(c.radius)


func _pass_ring() -> void:
	splits.append(time)
	var i := next_ring
	next_ring += 1
	var last: bool = next_ring >= land.checkpoints.size()
	var diff := ""
	if i < best_splits.size():
		var d := time - float(best_splits[i])
		diff = "   %s%.2f" % ["+" if d >= 0.0 else "-", absf(d)]
	if last:
		state = State.FINISHED
		var was_best := best_time
		if best_time < 0.0 or time < best_time:
			best_time = time
			best_splits = splits.duplicate()
			_save_best()
		var line := "FINISH  %s%s" % [_time_text(time), diff]
		if was_best < 0.0 or time < was_best:
			line += "\nNEW BEST!"
		else:
			line += "\nBest  %s" % _time_text(best_time)
		_note(line + "\nPress RESTART to go again", 9999.0)
	else:
		_note("Ring %s   %s%s" % [land.checkpoints[i].name, _time_text(time), diff], 2.5)
	_show_rings()


## After a crash: at the last ring passed, facing along the course, flying;
## or standing on the start mesa if he hasn't passed one yet. (The clock
## keeps going.)
func _respawn() -> void:
	_last_ft = Vector3.INF
	if next_ring == 0:
		flight.restart()
		_note("Crashed - back to the start", 2.0)
		return
	var i := next_ring - 1
	var c: Dictionary = land.checkpoints[i]
	var at: Vector3 = c.at
	var world_at: Vector3 = land.to_world_dir(Vector3(at.x, 0, at.z)) + Vector3(0, at.y, 0)
	flight.fly_from(world_at, land.to_world_dir(land.checkpoint_facing(i)), respawn_mph)
	_note("Crashed - back to ring %s" % c.name, 2.0)


# =============================================================================
# THE RINGS
# =============================================================================

func _build_rings() -> void:
	for i in land.checkpoints.size():
		var c: Dictionary = land.checkpoints[i]
		var holder := Node3D.new()
		holder.position = Vector3(c.at) * FT
		# (Facing along the course: the ring's hole looks along its facing.)
		var face: Vector3 = land.checkpoint_facing(i)
		holder.rotation.y = atan2(face.x, face.z)
		land.add_child(holder)   # (in the land's own frame: x right, z ahead)
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		var ring := MeshInstance3D.new()
		var t := TorusMesh.new()
		var r := float(c.radius)
		t.inner_radius = (r - ring_thickness_ft * 0.5) * FT
		t.outer_radius = (r + ring_thickness_ft * 0.5) * FT
		t.rings = 48
		t.ring_segments = 12
		t.material = mat
		ring.mesh = t
		# (A torus lies flat; stood up, its hole looks ahead.)
		ring.rotation.x = PI * 0.5
		holder.add_child(ring)
		var label := Label3D.new()
		label.text = String(c.name)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.05
		label.font_size = 96
		label.outline_size = 24
		label.no_depth_test = false
		label.position = Vector3(0, (r + 25.0) * FT, 0)
		holder.add_child(label)
		_rings.append(holder)
		_ring_mats.append(mat)
	# The beam over the next ring.
	_beam = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 12.0 * FT
	cyl.bottom_radius = 12.0 * FT
	cyl.height = beam_height_ft * FT
	var bm := StandardMaterial3D.new()
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.albedo_color = Color(next_colour.r, next_colour.g, next_colour.b, 0.25)
	cyl.material = bm
	_beam.mesh = cyl
	land.add_child(_beam)


## Colours the rings: passed, next, still to come; moves the beam.
func _show_rings() -> void:
	for i in _rings.size():
		var col := later_colour
		if i < next_ring:
			col = passed_colour
		elif i == next_ring:
			col = next_colour
		_ring_mats[i].albedo_color = col
	if _beam != null and next_ring < land.checkpoints.size():
		var c: Dictionary = land.checkpoints[next_ring]
		_beam.position = (Vector3(c.at) + Vector3(0, float(c.radius) + beam_height_ft * 0.5, 0)) * FT


# =============================================================================
# THE CLOCK AND MESSAGES ON SCREEN
# =============================================================================

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_ui = VBoxContainer.new()
	_ui.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_ui.offset_left = -300
	_ui.offset_right = 300
	_ui.offset_top = clock_top
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_ui)
	_clock_label = _text(clock_font_size)
	_ui.add_child(_clock_label)
	_note_label = _text(note_font_size)
	_note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ui.add_child(_note_label)
	restart_button = Button.new()
	restart_button.text = "RESTART"
	restart_button.add_theme_font_size_override("font_size", 20)
	restart_button.size = Vector2(112, 56)
	restart_button.position = Vector2(8, 8)
	restart_button.pressed.connect(func():
		if game != null and game.has_method("restart_run"):
			game.restart_run()
		else:
			reset())
	layer.add_child(restart_button)


func _text(size: int) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _note(text: String, seconds: float) -> void:
	_note_label.text = text
	_note_left = seconds


## 63.456 s -> "1:03.45"
func _time_text(t: float) -> String:
	var m := int(t / 60.0)
	var s := t - m * 60.0
	return "%d:%05.2f" % [m, s]


# =============================================================================
# BEST TIME (saved on the device)
# =============================================================================

func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(_save_path) == OK:
		best_time = float(cfg.get_value("best", "time", -1.0))
		best_splits = cfg.get_value("best", "splits", [])


func _save_best() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("best", "time", best_time)
	cfg.set_value("best", "splits", best_splits)
	cfg.save(_save_path)
