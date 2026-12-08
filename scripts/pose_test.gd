extends Node3D
## Pose Test
## ---------------------------------------------------------------------------
## A test bench for the dragon's pose blending, before flight and pen controls
## exist. Everything is built here in code: light, sky, the dragon, a target
## to lock on to, a camera, and a control panel.
##
## Left side panel  = CONTROLS: stand-ins for the S Pen (Slide field, Tilt
##                    field, and a Hover / Touch / Pressure slider), plus look
##                    and breath. They feed PenControls, the same script the
##                    real pen will feed on the phone.
## Right side panel = TUNING (every adjustable setting on the rig and breath).
## Space bar (or the Breathe button) = the breath weapon button.
## Right-drag to orbit the camera, mouse wheel to zoom.
## ---------------------------------------------------------------------------

# The pen scripts are loaded by file path, so they work even before the
# Godot editor has registered their class names.
const PenControlsScript := preload("res://scripts/pen_controls.gd")
const PenFieldScript := preload("res://scripts/pen_field.gd")
const HeadCameraScript := preload("res://scripts/head_camera.gd")
const FlightScript := preload("res://scripts/flight.gd")
const TouchControlsScript := preload("res://scripts/touch_controls.gd")
const TargetingScript := preload("res://scripts/targeting.gd")
const WorldTerrainScript := preload("res://scripts/world_terrain.gd")
const DensityLegScript := preload("res://scripts/density_leg.gd")
const AttitudeIndicatorScript := preload("res://scripts/attitude_indicator.gd")
const WindFieldScript := preload("res://scripts/wind_field.gd")
const WindStreaksScript := preload("res://scripts/wind_streaks.gd")
const AirRiversScript := preload("res://scripts/air_rivers.gd")
const SpeedLinesScript := preload("res://scripts/speed_lines.gd")
const AirSightScript := preload("res://scripts/air_sight.gd")
const GustOrbsScript := preload("res://scripts/gust_orbs.gd")
const AirDustScript := preload("res://scripts/air_dust.gd")
const WingTrailScript := preload("res://scripts/wing_trail.gd")

var rig: DragonRig
var world_terrain      # the land (world_terrain.gd, using the Terrain3D add-on)
var wind               # the moving air (wind_field.gd)
var wind_streaks       # the lines that show rising and sinking air (wind_streaks.gd)
var speed_lines        # the lines that streak past him at speed (speed_lines.gd)
var air_rivers         # the rivers of air you can ride, drawn as flowing light (air_rivers.gd)
var wave_streaks      # the long swooping trails through mountain waves (wind_streaks.gd)
var dive_lines         # the orange lines showing his dive boost (speed_lines.gd)
var wind_lines         # the cyan lines showing his wind boost (speed_lines.gd)
var air_sight          # the glows showing useful currents far around (air_sight.gd)
var gust_orbs          # orbs of light tumbling at the fronts of gusts (gust_orbs.gd)
var air_dust           # green and red dust in the good and bad air (air_dust.gd)
var wing_trail         # the wide ribbon he leaves behind him (wing_trail.gd)
var attitude_readout   # the artificial-horizon dial (attitude_indicator.gd)
var pen               # a PenControls (see scripts/pen_controls.gd)
var slide_field       # a PenField (see scripts/pen_field.gd)
var tilt_field        # a PenField
## Which land to fly over: the original test hills, the plateau trial
## (the cracked plateau, canyon, valley and lake - see trial_land.gd), or the
## canyon leg built from a density field (see density_leg.gd).
@export_enum("Test hills", "Plateau trial", "Canyon leg (density field)") var land: int = 0
## On the plateau trial, how high above the rim he starts (feet). He starts
## at the head of the main crack, facing down the canyon.
@export_range(10.0, 3000.0, 10.0) var trial_start_height_ft: float = 120.0
## The old drifting wind trails (the arcs showing where the air itself
## drifts, and the mountain-wave trails). Off: they showed where the air goes
## rather than where flying gains, so the air rivers, the glows and the
## boost lines took over. Tick to bring them back.
@export var show_drift_trails := false
## On the plateau trial: green dust in the good air (jets, lift) and red
## dust in the bad air (wakes, sinking, rough air) - see air_dust.gd.
@export var show_air_dust := true
## With the air dust showing, hide the older air glows (air_sight.gd), whose
## colours would mix up with the dust's. Untick to see both.
@export var dust_hides_glows := true

var pen_label: Label
var sun_light: DirectionalLight3D
var breath: DragonBreath
var cam: OrbitCamera
var head_cam           # the game camera on a spring arm from his head (head_camera.gd)
var target: Node3D
var touch               # on-screen touch controls (touch_controls.gd)
var targeting           # crosshair and auto lock-on (targeting.gd)
var use_touch := false  # which control scheme is in use
var _pen_slider: HSlider
var flight            # flight physics (flight.gd)
var hud: Label
var _hud_vel := Vector3.INF     # his velocity, averaged for the readout (INF = not yet)
var _flight_log: Array[String] = []   # the last 20 seconds of flight, 10 lines a second
var _log_timer := 0.0
var _log_clock := 0.0
var status: Label
var _ui_breath_down := false


