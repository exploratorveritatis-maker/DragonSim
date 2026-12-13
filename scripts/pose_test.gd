extends Node3D
## Pose Test
## ---------------------------------------------------------------------------
## The PC test bench, and the base the phone game (mobile_game.gd) is built
## on. Everything is built here in code: light, sky, land, wind, the dragon,
## his flight, targets to lock on to, cameras, and the screen controls.
##
## The dragon is flown with the touch sticks (touch_controls.gd) - on the
## PC, the mouse stands in for a thumb. The sticks write into the controls
## state (pen_controls.gd), which works his wings and body.
## Left side panel  = a few test controls (flight on/off, restart, flight
##                    log, look, free camera, breath).
## Right side panel = TUNING (every adjustable setting).
## Space bar (or the Breathe button) = the breath weapon button.
## Backspace = restart in the air. P = save the last 20 s of flight.
## ---------------------------------------------------------------------------

# The pen scripts are loaded by file path, so they work even before the
# Godot editor has registered their class names.
const PenControlsScript := preload("res://scripts/pen_controls.gd")
const HeadCameraScript := preload("res://scripts/head_camera.gd")
const FlightScript := preload("res://scripts/flight.gd")
const TouchControlsScript := preload("res://scripts/touch_controls.gd")
const TargetingScript := preload("res://scripts/targeting.gd")
const WorldTerrainScript := preload("res://scripts/world_terrain.gd")
const DensityLegScript := preload("res://scripts/density_leg.gd")
const SkyTestScript := preload("res://scripts/sky_test_land.gd")
const AirSolverScript := preload("res://scripts/air_solver.gd")
const BoostPadsScript := preload("res://scripts/boost_pads.gd")
const TrackLandScript := preload("res://scripts/track_land.gd")
const RaceScript := preload("res://scripts/race.gd")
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
var air_solver         # the solved air round the rock (air_solver.gd; the sky test)
var boost_pads         # boost gates and lift arrows (boost_pads.gd; the sky test and tracks)
var race               # the race: clock, rings, finish (race.gd; tracks only)
var attitude_readout   # the artificial-horizon dial (attitude_indicator.gd)
var pen               # the controls state the sticks write into (pen_controls.gd)
## Which land to fly over: the original test hills, the plateau trial
## (the cracked plateau, canyon, valley and lake - see trial_land.gd), or the
## canyon leg built from a density field (see density_leg.gd), the sky test
## (see sky_test_land.gd), or a race track (see track_land.gd and race.gd).
@export_enum("Test hills", "Plateau trial", "Canyon leg (density field)", "Sky test (solved air)", "Track 1 (race)") var land: int = 0
## Sky test: how high he starts (feet).
@export_range(20.0, 2000.0, 10.0) var sky_test_start_height_ft: float = 250.0
## Sky test and tracks: the plain wind's speed (mph). The rock's boosts scale with it:
## a squeeze that adds 10% adds 3 mph to a 30 mph wind (before Boost Gain).
@export_range(0.0, 80.0, 1.0) var sky_test_wind_mph: float = 30.0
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

var sun_light: DirectionalLight3D
var breath: DragonBreath
var cam: OrbitCamera
var head_cam           # the game camera on a spring arm from his head (head_camera.gd)
var target: Node3D
var touch               # on-screen touch controls (touch_controls.gd)
var targeting           # crosshair and auto lock-on (targeting.gd)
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
	# The canyon leg (and the sky test's course) runs the way he starts out
	# facing.
	if land >= 2:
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
	elif land == 3:
		flight.start_height_ft = sky_test_start_height_ft
	elif land == 4:
		# A race track: he starts standing on the start mesa, and running
		# off its edge launches him into the dive.
		flight.start_on_ground = true
		flight.ledges_launch_him = true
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
	if land >= 2:
		var fw: Vector3 = rig.get_forward_world()
		wind.wind_from_deg = fposmod(rad_to_deg(atan2(fw.x, -fw.z)), 360.0)
	if land >= 3:
		# The sky test and tracks: the air is solved from the rock, for one steady wind
		# (no wandering), on the graphics card while the game starts.
		wind.direction_wander_deg = 0.0
		wind.strength_wander = 0.0
		wind.wind_mph = sky_test_wind_mph
		air_solver = AirSolverScript.new()
		air_solver.name = "AirSolver"
		air_solver.land = world_terrain
		air_solver.wind_field = wind
		add_child(air_solver)
		air_solver.start()
		wind.solved_air = air_solver
		boost_pads = BoostPadsScript.new()
		boost_pads.name = "BoostPads"
		boost_pads.land = world_terrain
		boost_pads.flight = flight
		add_child(boost_pads)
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
	if show_air_dust and (land == 1 or land >= 3):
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
	if land == 4:
		# The race (after Flight has begun, since it puts him on the start).
		race = RaceScript.new()
		race.name = "Race"
		race.land = world_terrain
		race.flight = flight
		race.game = self
		add_child(race)