func _ready() -> void:
	_make_world()
	rig = DragonRig.new()
	rig.name = "DragonRig"
	add_child(rig)
	# Terrain3D keeps its physics collision switched on around the dragon.
	if world_terrain.has_terrain() and world_terrain.terrain != null:
		world_terrain.terrain.collision_target = rig
	# The canyon leg runs the way he starts out facing.
	if land == 2:
		world_terrain.face(rig.get_forward_world())
	breath = DragonBreath.new()
	breath.name = "DragonBreath"
	breath.terrain = world_terrain   # fireballs stop when they hit the ground
	rig.add_child(breath)
	pen = PenControlsScript.new()
	pen.name = "PenControls"
	pen.rig = rig
	add_child(pen)
	# Flight runs after PenControls each frame (it's added after it).
	flight = FlightScript.new()
	flight.name = "Flight"
	flight.rig = rig
	flight.pen = pen
	flight.terrain = world_terrain
	if land == 1 or land == 2:
		flight.start_height_ft = trial_start_height_ft
	add_child(flight)
	# The wind, the streaks that show its rising and sinking currents close
	# by, the air sight's glows that show the useful currents far around, and
	# the lines that show his speed. (The wind itself is the arrow beside the
	# attitude dial.)
	wind = WindFieldScript.new()
	wind.name = "Wind"
	wind.terrain = world_terrain
	add_child(wind)
	# On the canyon leg, the main wind blows at his back, up the canyon. (A
	# wind blowing FROM compass angle a moves toward (sin a, -cos a).)
	if land == 2:
		var fw: Vector3 = rig.get_forward_world()
		wind.wind_from_deg = fposmod(rad_to_deg(atan2(fw.x, -fw.z)), 360.0)
	flight.wind_field = wind
	wind.focus = rig   # reads the land around him ahead of time
	wind.sun = sun_light   # thermals favour slopes facing the sun
	wind_streaks = WindStreaksScript.new()
	wind_streaks.name = "WindStreaks"
	wind_streaks.wind_field = wind
	add_child(wind_streaks)
	# A second set just for mountain waves: long trails swooping up and down
	# through the waves behind the mountains, seen from far off.
	wave_streaks = WindStreaksScript.new()
	wave_streaks.name = "WaveStreaks"
	wave_streaks.wind_field = wind
	wave_streaks.waves_only = true
	wave_streaks.count = 40
	wave_streaks.far_spread_ft = 9000.0
	wave_streaks.spread_ft = 400.0
	wave_streaks.trail_length_ft = 3000.0
	wave_streaks.trail_points = 48
	wave_streaks.max_life_seconds = 40.0
	wave_streaks.show_from_fps = 2.0
	wave_streaks.width_ft = 4.0
	add_child(wave_streaks)
	if not show_drift_trails:
		for trails in [wind_streaks, wave_streaks]:
			trails.visible = false
			trails.set_process(false)
	# The rivers of air you can ride, as streams of flowing light.
	air_rivers = AirRiversScript.new()
	air_rivers.name = "AirRivers"
	air_rivers.wind_field = wind
	add_child(air_rivers)
	gust_orbs = GustOrbsScript.new()
	gust_orbs.name = "GustOrbs"
	gust_orbs.wind_field = wind
	add_child(gust_orbs)
	air_sight = AirSightScript.new()
	air_sight.name = "AirSight"
	air_sight.wind_field = wind
	add_child(air_sight)
	wing_trail = WingTrailScript.new()
	wing_trail.name = "WingTrail"
	wing_trail.flight = flight
	add_child(wing_trail)
	if show_air_dust and land == 1:
		air_dust = AirDustScript.new()
		air_dust.name = "AirDust"
		air_dust.wind_field = wind
		air_dust.terrain = world_terrain
		add_child(air_dust)
		if dust_hides_glows:
			air_sight.visible = false
			air_sight.set_process(false)
	speed_lines = SpeedLinesScript.new()
	speed_lines.name = "SpeedLines"
	speed_lines.flight = flight
	add_child(speed_lines)
	# The coloured boost lines beside the white ones: orange for the dive
	# boost, silvery cyan (like the gust orbs) for the wind boost.
	dive_lines = SpeedLinesScript.new()
	dive_lines.name = "DiveBoostLines"
	dive_lines.kind = 1
	dive_lines.count = 40
	dive_lines.colour = Color(1.0, 0.5, 0.15)
	dive_lines.opacity = 0.55
	dive_lines.thickness_ft = 0.1
	dive_lines.flight = flight
	add_child(dive_lines)
	wind_lines = SpeedLinesScript.new()
	wind_lines.name = "WindBoostLines"
	wind_lines.kind = 2
	wind_lines.count = 40
	wind_lines.colour = Color(0.55, 0.95, 1.0)
	wind_lines.opacity = 0.55
	wind_lines.thickness_ft = 0.1
	# (The wind's gifts are smaller than a dive's: all the lines by 6 mph.)
	wind_lines.boost_from_mph = 1.0
	wind_lines.boost_full_mph = 6.0
	wind_lines.flight = flight
	add_child(wind_lines)
	target = _make_target()
	cam = OrbitCamera.new()
	add_child(cam)
	cam.target = rig
	head_cam = HeadCameraScript.new()
	head_cam.name = "HeadCamera"
	head_cam.rig = rig
	head_cam.terrain = world_terrain   # keeps the camera above the ground
	head_cam.far = 4000.0
	add_child(head_cam)
	head_cam.current = true
	_build_ui()
	# The rig measures the dragon in its own _ready; point the camera behind him next frame.
	await get_tree().process_frame
	cam.set_forward(rig.get_forward_world())
	pen.begin()
	flight.begin()


func _process(_delta: float) -> void:
	# Show each field's current dead zone (it changes with the tuning sliders).
	if slide_field:
		slide_field.dead_zone = pen.slide_dead_zone if pen.pen_touching else pen.hover_dead_zone
	if tilt_field:
		tilt_field.dead_zone = pen.tilt_dead_zone
		tilt_field.center_dead_zone = pen.tilt_center_dead_zone
	# Breath button. With the S Pen, the side button can only be read while
	# the tip is off the screen (hovering), so breath only works then. With
	# the twin-stick touch controls, Space (or the Breathe button) still works.
	_keyboard_pen(_delta)
	breath.carrier_velocity = flight.velocity * 0.3048 if flight.flying else Vector3.ZERO
	var breath_pressed := Input.is_key_pressed(KEY_SPACE) or _ui_breath_down
	if use_touch:
		breath.set_button(breath_pressed or touch.breath_held)
	else:
		breath.set_button(breath_pressed and not pen.pen_touching)
	_update_hud()
	_record_flight(_delta)
	var names: Array[String] = ["Ready", "Inhaling", "Fireball", "Flamethrower", "Cooldown"]
	var s: String = names[breath.state]
	var extra := ""
	if breath.state == DragonBreath.State.INHALING:
		extra = "  %.2f s  (%d%% lungs)" % [breath.held, int(100.0 * breath.held / breath.lung_capacity)]
	elif breath.state == DragonBreath.State.STREAMING:
		extra = "  %.2f s left" % breath.stream_left
	elif breath.state == DragonBreath.State.COOLDOWN:
		extra = "  %.2f s" % breath.cooldown_left
	status.text = "Breath: " + s + extra


## --- Keyboard stand-ins for the pen (PC testing only) ---------------------
## The mouse can only work one field at a time, but the real pen changes
## pressure, slide and tilt all at once. These held keys let you combine them:
## hold a key for one control while you drag a field (or hold other keys) for
## the rest. While a key is held it takes over that control; let go and the
## control goes back to what its field or slider shows.
##   Pressure (held): H = Hover (pen lifted)   G = Glide (touching, below
##             0.01)   R = Resting flight (0.01, the lazy flap)   F = Full (1)
##   With none of those held: ' = more pressure, ; = less (moves the pressure
##             slider itself, so it stays where you leave it)
##   Tilt:     W = forward (nose down)   S = back (nose up)   A / D = lean
##   Slide:    I = forward (tuck)   K = back (flare / brake)   J / L = left / right
## (These are polled every frame rather than read as events, so they work even
## while a slider or field has the keyboard focus.)
## How fast ' and ; move the pressure slider, in whole slider lengths per
## second (the slider runs Hover, Touch, then 0.01 up to 1).
@export_range(0.05, 2.0, 0.05) var key_pressure_rate: float = 0.4
## How far a held key pushes the tilt and slide (1 = all the way to the edge).
@export_range(0.1, 1.0, 0.05) var key_tilt_amount: float = 1.0
@export_range(0.1, 1.0, 0.05) var key_slide_amount: float = 1.0
var _key_pressure_held := false
var _key_tilt_held := false
var _key_slide_held := false