## Restart: back to the start (on a track, the race starts over too).
func restart_run() -> void:
	if race != null:
		race.reset()
	else:
		flight.restart()


func _process(_delta: float) -> void:
	# Breath: Space, the Breathe button, or the sticks' Breath button.
	breath.carrier_velocity = flight.velocity * 0.3048 if flight.flying else Vector3.ZERO
	var breath_pressed := Input.is_key_pressed(KEY_SPACE) or _ui_breath_down
	breath.set_button(breath_pressed or (touch != null and touch.breath_held))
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
	if air_solver != null and not air_solver.done:
		hud.text += "   SOLVING THE AIR %d%%" % int(air_solver.progress * 100.0)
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
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_BACKSPACE:
		restart_run()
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
	_flight_log.append("t %6.1f | pen %s pressure %.3f tilt (%.2f, %.2f) slide (%.2f, %.2f) | wings asked L %.2f R %.2f shown L %.2f R %.2f stroke %.2f | work pitch %.2f roll %.2f | pitch %+.0f lean %+.0f spin %s | speed %d mph climb %+.0f ft/s height %d ft nose-vs-path %+.0f | hover %.2f ground %s | hang %.2f | head look yaw %+.0f pitch %+.0f (asked %+.0f, %+.0f) | fps %d" % [
		_log_clock, "sticks" if pen.pen_touching else "let go", pen.pen_pressure, pen.pen_tilt.x, pen.pen_tilt.y, pen.pen_slide.x, pen.pen_slide.y,
		rig.wing_left, rig.wing_right, rig._wing_l, rig._wing_r, rig._stroke, pen.pitch_work, pen.roll_work,
		flight.pitch_deg, flight.lean_deg, flight.spin, int(v.length() / 1.46667), v.y, int(flight.position_ft.y), flight.angle_of_attack,
		flight.hang_pose, flight.on_ground,
		flight._hang,
		rig._look_yaw, rig._look_pitch, rig.look_yaw_target, rig.look_pitch_target, Engine.get_frames_per_second()])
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
	elif land == 3:
		world_terrain = SkyTestScript.new()
		world_terrain.name = "SkyTest"
	elif land == 4:
		world_terrain = TrackLandScript.new()
		world_terrain.name = "Track1"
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
	# The touch sticks (the mouse stands in for a thumb on the PC).
	touch = TouchControlsScript.new()
	touch.pen = pen
	touch.flight = flight
	layer.add_child(touch)
	_header(left, "Controls")
	var fly_box := CheckBox.new()
	fly_box.text = "Flight physics on (Backspace = restart in the air)"
	fly_box.button_pressed = true
	fly_box.toggled.connect(func(on): flight.flying = on)
	left.add_child(fly_box)
	var restart_btn := Button.new()
	restart_btn.text = "Restart flight (Backspace)"
	restart_btn.pressed.connect(restart_run)
	left.add_child(restart_btn)
	var log_btn := Button.new()
	log_btn.text = "Save last 20 s of flight (P)"
	log_btn.pressed.connect(_save_flight_log)
	left.add_child(log_btn)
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
	btn.text = "Breath button (hold) - or hold Space"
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
	_header(right, "Tuning: controls state (wings, head)")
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