func _keyboard_pen(delta: float) -> void:
	if use_touch or pen == null:
		return
	# Pressure state keys. If several are held, the later one in this list
	# wins (H, pen lifted, beats them all).
	var key_pr := -1.0
	if Input.is_key_pressed(KEY_G):
		key_pr = 0.001   # Glide: touching, below 0.01
	if Input.is_key_pressed(KEY_R):
		key_pr = 0.01    # Resting flight: the lazy flap
	if Input.is_key_pressed(KEY_F):
		key_pr = 1.0     # Full pressure
	if Input.is_key_pressed(KEY_H):
		key_pr = 0.0     # Hover: pen lifted
	# A tilt or slide key (W/A/S/D, I/J/K/L) on its own, with the slider on
	# Hover, touches the pen at gliding pressure - a real pen has to touch the
	# screen to tilt or slide. (This is what lets I run him along the ground.)
	var tilt_key := Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_I) or Input.is_key_pressed(KEY_J) or Input.is_key_pressed(KEY_K) or Input.is_key_pressed(KEY_L)
	if key_pr < 0.0 and tilt_key and _pen_slider.value < HOVER_END:
		key_pr = 0.001
	# With no state key held, ' and ; slide the pressure slider up and down.
	if key_pr < 0.0 and not _key_pressure_held:
		var nudge := (1.0 if Input.is_key_pressed(KEY_APOSTROPHE) else 0.0) - (1.0 if Input.is_key_pressed(KEY_SEMICOLON) else 0.0)
		if nudge != 0.0:
			_pen_slider.value = clampf(_pen_slider.value + nudge * key_pressure_rate * delta, 0.0, 1.0)
	if key_pr >= 0.0:
		pen.pen_touching = key_pr > 0.0
		pen.pen_pressure = key_pr
		pen_label.text = "Pen (key): " + ("Hover (lifted)" if key_pr == 0.0 else "pressure %.3f" % key_pr)
		_set_slide_field_mode(pen.pen_touching)
		_key_pressure_held = true
	elif _key_pressure_held:
		_key_pressure_held = false
		_on_pen_slider(_pen_slider.value)   # back to the slider's setting
	# Tilt and slide: each axis a key is pressing on is taken over; an axis
	# no key is pressing keeps its field's value.
	var t := _key_axes(KEY_A, KEY_D, KEY_W, KEY_S)
	if t != Vector3.ZERO or _key_tilt_held:
		var tv: Vector2 = tilt_field.value
		if t.z > 0.0:
			tv.x = t.x * key_tilt_amount
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_S):
			tv.y = t.y * key_tilt_amount
		pen.pen_tilt = tv
		_key_tilt_held = t != Vector3.ZERO
	var sl := _key_axes(KEY_J, KEY_L, KEY_I, KEY_K)
	if sl != Vector3.ZERO or _key_slide_held:
		var sv: Vector2 = slide_field.value
		if sl.z > 0.0:
			sv.x = sl.x * key_slide_amount
		if Input.is_key_pressed(KEY_I) or Input.is_key_pressed(KEY_K):
			sv.y = sl.y * key_slide_amount
		pen.pen_slide = sv
		_key_slide_held = sl != Vector3.ZERO


## Reads four keys as a direction: x = right minus left, y = forward minus
## back (forward is +1, matching the fields), z = 1 if left or right is held.
func _key_axes(left: Key, right: Key, fwd: Key, back: Key) -> Vector3:
	var x := (1.0 if Input.is_key_pressed(right) else 0.0) - (1.0 if Input.is_key_pressed(left) else 0.0)
	var y := (1.0 if Input.is_key_pressed(fwd) else 0.0) - (1.0 if Input.is_key_pressed(back) else 0.0)
	var held := 1.0 if (Input.is_key_pressed(left) or Input.is_key_pressed(right)) else 0.0
	var any := held + (1.0 if (Input.is_key_pressed(fwd) or Input.is_key_pressed(back)) else 0.0)
	return Vector3(x, y, held) if any > 0.0 else Vector3.ZERO


## A note on the readout for a few seconds after he touches down.
## The wind where he is, in words (for tests; the game shows it as the arrow
## beside the attitude dial): its speed and which way it comes
## FROM, as a clock around him (12 o'clock = from straight ahead - a
## headwind; 6 = from behind - a tailwind).
func _wind_note() -> String:
	var w: Vector3 = flight.wind_ft
	var flat := Vector2(w.x, w.z)
	if flat.length() < 0.5 * 1.46667:
		return "Wind calm"
	var fwd: Vector3 = flight.attitude * flight._fwd_flat
	var ahead := Vector2(fwd.x, fwd.z)
	if ahead.length() < 0.05:
		ahead = Vector2(flight._fwd_flat.x, flight._fwd_flat.z)
	# The way it comes FROM, as an angle clockwise from his nose. (Looking
	# down with x and z as the 2D axes, his right-hand side is a positive
	# turn from his nose.)
	var from := -flat
	var a := rad_to_deg(ahead.normalized().angle_to(from.normalized()))
	var clock := int(round(fposmod(a, 360.0) / 30.0)) % 12
	if clock == 0:
		clock = 12
	return "Wind %d mph from %d o'clock" % [int(round(flat.length() / 1.46667)), clock]


## The readout's warning about his wings: DROPPING while he drops on purpose
## (the touch sticks' brake held at a stop - his wings are folded, so they're
## not flying), otherwise STALL when the air meets his wings too steeply.
func _stall_note(v: Vector3) -> String:
	if pen.hover_drop:
		return "   DROPPING"
	if absf(flight.angle_of_attack) > flight.stall_angle and v.length() > 5.0:
		return "   STALL"
	return ""


func _touchdown_note() -> String:
	if flight.touchdown_age > 3.0:
		return ""
	var kind: String = {"soft": "Soft landing", "rough": "Rough landing", "hard": "HARD LANDING"}.get(flight.last_landing, "Landed")
	return "\n%s: came down at %d ft/s, %d mph along the ground" % [kind, int(flight.last_touchdown_fps), int(flight.last_touchdown_mph)]


## Flight readout at the top of the screen.
func _update_hud() -> void:
	if hud == null or flight == null:
		return
	var state := "flying"
	if not flight.flying:
		state = "pose bench (flight off)"
	elif flight.fallen:
		state = "FALLEN - press (0.01+) to get up" if rig.ragdoll_settled() else "FALLEN (tumbling)"
	elif flight.on_ground:
		state = "on the ground"
	elif flight.hang_pose > 0.5:
		state = "hovering (Flying Idle)" if rig.flap_pressure <= rig.flap_start_pressure + 0.001 else "hovering, climbing"
	elif rig.flap_pressure >= rig.flap_start_pressure:
		state = "flapping"
	else:
		state = "gliding"
	var v: Vector3 = flight.velocity
	# (Speed and climb are shown averaged over about a second: each
	# wingbeat bobs him up and down, and the bob alone would read as several
	# mph of speed while he hovers in one spot.)
	var k := 1.0 - exp(-1.0 * get_process_delta_time())
	_hud_vel = v if _hud_vel == Vector3.INF else _hud_vel.lerp(v, k)
	var shown: Vector3 = _hud_vel
	hud.text = "Heading %03d   Airspeed %d mph (%+.1f mph/s)   Ground %d mph   Height %d ft   Climb %+d ft/s   Nose vs path %+d deg   Lean %+d deg   Pitch %+d deg   %s%s" % [
		int(flight.heading_deg), int(round((shown - flight.wind_ft).length() / 1.46667)), flight.speed_change_mph_s, int(round(Vector2(shown.x, shown.z).length() / 1.46667)), int(flight.position_ft.y - flight.ground_here_ft - flight.hips_above_ground_ft),
		int(round(shown.y)), int(flight.angle_of_attack), int(flight.lean_deg), int(flight.pitch_deg), state,
		_stall_note(v) + _touchdown_note() + _hit_note()]
	# (Frames per second, and the air dust's share of each frame, to check
	# how the phone keeps up.)
	hud.text += "   %d fps" % Engine.get_frames_per_second()
	if air_dust != null:
		hud.text += " (dust %.1f ms)" % air_dust.spent_ms


## What just hit the rock (for two seconds), so you can see which part it
## was and how hard.
func _hit_note() -> String:
	if flight.fallen:
		return "\nFELL: %s" % flight.fall_cause if flight.fall_cause != "" else ""
	if flight.hit_age > 2.0:
		return ""
	return "\nHIT: %s at %d ft/s" % [flight.last_hit_part, int(flight.last_hit_fps)]


func _unhandled_key_input(event: InputEvent) -> void:
	# (Restart is Backspace: R is the Resting-flight pressure key.)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACKSPACE:
		flight.restart()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
		_save_flight_log()


## Keeps a rolling record of the last 20 seconds of flight (everything the
## pen and the physics are doing), so a problem can be saved and looked at.
func _record_flight(delta: float) -> void:
	if flight == null or not flight.flying:
		return
	_log_clock += delta
	_log_timer -= delta
	if _log_timer > 0.0:
		return
	_log_timer = 0.1
	var v: Vector3 = flight.velocity
	_flight_log.append("t %6.1f | pen %s pressure %.3f tilt (%.2f, %.2f) slide (%.2f, %.2f) | wings asked L %.2f R %.2f shown L %.2f R %.2f stroke %.2f | work pitch %.2f roll %.2f | pitch %+.0f lean %+.0f spin %s | speed %d mph climb %+.0f ft/s height %d ft nose-vs-path %+.0f | hover %.2f ground %s | held %s hang %.2f | head look yaw %+.0f pitch %+.0f (asked %+.0f, %+.0f) phone tilt (%.2f, %.2f) | fps %d" % [
		_log_clock, "touch" if pen.pen_touching else "HOVER", pen.pen_pressure, pen.pen_tilt.x, pen.pen_tilt.y, pen.pen_slide.x, pen.pen_slide.y,
		rig.wing_left, rig.wing_right, rig._wing_l, rig._wing_r, rig._stroke, pen.pitch_work, pen.roll_work,
		flight.pitch_deg, flight.lean_deg, flight.spin, int(v.length() / 1.46667), v.y, int(flight.position_ft.y), flight.angle_of_attack,
		flight.hang_pose, flight.on_ground,
		("%+.0f deg" % rad_to_deg(asin(clampf(flight._hold_d.y, -1.0, 1.0)))) if flight._hold_active else "none", flight._hang,
		rig._look_yaw, rig._look_pitch, rig.look_yaw_target, rig.look_pitch_target, pen.phone_tilt.x, pen.phone_tilt.y, Engine.get_frames_per_second()])
	while _flight_log.size() > 200:
		_flight_log.pop_front()


## Saves the last 20 seconds of flight to tests/flight_log.txt (P or the button).
## (Not F9: with the Godot editor open, F9 also pauses the game in its debugger.)
func _save_flight_log() -> void:
	var f := FileAccess.open("res://tests/flight_log.txt", FileAccess.WRITE)
	if f == null:
		return
	f.store_string("\n".join(_flight_log))
	f.close()
	if hud:
		hud.text += "\n(flight log saved)"


func _make_world() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun_light = sun
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 600.0
	add_child(sun)
	# The land: hills and mountains (Terrain3D), about 5 miles across - or
	# the canyon leg, built from a density field.
	if land == 2:
		world_terrain = DensityLegScript.new()
		world_terrain.name = "CanyonLeg"
	else:
		world_terrain = WorldTerrainScript.new()
		world_terrain.name = "WorldTerrain"
		world_terrain.land_kind = land
	add_child(world_terrain)
	world_terrain.build(null)
	# Beyond the land: a huge checkered plane (each square 100 ft) so speed
	# and height can be judged, sitting just under the land's flat edges.
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30000.0, 30000.0) * 0.3048
	ground.mesh = pm
	var gs := Shader.new()
	gs.code = """
shader_type spatial;
void fragment() {
	vec3 w = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz / 0.3048;
	float c = mod(floor(w.x / 100.0) + floor(w.z / 100.0), 2.0);
	ALBEDO = mix(vec3(0.30, 0.42, 0.25), vec3(0.36, 0.50, 0.30), c);
	ROUGHNESS = 1.0;
}
"""
	var gm := ShaderMaterial.new()
	gm.shader = gs
	ground.material_override = gm
	ground.position.y = -0.5
	add_child(ground)
	# A solid floor for anything using Godot's physics (the ragdoll) beyond
	# the land. (The land itself has Terrain3D's own collision.)
	var floor_body := StaticBody3D.new()
	var floor_shape := CollisionShape3D.new()
	floor_shape.shape = WorldBoundaryShape3D.new()
	floor_body.add_child(floor_shape)
	floor_body.position.y = -0.5
	add_child(floor_body)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var pillar_mats := []
	for col in [Color(0.75, 0.25, 0.2), Color(0.85, 0.75, 0.25), Color(0.25, 0.4, 0.8), Color(0.9, 0.9, 0.9)]:
		var pmat := StandardMaterial3D.new()
		pmat.albedo_color = col
		pillar_mats.append(pmat)
	# (The coloured landmark pillars are only for the test hills; the plateau
	# trial has its own landmarks.)
	for i in (80 if land == 0 else 0):
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var h := rng.randf_range(150.0, 600.0)
		bm.size = Vector3(40.0, h, 40.0) * 0.3048
		var r := rng.randf_range(400.0, 9000.0)
		var a := rng.randf() * TAU
		# Pillars are coloured by direction from the start, as landmarks:
		# ahead red, right yellow, behind blue, left white (the start faces "ahead").
		bm.material = pillar_mats[int(fposmod(a - PI / 4.0, TAU) / (PI / 2.0)) % 4]
		mi.mesh = bm
		# Standing on the land (sunk 30 ft so they don't float on slopes).
		var px := cos(a) * r
		var pz := sin(a) * r
		var base: float = world_terrain.height_ft_at(Vector3(px, 0.0, pz)) - 30.0
		bm.size.y += 30.0 * 0.3048
		mi.position = Vector3(px, base + (h + 30.0) * 0.5, pz) * 0.3048
		add_child(mi)


## Stand-in targets for the lock-on: blue balls (12 ft across) floating
## around the start, until there are other dragons. Returns the first one.
func _make_target() -> Node3D:
	var first: Node3D = null
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 10:
		var b := _make_one_target()
		var r := rng.randf_range(600.0, 4000.0)
		var a := rng.randf() * TAU
		var bx := cos(a) * r
		var bz := sin(a) * r
		# (Heights are above the land under them.)
		b.position = Vector3(bx, world_terrain.height_ft_at(Vector3(bx, 0.0, bz)) + rng.randf_range(900.0, 2000.0), bz) * 0.3048
		if first == null:
			first = b
	return first


func _make_one_target() -> Node3D:
	var t := MeshInstance3D.new()
	t.add_to_group("lock_targets")
	var m := SphereMesh.new()
	m.radius = 6.0 * 0.3048
	m.height = 12.0 * 0.3048
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.7, 1.0)
	m.material = mat
	t.mesh = m
	add_child(t)
	return t


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var left := _panel(layer, true)
	var right := _panel(layer, false)

	hud = Label.new()
	hud.anchor_left = 0.5
	hud.anchor_right = 0.5
	hud.offset_left = -330
	hud.offset_right = 330
	hud.offset_top = 8
	hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hud.add_theme_font_size_override("font_size", 18)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud)
	# The artificial horizon: his nose and bank angles at a glance.
	attitude_readout = AttitudeIndicatorScript.new()
	attitude_readout.flight = flight
	layer.add_child(attitude_readout)
	# Crosshair and lock-on, drawn over the game view.
	targeting = TargetingScript.new()
	targeting.rig = rig
	targeting.breath = breath
	layer.add_child(targeting)
	# Touch controls (hidden unless chosen below).
	touch = TouchControlsScript.new()
	touch.pen = pen
	touch.flight = flight
	touch.visible = false
	layer.add_child(touch)
	_header(left, "Controls")
	var scheme := OptionButton.new()
	scheme.add_item("Controls: S Pen (fields below)")
	scheme.add_item("Controls: touch sticks (floating; left = nose & bank, right = throttle, brake & yaw)")
	scheme.item_selected.connect(func(i):
		use_touch = i == 1
		touch.visible = use_touch
		if not use_touch:
			# Back to the pen fields: take the pen state from them again.
			pen.pen_tilt = tilt_field.value
			pen.pen_slide = slide_field.value
			_on_pen_slider(_pen_slider.value))
	left.add_child(scheme)
	var fly_box := CheckBox.new()
	fly_box.text = "Flight physics on (Backspace = restart in the air)"
	fly_box.button_pressed = true
	fly_box.toggled.connect(func(on): flight.flying = on)
	left.add_child(fly_box)
	var restart_btn := Button.new()
	restart_btn.text = "Restart flight (Backspace)"
	restart_btn.pressed.connect(func(): flight.restart())
	left.add_child(restart_btn)
	var log_btn := Button.new()
	log_btn.text = "Save last 20 s of flight (P)"
	log_btn.pressed.connect(_save_flight_log)
	left.add_child(log_btn)
	# --- S Pen stand-ins --------------------------------------------------
	_pen_pressure_slider(left)
	slide_field = PenFieldScript.new()
	_set_slide_field_mode(false)
	slide_field.changed.connect(func(v): pen.pen_slide = v)
	left.add_child(slide_field)
	tilt_field = PenFieldScript.new()
	tilt_field.title = "TILT (dragon)"
	tilt_field.edge_labels = ["forward: nose down", "back: nose up", "lean L", "lean R"]
	tilt_field.changed.connect(func(v): pen.pen_tilt = v)
	left.add_child(tilt_field)
	# Stand-in for tilting the PHONE itself (its motion sensor): turns his head
	# while flying, with either control scheme.
	var phone_field = PenFieldScript.new()
	phone_field.title = "PHONE TILT (head)"
	phone_field.edge_labels = ["top away: look down", "top toward you: look up", "look L", "look R"]
	phone_field.changed.connect(func(v): pen.phone_tilt = v)
	left.add_child(phone_field)
	_set_slide_field_mode(pen.pen_touching)
	var hint := Label.new()
	hint.text = "Click or drag in a field; the dot stays put.\nDouble-click a field to center it.\nHover: the pad turns his head; the camera follows it.\nKEYS (hold, to combine with the mouse):\n  pressure H hover  G glide  R rest (0.01)  F full\n  ' / ; = more / less pressure (stays)\n  tilt W/S fwd/back  A/D lean   slide I/K tuck/brake  J/L\n  on the ground: I run  K stop  J/L turn  W/A/S/D look"
	hint.modulate = Color(1, 1, 1, 0.6)
	left.add_child(hint)
	# --- Other controls ---------------------------------------------------
	_control_slider(left, "Look left / right (deg)", -120.0, 120.0, 1.0, func(v): rig.look_yaw_target = v)
	_control_slider(left, "Look down / up (deg)", -90.0, 90.0, 1.0, func(v): rig.look_pitch_target = v)
	var free_cam := CheckBox.new()
	free_cam.text = "Free orbit camera (right-drag, wheel) instead of head camera"
	free_cam.toggled.connect(func(on):
		cam.current = on
		head_cam.current = not on)
	left.add_child(free_cam)
	var btn := Button.new()
	btn.text = "Breath button (hold) - or hold Space. S Pen: only while hovering"
	btn.custom_minimum_size.y = 44
	btn.button_down.connect(func(): _ui_breath_down = true)
	btn.button_up.connect(func(): _ui_breath_down = false)
	left.add_child(btn)
	status = Label.new()
	left.add_child(status)
	var tip := Label.new()
	tip.text = "Right-drag: orbit camera.  Wheel: zoom."
	tip.modulate = Color(1, 1, 1, 0.6)
	left.add_child(tip)

	_header(right, "Tuning: flight")
	_tuning_for(right, flight)
	_header(right, "Tuning: attitude readout (nose / bank dial)")
	_tuning_for(right, attitude_readout)
	_header(right, "Tuning: crosshair and lock-on")
	_tuning_for(right, targeting)
	_header(right, "Tuning: touch controls")
	_tuning_for(right, touch)
	_header(right, "Tuning: pen")
	_tuning_for(right, pen)
	_header(right, "Tuning: head camera")
	_tuning_for(right, head_cam)
	_header(right, "Tuning: rig")
	_tuning_for(right, rig)
	_header(right, "Tuning: breath")
	_tuning_for(right, breath)


func _panel(layer: CanvasLayer, on_left: bool) -> VBoxContainer:
	var bg := PanelContainer.new()
	bg.custom_minimum_size = Vector2(330, 0)
	bg.anchor_top = 0.0
	bg.anchor_bottom = 1.0
	if on_left:
		bg.anchor_left = 0.0
		bg.anchor_right = 0.0
		bg.offset_right = 330
	else:
		bg.anchor_left = 1.0
		bg.anchor_right = 1.0
		bg.offset_left = -330
	layer.add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bg.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	return box


func _header(box: VBoxContainer, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	box.add_child(l)


## The pen's contact slider. From the left: Hover (pen above the screen),
## Touch (tip resting on the screen below 0.01 pressure, which glides with
## wing control), then pressure from 0.01 up to 1 in thousandths.
## (The Hover and Touch zones are wide so they are easy to click.)
const HOVER_END := 0.1
const TOUCH_END := 0.2

func _pen_pressure_slider(box: VBoxContainer) -> void:
	pen_label = Label.new()
	box.add_child(pen_label)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.0001
	s.value = 0.0
	s.custom_minimum_size.y = 28
	s.value_changed.connect(_on_pen_slider)
	box.add_child(s)
	_pen_slider = s
	var marks := Label.new()
	marks.text = "Hover | Touch | 0.01 ------------ pressure ------------ 1"
	marks.modulate = Color(1, 1, 1, 0.6)
	marks.add_theme_font_size_override("font_size", 11)
	box.add_child(marks)
	_on_pen_slider(0.0)


func _on_pen_slider(v: float) -> void:
	if v < HOVER_END:
		pen.pen_touching = false
		pen.pen_pressure = 0.0
		pen_label.text = "Pen: Hover (not touching)"
	elif v < TOUCH_END:
		pen.pen_touching = true
		pen.pen_pressure = 0.001
		pen_label.text = "Pen: Touch (below 0.01, gliding)"
	else:
		var pr := snappedf(lerpf(0.01, 1.0, (v - TOUCH_END) / (1.0 - TOUCH_END)), 0.001)
		pen.pen_touching = true
		pen.pen_pressure = pr
		pen_label.text = "Pen: pressure %.3f" % pr
	_set_slide_field_mode(pen.pen_touching)


## The Slide field is the pad under the pen. Touching, it works the wings;
## hovering, it is the hover spot that steers the camera (and Tilt is ignored).
func _set_slide_field_mode(touching: bool) -> void:
	if slide_field == null:
		return
	if touching:
		slide_field.title = "SLIDE (wings)"
		slide_field.edge_labels = ["forward: tuck", "back: flare", "left", "right"]
	else:
		slide_field.title = "HOVER SPOT (head + camera)"
		slide_field.edge_labels = ["head down", "head up", "head L", "head R"]
	slide_field.queue_redraw()
	if tilt_field:
		tilt_field.active = touching


func _control_slider(box: VBoxContainer, label: String, lo: float, hi: float, step: float, on_change: Callable) -> void:
	var l := Label.new()
	box.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = 0.0
	s.custom_minimum_size.y = 24
	s.value_changed.connect(func(v):
		l.text = "%s: %s" % [label, str(snappedf(v, step))]
		on_change.call(v))
	box.add_child(s)
	l.text = "%s: %s" % [label, str(snappedf(0.0, step))]


## Makes a slider (or checkbox) for every @export setting on a node,
## using the ranges written in that node's script.
func _tuning_for(box: VBoxContainer, node: Object) -> void:
	for prop in node.get_property_list():
		if not (prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE) or not (prop.usage & PROPERTY_USAGE_EDITOR):
			continue
		var pname: String = prop.name
		if (prop.type == TYPE_FLOAT or prop.type == TYPE_INT) and prop.hint == PROPERTY_HINT_RANGE:
			var parts: PackedStringArray = str(prop.hint_string).split(",")
			var l := Label.new()
			box.add_child(l)
			var s := HSlider.new()
			s.min_value = float(parts[0])
			s.max_value = float(parts[1])
			s.step = float(parts[2]) if parts.size() > 2 else 0.01
			s.value = node.get(pname)
			s.custom_minimum_size.y = 22
			var nice := pname.capitalize()
			l.text = "%s: %s" % [nice, str(snappedf(s.value, s.step))]
			s.value_changed.connect(func(v):
				node.set(pname, int(v) if prop.type == TYPE_INT else v)
				l.text = "%s: %s" % [nice, str(snappedf(v, s.step))])
			box.add_child(s)
		elif prop.type == TYPE_BOOL:
			var c := CheckBox.new()
			c.text = pname.capitalize()
			c.button_pressed = node.get(pname)
			c.toggled.connect(func(on): node.set(pname, on))
			box.add_child(c)
		elif prop.type == TYPE_COLOR:
			var row := HBoxContainer.new()
			var l := Label.new()
			l.text = pname.capitalize()
			row.add_child(l)
			var cp := ColorPickerButton.new()
			cp.color = node.get(pname)
			cp.custom_minimum_size = Vector2(60, 22)
			cp.color_changed.connect(func(col): node.set(pname, col))
			row.add_child(cp)
			box.add_child(row)
